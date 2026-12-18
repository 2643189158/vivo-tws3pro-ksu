#include "art_symbol_resolver.hpp"

#include <dlfcn.h>
#include <elf.h>
#include <fcntl.h>
#include <linux/xz.h>
#include <sys/mman.h>
#include <sys/stat.h>
#include <unistd.h>

#include <algorithm>
#include <cerrno>
#include <cstring>
#include <cstdio>
#include <limits>
#include <cstdlib>

namespace {
constexpr std::size_t kInitialDebugSize = 1U << 20;
constexpr std::size_t kMaxDebugSize = 128U << 20;
constexpr std::uint32_t kMaxDictionary = 1U << 26;

bool in_bounds(std::size_t total, std::uint64_t offset, std::uint64_t size) {
    if (offset > total) return false;
    return size <= total - static_cast<std::size_t>(offset);
}

bool starts_with(std::string_view text, std::string_view prefix) {
    return text.size() >= prefix.size() && text.substr(0, prefix.size()) == prefix;
}

bool valid_elf64(const std::uint8_t* image, std::size_t size) {
    if (image == nullptr || size < sizeof(Elf64_Ehdr)) return false;
    const auto* ehdr = reinterpret_cast<const Elf64_Ehdr*>(image);
    return std::memcmp(ehdr->e_ident, ELFMAG, SELFMAG) == 0
            && ehdr->e_ident[EI_CLASS] == ELFCLASS64
            && ehdr->e_ident[EI_DATA] == ELFDATA2LSB
            && ehdr->e_shentsize == sizeof(Elf64_Shdr)
            && ehdr->e_shnum != 0
            && in_bounds(size, ehdr->e_shoff,
                         static_cast<std::uint64_t>(ehdr->e_shnum) * sizeof(Elf64_Shdr));
}

const Elf64_Shdr* section_table(const std::uint8_t* image) {
    const auto* ehdr = reinterpret_cast<const Elf64_Ehdr*>(image);
    return reinterpret_cast<const Elf64_Shdr*>(image + ehdr->e_shoff);
}

std::string trim_left(std::string value) {
    const auto first = value.find_first_not_of(' ');
    if (first == std::string::npos) return {};
    value.erase(0, first);
    return value;
}
}

ArtSymbolResolver::ArtSymbolResolver() {
    if (!discover_art()) return;
    map_art();
}

ArtSymbolResolver::~ArtSymbolResolver() {
    unmap_art();
}

bool ArtSymbolResolver::ready() const {
    return art_.data != nullptr && art_.size != 0 && load_bias_ != 0;
}

const std::string& ArtSymbolResolver::path() const {
    return art_path_;
}

bool ArtSymbolResolver::discover_art() {
    FILE* maps = fopen("/proc/self/maps", "r");
    if (maps == nullptr) return false;
    std::string selected_path;
    std::uintptr_t selected_bias = 0;
    char* line = nullptr;
    size_t capacity = 0;
    while (getline(&line, &capacity, maps) >= 0) {
        unsigned long long start = 0, end = 0, offset = 0;
        int path_offset = 0;
        if (sscanf(line, "%llx-%llx %*4s %llx %*s %*s %n", &start, &end, &offset, &path_offset) != 3) continue;
        std::string pathname = trim_left(line + path_offset);
        pathname.erase(pathname.find_last_not_of("\r\n") + 1);
        if (pathname.size() < 10 || pathname.substr(pathname.size() - 10) != "/libart.so") continue;
        if (start < offset) continue;
        const auto bias = static_cast<std::uintptr_t>(start - offset);
        if ((selected_path.empty() || pathname == selected_path) &&
                (selected_path.empty() || bias < selected_bias)) {
            selected_path = pathname;
            selected_bias = bias;
        }
    }
    free(line);
    fclose(maps);
    if (selected_path.empty()) return false;
    art_path_ = selected_path;
    load_bias_ = selected_bias;
    return true;
}
bool ArtSymbolResolver::map_art() {
    art_.fd = open(art_path_.c_str(), O_RDONLY | O_CLOEXEC);
    if (art_.fd < 0) return false;

    struct stat st {};
    if (fstat(art_.fd, &st) != 0 || st.st_size <= 0) {
        unmap_art();
        return false;
    }
    art_.size = static_cast<std::size_t>(st.st_size);
    void* mapping = mmap(nullptr, art_.size, PROT_READ, MAP_PRIVATE, art_.fd, 0);
    if (mapping == MAP_FAILED) {
        unmap_art();
        return false;
    }
    art_.data = static_cast<const std::uint8_t*>(mapping);
    if (!valid_elf64(art_.data, art_.size)) {
        unmap_art();
        return false;
    }
    return true;
}

