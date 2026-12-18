#pragma once

#include <cstddef>
#include <cstdint>
#include <mutex>
#include <string>
#include <string_view>
#include <unordered_map>
#include <vector>

class ArtSymbolResolver {
public:
    ArtSymbolResolver();
    ~ArtSymbolResolver();

    ArtSymbolResolver(const ArtSymbolResolver&) = delete;
    ArtSymbolResolver& operator=(const ArtSymbolResolver&) = delete;

    bool ready() const;
    void* resolve(std::string_view name);
    void* resolve_prefix(std::string_view prefix);
    const std::string& path() const;

private:
    struct MappedFile {
        int fd = -1;
        const std::uint8_t* data = nullptr;
        std::size_t size = 0;
    };

    bool discover_art();
    bool map_art();
    void unmap_art();
    bool load_debugdata();

    std::uintptr_t find_value(const std::uint8_t* image, std::size_t size,
                              std::string_view query, bool prefix) const;
    std::uintptr_t find_value_in_sections(const std::uint8_t* image, std::size_t size,
                                          std::string_view query, bool prefix,
                                          std::uint32_t section_type) const;

    std::string art_path_;
    std::uintptr_t load_bias_ = 0;
    MappedFile art_;
    std::vector<std::uint8_t> debug_;
    bool debug_attempted_ = false;
    mutable std::mutex mutex_;
    std::unordered_map<std::string, void*> exact_cache_;
    std::unordered_map<std::string, void*> prefix_cache_;
};
