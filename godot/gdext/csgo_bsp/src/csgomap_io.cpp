#include "csgomap_io.hpp"
#include <cstdio>
#include <cstring>

namespace csgo {

namespace {

class BinWriter {
public:
    std::vector<uint8_t> buf;

    void reserve(size_t n) { buf.reserve(n); }

    template <typename T>
    void write_pod(const T& v) {
        const uint8_t* p = reinterpret_cast<const uint8_t*>(&v);
        buf.insert(buf.end(), p, p + sizeof(T));
    }

    void write_bytes(const void* data, size_t n) {
        if (n == 0) return;
        const uint8_t* p = static_cast<const uint8_t*>(data);
        buf.insert(buf.end(), p, p + n);
    }

    void write_str(const std::string& s) {
        uint32_t len = static_cast<uint32_t>(s.size());
        write_pod(len);
        write_bytes(s.data(), len);
    }

    void write_vec3(const Vec3& v) {
        write_pod(v.x);
        write_pod(v.y);
        write_pod(v.z);
    }

    void write_tex(const TextureAsset& t) {
        write_str(t.name);
        write_pod(t.width);
        write_pod(t.height);
        uint8_t fmt = static_cast<uint8_t>(t.format);
        write_pod(fmt);
        write_pod(t.mip_count);
        uint32_t sz = static_cast<uint32_t>(t.data.size());
        write_pod(sz);
        write_bytes(t.data.data(), sz);
    }
};

class BinReader {
public:
    const uint8_t* data = nullptr;
    size_t size = 0;
    size_t pos = 0;
    bool ok = true;

    BinReader(const uint8_t* d, size_t s) : data(d), size(s) {}

    template <typename T>
    T read_pod() {
        T v{};
        if (!ok || pos + sizeof(T) > size) {
            ok = false;
            return v;
        }
        std::memcpy(&v, data + pos, sizeof(T));
        pos += sizeof(T);
        return v;
    }

    bool read_bytes(void* dst, size_t n) {
        if (!ok || pos + n > size) {
            ok = false;
            return false;
        }
        if (n > 0) std::memcpy(dst, data + pos, n);
        pos += n;
        return true;
    }

    std::string read_str() {
        uint32_t len = read_pod<uint32_t>();
        if (!ok || pos + len > size) {
            ok = false;
            return {};
        }
        std::string s(reinterpret_cast<const char*>(data + pos), len);
        pos += len;
        return s;
    }

    Vec3 read_vec3() {
        Vec3 v;
        v.x = read_pod<float>();
        v.y = read_pod<float>();
        v.z = read_pod<float>();
        return v;
    }