void ArtSymbolResolver::unmap_art() {
    if (art_.data != nullptr) {
        munmap(const_cast<std::uint8_t*>(art_.data), art_.size);
        art_.data = nullptr;
    }
    if (art_.fd >= 0) {
        close(art_.fd);
        art_.fd = -1;
    }
    art_.size = 0;
}

std::uintptr_t ArtSymbolResolver::find_value_in_sections(
        const std::uint8_t* image, std::size_t size, std::string_view query,
        bool prefix, std::uint32_t section_type) const {
    if (!valid_elf64(image, size)) return 0;
    const auto* ehdr = reinterpret_cast<const Elf64_Ehdr*>(image);
    const auto* shdr = section_table(image);

    for (std::uint16_t i = 0; i < ehdr->e_shnum; ++i) {
        const auto& symsec = shdr[i];
        if (symsec.sh_type != section_type || symsec.sh_entsize != sizeof(Elf64_Sym)) continue;
        if (symsec.sh_link >= ehdr->e_shnum) continue;
        if (!in_bounds(size, symsec.sh_offset, symsec.sh_size)) continue;

        const auto& strsec = shdr[symsec.sh_link];
        if (strsec.sh_type != SHT_STRTAB || !in_bounds(size, strsec.sh_offset, strsec.sh_size)) continue;

        const auto* symbols = reinterpret_cast<const Elf64_Sym*>(image + symsec.sh_offset);
        const auto count = static_cast<std::size_t>(symsec.sh_size / sizeof(Elf64_Sym));
        const char* strings = reinterpret_cast<const char*>(image + strsec.sh_offset);
        const auto strings_size = static_cast<std::size_t>(strsec.sh_size);

        for (std::size_t j = 0; j < count; ++j) {
            const auto& symbol = symbols[j];
            if (symbol.st_value == 0 || symbol.st_shndx == SHN_UNDEF || symbol.st_name >= strings_size) continue;
            const char* name = strings + symbol.st_name;
            const auto remaining = strings_size - symbol.st_name;
            const void* end = std::memchr(name, '\0', remaining);
            if (end == nullptr) continue;
            const auto length = static_cast<const char*>(end) - name;
            std::string_view candidate(name, static_cast<std::size_t>(length));
            if ((!prefix && candidate == query) || (prefix && starts_with(candidate, query))) {
                return static_cast<std::uintptr_t>(symbol.st_value);
            }
        }
    }
    return 0;
}

std::uintptr_t ArtSymbolResolver::find_value(
        const std::uint8_t* image, std::size_t size, std::string_view query, bool prefix) const {
    auto value = find_value_in_sections(image, size, query, prefix, SHT_DYNSYM);
    if (value != 0) return value;
    return find_value_in_sections(image, size, query, prefix, SHT_SYMTAB);
}

