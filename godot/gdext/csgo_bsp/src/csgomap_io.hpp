#pragma once

#include "bsp_types.hpp"

namespace csgo {

class CsgoMapIO {
public:
    static bool save_csgomap(const std::string& path, const LoadedMap& map);
    static bool load_csgomap(const std::string& path, LoadedMap& out);
    static bool load_csgomap_memory(const uint8_t* data, size_t size, LoadedMap& out);
};

} // namespace csgo
