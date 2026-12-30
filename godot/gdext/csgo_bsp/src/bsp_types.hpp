#pragma once

#include <cstdint>
#include <cmath>
#include <cstring>
#include <string>
#include <vector>
#include <unordered_map>
#include <algorithm>
#include "miniz_inflate.hpp"
#ifdef _WIN32
#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <windows.h>
#else
#include <dlfcn.h>
#endif

namespace csgo {

// CS:GO Legacy movement scale used throughout this project: 40 Hammer Units = 1.0 meter
static constexpr float HU_PER_METER = 40.0f;
static constexpr float HU_TO_M = 1.0f / HU_PER_METER;

struct Vec2 {
    float x = 0.0f, y = 0.0f;
    Vec2() = default;
    Vec2(float a, float b) : x(a), y(b) {}
};

struct Vec3 {
    float x = 0.0f, y = 0.0f, z = 0.0f;
    Vec3() = default;
    Vec3(float a, float b, float c) : x(a), y(b), z(c) {}

    Vec3 operator+(const Vec3& o) const { return {x + o.x, y + o.y, z + o.z}; }
    Vec3 operator-(const Vec3& o) const { return {x - o.x, y - o.y, z - o.z}; }
    Vec3 operator*(float s) const { return {x * s, y * s, z * s}; }
    Vec3 operator-() const { return {-x, -y, -z}; }
};

inline float dot(const Vec3& a, const Vec3& b) {
    return a.x * b.x + a.y * b.y + a.z * b.z;
}

inline Vec3 cross(const Vec3& a, const Vec3& b) {
    return {
        a.y * b.z - a.z * b.y,
        a.z * b.x - a.x * b.z,
        a.x * b.y - a.y * b.x
    };
}

inline float length(const Vec3& v) {
    return std::sqrt(dot(v, v));
}

inline Vec3 normalize(const Vec3& v) {
    float l = length(v);
    if (l < 1e-7f) return {0.0f, 1.0f, 0.0f};
    return {v.x / l, v.y / l, v.z / l};
}

// Pure right-handed rotation (det = +1) from Source (X right, Y forward, Z up)
// to Godot (X right, Y up, -Z forward).
inline Vec3 source_to_godot_pos(float sx, float sy, float sz) {
    return {sx * HU_TO_M, sz * HU_TO_M, -sy * HU_TO_M};
}

inline Vec3 source_to_godot_pos(const Vec3& s) {
    return source_to_godot_pos(s.x, s.y, s.z);
}

inline Vec3 source_to_godot_dir(const Vec3& s) {
    return normalize(Vec3{s.x, s.z, -s.y});
}

inline Vec3 godot_to_source_pos(const Vec3& g) {
    return {g.x * HU_PER_METER, -g.z * HU_PER_METER, g.y * HU_PER_METER};
}

// Godot 4 uses CLOCKWISE front-face winding when looking opposite to the normal:
// cross(v1 - v0, v2 - v0) must point OPPOSITE to the desired outward normal N (dot < 0).
inline bool should_flip_winding_for_godot(const Vec3& v0, const Vec3& v1, const Vec3& v2, const Vec3& desired_normal) {
    Vec3 c = cross(v1 - v0, v2 - v0);
    return dot(c, desired_normal) > 0.0f;
}

inline std::string to_lower_ascii(std::string s) {
    for (char& c : s) {
        if (c >= 'A' && c <= 'Z') c = static_cast<char>(c - 'A' + 'a');
        else if (c == '\\') c = '/';
    }
    while (!s.empty() && s.front() == '/') s.erase(s.begin());
    return s;
}

// Matches Godot Image::Format enum values for direct GPU upload
enum TexFormat : uint8_t {
    TEX_RGB8 = 0,     // Image::FORMAT_RGB8
    TEX_RGBA8 = 1,    // Image::FORMAT_RGBA8
    TEX_DXT1 = 2,     // Image::FORMAT_DXT1
    TEX_DXT3 = 3,     // Image::FORMAT_DXT3
    TEX_DXT5 = 4,     // Image::FORMAT_DXT5
};

struct SurfacePropDef {
    std::string name = "concrete";
    char game_material = 'C';
    float penetration_modifier = 0.45f; // CS:GO default concrete-like
    float damage_modifier = 0.50f;
};

struct TextureAsset {
    std::string name;
    uint16_t width = 0;
    uint16_t height = 0;
    TexFormat format = TEX_RGBA8;
    uint8_t mip_count = 1; // 1 = base mip only (Godot generates mipmaps on GPU for uncompressed, or stored mips for DXT)
    std::vector<uint8_t> data;
};

struct MaterialDef {
    std::string name;
    std::string base_tex;
    std::string bump_tex;
    std::string surface_prop = "concrete";
    float pen_mod = 0.45f;
    float dmg_mod = 0.50f;
    bool alpha_test = false;
    bool translucent = false;
    bool nocull = false;
    bool is_displacement = false;
    bool use_lightmap = true;
};

struct MeshBucket {
    std::string mat_name;
    std::string base_tex;
    std::string bump_tex;
    std::string surface_prop = "concrete";
    float pen_mod = 0.45f;
    float dmg_mod = 0.50f;
    bool is_solid = true;
    bool is_prop = false;
    bool alpha_test = false;
    bool translucent = false;
    bool nocull = false;
    bool use_lightmap = true;