    TextureAsset read_tex() {
        TextureAsset t;
        t.name = read_str();
        t.width = read_pod<uint16_t>();
        t.height = read_pod<uint16_t>();
        t.format = static_cast<TexFormat>(read_pod<uint8_t>());
        t.mip_count = read_pod<uint8_t>();
        uint32_t sz = read_pod<uint32_t>();
        if (ok && pos + sz <= size) {
            t.data.resize(sz);
            read_bytes(t.data.data(), sz);
        } else {
            ok = false;
        }
        return t;
    }
};

} // namespace

bool CsgoMapIO::save_csgomap(const std::string& path, const LoadedMap& map) {
    BinWriter w;
    w.reserve(8 * 1024 * 1024);

    w.write_str(map.map_id);
    w.write_str(map.sky_name);
    w.write_vec3(map.sun_color);
    w.write_pod(map.sun_pitch);
    w.write_pod(map.sun_yaw);

    w.write_pod(map.radar_pos_x);
    w.write_pod(map.radar_pos_y);
    w.write_pod(map.radar_scale);
    w.write_pod(map.radar_lower_z);

    w.write_vec3(map.showcase_agent_pos);
    w.write_vec3(map.showcase_cam_focus);

    auto write_vec3_list = [&](const std::vector<Vec3>& list) {
        uint32_t n = static_cast<uint32_t>(list.size());
        w.write_pod(n);
        if (n > 0) w.write_bytes(list.data(), n * sizeof(Vec3));
    };
    write_vec3_list(map.t_spawns);
    write_vec3_list(map.ct_spawns);
    write_vec3_list(map.dm_spawns);

    w.write_pod(static_cast<uint32_t>(map.duel_arenas.size()));
    for (const auto& a : map.duel_arenas) {
        w.write_str(a.name);
        w.write_vec3(a.t_pos);
        w.write_vec3(a.ct_pos);
        w.write_pod(a.t_yaw);
        w.write_pod(a.ct_yaw);
    }

    w.write_pod(static_cast<uint32_t>(map.lights.size()));
    for (const auto& l : map.lights) {
        w.write_vec3(l.pos);
        w.write_vec3(l.color);
        w.write_pod(l.range);
        w.write_pod(l.energy);
    }

    w.write_pod(static_cast<uint32_t>(map.textures.size()));
    for (const auto& t : map.textures) {
        w.write_tex(t);
    }

    w.write_pod(map.lightmap_w);
    w.write_pod(map.lightmap_h);
    w.write_pod(static_cast<uint32_t>(map.lightmap_rgb.size()));
    w.write_bytes(map.lightmap_rgb.data(), map.lightmap_rgb.size());

    w.write_pod(static_cast<uint32_t>(map.sky_faces.size()));
    for (const auto& sf : map.sky_faces) {
        w.write_tex(sf);
    }

    w.write_pod(static_cast<uint32_t>(map.buckets.size()));
    for (const auto& b : map.buckets) {
        w.write_str(b.mat_name);
        w.write_str(b.base_tex);
        w.write_str(b.bump_tex);
        w.write_str(b.surface_prop);
        w.write_pod(b.pen_mod);
        w.write_pod(b.dmg_mod);
        uint8_t flags = 0;
        if (b.is_solid) flags |= 1u;
        if (b.is_prop) flags |= 2u;
        if (b.alpha_test) flags |= 4u;
        if (b.translucent) flags |= 8u;
        if (b.nocull) flags |= 16u;
        if (b.use_lightmap) flags |= 32u;
        w.write_pod(flags);

        uint32_t vcount = static_cast<uint32_t>(b.positions.size());
        uint32_t icount = static_cast<uint32_t>(b.indices.size());
        uint8_t has_uv2 = (b.uv2.size() == b.positions.size() && vcount > 0) ? 1 : 0;
        w.write_pod(vcount);
        w.write_pod(icount);
        w.write_pod(has_uv2);
        if (vcount > 0) {
            w.write_bytes(b.positions.data(), vcount * sizeof(Vec3));
            w.write_bytes(b.normals.data(), vcount * sizeof(Vec3));
            w.write_bytes(b.uv1.data(), vcount * sizeof(Vec2));
            if (has_uv2) w.write_bytes(b.uv2.data(), vcount * sizeof(Vec2));
        }
        if (icount > 0) {
            w.write_bytes(b.indices.data(), icount * sizeof(int32_t));
        }
    }

    w.write_pod(static_cast<uint32_t>(map.nav_areas.size()));
    for (const auto& a : map.nav_areas) {
        w.write_pod(a.id);
        w.write_vec3(a.center);
        w.write_vec3(a.nw);
        w.write_vec3(a.se);
        w.write_str(a.place);
        w.write_pod(a.flags);
        w.write_pod(a.tag_mask);
        uint32_t nc = static_cast<uint32_t>(a.neighbors.size());
        w.write_pod(nc);
        if (nc > 0) w.write_bytes(a.neighbors.data(), nc * sizeof(int32_t));
    }

    std::vector<uint8_t> comp;
    if (!DynCompression::compress_zlib(w.buf.data(), w.buf.size(), comp, 6)) {
        return false;
    }

    FILE* fp = std::fopen(path.c_str(), "wb");
    if (!fp) return false;
    const char magic[4] = {'C', 'S', 'G', 'M'};
    uint32_t ver = 1;
    uint32_t uncomp_sz = static_cast<uint32_t>(w.buf.size());
    uint32_t comp_sz = static_cast<uint32_t>(comp.size());
    bool ok = true;
    ok &= (std::fwrite(magic, 1, 4, fp) == 4);
    ok &= (std::fwrite(&ver, 4, 1, fp) == 1);
    ok &= (std::fwrite(&uncomp_sz, 4, 1, fp) == 1);
    ok &= (std::fwrite(&comp_sz, 4, 1, fp) == 1);
    ok &= (std::fwrite(comp.data(), 1, comp.size(), fp) == comp.size());
    std::fclose(fp);
    return ok;
}

bool CsgoMapIO::load_csgomap(const std::string& path, LoadedMap& out) {
    out = LoadedMap{};
    FILE* fp = std::fopen(path.c_str(), "rb");
    if (!fp) return false;
    std::fseek(fp, 0, SEEK_END);
    long fsz = std::ftell(fp);
    if (fsz < 16) {
        std::fclose(fp);
        return false;
    }
    std::fseek(fp, 0, SEEK_SET);
    std::vector<uint8_t> bytes(static_cast<size_t>(fsz));
    bool read_ok = (std::fread(bytes.data(), 1, bytes.size(), fp) == bytes.size());
    std::fclose(fp);
    if (!read_ok) return false;
    return load_csgomap_memory(bytes.data(), bytes.size(), out);
}

bool CsgoMapIO::load_csgomap_memory(const uint8_t* data, size_t size, LoadedMap& out) {
    out = LoadedMap{};
    if (!data || size < 16 || std::memcmp(data, "CSGM", 4) != 0) {
        return false;
    }
    uint32_t ver = 0, uncomp_sz = 0, comp_sz = 0;
    std::memcpy(&ver, data + 4, 4);
    std::memcpy(&uncomp_sz, data + 8, 4);
    std::memcpy(&comp_sz, data + 12, 4);
    if (ver != 1 || 16 + static_cast<size_t>(comp_sz) > size) {
        return false;
    }

    std::vector<uint8_t> raw;
    if (!DynCompression::inflate_bytes(data + 16, comp_sz, raw, uncomp_sz, 15)) {
        return false;
    }

    BinReader r(raw.data(), raw.size());
    out.map_id = r.read_str();
    out.sky_name = r.read_str();
    out.sun_color = r.read_vec3();
    out.sun_pitch = r.read_pod<float>();
    out.sun_yaw = r.read_pod<float>();

    out.radar_pos_x = r.read_pod<float>();
    out.radar_pos_y = r.read_pod<float>();
    out.radar_scale = r.read_pod<float>();
    out.radar_lower_z = r.read_pod<float>();

    out.showcase_agent_pos = r.read_vec3();
    out.showcase_cam_focus = r.read_vec3();

    auto read_vec3_list = [&](std::vector<Vec3>& list) {
        uint32_t n = r.read_pod<uint32_t>();
        if (!r.ok) return;
        list.resize(n);
        if (n > 0) r.read_bytes(list.data(), n * sizeof(Vec3));
    };
    read_vec3_list(out.t_spawns);
    read_vec3_list(out.ct_spawns);
    read_vec3_list(out.dm_spawns);

    uint32_t arena_n = r.read_pod<uint32_t>();
    out.duel_arenas.reserve(arena_n);
    for (uint32_t i = 0; i < arena_n && r.ok; ++i) {
        DuelArenaDef a;
        a.name = r.read_str();
        a.t_pos = r.read_vec3();
        a.ct_pos = r.read_vec3();
        a.t_yaw = r.read_pod<float>();
        a.ct_yaw = r.read_pod<float>();
        out.duel_arenas.push_back(std::move(a));
    }

    uint32_t light_n = r.read_pod<uint32_t>();
    out.lights.reserve(light_n);
    for (uint32_t i = 0; i < light_n && r.ok; ++i) {
        PointLightDef l;
        l.pos = r.read_vec3();
        l.color = r.read_vec3();
        l.range = r.read_pod<float>();
        l.energy = r.read_pod<float>();
        out.lights.push_back(l);
    }

    uint32_t tex_n = r.read_pod<uint32_t>();
    out.textures.reserve(tex_n);
    for (uint32_t i = 0; i < tex_n && r.ok; ++i) {
        out.textures.push_back(r.read_tex());
    }

    out.lightmap_w = r.read_pod<uint16_t>();
    out.lightmap_h = r.read_pod<uint16_t>();
    uint32_t lm_sz = r.read_pod<uint32_t>();
    if (r.ok && lm_sz > 0) {
        out.lightmap_rgb.resize(lm_sz);
        r.read_bytes(out.lightmap_rgb.data(), lm_sz);
    }

    uint32_t sky_n = r.read_pod<uint32_t>();
    out.sky_faces.reserve(sky_n);
    for (uint32_t i = 0; i < sky_n && r.ok; ++i) {
        out.sky_faces.push_back(r.read_tex());
    }

    uint32_t buck_n = r.read_pod<uint32_t>();
    out.buckets.reserve(buck_n);
    for (uint32_t i = 0; i < buck_n && r.ok; ++i) {
        MeshBucket b;
        b.mat_name = r.read_str();
        b.base_tex = r.read_str();
        b.bump_tex = r.read_str();
        b.surface_prop = r.read_str();
        b.pen_mod = r.read_pod<float>();
        b.dmg_mod = r.read_pod<float>();
        uint8_t flags = r.read_pod<uint8_t>();
        b.is_solid = (flags & 1u) != 0;
        b.is_prop = (flags & 2u) != 0;
        b.alpha_test = (flags & 4u) != 0;
        b.translucent = (flags & 8u) != 0;
        b.nocull = (flags & 16u) != 0;
        b.use_lightmap = (flags & 32u) != 0;

        uint32_t vcount = r.read_pod<uint32_t>();
        uint32_t icount = r.read_pod<uint32_t>();
        uint8_t has_uv2 = r.read_pod<uint8_t>();
        if (vcount > 0 && r.ok) {
            b.positions.resize(vcount);
            b.normals.resize(vcount);
            b.uv1.resize(vcount);
            r.read_bytes(b.positions.data(), vcount * sizeof(Vec3));
            r.read_bytes(b.normals.data(), vcount * sizeof(Vec3));
            r.read_bytes(b.uv1.data(), vcount * sizeof(Vec2));
            if (has_uv2) {
                b.uv2.resize(vcount);
                r.read_bytes(b.uv2.data(), vcount * sizeof(Vec2));
            }
        }
        if (icount > 0 && r.ok) {
            b.indices.resize(icount);
            r.read_bytes(b.indices.data(), icount * sizeof(int32_t));
        }
        out.buckets.push_back(std::move(b));
    }

    uint32_t nav_n = r.read_pod<uint32_t>();
    out.nav_areas.reserve(nav_n);
    for (uint32_t i = 0; i < nav_n && r.ok; ++i) {
        NavArea a;
        a.id = r.read_pod<uint32_t>();
        a.center = r.read_vec3();
        a.nw = r.read_vec3();
        a.se = r.read_vec3();
        a.place = r.read_str();
        a.flags = r.read_pod<uint32_t>();
        a.tag_mask = r.read_pod<uint8_t>();
        uint32_t nc = r.read_pod<uint32_t>();
        if (nc > 0 && r.ok) {
            a.neighbors.resize(nc);
            r.read_bytes(a.neighbors.data(), nc * sizeof(int32_t));
        }
        out.nav_areas.push_back(std::move(a));
    }

    return r.ok;
}

} // namespace csgo