bool ArtSymbolResolver::load_debugdata() {
    if (debug_attempted_) return !debug_.empty();
    debug_attempted_ = true;
    if (!valid_elf64(art_.data, art_.size)) return false;

    const auto* ehdr = reinterpret_cast<const Elf64_Ehdr*>(art_.data);
    const auto* shdr = section_table(art_.data);
    if (ehdr->e_shstrndx >= ehdr->e_shnum) return false;
    const auto& shstr = shdr[ehdr->e_shstrndx];
    if (!in_bounds(art_.size, shstr.sh_offset, shstr.sh_size)) return false;
    const char* names = reinterpret_cast<const char*>(art_.data + shstr.sh_offset);

    const std::uint8_t* compressed = nullptr;
    std::size_t compressed_size = 0;
    for (std::uint16_t i = 0; i < ehdr->e_shnum; ++i) {
        const auto& sec = shdr[i];
        if (sec.sh_name >= shstr.sh_size) continue;
        const char* name = names + sec.sh_name;
        const auto remaining = static_cast<std::size_t>(shstr.sh_size - sec.sh_name);
        if (std::memchr(name, '\0', remaining) == nullptr) continue;
        if (std::strcmp(name, ".gnu_debugdata") != 0) continue;
        if (!in_bounds(art_.size, sec.sh_offset, sec.sh_size)) return false;
        compressed = art_.data + sec.sh_offset;
        compressed_size = static_cast<std::size_t>(sec.sh_size);
        break;
    }
    if (compressed == nullptr || compressed_size == 0) return false;

    static std::once_flag crc_once;
    std::call_once(crc_once, [] {
        xz_crc32_init();
#ifdef XZ_USE_CRC64
        xz_crc64_init();
#endif
    });

    xz_dec* decoder = xz_dec_init(XZ_DYNALLOC, kMaxDictionary);
    if (decoder == nullptr) return false;

    std::vector<std::uint8_t> output(kInitialDebugSize);
    xz_buf buffer {};
    buffer.in = compressed;
    buffer.in_pos = 0;
    buffer.in_size = compressed_size;
    buffer.out = output.data();
    buffer.out_pos = 0;
    buffer.out_size = output.size();

    bool success = false;
    for (;;) {
        const auto result = xz_dec_run(decoder, &buffer);
        if (result == XZ_STREAM_END) {
            output.resize(buffer.out_pos);
            success = valid_elf64(output.data(), output.size());
            break;
        }
        if (result == XZ_UNSUPPORTED_CHECK) continue;
        if (result != XZ_OK) break;

        if (buffer.out_pos == buffer.out_size) {
            if (output.size() >= kMaxDebugSize) break;
            const auto new_size = std::min(output.size() * 2, kMaxDebugSize);
            output.resize(new_size);
            buffer.out = output.data();
            buffer.out_size = output.size();
            continue;
        }

        if (buffer.in_pos == buffer.in_size) break;
    }

    xz_dec_end(decoder);
    if (!success) return false;
    debug_ = std::move(output);
    return true;
}

void* ArtSymbolResolver::resolve(std::string_view name) {
    std::lock_guard<std::mutex> lock(mutex_);
    const std::string key(name);
    if (const auto it = exact_cache_.find(key); it != exact_cache_.end()) return it->second;

    if (void* exported = dlsym(RTLD_DEFAULT, key.c_str()); exported != nullptr) {
        exact_cache_.emplace(key, exported);
        return exported;
    }

    std::uintptr_t value = find_value(art_.data, art_.size, name, false);
    if (value == 0 && load_debugdata()) {
        value = find_value(debug_.data(), debug_.size(), name, false);
    }
    void* result = value == 0 ? nullptr : reinterpret_cast<void*>(load_bias_ + value);
    exact_cache_.emplace(key, result);
    return result;
}

void* ArtSymbolResolver::resolve_prefix(std::string_view prefix) {
    std::lock_guard<std::mutex> lock(mutex_);
    const std::string key(prefix);
    if (const auto it = prefix_cache_.find(key); it != prefix_cache_.end()) return it->second;

    std::uintptr_t value = find_value(art_.data, art_.size, prefix, true);
    if (value == 0 && load_debugdata()) {
        value = find_value(debug_.data(), debug_.size(), prefix, true);
    }
    void* result = value == 0 ? nullptr : reinterpret_cast<void*>(load_bias_ + value);
    prefix_cache_.emplace(key, result);
    return result;
}

