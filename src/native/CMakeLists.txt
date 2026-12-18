cmake_minimum_required(VERSION 3.28)
project(vivotws_ksu LANGUAGES C CXX ASM)
set(CMAKE_C_STANDARD 11)
set(CMAKE_CXX_STANDARD 23)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_POSITION_INDEPENDENT_CODE ON)
add_compile_options($<$<COMPILE_LANGUAGE:CXX>:-fno-exceptions> $<$<COMPILE_LANGUAGE:CXX>:-fno-rtti>)
set(TP "${CMAKE_CURRENT_LIST_DIR}/../../NativeInstallerFix/third_party")
set(DOBBY_GENERATE_SHARED OFF CACHE BOOL "" FORCE)
set(DOBBY_DEBUG OFF CACHE BOOL "" FORCE)
set(Plugin.SymbolResolver OFF CACHE BOOL "" FORCE)
set(Plugin.ImportTableReplace OFF CACHE BOOL "" FORCE)
set(Plugin.Android.BionicLinkerUtil OFF CACHE BOOL "" FORCE)
set(BUILD_EXAMPLE OFF CACHE BOOL "" FORCE)
set(BUILD_TEST OFF CACHE BOOL "" FORCE)
add_subdirectory("${TP}/dobby" "${CMAKE_BINARY_DIR}/dobby")
target_include_directories(dobby SYSTEM PRIVATE "${CMAKE_CURRENT_LIST_DIR}/../libcxx/prefab/modules/cxx/include")
set(LSPLANT_BUILD_SHARED OFF CACHE BOOL "" FORCE)
set(LSPLANT_STANDALONE ON CACHE BOOL "" FORCE)
set(cxx_DIR "${CMAKE_CURRENT_LIST_DIR}/../cmake/cxx" CACHE PATH "" FORCE)
add_subdirectory("${TP}/lsplant/lsplant/src/main/jni" "${CMAKE_BINARY_DIR}/lsplant")
target_compile_options(lsplant_static PRIVATE -nostdinc++)
target_compile_options(dex_builder_static PRIVATE -nostdinc++)
set(XZ_DIR "${TP}/xz-embedded")
add_library(xz_static STATIC "${XZ_DIR}/linux/lib/xz/xz_crc32.c" "${XZ_DIR}/linux/lib/xz/xz_crc64.c" "${XZ_DIR}/linux/lib/xz/xz_dec_lzma2.c" "${XZ_DIR}/linux/lib/xz/xz_dec_stream.c")
target_compile_definitions(xz_static PRIVATE XZ_USE_CRC64)
target_include_directories(xz_static PUBLIC "${XZ_DIR}/linux/include" "${XZ_DIR}/linux/include/linux" "${XZ_DIR}/userspace")
find_package(cxx REQUIRED CONFIG)
add_library(vivotws_ksu SHARED main.cpp art_symbol_resolver.cpp)
target_compile_definitions(vivotws_ksu PRIVATE XZ_USE_CRC64)
target_compile_options(vivotws_ksu PRIVATE -nostdinc++ -fvisibility=hidden)
target_link_libraries(vivotws_ksu PRIVATE cxx::cxx dobby lsplant_static dex_builder_static xz_static log dl )









