#include "source_bsp.hpp"
#include "csgomap_io.hpp"

#include <cstdio>
#include <cstdlib>
#include <string>
#include <vector>

static void print_usage(const char* argv0) {
    std::fprintf(stderr,
        "Usage: %s <csgo_dir> <out_maps_dir> [map1 map2 ...]\n"
        "  Example: %s \"/home/user/.steam/steam/steamapps/common/Counter-Strike Global Offensive/csgo\" godot/assets/maps\n",
        argv0, argv0);
}

int main(int argc, char** argv) {
    if (argc < 3) {
        print_usage(argv[0]);
        return 1;
    }
    std::string csgo_dir = argv[1];
    while (!csgo_dir.empty() && csgo_dir.back() == '/') csgo_dir.pop_back();
    std::string out_dir = argv[2];
    while (!out_dir.empty() && out_dir.back() == '/') out_dir.pop_back();

    std::vector<std::string> maps;
    if (argc >= 4) {
        for (int i = 3; i < argc; ++i) maps.push_back(argv[i]);
    } else {
        maps = {"de_dust2", "de_mirage", "de_nuke", "de_inferno"};
    }

    std::string surf_path = "godot/assets/csgo/scripts/surfaceproperties_cs.txt";
    int ok_cnt = 0;

    for (const auto& m : maps) {
        std::string bsp_path = csgo_dir + "/maps/" + m + ".bsp";
        std::string out_path = out_dir + "/" + m + ".csgomap";
        std::printf("[bake] Loading %s (VPK/dir: %s)...\n", bsp_path.c_str(), csgo_dir.c_str());
        std::fflush(stdout);

        csgo::LoadedMap lm;
        if (!csgo::SourceBspLoader::load_bsp(bsp_path, csgo_dir, surf_path, lm, 512, true)) {
            std::fprintf(stderr, "[bake] FAILED to load %s\n", bsp_path.c_str());
            continue;
        }

        size_t world_tris = 0, prop_tris = 0, prop_buckets = 0;
        for (const auto& b : lm.buckets) {
            if (b.mat_name.rfind("__collision__|", 0) == 0) continue;
            size_t t = b.indices.size() / 3;
            if (b.is_prop) {
                prop_tris += t;
                ++prop_buckets;
            } else {
                world_tris += t;
            }
        }

        if (!csgo::CsgoMapIO::save_csgomap(out_path, lm)) {
            std::fprintf(stderr, "[bake] FAILED to write %s\n", out_path.c_str());
            continue;
        }
        std::printf("[bake] Saved %s | world=%zu tris, props=%zu tris (%zu buckets), textures=%zu, nav=%zu\n",
                    out_path.c_str(), world_tris, prop_tris, prop_buckets, lm.textures.size(), lm.nav_areas.size());
        ++ok_cnt;
    }

    return (ok_cnt == static_cast<int>(maps.size())) ? 0 : 2;
}