    std::vector<Vec3> positions;
    std::vector<Vec3> normals;
    std::vector<Vec2> uv1;
    std::vector<Vec2> uv2;
    std::vector<int32_t> indices;
};

struct PointLightDef {
    Vec3 pos;
    Vec3 color;
    float range = 20.0f;
    float energy = 1.15f;
};

struct DuelArenaDef {
    std::string name;
    Vec3 t_pos;
    Vec3 ct_pos;
    float t_yaw = 0.0f;
    float ct_yaw = 3.14159f;
};

struct NavArea {
    uint32_t id = 0;
    Vec3 center;
    Vec3 nw;
    Vec3 se;
    std::string place;
    uint32_t flags = 0;
    uint8_t tag_mask = 0; // bit0=a_site, bit1=b_site, bit2=mid, bit3=t_spawn, bit4=ct_spawn, bit5=choke
    std::vector<int32_t> neighbors; // indices into LoadedMap::nav_areas
};

struct LoadedMap {
    std::string map_id;
    std::string sky_name;
    Vec3 sun_color = {1.0f, 0.94f, 0.84f};
    float sun_pitch = -55.0f;
    float sun_yaw = 35.0f;

    float radar_pos_x = -2476.0f;
    float radar_pos_y = 3239.0f;
    float radar_scale = 4.4f;
    float radar_lower_z = -9999.0f;

    Vec3 showcase_agent_pos = {0.0f, 0.0f, 0.0f};
    Vec3 showcase_cam_focus = {0.0f, 1.4f, 0.0f};

    std::vector<Vec3> t_spawns;
    std::vector<Vec3> ct_spawns;
    std::vector<Vec3> dm_spawns;
    std::vector<DuelArenaDef> duel_arenas;
    std::vector<PointLightDef> lights;

    std::vector<TextureAsset> textures;
    uint16_t lightmap_w = 0;
    uint16_t lightmap_h = 0;
    std::vector<uint8_t> lightmap_rgb; // RGB8 packed atlas

    // 6 skybox faces in order: ft, bk, lf, rt, up, dn
    std::vector<TextureAsset> sky_faces;

    std::vector<MeshBucket> buckets;
    std::vector<NavArea> nav_areas;
};

// Cross-platform compression helpers:
// - inflate_bytes uses built-in zero-dependency C++17 RFC1950/RFC1951 inflater (works on Linux & Windows with no external DLLs!)
// - compress_zlib and decompress_source_lzma (used only when baking/loading raw CS:GO BSPs) dynamically load zlib/liblzma
struct DynCompression {
    static void* dyn_open(const char* lib_name) {
#ifdef _WIN32
        return reinterpret_cast<void*>(LoadLibraryA(lib_name));
#else
        return dlopen(lib_name, RTLD_LAZY | RTLD_LOCAL);
#endif
    }

    static void* dyn_sym(void* h, const char* sym) {
        if (!h) return nullptr;
#ifdef _WIN32
        return reinterpret_cast<void*>(GetProcAddress(reinterpret_cast<HMODULE>(h), sym));
#else
        return dlsym(h, sym);
#endif
    }

