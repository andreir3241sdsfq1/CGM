#include "source_bsp.hpp"
#include "csgomap_io.hpp"
#include <cstdio>
#include <cstdlib>
#include <chrono>

int main(int argc, char** argv) {
    if (argc < 5) {
        std::fprintf(stderr, "Usage: %s <map.bsp> <vpk_or_dir> <surfaceproperties_cs.txt> <out.csgomap> [max_tex_dim=512]\n", argv[0]);
        return 1;
    }
    std::string bsp_path = argv[1];
    std::string vpk_dir = argv[2];
    std::string surf_path = argv[3];
    std::string out_path = argv[4];
    uint16_t max_dim = (argc >= 6) ? static_cast<uint16_t>(std::atoi(argv[5])) : 512;

    auto t0 = std::chrono::steady_clock::now();
    csgo::LoadedMap map;
    if (!csgo::SourceBspLoader::load_bsp(bsp_path, vpk_dir, surf_path, map, max_dim, true)) {
        std::fprintf(stderr, "ERROR: failed to load BSP: %s\n", bsp_path.c_str());
        return 2;
    }
    auto t1 = std::chrono::steady_clock::now();
    if (!csgo::CsgoMapIO::save_csgomap(out_path, map)) {
        std::fprintf(stderr, "ERROR: failed to save .csgomap: %s\n", out_path.c_str());
        return 3;
    }
    auto t2 = std::chrono::steady_clock::now();

    size_t total_tris = 0, world_tris = 0, prop_tris = 0, solid_tris = 0;
    for (const auto& b : map.buckets) {
        size_t nt = b.indices.size() / 3;
        total_tris += nt;
        if (b.is_prop) prop_tris += nt; else world_tris += nt;
        if (b.is_solid) solid_tris += nt;
    }
    size_t tex_bytes = 0;
    for (const auto& t : map.textures) tex_bytes += t.data.size();

    double parse_ms = std::chrono::duration<double, std::milli>(t1 - t0).count();
    double save_ms = std::chrono::duration<double, std::milli>(t2 - t1).count();

    std::printf("OK [%s]: parse=%.0fms save=%.0fms | buckets=%zu tris=%zu (world=%zu prop=%zu solid=%zu)\n",
                map.map_id.c_str(), parse_ms, save_ms, map.buckets.size(), total_tris, world_tris, prop_tris, solid_tris);
    std::printf("   textures=%zu (%.2f MB raw GPU) lightmap=%ux%u sky_faces=%zu | spawns T=%zu CT=%zu DM=%zu arenas=%zu lights=%zu nav_areas=%zu\n",
                map.textures.size(), tex_bytes / (1024.0 * 1024.0),
                map.lightmap_w, map.lightmap_h, map.sky_faces.size(),
                map.t_spawns.size(), map.ct_spawns.size(), map.dm_spawns.size(),
                map.duel_arenas.size(), map.lights.size(), map.nav_areas.size());

    // Quick roundtrip & C++ A* sanity test
    csgo::LoadedMap reloaded;
    auto t3 = std::chrono::steady_clock::now();
    if (!csgo::CsgoMapIO::load_csgomap(out_path, reloaded)) {
        std::fprintf(stderr, "ERROR: roundtrip load failed!\n");
        return 4;
    }
    auto t4 = std::chrono::steady_clock::now();
    double reload_ms = std::chrono::duration<double, std::milli>(t4 - t3).count();

    if (!reloaded.t_spawns.empty() && !reloaded.ct_spawns.empty()) {
        auto path = csgo::SourceBspLoader::nav_find_path(reloaded, reloaded.t_spawns[0], reloaded.ct_spawns[0], 42);
        std::string t_call = csgo::SourceBspLoader::nav_get_callout(reloaded, reloaded.t_spawns[0]);
        std::string ct_call = csgo::SourceBspLoader::nav_get_callout(reloaded, reloaded.ct_spawns[0]);
        std::printf("   reload=%.0fms | A* T->CT (%s -> %s): %zu waypoints\n",
                    reload_ms, t_call.c_str(), ct_call.c_str(), path.size());
    }
    return 0;
}
