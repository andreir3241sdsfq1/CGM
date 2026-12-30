#pragma once

#include "bsp_types.hpp"
#include "source_vpk.hpp"

namespace csgo {

class SourceBspLoader {
public:
    // Load raw CS:GO BSP v21 + sibling .nav + VPK / loose asset directory + surfaceproperties_cs.txt
    static bool load_bsp(
        const std::string& bsp_path,
        const std::string& vpk_or_dir,
        const std::string& surface_props_path,
        LoadedMap& out,
        uint16_t max_tex_dim = 512,
        bool include_bump_maps = true
    );

    // Fast C++ A* over full un-pruned CS:GO .nav graph (all 1500..3000 areas)
    static std::vector<Vec3> nav_find_path(const LoadedMap& map, const Vec3& from_pos, const Vec3& to_pos, uint32_t rng_seed = 0);
    static int32_t nav_find_nearest_area(const LoadedMap& map, const Vec3& pos);
    static std::string nav_get_callout(const LoadedMap& map, const Vec3& pos);
    static Vec3 nav_get_random_point_by_tag(const LoadedMap& map, uint8_t tag_mask, uint32_t rng_seed);
};

} // namespace csgo