    // Deflate/zlib inflate (window_bits = -15 for raw DEFLATE/ZIP, +15 for zlib stream)
    static bool inflate_bytes(const uint8_t* src, size_t src_len, std::vector<uint8_t>& out, size_t expected_out, int window_bits = -15) {
        const bool is_zlib = (window_bits > 0);
        return detail::Inflater::inflate(src, src_len, out, is_zlib, expected_out);
    }

    static bool compress_zlib(const uint8_t* src, size_t src_len, std::vector<uint8_t>& out, int level = 6) {
        using FnBound = unsigned long (*)(unsigned long);
        using FnComp2 = int (*)(uint8_t*, unsigned long*, const uint8_t*, unsigned long, int);
#ifdef _WIN32
        static void* h = dyn_open("zlib1.dll");
#else
        static void* h = dyn_open("libz.so.1");
#endif
        static FnBound fn_bound = reinterpret_cast<FnBound>(dyn_sym(h, "compressBound"));
        static FnComp2 fn_comp2 = reinterpret_cast<FnComp2>(dyn_sym(h, "compress2"));
        if (!fn_bound || !fn_comp2) return false;
        unsigned long dst_len = fn_bound(static_cast<unsigned long>(src_len));
        out.resize(dst_len);
        if (fn_comp2(out.data(), &dst_len, src, static_cast<unsigned long>(src_len), level) != 0) return false;
        out.resize(dst_len);
        return true;
    }

    // Source Engine LZMA lump decompression ("LZMA" + uint32 actual + uint32 lzma_sz + 5-byte props + stream)
    static bool decompress_source_lzma(const uint8_t* src, size_t src_len, std::vector<uint8_t>& out) {
        if (src_len < 17 || src[0] != 'L' || src[1] != 'Z' || src[2] != 'M' || src[3] != 'A') return false;
        uint32_t actual_sz = 0, lzma_sz = 0;
        std::memcpy(&actual_sz, src + 4, 4);
        std::memcpy(&lzma_sz, src + 8, 4);
        size_t lzma_avail = src_len - 17;
        size_t lzma_len = std::min<size_t>(static_cast<size_t>(lzma_sz), lzma_avail);

        // Build standard 13-byte LZMA-Alone header: 5 props + 8-byte uint64 uncompressed size
        std::vector<uint8_t> alone(13 + lzma_len);
        std::memcpy(alone.data(), src + 12, 5);
        uint64_t u64 = actual_sz;
        std::memcpy(alone.data() + 5, &u64, 8);
        if (lzma_len > 0) std::memcpy(alone.data() + 13, src + 17, lzma_len);

        // liblzma ABI: lzma_stream (136 bytes on x86_64)
        struct LzmaStream {
            const uint8_t* next_in;
            size_t avail_in;
            uint64_t total_in;
            uint8_t* next_out;
            size_t avail_out;
            uint64_t total_out;
            const void* allocator;
            void* internal;
            void* r1; void* r2; void* r3; void* r4;
            uint64_t r5; uint64_t r6;
            size_t r7; size_t r8;
            int r9; int r10;
        };
        using FnAlone = int (*)(LzmaStream*, uint64_t);
        using FnCode = int (*)(LzmaStream*, int);
        using FnEnd = void (*)(LzmaStream*);

#ifdef _WIN32
        static void* h = dyn_open("liblzma.dll");
#else
        static void* h = dyn_open("liblzma.so.5");
#endif
        static FnAlone fn_alone = reinterpret_cast<FnAlone>(dyn_sym(h, "lzma_alone_decoder"));
        static FnCode fn_code = reinterpret_cast<FnCode>(dyn_sym(h, "lzma_code"));
        static FnEnd fn_end = reinterpret_cast<FnEnd>(dyn_sym(h, "lzma_end"));
        if (!fn_alone || !fn_code || !fn_end) return false;

        LzmaStream strm{};
        if (fn_alone(&strm, UINT64_MAX) != 0) return false;
        out.resize(actual_sz);
        strm.next_in = alone.data();
        strm.avail_in = alone.size();
        strm.next_out = out.data();
        strm.avail_out = out.size();
        int ret = fn_code(&strm, 3 /* LZMA_FINISH */);
        fn_end(&strm);
        return (ret == 1 /* LZMA_STREAM_END */ || strm.total_out == actual_sz);
    }
};

} // namespace csgo
