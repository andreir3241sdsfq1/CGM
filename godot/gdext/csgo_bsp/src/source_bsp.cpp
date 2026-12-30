#include "source_bsp.hpp"

#include <cstring>
#include <fstream>
#include <sstream>
#include <queue>
#include <set>
#include <unordered_set>
#include <cmath>
#include <cstdio>

namespace csgo {

namespace {

static constexpr float kPi = 3.14159265358979323846f;
static constexpr float kDeg2Rad = kPi / 180.0f;

template <typename T>
inline T read_le(const uint8_t* p, size_t off) {
    T v{};
    std::memcpy(&v, p + off, sizeof(T));
    return v;
}

struct BspLump {
    int32_t fileofs = 0;
    int32_t filelen = 0;
    int32_t version = 0;
    uint8_t fourcc[4] = {0, 0, 0, 0};
};

struct DPlane {
    float normal[3];
    float dist;
    int32_t type;
};

struct DTexData {
    float reflectivity[3];
    int32_t nameStringTableID;
    int32_t width;
    int32_t height;
    int32_t view_width;
    int32_t view_height;
};

struct TexInfo {
    float textureVecs[2][4];
    float lightmapVecs[2][4];
    int32_t flags;
    int32_t texdata;
};

struct DFace {
    uint16_t planenum;
    uint8_t side;
    uint8_t onNode;
    int32_t firstedge;
    int16_t numedges;
    int16_t texinfo;
    int16_t dispinfo;
    int16_t surfaceFogVolumeID;
    uint8_t styles[4];
    int32_t lightofs;
    float area;
    int32_t lightmapMins[2];
    int32_t lightmapSize[2];
    int32_t origFace;
    uint16_t numPrims;
    uint16_t firstPrimID;
    uint32_t smoothingGroups;
};

struct DModel {
    float mins[3];
    float maxs[3];
    float origin[3];
    int32_t headnode;
    int32_t firstface;
    int32_t numfaces;
};

struct DDispInfo {
    float startPosition[3];
    int32_t dispVertStart;
    int32_t dispTriStart;
    int32_t power;
    int32_t minTess;
    float smoothingAngle;
    int32_t contents;
    uint16_t mapFace;
    int32_t lightmapAlphaStart;
    int32_t lightmapSamplePositionStart;
};

struct DDispVert {
    float vec[3];
    float dist;
    float alpha;
};

struct EntityKv {
    std::string classname;
    std::unordered_map<std::string, std::string> kv;
};

static std::vector<EntityKv> parse_entities(const char* data, size_t len) {
    std::vector<EntityKv> ents;
    size_t i = 0;
    while (i < len) {
        while (i < len && data[i] != '{') ++i;
        if (i >= len) break;
        ++i;
        EntityKv e;
        while (i < len) {
            while (i < len && std::isspace(static_cast<unsigned char>(data[i]))) ++i;
            if (i >= len || data[i] == '}') {
                if (i < len) ++i;
                break;
            }
            if (data[i] != '"') {
                ++i;
                continue;
            }
            ++i;
            size_t ks = i;
            while (i < len && data[i] != '"') ++i;
            std::string key(data + ks, i - ks);
            if (i < len) ++i;

            while (i < len && std::isspace(static_cast<unsigned char>(data[i]))) ++i;
            if (i < len && data[i] == '"') {
                ++i;
                size_t vs = i;
                while (i < len && data[i] != '"') ++i;
                std::string val(data + vs, i - vs);
                if (i < len) ++i;
                std::string kl = to_lower_ascii(key);
                if (kl == "classname") e.classname = to_lower_ascii(val);
                e.kv[kl] = val;
            }
        }
        if (!e.classname.empty()) ents.push_back(std::move(e));
    }
    return ents;
}

static Vec3 parse_vec3_str(const std::string& s) {
    Vec3 v;
    std::sscanf(s.c_str(), "%f %f %f", &v.x, &v.y, &v.z);
    return v;
}

static bool is_tool_material(const std::string& m_low) {
    if (m_low.empty()) return true;
    if (m_low.find("tools/") != std::string::npos) return true;
    if (m_low.find("toolsnodraw") != std::string::npos) return true;
    if (m_low.find("toolsskybox") != std::string::npos) return true;
    if (m_low.find("toolsclip") != std::string::npos) return true;
    if (m_low.find("playerclip") != std::string::npos) return true;
    if (m_low.find("npcclip") != std::string::npos) return true;
    if (m_low.find("grenadeclip") != std::string::npos) return true;
    if (m_low.find("droneclip") != std::string::npos) return true;
    if (m_low.find("blockbullets") != std::string::npos) return true;
    if (m_low.find("blocklos") != std::string::npos) return true;
    if (m_low.find("blocklight") != std::string::npos) return true;
    if (m_low.find("toolsinvisible") != std::string::npos) return true;
    if (m_low.find("toolstrigger") != std::string::npos) return true;
    if (m_low.find("toolsoccluder") != std::string::npos) return true;
    if (m_low.find("toolsareaportal") != std::string::npos) return true;
    if (m_low.find("toolsblack") != std::string::npos) return true;
    if (m_low.find("toolswhite") != std::string::npos) return true;
    if (m_low.find("toolsfog") != std::string::npos) return true;
    if (m_low.find("toolsskip") != std::string::npos) return true;
    if (m_low.find("toolshint") != std::string::npos) return true;
    if (m_low.find("toolsorigin") != std::string::npos) return true;
    if (m_low.find("nodraw") != std::string::npos) return true;
    if (m_low.find("invisible") != std::string::npos) return true;
    if (m_low.find("skybox/") != std::string::npos) return true;
    return false;
}

static bool is_nonsolid_detail_material(const std::string& m_low, bool alpha_test) {
    if (m_low.empty()) return false;
    // Keep walkable metal grates solid!
    if (m_low.find("grating") != std::string::npos || m_low.find("catwalk") != std::string::npos) return false;
    if (m_low.find("hanging_wires") != std::string::npos ||
        m_low.find("wire") != std::string::npos ||
        m_low.find("cable") != std::string::npos ||
        m_low.find("railing_001_card") != std::string::npos ||
        m_low.find("foliage") != std::string::npos ||
        m_low.find("leaves") != std::string::npos ||
        m_low.find("ivy") != std::string::npos ||
        m_low.find("vines") != std::string::npos ||
        m_low.find("decal") != std::string::npos ||
        m_low.find("overlay") != std::string::npos ||
        m_low.find("banner") != std::string::npos ||
        m_low.find("curtain") != std::string::npos ||
        m_low.find("cloth") != std::string::npos ||
        m_low.find("cobweb") != std::string::npos ||
        m_low.find("chainlink") != std::string::npos ||
        m_low.find("netting") != std::string::npos) {
        return true;
    }
    if (alpha_test && (m_low.find("card") != std::string::npos || m_low.find("tree") != std::string::npos || m_low.find("bush") != std::string::npos)) {
        return true;
    }
    return false;
}

// ============================================================
// Simple Shelf Lightmap Atlas Packer (RGB8, 1px clamped border)
// ============================================================
struct LightmapAtlas {
    uint16_t width = 2048;
    uint16_t height = 2048;
    std::vector<uint8_t> rgb;
    int cur_x = 1;
    int cur_y = 1;
    int shelf_h = 0;

    void init(uint16_t w, uint16_t h) {
        width = w;
        height = h;
        rgb.assign(static_cast<size_t>(w) * h * 3, 210); // neutral bright default at (0,0)
        cur_x = 4;
        cur_y = 1;
        shelf_h = 4;
    }

    static uint8_t hdr_to_srgb(uint8_t raw_c, int8_t exp) {
        float linear = static_cast<float>(raw_c) * std::ldexp(1.0f, static_cast<int>(exp)) / 255.0f;
        // Balanced Filmic/Reinhard curve tailored for Godot StandardMaterial3D MUL detail blend
        float mapped = (linear * 1.35f) / (linear * 0.85f + 0.52f);
        float gamma = std::pow(std::clamp(mapped, 0.0f, 1.0f), 1.0f / 2.2f);
        return static_cast<uint8_t>(std::clamp(gamma * 255.0f, 28.0f, 255.0f));
    }

    // Allocates (w x h) luxels with 1px padding border and copies HDR RGBExp32 into atlas
    bool pack_hdr(const uint8_t* hdr_ptr, int w, int h, int& out_x, int& out_y) {
        int pw = w + 2;
        int ph = h + 2;
        if (cur_x + pw > width) {
            cur_x = 1;
            cur_y += shelf_h + 1;
            shelf_h = 0;
        }
        if (cur_y + ph > height) return false;

        int bx = cur_x;
        int by = cur_y;
        cur_x += pw + 1;
        shelf_h = std::max(shelf_h, ph);

        out_x = bx + 1;
        out_y = by + 1;

        for (int y = -1; y <= h; ++y) {
            int sy = std::clamp(y, 0, h - 1);
            for (int x = -1; x <= w; ++x) {
                int sx = std::clamp(x, 0, w - 1);
                const uint8_t* lux = hdr_ptr + (sy * w + sx) * 4;
                int8_t exp = static_cast<int8_t>(lux[3]);
                size_t dst = (static_cast<size_t>(by + 1 + y) * width + (bx + 1 + x)) * 3;
                rgb[dst + 0] = hdr_to_srgb(lux[0], exp);
                rgb[dst + 1] = hdr_to_srgb(lux[1], exp);
                rgb[dst + 2] = hdr_to_srgb(lux[2], exp);
            }
        }
        return true;
    }
};

// ============================================================
// Source MDL v48/49 + VVD + DX90.VTX Mesh Loader (for Static Props)
// ============================================================
struct PropSubMesh {
    std::string mat_name;
    std::vector<Vec3> positions; // in Source coords (local)
    std::vector<Vec3> normals;
    std::vector<Vec2> uvs;
    std::vector<int32_t> indices;
};

struct CachedPropModel {
    bool valid = false;
    std::vector<PropSubMesh> submeshes;
};

static bool load_prop_model(const VirtualFileSystem& vfs, const std::string& mdl_rel, int desired_lod, CachedPropModel& out) {
    std::string base = to_lower_ascii(mdl_rel);
    if (base.size() > 4 && base.substr(base.size() - 4) == ".mdl") base = base.substr(0, base.size() - 4);

    std::vector<uint8_t> mdl, vvd, vtx;
    if (!vfs.read_file(base + ".mdl", mdl)) return false;
    if (!vfs.read_file(base + ".vvd", vvd)) return false;
    if (!vfs.read_file(base + ".dx90.vtx", vtx)) {
        if (!vfs.read_file(base + ".dx80.vtx", vtx)) {
            if (!vfs.read_file(base + ".sw.vtx", vtx)) return false;
        }
    }

    if (mdl.size() < 260 || std::memcmp(mdl.data(), "IDST", 4) != 0) return false;
    if (vvd.size() < 64 || std::memcmp(vvd.data(), "IDSV", 4) != 0) return false;
    if (vtx.size() < 36) return false;
    int32_t mdl_ver = read_le<int32_t>(mdl.data(), 4);

    // 1. Parse MDL material list (textures + cdmaterials)
    int32_t tex_cnt = read_le<int32_t>(mdl.data(), 204);
    int32_t tex_off = read_le<int32_t>(mdl.data(), 208);
    int32_t td_cnt = read_le<int32_t>(mdl.data(), 212);
    int32_t td_off = read_le<int32_t>(mdl.data(), 216);

    std::vector<std::string> mat_dirs;
    for (int i = 0; i < td_cnt && i < 64; ++i) {
        if (td_off + i * 4 + 4 > static_cast<int32_t>(mdl.size())) break;
        int32_t doff = read_le<int32_t>(mdl.data(), td_off + i * 4);
        if (doff > 0 && static_cast<size_t>(doff) < mdl.size()) {
            const char* s = reinterpret_cast<const char*>(mdl.data() + doff);
            std::string d = to_lower_ascii(std::string(s));
            while (!d.empty() && d.back() == '/') d.pop_back();
            mat_dirs.push_back(d);
        }
    }
    if (mat_dirs.empty()) mat_dirs.push_back("");

    std::vector<std::string> mat_names;
    for (int i = 0; i < tex_cnt && i < 128; ++i) {
        int32_t toff = tex_off + i * 64;
        if (toff + 4 > static_cast<int32_t>(mdl.size())) break;
        int32_t nrel = read_le<int32_t>(mdl.data(), toff);
        int32_t npos = toff + nrel;
        std::string resolved;
        if (npos > 0 && static_cast<size_t>(npos) < mdl.size()) {
            std::string nm = to_lower_ascii(std::string(reinterpret_cast<const char*>(mdl.data() + npos)));
            for (const auto& d : mat_dirs) {
                std::string cand = d.empty() ? nm : (d + "/" + nm);
                if (vfs.exists("materials/" + cand + ".vmt")) {
                    resolved = cand;
                    break;
                }
            }
            if (resolved.empty()) resolved = mat_dirs[0].empty() ? nm : (mat_dirs[0] + "/" + nm);
        }
        mat_names.push_back(resolved);
    }

    // 2. Parse MDL bodyparts -> models -> meshes (to get material index and vertexoffset per mesh)
    int32_t bp_cnt = read_le<int32_t>(mdl.data(), 232);
    int32_t bp_off = read_le<int32_t>(mdl.data(), 236);

    struct MdlMeshInfo { int32_t material = 0; int32_t vertex_offset = 0; };
    std::vector<std::vector<MdlMeshInfo>> bp_meshes;
    for (int b = 0; b < bp_cnt && b < 32; ++b) {
        int32_t bpos = bp_off + b * 16;
        if (bpos + 16 > static_cast<int32_t>(mdl.size())) break;
        int32_t num_models = read_le<int32_t>(mdl.data(), bpos + 4);
        int32_t model_idx = read_le<int32_t>(mdl.data(), bpos + 12);
        std::vector<MdlMeshInfo> mlist;
        if (num_models > 0) {
            int32_t mpos = bpos + model_idx; // first model in bodypart
            if (mpos + 148 <= static_cast<int32_t>(mdl.size())) {
                int32_t num_meshes = read_le<int32_t>(mdl.data(), mpos + 72);
                int32_t mesh_idx = read_le<int32_t>(mdl.data(), mpos + 76);
                for (int mi = 0; mi < num_meshes && mi < 64; ++mi) {
                    int32_t p = mpos + mesh_idx + mi * 116;
                    if (p + 28 > static_cast<int32_t>(mdl.size())) break;
                    MdlMeshInfo info;
                    info.material = read_le<int32_t>(mdl.data(), p + 0);
                    info.vertex_offset = read_le<int32_t>(mdl.data(), p + 12);
                    mlist.push_back(info);
                }
            }
        }
        bp_meshes.push_back(std::move(mlist));
    }

    // 3. Parse VVD vertices (with fixup table synchronized to VTX numLODs!)
    int32_t num_lods_vvd = read_le<int32_t>(vvd.data(), 12);
    int32_t num_lods_vtx = read_le<int32_t>(vtx.data(), 20);
    int32_t max_shared_lods = std::max(1, std::min(num_lods_vvd, std::max(1, num_lods_vtx)));
    int32_t lod_verts[8] = {};
    for (int i = 0; i < 8; ++i) lod_verts[i] = read_le<int32_t>(vvd.data(), 16 + i * 4);
    int32_t num_fixups = read_le<int32_t>(vvd.data(), 48);
    int32_t fixup_start = read_le<int32_t>(vvd.data(), 52);
    int32_t vert_start = read_le<int32_t>(vvd.data(), 56);

    int use_lod = std::clamp(desired_lod, 0, max_shared_lods - 1);
    struct VvdVert { Vec3 pos; Vec3 norm; Vec2 uv; };
    std::vector<VvdVert> verts;

    auto read_vvd_vert = [&](int32_t idx) -> VvdVert {
        size_t off = static_cast<size_t>(vert_start) + static_cast<size_t>(idx) * 48;
        VvdVert vv;
        if (off + 48 <= vvd.size()) {
            vv.pos = {read_le<float>(vvd.data(), off + 16), read_le<float>(vvd.data(), off + 20), read_le<float>(vvd.data(), off + 24)};
            vv.norm = {read_le<float>(vvd.data(), off + 28), read_le<float>(vvd.data(), off + 32), read_le<float>(vvd.data(), off + 36)};
            vv.uv = {read_le<float>(vvd.data(), off + 40), read_le<float>(vvd.data(), off + 44)};
        }
        return vv;
    };

    if (num_fixups > 0) {
        for (int f = 0; f < num_fixups; ++f) {
            size_t foff = static_cast<size_t>(fixup_start) + static_cast<size_t>(f) * 12;
            if (foff + 12 > vvd.size()) break;
            int32_t flod = read_le<int32_t>(vvd.data(), foff + 0);
            int32_t src_id = read_le<int32_t>(vvd.data(), foff + 4);
            int32_t nverts = read_le<int32_t>(vvd.data(), foff + 8);
            if (flod >= use_lod) {
                for (int k = 0; k < nverts; ++k) verts.push_back(read_vvd_vert(src_id + k));
            }
        }
    } else {
        int32_t n = lod_verts[0];
        verts.reserve(n);
        for (int i = 0; i < n; ++i) verts.push_back(read_vvd_vert(i));
    }
    if (verts.empty()) return false;

    // 4. Parse DX90.VTX bodyparts (FileHeader_t offsets 28/32) -> model 0 -> LOD -> meshes -> stripgroups (33B) -> strips (35B)
    int32_t vtx_bp_cnt = read_le<int32_t>(vtx.data(), 28);
    int32_t vtx_bp_off = read_le<int32_t>(vtx.data(), 32);

    for (int b = 0; b < vtx_bp_cnt && b < static_cast<int32_t>(bp_meshes.size()); ++b) {
        int32_t bpos = vtx_bp_off + b * 8;
        if (bpos + 8 > static_cast<int32_t>(vtx.size())) break;
        int32_t nmodels = read_le<int32_t>(vtx.data(), bpos + 0);
        int32_t moff = read_le<int32_t>(vtx.data(), bpos + 4);
        if (nmodels <= 0) continue;
        int32_t mpos = bpos + moff;
        if (mpos + 8 > static_cast<int32_t>(vtx.size())) continue;
        int32_t nlods = read_le<int32_t>(vtx.data(), mpos + 0);
        int32_t loff = read_le<int32_t>(vtx.data(), mpos + 4);
        if (nlods <= 0) continue;
        int lod_idx = std::clamp(use_lod, 0, nlods - 1);
        int32_t lpos = mpos + loff + lod_idx * 12;
        if (lpos + 12 > static_cast<int32_t>(vtx.size())) continue;
        int32_t nmeshes = read_le<int32_t>(vtx.data(), lpos + 0);
        int32_t mesh_off = read_le<int32_t>(vtx.data(), lpos + 4);

        for (int mi = 0; mi < nmeshes && mi < static_cast<int32_t>(bp_meshes[b].size()); ++mi) {
            int32_t mesh_pos = lpos + mesh_off + mi * 9;
            if (mesh_pos + 9 > static_cast<int32_t>(vtx.size())) break;
            int32_t nsg = read_le<int32_t>(vtx.data(), mesh_pos + 0);
            int32_t sg_off = read_le<int32_t>(vtx.data(), mesh_pos + 4);

            PropSubMesh sub;
            int32_t mat_idx = bp_meshes[b][mi].material;
            sub.mat_name = (mat_idx >= 0 && mat_idx < static_cast<int32_t>(mat_names.size())) ? mat_names[mat_idx] : "";
            int32_t vert_base_off = bp_meshes[b][mi].vertex_offset;

            // Support both MDL v49 (33B StripGroup / 35B Strip) and MDL v48 (25B StripGroup / 27B Strip)
            int32_t sg_stride = (mdl_ver >= 49) ? 33 : 25;
            int32_t st_stride = (mdl_ver >= 49) ? 35 : 27;
            if (nsg > 1) {
                auto sg_valid = [&](int32_t cand_stride) -> bool {
                    int32_t p1 = mesh_pos + sg_off + cand_stride;
                    if (p1 + 25 > static_cast<int32_t>(vtx.size())) return false;
                    int32_t nv = read_le<int32_t>(vtx.data(), p1 + 0);
                    int32_t vo = read_le<int32_t>(vtx.data(), p1 + 4);
                    int32_t ni = read_le<int32_t>(vtx.data(), p1 + 8);
                    int32_t io = read_le<int32_t>(vtx.data(), p1 + 12);
                    int32_t ns = read_le<int32_t>(vtx.data(), p1 + 16);
                    if (nv <= 0 || nv > 65535 || ni <= 0 || ns <= 0 || ns > 4096) return false;
                    return (p1 + vo >= 0 && static_cast<size_t>(p1 + vo + nv * 9) <= vtx.size() &&
                            p1 + io >= 0 && static_cast<size_t>(p1 + io + ni * 2) <= vtx.size());
                };
                if (!sg_valid(sg_stride) && sg_valid(sg_stride == 33 ? 25 : 33)) {
                    sg_stride = (sg_stride == 33) ? 25 : 33;
                    st_stride = (sg_stride == 33) ? 35 : 27;
                }
            }

            for (int sg = 0; sg < nsg; ++sg) {
                int32_t sg_pos = mesh_pos + sg_off + sg * sg_stride;
                if (sg_pos + 25 > static_cast<int32_t>(vtx.size())) break;
                int32_t nverts = read_le<int32_t>(vtx.data(), sg_pos + 0);
                int32_t voff = read_le<int32_t>(vtx.data(), sg_pos + 4);
                int32_t nindices = read_le<int32_t>(vtx.data(), sg_pos + 8);
                int32_t ioff = read_le<int32_t>(vtx.data(), sg_pos + 12);
                int32_t nstrips = read_le<int32_t>(vtx.data(), sg_pos + 16);
                int32_t soff = read_le<int32_t>(vtx.data(), sg_pos + 20);

                if (nverts <= 0 || nindices <= 0 || nstrips <= 0) continue;
                int32_t vtx_vert_base = sg_pos + voff;
                int32_t vtx_idx_base = sg_pos + ioff;
                if (vtx_vert_base < 0 || static_cast<size_t>(vtx_vert_base + nverts * 9) > vtx.size()) continue;
                if (vtx_idx_base < 0 || static_cast<size_t>(vtx_idx_base + nindices * 2) > vtx.size()) continue;

                int32_t out_vbase = static_cast<int32_t>(sub.positions.size());
                sub.positions.reserve(out_vbase + nverts);
                sub.normals.reserve(out_vbase + nverts);
                sub.uvs.reserve(out_vbase + nverts);
                std::vector<uint8_t> vert_valid(static_cast<size_t>(nverts), 0);

                for (int vi = 0; vi < nverts; ++vi) {
                    uint16_t orig_id = read_le<uint16_t>(vtx.data(), vtx_vert_base + vi * 9 + 4);
                    int32_t gidx = vert_base_off + static_cast<int32_t>(orig_id);
                    if (gidx >= 0 && gidx < static_cast<int32_t>(verts.size())) {
                        sub.positions.push_back(verts[gidx].pos);
                        sub.normals.push_back(verts[gidx].norm);
                        sub.uvs.push_back(verts[gidx].uv);
                        vert_valid[static_cast<size_t>(vi)] = 1;
                    } else {
                        sub.positions.push_back({});
                        sub.normals.push_back({0, 0, 1});
                        sub.uvs.push_back({});
                    }
                }

                for (int st = 0; st < nstrips; ++st) {
                    int32_t st_pos = sg_pos + soff + st * st_stride;
                    if (st_pos + 19 > static_cast<int32_t>(vtx.size())) break;
                    int32_t st_nidx = read_le<int32_t>(vtx.data(), st_pos + 0);
                    int32_t st_ioff = read_le<int32_t>(vtx.data(), st_pos + 4);
                    uint8_t st_flags = vtx[st_pos + 18];
                    if (st_ioff < 0 || st_ioff + st_nidx > nindices) continue;

                    if (st_flags & 1) { // STRIP_IS_TRILIST
                        for (int k = 0; k + 2 < st_nidx; k += 3) {
                            uint16_t i0 = read_le<uint16_t>(vtx.data(), vtx_idx_base + (st_ioff + k + 0) * 2);
                            uint16_t i1 = read_le<uint16_t>(vtx.data(), vtx_idx_base + (st_ioff + k + 1) * 2);
                            uint16_t i2 = read_le<uint16_t>(vtx.data(), vtx_idx_base + (st_ioff + k + 2) * 2);
                            if (i0 < nverts && i1 < nverts && i2 < nverts &&
                                vert_valid[i0] && vert_valid[i1] && vert_valid[i2]) {
                                sub.indices.push_back(out_vbase + i0);
                                sub.indices.push_back(out_vbase + i1);
                                sub.indices.push_back(out_vbase + i2);
                            }
                        }
                    } else if (st_flags & 2) { // STRIP_IS_TRISTRIP
                        for (int k = 0; k + 2 < st_nidx; ++k) {
                            uint16_t i0 = read_le<uint16_t>(vtx.data(), vtx_idx_base + (st_ioff + k + 0) * 2);
                            uint16_t i1 = read_le<uint16_t>(vtx.data(), vtx_idx_base + (st_ioff + k + 1) * 2);
                            uint16_t i2 = read_le<uint16_t>(vtx.data(), vtx_idx_base + (st_ioff + k + 2) * 2);
                            if (i0 == i1 || i1 == i2 || i0 == i2) continue;
                            if (i0 < nverts && i1 < nverts && i2 < nverts &&
                                vert_valid[i0] && vert_valid[i1] && vert_valid[i2]) {
                                if (k & 1) {
                                    sub.indices.push_back(out_vbase + i0);
                                    sub.indices.push_back(out_vbase + i2);
                                    sub.indices.push_back(out_vbase + i1);
                                } else {
                                    sub.indices.push_back(out_vbase + i0);
                                    sub.indices.push_back(out_vbase + i1);
                                    sub.indices.push_back(out_vbase + i2);
                                }
                            }
                        }
                    }
                }
            }
            if (!sub.indices.empty()) out.submeshes.push_back(std::move(sub));
        }
    }

    out.valid = !out.submeshes.empty();
    return out.valid;
}

// ============================================================
// Full CS:GO .NAV v16.1 Parser (zero pruning — keeps ALL 1500..3000 areas!)
// ============================================================
static uint8_t classify_nav_place(const std::string& p_upper) {
    uint8_t m = 0;
    if (p_upper.find("BOMBSITE A") != std::string::npos || p_upper == "A" || p_upper.find("SITE A") != std::string::npos) m |= 1u;
    if (p_upper.find("BOMBSITE B") != std::string::npos || p_upper == "B" || p_upper.find("SITE B") != std::string::npos) m |= 2u;
    if (p_upper.find("MID") != std::string::npos || p_upper.find("OUTSIDE") != std::string::npos) m |= 4u;
    if (p_upper.find("TSPAWN") != std::string::npos || p_upper.find("T SPAWN") != std::string::npos) m |= 8u;
    if (p_upper.find("CTSPAWN") != std::string::npos || p_upper.find("CT SPAWN") != std::string::npos) m |= 16u;
    if (p_upper.find("TUNNEL") != std::string::npos || p_upper.find("APART") != std::string::npos ||
        p_upper.find("BANANA") != std::string::npos || p_upper.find("RAMP") != std::string::npos ||
        p_upper.find("LONG") != std::string::npos || p_upper.find("SHORT") != std::string::npos ||
        p_upper.find("CATWALK") != std::string::npos || p_upper.find("CONNECTOR") != std::string::npos ||
        p_upper.find("PALACE") != std::string::npos || p_upper.find("LOBBY") != std::string::npos ||
        p_upper.find("SECRET") != std::string::npos) m |= 32u;
    return m;
}

static bool parse_csgo_nav_full(const std::string& nav_path, LoadedMap& out) {
    std::ifstream ifs(nav_path, std::ios::binary | std::ios::ate);
    if (!ifs) return false;
    auto sz = ifs.tellg();
    if (sz < 32) return false;
    std::vector<uint8_t> buf(static_cast<size_t>(sz));
    ifs.seekg(0, std::ios::beg);
    ifs.read(reinterpret_cast<char*>(buf.data()), sz);

    size_t pos = 0;
    auto can_read = [&](size_t n) { return pos + n <= buf.size(); };
    auto r_u8 = [&]() -> uint8_t { uint8_t v = buf[pos]; pos += 1; return v; };
    auto r_u16 = [&]() -> uint16_t { uint16_t v = read_le<uint16_t>(buf.data(), pos); pos += 2; return v; };
    auto r_u32 = [&]() -> uint32_t { uint32_t v = read_le<uint32_t>(buf.data(), pos); pos += 4; return v; };
    auto r_f32 = [&]() -> float { float v = read_le<float>(buf.data(), pos); pos += 4; return v; };

    uint32_t magic = r_u32();
    if (magic != 0xFEEDFACEu) return false;
    uint32_t version = r_u32();
    uint32_t subver = (version >= 10) ? r_u32() : 0;
    if (version >= 4) r_u32(); // saveBspSize
    if (version >= 14) r_u8(); // isAnalyzed

    std::vector<std::string> places;
    if (version >= 5) {
        uint16_t pcnt = r_u16();
        places.reserve(pcnt);
        for (uint16_t i = 0; i < pcnt && can_read(2); ++i) {
            uint16_t plen = r_u16();
            if (!can_read(plen)) break;
            std::string s(reinterpret_cast<const char*>(buf.data() + pos), plen);
            while (!s.empty() && s.back() == '\0') s.pop_back();
            // Convert CamelCase / underscore to UPPER CALLOUT
            std::string up;
            for (size_t k = 0; k < s.size(); ++k) {
                char c = s[k];
                if (c == '_') up.push_back(' ');
                else {
                    if (k > 0 && std::isupper(static_cast<unsigned char>(c)) && std::islower(static_cast<unsigned char>(s[k - 1]))) {
                        up.push_back(' ');
                    }
                    up.push_back(static_cast<char>(std::toupper(static_cast<unsigned char>(c))));
                }
            }
            places.push_back(up);
            pos += plen;
        }
    }
    if (version > 11 && can_read(1)) r_u8(); // hasUnnamedAreas

    if (!can_read(4)) return false;
    uint32_t area_cnt = r_u32();
    out.nav_areas.clear();
    out.nav_areas.reserve(area_cnt);

    std::unordered_map<uint32_t, int32_t> id_to_idx;
    std::vector<std::vector<uint32_t>> raw_conns;
    raw_conns.reserve(area_cnt);

    for (uint32_t a = 0; a < area_cnt && can_read(40); ++a) {
        NavArea na;
        na.id = r_u32();
        na.flags = (version <= 8) ? r_u8() : (version < 13 ? r_u16() : r_u32());
        float nwx = r_f32(), nwy = r_f32(), nwz = r_f32();
        float sex = r_f32(), sey = r_f32(), sez = r_f32();
        float nez = r_f32(), swz = r_f32();

        float cx = 0.5f * (nwx + sex);
        float cy = 0.5f * (nwy + sey);
        float cz = 0.25f * (nwz + sez + nez + swz);
        na.center = source_to_godot_pos(cx, cy, cz);
        na.nw = source_to_godot_pos(nwx, nwy, nwz);
        na.se = source_to_godot_pos(sex, sey, sez);

        std::vector<uint32_t> conns;
        for (int d = 0; d < 4 && can_read(4); ++d) {
            uint32_t ccnt = r_u32();
            for (uint32_t c = 0; c < ccnt && can_read(4); ++c) {
                conns.push_back(r_u32());
            }
        }

        // Hiding spots
        if (can_read(1)) {
            uint8_t hcnt = r_u8();
            size_t skip = static_cast<size_t>(hcnt) * 17; // id(4)+pos(12)+flags(1)
            if (can_read(skip)) pos += skip;
        }
        // Approach areas (v < 15)
        if (version < 15 && can_read(1)) {
            uint8_t acnt = r_u8();
            size_t skip = static_cast<size_t>(acnt) * 14;
            if (can_read(skip)) pos += skip;
        }
        // Encounter paths
        if (can_read(4)) {
            uint32_t ecnt = r_u32();
            for (uint32_t e = 0; e < ecnt && can_read(11); ++e) {
                pos += 10; // from(4)+dir(1)+to(4)+dir(1)
                uint8_t scnt = r_u8();
                size_t skip = static_cast<size_t>(scnt) * 5;
                if (can_read(skip)) pos += skip;
            }
        }
        // Place index
        if (can_read(2)) {
            uint16_t pidx = r_u16();
            if (pidx > 0 && pidx <= places.size()) na.place = places[pidx - 1];
            else na.place = out.map_id;
        }
        na.tag_mask = classify_nav_place(na.place);

        // Ladders (2 directions)
        if (version >= 7) {
            for (int ld = 0; ld < 2 && can_read(4); ++ld) {
                uint32_t lcnt = r_u32();
                size_t skip = static_cast<size_t>(lcnt) * 4;
                if (can_read(skip)) pos += skip;
            }
        }
        // Earliest occupy times (2 floats) + light intensities (4 floats)
        if (version >= 8 && can_read(8)) pos += 8;
        if (version >= 11 && can_read(16)) pos += 16;
        // Visible areas (v >= 16)
        if (version >= 16 && can_read(4)) {
            uint32_t vcnt = r_u32();
            size_t skip = static_cast<size_t>(vcnt) * 5; // id(4)+attrs(1)
            if (can_read(skip)) pos += skip;
            if (can_read(4)) pos += 4; // inheritVisibilityFrom
        }
        // CS:GO subVersion >= 1 extra byte (ApproachAreas count * 14 bytes or unk)
        if (version >= 16 && subver >= 1 && can_read(1)) {
            uint8_t extra = r_u8();
            size_t skip = static_cast<size_t>(extra) * 14;
            if (can_read(skip)) pos += skip;
        }

        id_to_idx[na.id] = static_cast<int32_t>(out.nav_areas.size());
        out.nav_areas.push_back(std::move(na));
        raw_conns.push_back(std::move(conns));
    }

    // Resolve connection IDs -> indices and ensure spawn connectivity (bidirectional where slope is walkable)
    for (size_t i = 0; i < out.nav_areas.size(); ++i) {
        for (uint32_t cid : raw_conns[i]) {
            auto it = id_to_idx.find(cid);
            if (it != id_to_idx.end() && it->second != static_cast<int32_t>(i)) {
                int32_t nb = it->second;
                auto& nvec = out.nav_areas[i].neighbors;
                if (std::find(nvec.begin(), nvec.end(), nb) == nvec.end()) {
                    nvec.push_back(nb);
                }
            }
        }
    }

    // Bridge any isolated small components (e.g. spawn ledges) into the largest connected component
    if (!out.nav_areas.empty()) {
        std::vector<int32_t> comp(out.nav_areas.size(), -1);
        int32_t best_comp = 0;
        size_t best_sz = 0;
        int32_t cid_cur = 0;
        for (size_t i = 0; i < out.nav_areas.size(); ++i) {
            if (comp[i] != -1) continue;
            std::queue<int32_t> q;
            q.push(static_cast<int32_t>(i));
            comp[i] = cid_cur;
            size_t csz = 0;
            while (!q.empty()) {
                int32_t u = q.front();
                q.pop();
                ++csz;
                for (int32_t v : out.nav_areas[u].neighbors) {
                    if (comp[v] == -1) {
                        comp[v] = cid_cur;
                        q.push(v);
                    }
                }
            }
            if (csz > best_sz) {
                best_sz = csz;
                best_comp = cid_cur;
            }
            ++cid_cur;
        }

        // Connect any non-main component node that is close (< 5m) to a main component node
        for (size_t i = 0; i < out.nav_areas.size(); ++i) {
            if (comp[i] == best_comp) continue;
            int32_t best_main = -1;
            float best_d2 = 25.0f; // 5m
            for (size_t j = 0; j < out.nav_areas.size(); ++j) {
                if (comp[j] != best_comp) continue;
                Vec3 d = out.nav_areas[i].center - out.nav_areas[j].center;
                if (std::fabs(d.y) > 2.2f) continue;
                float d2 = d.x * d.x + d.z * d.z + d.y * d.y * 4.0f;
                if (d2 < best_d2) {
                    best_d2 = d2;
                    best_main = static_cast<int32_t>(j);
                }
            }
            if (best_main >= 0) {
                out.nav_areas[i].neighbors.push_back(best_main);
                out.nav_areas[best_main].neighbors.push_back(static_cast<int32_t>(i));
            }
        }
    }

    return !out.nav_areas.empty();
}

static void populate_radar_defaults(LoadedMap& out) {
    if (out.map_id == "de_dust2") {
        // Official CS:GO Dust 2 Remake (2017+) radar overview calibration
        out.radar_pos_x = -2476.0f;
        out.radar_pos_y = 3239.0f;
        out.radar_scale = 4.4f;
        out.radar_lower_z = -9999.0f;
    } else if (out.map_id == "de_mirage") {
        out.radar_pos_x = -3230.0f;
        out.radar_pos_y = 1713.0f;
        out.radar_scale = 5.0f;
        out.radar_lower_z = -9999.0f;
    } else if (out.map_id == "de_nuke") {
        out.radar_pos_x = -3453.0f;
        out.radar_pos_y = 2887.0f;
        out.radar_scale = 7.0f;
        out.radar_lower_z = -12.375f; // -495 HU
    } else if (out.map_id == "de_inferno") {
        out.radar_pos_x = -2087.0f;
        out.radar_pos_y = 3870.0f;
        out.radar_scale = 4.9f;
        out.radar_lower_z = -9999.0f;
    }
}

static void generate_arenas_and_dm_spawns(LoadedMap& out) {
    if (out.nav_areas.empty()) return;

    // 1. Choose 16 well-spaced DM spawns across nav areas
    out.dm_spawns.clear();
    for (size_t i = 0; i < out.nav_areas.size() && out.dm_spawns.size() < 16; i += std::max<size_t>(1, out.nav_areas.size() / 48)) {
        const auto& a = out.nav_areas[i];
        if (a.neighbors.size() < 2) continue;
        bool too_close = false;
        for (const auto& sp : out.dm_spawns) {
            if (length(a.center - sp) < 14.0f) {
                too_close = true;
                break;
            }
        }
        if (!too_close) out.dm_spawns.push_back(a.center);
    }

    // 2. Choose 4 distinct 1v1 Duel Arenas (pairs 16..28m apart with similar elevation)
    out.duel_arenas.clear();
    std::vector<Vec3> used_centers;
    for (size_t i = 0; i < out.nav_areas.size() && out.duel_arenas.size() < 4; i += std::max<size_t>(1, out.nav_areas.size() / 90)) {
        const auto& a = out.nav_areas[i];
        if (a.neighbors.size() < 2) continue;
        bool skip = false;
        for (const auto& u : used_centers) {
            if (length(a.center - u) < 18.0f) { skip = true; break; }
        }
        if (skip) continue;

        for (size_t j = i + 1; j < out.nav_areas.size(); j += std::max<size_t>(1, out.nav_areas.size() / 120)) {
            const auto& b = out.nav_areas[j];
            if (b.neighbors.size() < 2) continue;
            float dy = std::fabs(a.center.y - b.center.y);
            float dist = length(a.center - b.center);
            if (dy < 1.8f && dist >= 16.0f && dist <= 28.0f) {
                Vec3 dir = b.center - a.center;
                float t_yaw = std::atan2(-dir.x, -dir.z);
                float ct_yaw = std::atan2(dir.x, dir.z);
                DuelArenaDef ar;
                ar.name = (a.place.empty() ? out.map_id : a.place) + " DUEL";
                ar.t_pos = a.center;
                ar.ct_pos = b.center;
                ar.t_yaw = t_yaw;
                ar.ct_yaw = ct_yaw;
                out.duel_arenas.push_back(ar);
                used_centers.push_back(a.center);
                used_centers.push_back(b.center);
                break;
            }
        }
    }

    // 3. Pick Bombsite A (or first spacious nav area) for MainMenu 3D showcase
    bool found_sc = false;
    for (const auto& a : out.nav_areas) {
        if ((a.tag_mask & 1u) && a.neighbors.size() >= 3) {
            out.showcase_agent_pos = a.center;
            out.showcase_cam_focus = a.center + Vec3{0.0f, 1.38f, 0.0f};
            found_sc = true;
            break;
        }
    }
    if (!found_sc && !out.t_spawns.empty()) {
        out.showcase_agent_pos = out.t_spawns[0];
        out.showcase_cam_focus = out.t_spawns[0] + Vec3{0.0f, 1.38f, 0.0f};
    }
}

} // namespace

// ============================================================
// Main BSP v21 Loader
// ============================================================
bool SourceBspLoader::load_bsp(
    const std::string& bsp_path,
    const std::string& vpk_or_dir,
    const std::string& surface_props_path,
    LoadedMap& out,
    uint16_t max_tex_dim,
    bool include_bump_maps
) {
    out = LoadedMap{};

    // Infer map_id from filename
    std::string fn = bsp_path;
    auto sl = fn.find_last_of("/\\");
    if (sl != std::string::npos) fn = fn.substr(sl + 1);
    auto dotp = fn.rfind('.');
    out.map_id = to_lower_ascii(dotp != std::string::npos ? fn.substr(0, dotp) : fn);
    populate_radar_defaults(out);

    // Read entire BSP file
    std::ifstream ifs(bsp_path, std::ios::binary | std::ios::ate);
    if (!ifs) return false;
    auto bsp_sz = ifs.tellg();
    if (bsp_sz < 1036) return false;
    std::vector<uint8_t> bsp(static_cast<size_t>(bsp_sz));
    ifs.seekg(0, std::ios::beg);
    ifs.read(reinterpret_cast<char*>(bsp.data()), bsp_sz);

    if (std::memcmp(bsp.data(), "VBSP", 4) != 0) return false;
    BspLump lumps[64];
    for (int i = 0; i < 64; ++i) {
        size_t o = 8 + i * 16;
        lumps[i].fileofs = read_le<int32_t>(bsp.data(), o + 0);
        lumps[i].filelen = read_le<int32_t>(bsp.data(), o + 4);
        lumps[i].version = read_le<int32_t>(bsp.data(), o + 8);
        std::memcpy(lumps[i].fourcc, bsp.data() + o + 12, 4);
    }

    auto lump_slice = [&](int idx, const uint8_t*& ptr, size_t& len) -> bool {
        if (idx < 0 || idx >= 64) return false;
        int32_t ofs = lumps[idx].fileofs;
        int32_t sz = lumps[idx].filelen;
        if (ofs <= 0 || sz <= 0 || static_cast<size_t>(ofs + sz) > bsp.size()) {
            ptr = nullptr;
            len = 0;
            return false;
        }
        ptr = bsp.data() + ofs;
        len = static_cast<size_t>(sz);
        return true;
    };

    // 1. Setup VirtualFileSystem (Pakfile Lump 40 -> loose dir -> VPK) + SurfacePropTable
    VirtualFileSystem vfs;
    const uint8_t* pak_ptr = nullptr;
    size_t pak_len = 0;
    if (lump_slice(40, pak_ptr, pak_len)) {
        vfs.mount_zip_memory(pak_ptr, pak_len);
    }
    if (!vpk_or_dir.empty()) {
        if (vpk_or_dir.size() > 4 && vpk_or_dir.substr(vpk_or_dir.size() - 4) == ".vpk") {
            vfs.mount_vpk(vpk_or_dir);
        } else {
            vfs.add_loose_dir(vpk_or_dir);
            vfs.mount_vpk(vpk_or_dir);
        }
    }

    SurfacePropTable surf_table;
    bool sp_loaded = false;
    if (!surface_props_path.empty()) {
        sp_loaded = surf_table.load_from_file(surface_props_path);
    }
    if (!sp_loaded) {
        std::vector<uint8_t> sp_raw;
        if (vfs.read_file("scripts/surfaceproperties_cs.txt", sp_raw)) {
            sp_loaded = surf_table.load_from_text(std::string(reinterpret_cast<const char*>(sp_raw.data()), sp_raw.size()));
        }
    }
    if (!sp_loaded) {
        surf_table.load_from_text("");
    }

    // 2. Parse sibling .nav file first so we have exact playable AABB (excludes 3D skybox room!)
    std::string nav_path = bsp_path;
    if (nav_path.size() > 4 && nav_path.substr(nav_path.size() - 4) == ".bsp") {
        nav_path = nav_path.substr(0, nav_path.size() - 4) + ".nav";
    }
    parse_csgo_nav_full(nav_path, out);

    // 3. Parse Lump 0 (Entities): skyname, sun, spawns, lights, brush entities (*1..*N)
    const uint8_t* ent_ptr = nullptr;
    size_t ent_len = 0;
    std::unordered_map<int, Vec3> brush_model_origins;
    std::unordered_set<int> brush_model_nonsolid;
    Vec3 sky_cam_pos{999999.0f, 999999.0f, 999999.0f};
    bool has_sky_cam = false;

    if (lump_slice(0, ent_ptr, ent_len)) {
        auto ents = parse_entities(reinterpret_cast<const char*>(ent_ptr), ent_len);
        for (const auto& e : ents) {
            if (e.classname == "worldspawn") {
                auto it = e.kv.find("skyname");
                if (it != e.kv.end()) out.sky_name = to_lower_ascii(it->second);
            } else if (e.classname == "sky_camera") {
                auto it = e.kv.find("origin");
                if (it != e.kv.end()) {
                    sky_cam_pos = parse_vec3_str(it->second);
                    has_sky_cam = true;
                }
            } else if (e.classname == "light_environment") {
                auto it = e.kv.find("_light");
                if (it != e.kv.end()) {
                    float r = 255, g = 240, b = 215;
                    std::sscanf(it->second.c_str(), "%f %f %f", &r, &g, &b);
                    out.sun_color = {std::clamp(r / 255.0f, 0.2f, 1.0f), std::clamp(g / 255.0f, 0.2f, 1.0f), std::clamp(b / 255.0f, 0.2f, 1.0f)};
                }
                auto pit = e.kv.find("pitch");
                if (pit != e.kv.end()) out.sun_pitch = std::strtof(pit->second.c_str(), nullptr);
                auto ait = e.kv.find("angles");
                if (ait != e.kv.end()) {
                    Vec3 ang = parse_vec3_str(ait->second);
                    out.sun_yaw = ang.y;
                    if (pit == e.kv.end() && std::fabs(ang.x) > 1.0f) out.sun_pitch = ang.x;
                }
            } else if (e.classname == "info_player_terrorist") {
                auto it = e.kv.find("origin");
                if (it != e.kv.end()) {
                    Vec3 p = parse_vec3_str(it->second);
                    out.t_spawns.push_back(source_to_godot_pos(p.x, p.y, p.z + 2.0f));
                }
            } else if (e.classname == "info_player_counterterrorist") {
                auto it = e.kv.find("origin");
                if (it != e.kv.end()) {
                    Vec3 p = parse_vec3_str(it->second);
                    out.ct_spawns.push_back(source_to_godot_pos(p.x, p.y, p.z + 2.0f));
                }
            } else if ((e.classname == "light" || e.classname == "light_spot") && out.lights.size() < 24) {
                auto oit = e.kv.find("origin");
                auto lit = e.kv.find("_light");
                if (oit != e.kv.end()) {
                    Vec3 p = parse_vec3_str(oit->second);
                    float r = 255, g = 235, b = 205, br = 200;
                    if (lit != e.kv.end()) std::sscanf(lit->second.c_str(), "%f %f %f %f", &r, &g, &b, &br);
                    if (br >= 80.0f) {
                        PointLightDef pl;
                        pl.pos = source_to_godot_pos(p);
                        pl.color = {std::clamp(r / 255.0f, 0.25f, 1.0f), std::clamp(g / 255.0f, 0.25f, 1.0f), std::clamp(b / 255.0f, 0.25f, 1.0f)};
                        pl.range = 18.0f;
                        pl.energy = 0.85f;
                        out.lights.push_back(pl);
                    }
                }
            } else {
                // Brush-based world entities: func_brush, func_detail, func_wall, func_breakable, func_door, func_illusionary
                auto mit = e.kv.find("model");
                if (mit != e.kv.end() && !mit->second.empty() && mit->second[0] == '*') {
                    auto has_kv_eq = [&](const char* k, const char* v) -> bool {
                        auto it = e.kv.find(k);
                        return it != e.kv.end() && it->second == v;
                    };
                    bool is_volume_or_hidden = (
                        e.classname.find("trigger") != std::string::npos ||
                        e.classname.find("buyzone") != std::string::npos ||
                        e.classname.find("bomb_target") != std::string::npos ||
                        e.classname.find("hostage_rescue") != std::string::npos ||
                        e.classname.find("no_defuse") != std::string::npos ||
                        e.classname.find("func_occluder") != std::string::npos ||
                        e.classname.find("func_areaportal") != std::string::npos ||
                        e.classname.find("func_clip") != std::string::npos ||
                        e.classname.find("func_viscluster") != std::string::npos ||
                        e.classname.find("func_dust") != std::string::npos ||
                        e.classname.find("func_smoke") != std::string::npos ||
                        e.classname.find("func_precipitation") != std::string::npos ||
                        e.classname.find("func_nav_") != std::string::npos ||
                        e.classname.find("func_lod") != std::string::npos ||
                        e.classname.find("func_detail_blocker") != std::string::npos ||
                        e.classname.find("fog_volume") != std::string::npos ||
                        e.classname.find("color_correction") != std::string::npos ||
                        e.classname.find("postprocess") != std::string::npos ||
                        e.classname.find("game_zone") != std::string::npos ||
                        e.classname.find("env_") == 0 ||
                        e.classname.find("info_") == 0 ||
                        has_kv_eq("startdisabled", "1") ||
                        has_kv_eq("rendermode", "10")
                    );
                    if (!is_volume_or_hidden) {
                        int midx = std::atoi(mit->second.c_str() + 1);
                        if (midx > 0) {
                            Vec3 orig{0, 0, 0};
                            auto oit = e.kv.find("origin");
                            if (oit != e.kv.end()) orig = parse_vec3_str(oit->second);
                            brush_model_origins[midx] = orig;
                            if (e.classname == "func_illusionary" ||
                                e.classname == "func_wall_toggle" ||
                                e.classname.find("func_water") != std::string::npos ||
                                has_kv_eq("solidity", "1") ||
                                has_kv_eq("solidbsp", "0")) {
                                brush_model_nonsolid.insert(midx);
                            }
                        }
                    }
                }
            }
        }
    }

    // Compute playable bounds in Source HU from nav areas + spawns (to exclude far 3D skybox box)
    Vec3 play_min{1e9f, 1e9f, 1e9f}, play_max{-1e9f, -1e9f, -1e9f};
    auto expand_play = [&](const Vec3& gpos) {
        Vec3 sp = godot_to_source_pos(gpos);
        play_min.x = std::min(play_min.x, sp.x);
        play_min.y = std::min(play_min.y, sp.y);
        play_min.z = std::min(play_min.z, sp.z);
        play_max.x = std::max(play_max.x, sp.x);
        play_max.y = std::max(play_max.y, sp.y);
        play_max.z = std::max(play_max.z, sp.z);
    };
    for (const auto& a : out.nav_areas) expand_play(a.center);
    for (const auto& p : out.t_spawns) expand_play(p);
    for (const auto& p : out.ct_spawns) expand_play(p);
    bool has_play_bounds = (play_min.x < play_max.x);

    auto in_playable_zone = [&](const Vec3& sp) -> bool {
        if (!has_play_bounds) return true;
        if (has_sky_cam && length(sp - sky_cam_pos) < 1200.0f) return false;
        return sp.x >= play_min.x - 1600.0f && sp.x <= play_max.x + 1600.0f &&
               sp.y >= play_min.y - 1600.0f && sp.y <= play_max.y + 1600.0f &&
               sp.z >= play_min.z - 1200.0f && sp.z <= play_max.z + 1800.0f;
    };

    // 4. Load core BSP geometry lumps
    const uint8_t *p_planes = nullptr, *p_texdata = nullptr, *p_verts = nullptr, *p_texinfo = nullptr;
    const uint8_t *p_faces = nullptr, *p_edges = nullptr, *p_sedges = nullptr, *p_models = nullptr;
    const uint8_t *p_tdstr = nullptr, *p_tdtbl = nullptr, *p_disp = nullptr, *p_dverts = nullptr, *p_hdrlm = nullptr;
    size_t l_planes = 0, l_texdata = 0, l_verts = 0, l_texinfo = 0;
    size_t l_faces = 0, l_edges = 0, l_sedges = 0, l_models = 0;
    size_t l_tdstr = 0, l_tdtbl = 0, l_disp = 0, l_dverts = 0, l_hdrlm = 0;

    if (!lump_slice(1, p_planes, l_planes) ||
        !lump_slice(2, p_texdata, l_texdata) ||
        !lump_slice(3, p_verts, l_verts) ||
        !lump_slice(6, p_texinfo, l_texinfo) ||
        !lump_slice(12, p_edges, l_edges) ||
        !lump_slice(13, p_sedges, l_sedges) ||
        !lump_slice(14, p_models, l_models) ||
        !lump_slice(43, p_tdstr, l_tdstr) ||
        !lump_slice(44, p_tdtbl, l_tdtbl)) {
        return false;
    }
    // Prefer HDR Faces (Lump 58) + HDR Lighting (Lump 53); fallback to LDR (Lump 7 / Lump 8)
    if (!lump_slice(58, p_faces, l_faces)) lump_slice(7, p_faces, l_faces);
    if (!lump_slice(53, p_hdrlm, l_hdrlm)) lump_slice(8, p_hdrlm, l_hdrlm);
    lump_slice(26, p_disp, l_disp);
    lump_slice(33, p_dverts, l_dverts);

    size_t n_planes = l_planes / 20;
    size_t n_texdata = l_texdata / 32;
    size_t n_verts = l_verts / 12;
    size_t n_texinfo = l_texinfo / 72;
    size_t n_faces = l_faces / 56;
    size_t n_edges = l_edges / 4;
    size_t n_sedges = l_sedges / 4;
    size_t n_models = l_models / 48;
    size_t n_tdtbl = l_tdtbl / 4;
    size_t n_disp = l_disp / 176;
    size_t n_dverts = l_dverts / 20;

    auto get_texdata_name = [&](int32_t td_idx) -> std::string {
        if (td_idx < 0 || static_cast<size_t>(td_idx) >= n_texdata) return "";
        int32_t str_id = read_le<int32_t>(p_texdata, td_idx * 32 + 12);
        if (str_id < 0 || static_cast<size_t>(str_id) >= n_tdtbl) return "";
        int32_t str_off = read_le<int32_t>(p_tdtbl, str_id * 4);
        if (str_off < 0 || static_cast<size_t>(str_off) >= l_tdstr) return "";
        return to_lower_ascii(std::string(reinterpret_cast<const char*>(p_tdstr + str_off)));
    };

    // Material & MeshBucket caches
    std::unordered_map<std::string, MaterialDef> mat_cache;
    auto get_material = [&](const std::string& mname) -> const MaterialDef& {
        auto it = mat_cache.find(mname);
        if (it != mat_cache.end()) return it->second;
        MaterialDef d = vfs.parse_vmt(mname, surf_table);
        auto res = mat_cache.emplace(mname, std::move(d));
        return res.first->second;
    };

    std::unordered_map<std::string, size_t> bucket_map;
    auto get_bucket = [&](const MaterialDef& mdef, bool is_solid, bool is_prop, bool use_lm) -> MeshBucket& {
        std::string bkey = mdef.name + (is_solid ? "|S" : "|N") + (is_prop ? "|P" : "|W") + (use_lm ? "|L" : "|U");
        auto it = bucket_map.find(bkey);
        if (it != bucket_map.end()) return out.buckets[it->second];
        MeshBucket b;
        b.mat_name = mdef.name;
        b.base_tex = mdef.base_tex;
        b.bump_tex = mdef.bump_tex;
        b.surface_prop = mdef.surface_prop;
        b.pen_mod = mdef.pen_mod;
        b.dmg_mod = mdef.dmg_mod;
        b.is_solid = is_solid;
        b.is_prop = is_prop;
        b.alpha_test = mdef.alpha_test;
        b.translucent = mdef.translucent;
        b.nocull = mdef.nocull;
        b.use_lightmap = use_lm && mdef.use_lightmap && !is_prop;
        bucket_map[bkey] = out.buckets.size();
        out.buckets.push_back(std::move(b));
        return out.buckets.back();
    };

    LightmapAtlas atlas;
    atlas.init(2048, 2048);

    // Helper: process one BSP face (worldspawn or brush model *N, regular face OR displacement!)
    auto process_bsp_face = [&](size_t f_idx, const Vec3& model_origin, bool is_solid) {
        if (f_idx >= n_faces) return;
        DFace f{};
        std::memcpy(&f, p_faces + f_idx * 56, 56);
        if (f.numedges < 3 || f.texinfo < 0 || static_cast<size_t>(f.texinfo) >= n_texinfo) return;
        if (f.planenum >= n_planes) return;

        TexInfo ti{};
        std::memcpy(&ti, p_texinfo + f.texinfo * 72, 72);
        // Skip SURF_NODRAW (0x80), SURF_SKY (0x04), SURF_SKY2D (0x02), SURF_HINT (0x100), SURF_SKIP (0x200), SURF_TRIGGER (0x400)
        if (ti.flags & (0x02 | 0x04 | 0x80 | 0x100 | 0x200 | 0x400)) return;
        if (ti.texdata < 0 || static_cast<size_t>(ti.texdata) >= n_texdata) return;

        std::string mname = get_texdata_name(ti.texdata);
        if (is_tool_material(mname)) return;

        int32_t tex_w = std::max(1, read_le<int32_t>(p_texdata, ti.texdata * 32 + 16));
        int32_t tex_h = std::max(1, read_le<int32_t>(p_texdata, ti.texdata * 32 + 20));

        // Gather face polygon vertices in Source coords FIRST so we can verify true outward normal
        std::vector<Vec3> poly_src;
        poly_src.reserve(f.numedges);
        Vec3 center_src{0, 0, 0};
        for (int e = 0; e < f.numedges; ++e) {
            int32_t se_idx = f.firstedge + e;
            if (se_idx < 0 || static_cast<size_t>(se_idx) >= n_sedges) return;
            int32_t se = read_le<int32_t>(p_sedges, se_idx * 4);
            uint32_t e_abs = static_cast<uint32_t>(se >= 0 ? se : -se);
            if (e_abs >= n_edges) return;
            uint16_t vidx = read_le<uint16_t>(p_edges, e_abs * 4 + (se >= 0 ? 0 : 2));
            if (vidx >= n_verts) return;
            Vec3 p{
                read_le<float>(p_verts, vidx * 12 + 0) + model_origin.x,
                read_le<float>(p_verts, vidx * 12 + 4) + model_origin.y,
                read_le<float>(p_verts, vidx * 12 + 8) + model_origin.z
            };
            poly_src.push_back(p);
            center_src = center_src + p;
        }
        if (poly_src.size() < 3) return;
        center_src = center_src * (1.0f / static_cast<float>(poly_src.size()));
        if (!in_playable_zone(center_src)) return;

        // Compute true outward normal from Source BSP surfedge winding (Source polygons are ALWAYS CW
        // when viewed from the front, so cross(p_next - p0, p_cur - p0) points strictly OUTWARD).
        // Do NOT trust f.side alone — vbsp leaves f.side == 0 on axial displacement/HDR faces!
        DPlane pl{};
        std::memcpy(&pl, p_planes + f.planenum * 20, 20);
        Vec3 src_normal{pl.normal[0], pl.normal[1], pl.normal[2]};
        Vec3 poly_outward{0, 0, 0};
        for (size_t k = 1; k + 1 < poly_src.size(); ++k) {
            poly_outward = poly_outward + cross(poly_src[k + 1] - poly_src[0], poly_src[k] - poly_src[0]);
        }
        if (length(poly_outward) > 1e-5f) {
            if (dot(src_normal, poly_outward) < 0.0f) src_normal = -src_normal;
        } else if (f.side != 0) {
            src_normal = -src_normal;
        }
        Vec3 g_normal = source_to_godot_dir(src_normal);

        // Pack HDR lightmap for this face if valid
        int lm_x = 0, lm_y = 0;
        int lm_w = f.lightmapSize[0] + 1;
        int lm_h = f.lightmapSize[1] + 1;
        bool has_lm = false;
        if (p_hdrlm && f.lightofs >= 0 && lm_w > 0 && lm_h > 0 && lm_w <= 256 && lm_h <= 256) {
            size_t lm_bytes = static_cast<size_t>(lm_w) * lm_h * 4;
            if (static_cast<size_t>(f.lightofs) + lm_bytes <= l_hdrlm) {
                has_lm = atlas.pack_hdr(p_hdrlm + f.lightofs, lm_w, lm_h, lm_x, lm_y);
            }
        }

        const MaterialDef& mdef = get_material(mname);
        bool face_solid = is_solid && !mdef.translucent && !is_nonsolid_detail_material(mname, mdef.alpha_test);
        MeshBucket& b = get_bucket(mdef, face_solid, false, true);

        auto calc_uv1 = [&](const Vec3& p_world) -> Vec2 {
            Vec3 p = p_world - model_origin;
            float u = (p.x * ti.textureVecs[0][0] + p.y * ti.textureVecs[0][1] + p.z * ti.textureVecs[0][2] + ti.textureVecs[0][3]) / static_cast<float>(tex_w);
            float v = (p.x * ti.textureVecs[1][0] + p.y * ti.textureVecs[1][1] + p.z * ti.textureVecs[1][2] + ti.textureVecs[1][3]) / static_cast<float>(tex_h);
            return {u, v};
        };

        auto calc_uv2_face = [&](const Vec3& p_world) -> Vec2 {
            if (!has_lm) return {1.5f / atlas.width, 1.5f / atlas.height};
            Vec3 p = p_world - model_origin;
            float lu = (p.x * ti.lightmapVecs[0][0] + p.y * ti.lightmapVecs[0][1] + p.z * ti.lightmapVecs[0][2] + ti.lightmapVecs[0][3]) - static_cast<float>(f.lightmapMins[0]);
            float lv = (p.x * ti.lightmapVecs[1][0] + p.y * ti.lightmapVecs[1][1] + p.z * ti.lightmapVecs[1][2] + ti.lightmapVecs[1][3]) - static_cast<float>(f.lightmapMins[1]);
            lu = std::clamp(lu + 0.5f, 0.5f, static_cast<float>(lm_w) - 0.5f);
            lv = std::clamp(lv + 0.5f, 0.5f, static_cast<float>(lm_h) - 0.5f);
            return {(static_cast<float>(lm_x) + lu) / atlas.width, (static_cast<float>(lm_y) + lv) / atlas.height};
        };

        // Case A: Displacement Surface (Lump 26 + Lump 33) — grounds, hills, rubble, Dust2/Inferno roads!
        if (f.dispinfo >= 0 && static_cast<size_t>(f.dispinfo) < n_disp && poly_src.size() == 4) {
            DDispInfo di{};
            std::memcpy(&di, p_disp + f.dispinfo * 176, sizeof(DDispInfo));
            if (di.power >= 2 && di.power <= 4) {
                int side = (1 << di.power) + 1;
                int total_v = side * side;
                if (di.dispVertStart >= 0 && static_cast<size_t>(di.dispVertStart + total_v) <= n_dverts) {
                    // Find which of the 4 face corners matches startPosition
                    Vec3 start_p{di.startPosition[0] + model_origin.x, di.startPosition[1] + model_origin.y, di.startPosition[2] + model_origin.z};
                    int best_c = 0;
                    float best_d = 1e30f;
                    for (int c = 0; c < 4; ++c) {
                        float d = length(poly_src[c] - start_p);
                        if (d < best_d) { best_d = d; best_c = c; }
                    }
                    Vec3 c0 = poly_src[(best_c + 0) % 4];
                    Vec3 c1 = poly_src[(best_c + 1) % 4];
                    Vec3 c2 = poly_src[(best_c + 2) % 4];
                    Vec3 c3 = poly_src[(best_c + 3) % 4];

                    int32_t vbase = static_cast<int32_t>(b.positions.size());
                    std::vector<Vec3> grid_g(total_v);
                    for (int row = 0; row < side; ++row) {
                        float vfrac = static_cast<float>(row) / static_cast<float>(side - 1);
                        Vec3 left = c0 + (c1 - c0) * vfrac;
                        Vec3 right = c3 + (c2 - c3) * vfrac;
                        for (int col = 0; col < side; ++col) {
                            float ufrac = static_cast<float>(col) / static_cast<float>(side - 1);
                            Vec3 base_p = left + (right - left) * ufrac;
                            int idx = row * side + col;
                            DDispVert dv{};
                            std::memcpy(&dv, p_dverts + (di.dispVertStart + idx) * 20, 20);
                            Vec3 disp_p = base_p + Vec3{dv.vec[0], dv.vec[1], dv.vec[2]} * dv.dist;

                            Vec3 gp = source_to_godot_pos(disp_p);
                            grid_g[idx] = gp;
                            b.positions.push_back(gp);
                            b.normals.push_back(g_normal);
                            b.uv1.push_back(calc_uv1(base_p));
                            if (has_lm) {
                                float lu = 0.5f + ufrac * static_cast<float>(lm_w - 1);
                                float lv = 0.5f + vfrac * static_cast<float>(lm_h - 1);
                                b.uv2.push_back({(static_cast<float>(lm_x) + lu) / atlas.width, (static_cast<float>(lm_y) + lv) / atlas.height});
                            } else {
                                b.uv2.push_back({1.5f / atlas.width, 1.5f / atlas.height});
                            }
                        }
                    }

                    // Compute smooth vertex normals on displacement grid
                    for (int row = 0; row < side; ++row) {
                        for (int col = 0; col < side; ++col) {
                            int idx = row * side + col;
                            int r0 = std::max(0, row - 1), r1 = std::min(side - 1, row + 1);
                            int c0i = std::max(0, col - 1), c1i = std::min(side - 1, col + 1);
                            Vec3 du = grid_g[row * side + c1i] - grid_g[row * side + c0i];
                            Vec3 dv = grid_g[r1 * side + col] - grid_g[r0 * side + col];
                            Vec3 n = cross(dv, du);
                            if (dot(n, g_normal) < 0.0f) n = -n;
                            b.normals[vbase + idx] = normalize(n);
                        }
                    }

                    // Emit triangles with guaranteed Godot CW winding against parent face normal!
                    for (int row = 0; row < side - 1; ++row) {
                        for (int col = 0; col < side - 1; ++col) {
                            int32_t i00 = vbase + row * side + col;
                            int32_t i10 = vbase + row * side + (col + 1);
                            int32_t i01 = vbase + (row + 1) * side + col;
                            int32_t i11 = vbase + (row + 1) * side + (col + 1);
                            auto emit_tri = [&](int32_t a, int32_t c, int32_t d) {
                                if (should_flip_winding_for_godot(b.positions[a], b.positions[c], b.positions[d], g_normal)) {
                                    b.indices.push_back(a); b.indices.push_back(d); b.indices.push_back(c);
                                } else {
                                    b.indices.push_back(a); b.indices.push_back(c); b.indices.push_back(d);
                                }
                            };
                            if (((row * (side - 1) + col) & 1) == 0) {
                                emit_tri(i00, i01, i10);
                                emit_tri(i10, i01, i11);
                            } else {
                                emit_tri(i00, i01, i11);
                                emit_tri(i00, i11, i10);
                            }
                        }
                    }
                    return;
                }
            }
        }

        // Case B: Regular BSP Brush Polygon -> Fan Triangulation with GUARANTEED Godot CW winding!
        int32_t vbase = static_cast<int32_t>(b.positions.size());
        for (const auto& sp : poly_src) {
            b.positions.push_back(source_to_godot_pos(sp));
            b.normals.push_back(g_normal);
            b.uv1.push_back(calc_uv1(sp));
            b.uv2.push_back(calc_uv2_face(sp));
        }

        // Check winding on first non-degenerate triangle against exact BSP plane normal
        bool flip = false;
        for (size_t k = 1; k + 1 < poly_src.size(); ++k) {
            Vec3 c = cross(b.positions[vbase + k] - b.positions[vbase], b.positions[vbase + k + 1] - b.positions[vbase]);
            if (length(c) > 1e-6f) {
                flip = (dot(c, g_normal) > 0.0f);
                break;
            }
        }
        for (size_t k = 1; k + 1 < poly_src.size(); ++k) {
            int32_t i0 = vbase;
            int32_t i1 = vbase + static_cast<int32_t>(k);
            int32_t i2 = vbase + static_cast<int32_t>(k + 1);
            if (flip) {
                b.indices.push_back(i0); b.indices.push_back(i2); b.indices.push_back(i1);
            } else {
                b.indices.push_back(i0); b.indices.push_back(i1); b.indices.push_back(i2);
            }
        }
    };

    // Emit model[0] (worldspawn) + all active brush models (*1..*N)
    if (n_models > 0) {
        DModel m0{};
        std::memcpy(&m0, p_models, 48);
        for (int32_t fi = m0.firstface; fi < m0.firstface + m0.numfaces; ++fi) {
            process_bsp_face(static_cast<size_t>(fi), {0, 0, 0}, true);
        }
        for (const auto& kv : brush_model_origins) {
            int midx = kv.first;
            if (midx <= 0 || static_cast<size_t>(midx) >= n_models) continue;
            DModel bm{};
            std::memcpy(&bm, p_models + midx * 48, 48);
            bool solid = (brush_model_nonsolid.count(midx) == 0);
            for (int32_t fi = bm.firstface; fi < bm.firstface + bm.numfaces; ++fi) {
                process_bsp_face(static_cast<size_t>(fi), kv.second, solid);
            }
        }
    }

    // 5. Parse Lump 35 (GAME_LUMP 'sprp' Static Props v10/v11 + LZMA) — ALL playable props!
    const uint8_t* gl_ptr = nullptr;
    size_t gl_len = 0;
    if (lump_slice(35, gl_ptr, gl_len) && gl_len >= 4) {
        int32_t gl_cnt = read_le<int32_t>(gl_ptr, 0);
        struct GameLumpHdr { int32_t id; uint16_t flags; uint16_t ver; int32_t ofs; int32_t len; };
        std::vector<GameLumpHdr> gls;
        size_t pos = 4;
        for (int32_t gi = 0; gi < gl_cnt && pos + 16 <= gl_len; ++gi, pos += 16) {
            GameLumpHdr h;
            h.id = read_le<int32_t>(gl_ptr, pos + 0);
            h.flags = read_le<uint16_t>(gl_ptr, pos + 4);
            h.ver = read_le<uint16_t>(gl_ptr, pos + 6);
            h.ofs = read_le<int32_t>(gl_ptr, pos + 8);
            h.len = read_le<int32_t>(gl_ptr, pos + 12);
            gls.push_back(h);
        }
        size_t lump35_end = static_cast<size_t>(lumps[35].fileofs) + static_cast<size_t>(lumps[35].filelen);
        if (lump35_end > bsp.size()) lump35_end = bsp.size();

        for (size_t gi = 0; gi < gls.size(); ++gi) {
            const auto& h = gls[gi];
            if ((h.id != 0x73707270 && h.id != 0x70727073) || h.ofs <= 0) continue;
            if (static_cast<size_t>(h.ofs) >= bsp.size()) continue;
            uint16_t gver = h.ver;

            // For compressed GameLumps (flags & 1), h.len is UNCOMPRESSED size; actual file span runs to next GameLump offset!
            size_t next_ofs = lump35_end;
            for (size_t gj = 0; gj < gls.size(); ++gj) {
                if (gls[gj].ofs > h.ofs && static_cast<size_t>(gls[gj].ofs) < next_ofs) {
                    next_ofs = static_cast<size_t>(gls[gj].ofs);
                }
            }
            size_t file_avail = bsp.size() - static_cast<size_t>(h.ofs);
            size_t raw_l = (h.flags & 1u)
                ? std::min(file_avail, next_ofs > static_cast<size_t>(h.ofs) ? (next_ofs - static_cast<size_t>(h.ofs)) : file_avail)
                : (h.len > 0 ? std::min(file_avail, static_cast<size_t>(h.len)) : 0);
            if (raw_l == 0) continue;

            std::vector<uint8_t> sprp;
            const uint8_t* raw_p = bsp.data() + h.ofs;
            if (raw_l >= 17 && std::memcmp(raw_p, "LZMA", 4) == 0) {
                if (!DynCompression::decompress_source_lzma(raw_p, raw_l, sprp)) continue;
            } else {
                sprp.assign(raw_p, raw_p + raw_l);
            }

            size_t sp = 0;
            if (sp + 4 > sprp.size()) continue;
            int32_t dict_cnt = read_le<int32_t>(sprp.data(), sp);
            sp += 4;
            std::vector<std::string> dict;
            dict.reserve(dict_cnt);
            for (int32_t d = 0; d < dict_cnt && sp + 128 <= sprp.size(); ++d) {
                const char* s = reinterpret_cast<const char*>(sprp.data() + sp);
                size_t slen = strnlen(s, 128);
                dict.push_back(to_lower_ascii(std::string(s, slen)));
                sp += 128;
            }
            if (sp + 4 > sprp.size()) continue;
            int32_t leaf_cnt = read_le<int32_t>(sprp.data(), sp);
            sp += 4 + static_cast<size_t>(leaf_cnt) * 2;
            if (sp + 4 > sprp.size()) continue;
            int32_t prop_cnt = read_le<int32_t>(sprp.data(), sp);
            sp += 4;
            if (prop_cnt <= 0 || sp >= sprp.size()) continue;
            size_t stride = (sprp.size() - sp) / static_cast<size_t>(prop_cnt);
            if (stride < 56) continue;

            std::unordered_map<std::string, CachedPropModel> model_cache;

            for (int32_t pi = 0; pi < prop_cnt && sp + stride <= sprp.size(); ++pi, sp += stride) {
                Vec3 origin{
                    read_le<float>(sprp.data(), sp + 0),
                    read_le<float>(sprp.data(), sp + 4),
                    read_le<float>(sprp.data(), sp + 8)
                };
                if (!in_playable_zone(origin)) continue;

                float pitch = read_le<float>(sprp.data(), sp + 12) * kDeg2Rad;
                float yaw = read_le<float>(sprp.data(), sp + 16) * kDeg2Rad;
                float roll = read_le<float>(sprp.data(), sp + 20) * kDeg2Rad;
                uint16_t ptype = read_le<uint16_t>(sprp.data(), sp + 24);
                uint8_t solid_flag = sprp[sp + 30];
                float uscale = 1.0f;
                if (gver >= 11 && stride >= 76) {
                    uscale = read_le<float>(sprp.data(), sp + stride - 4);
                    if (!std::isfinite(uscale) || uscale <= 0.01f || uscale > 50.0f) uscale = 1.0f;
                }
                if (ptype >= dict.size()) continue;
                const std::string& mdl_path = dict[ptype];
                // Skip pure distant 3D skybox props
                if (mdl_path.find("skybox") != std::string::npos) continue;

                bool is_solid = (solid_flag != 0);
                // Keep all solid & architectural props (many CS:GO HD building facades/arches are non-solid backed by playerclip!)
                if (!is_solid) {
                    if (mdl_path.find("props_foliage") != std::string::npos ||
                        mdl_path.find("foliage") != std::string::npos ||
                        mdl_path.find("debris") != std::string::npos ||
                        mdl_path.find("trash") != std::string::npos ||
                        mdl_path.find("garbage") != std::string::npos ||
                        mdl_path.find("grass") != std::string::npos ||
                        mdl_path.find("weeds") != std::string::npos ||
                        mdl_path.find("ivy") != std::string::npos ||
                        mdl_path.find("leaves") != std::string::npos ||
                        mdl_path.find("paper") != std::string::npos ||
                        mdl_path.find("rubble") != std::string::npos) {
                        continue;
                    }
                }

                // Use crisp LOD0 for solid gameplay props and LOD1 for non-solid architectural facades
                int want_lod = is_solid ? 0 : 1;
                std::string ckey = mdl_path + "#" + std::to_string(want_lod);
                auto mit = model_cache.find(ckey);
                if (mit == model_cache.end()) {
                    CachedPropModel cm;
                    load_prop_model(vfs, mdl_path, want_lod, cm);
                    mit = model_cache.emplace(ckey, std::move(cm)).first;
                }
                const CachedPropModel& cm = mit->second;
                if (!cm.valid) continue;

                // Compute prop model triangle count (never replace static props with bounding-box OBBs —
                // giant OBB colliders turn arches/gantries/overpasses/buildings into invisible unshootable walls!).
                size_t model_tris = 0;
                for (const auto& sub : cm.submeshes) {
                    model_tris += sub.indices.size() / 3;
                }
                // Only skip extreme mega-clutter non-solid props (> 8000 tris); keep all walls, arches, roofs, facades!
                if (!is_solid && model_tris > 8000) continue;

                // Exact Valve AngleMatrix(pitch, yaw, roll)
                float cp = std::cos(pitch), sp_ = std::sin(pitch);
                float cy = std::cos(yaw),   sy = std::sin(yaw);
                float cr = std::cos(roll),  sr = std::sin(roll);
                Vec3 col0{cp * cy, cp * sy, -sp_};
                Vec3 col1{sr * sp_ * cy - cr * sy, sr * sp_ * sy + cr * cy, sr * cp};
                Vec3 col2{cr * sp_ * cy + sr * sy, cr * sp_ * sy - sr * cy, cr * cp};

                auto xform_pos = [&](const Vec3& v) -> Vec3 {
                    Vec3 sv = v * uscale;
                    Vec3 r{
                        col0.x * sv.x + col1.x * sv.y + col2.x * sv.z + origin.x,
                        col0.y * sv.x + col1.y * sv.y + col2.y * sv.z + origin.y,
                        col0.z * sv.x + col1.z * sv.y + col2.z * sv.z + origin.z
                    };
                    return source_to_godot_pos(r);
                };
                auto xform_norm = [&](const Vec3& n) -> Vec3 {
                    Vec3 r{
                        col0.x * n.x + col1.x * n.y + col2.x * n.z,
                        col0.y * n.x + col1.y * n.y + col2.y * n.z,
                        col0.z * n.x + col1.z * n.y + col2.z * n.z
                    };
                    return source_to_godot_dir(r);
                };

                for (const auto& sub : cm.submeshes) {
                    if (is_tool_material(sub.mat_name)) continue;
                    const MaterialDef& mdef = get_material(sub.mat_name);
                    bool mesh_solid = is_solid && !mdef.translucent && !is_nonsolid_detail_material(sub.mat_name, mdef.alpha_test);
                    MeshBucket& b = get_bucket(mdef, mesh_solid, true, false);
                    int32_t vbase = static_cast<int32_t>(b.positions.size());
                    b.positions.reserve(vbase + sub.positions.size());
                    b.normals.reserve(vbase + sub.normals.size());
                    b.uv1.reserve(vbase + sub.uvs.size());
                    for (size_t vi = 0; vi < sub.positions.size(); ++vi) {
                        b.positions.push_back(xform_pos(sub.positions[vi]));
                        b.normals.push_back(xform_norm(sub.normals[vi]));
                        b.uv1.push_back(sub.uvs[vi]);
                    }
                    // Emit triangles with guaranteed Godot CW winding verified against transformed VVD normals!
                    for (size_t k = 0; k + 2 < sub.indices.size(); k += 3) {
                        int32_t i0 = vbase + sub.indices[k + 0];
                        int32_t i1 = vbase + sub.indices[k + 1];
                        int32_t i2 = vbase + sub.indices[k + 2];
                        Vec3 avg_n = b.normals[i0] + b.normals[i1] + b.normals[i2];
                        if (should_flip_winding_for_godot(b.positions[i0], b.positions[i1], b.positions[i2], avg_n)) {
                            b.indices.push_back(i0); b.indices.push_back(i2); b.indices.push_back(i1);
                        } else {
                            b.indices.push_back(i0); b.indices.push_back(i1); b.indices.push_back(i2);
                        }
                    }
                }
            }
        }
    }

    // Store packed HDR lightmap atlas
    out.lightmap_w = atlas.width;
    out.lightmap_h = atlas.height;
    out.lightmap_rgb = std::move(atlas.rgb);

    // 6. Decode all unique VTF base textures & bump maps directly to GPU-ready DXT1/DXT5!
    std::unordered_set<std::string> loaded_tex;
    auto ensure_tex = [&](const std::string& tname, uint16_t dim_cap) {
        if (tname.empty() || loaded_tex.count(tname)) return;
        loaded_tex.insert(tname);
        TextureAsset ta;
        if (vfs.decode_vtf(tname, ta, dim_cap, false)) {
            out.textures.push_back(std::move(ta));
        }
    };
    for (const auto& b : out.buckets) {
        ensure_tex(b.base_tex, max_tex_dim);
        if (include_bump_maps && !b.bump_tex.empty()) {
            // Bump maps look great at 256-512px DXT1/DXT5
            ensure_tex(b.bump_tex, std::min<uint16_t>(max_tex_dim, 256));
        }
    }

    // 7. Decode 6 Skybox faces (ft, bk, lf, rt, up, dn) via VMT -> VTF resolution
    if (!out.sky_name.empty()) {
        static const char* kSkySuf[6] = {"ft", "bk", "lf", "rt", "up", "dn"};
        for (int s = 0; s < 6; ++s) {
            TextureAsset face_ta;
            std::string vmt_name = "skybox/" + out.sky_name + kSkySuf[s];
            MaterialDef smat = vfs.parse_vmt(vmt_name, surf_table);
            bool ok = false;
            if (!smat.base_tex.empty()) ok = vfs.decode_vtf(smat.base_tex, face_ta, 512, false);
            if (!ok) ok = vfs.decode_vtf("skybox/" + out.sky_name + kSkySuf[s], face_ta, 512, false);
            if (!ok) ok = vfs.decode_vtf("skybox/" + out.sky_name + "_hdr" + kSkySuf[s], face_ta, 512, false);
            if (ok) {
                face_ta.name = std::string("sky_") + kSkySuf[s];
                out.sky_faces.push_back(std::move(face_ta));
            }
        }
    }

    // 8. Generate arenas, DM spawns & showcase pos from full .nav
    generate_arenas_and_dm_spawns(out);
    return !out.buckets.empty();
}

// ============================================================
// Fast C++ Navigation Queries & A* over Full CS:GO .NAV
// ============================================================
int32_t SourceBspLoader::nav_find_nearest_area(const LoadedMap& map, const Vec3& pos) {
    if (map.nav_areas.empty()) return -1;
    int32_t best = 0;
    float best_score = 1e30f;
    for (size_t i = 0; i < map.nav_areas.size(); ++i) {
        const auto& a = map.nav_areas[i];
        float dx = a.center.x - pos.x;
        float dz = a.center.z - pos.z;
        float dy = a.center.y - pos.y;
        // Strongly weight vertical separation so Nuke upper/lower levels never confuse each other!
        float score = dx * dx + dz * dz + dy * dy * 16.0f;
        if (score < best_score) {
            best_score = score;
            best = static_cast<int32_t>(i);
        }
    }
    return best;
}

std::string SourceBspLoader::nav_get_callout(const LoadedMap& map, const Vec3& pos) {
    int32_t idx = nav_find_nearest_area(map, pos);
    if (idx < 0) return map.map_id;
    return map.nav_areas[idx].place;
}

Vec3 SourceBspLoader::nav_get_random_point_by_tag(const LoadedMap& map, uint8_t tag_mask, uint32_t rng_seed) {
    if (map.nav_areas.empty()) return {0, 0, 0};
    std::vector<int32_t> cands;
    for (size_t i = 0; i < map.nav_areas.size(); ++i) {
        if ((map.nav_areas[i].tag_mask & tag_mask) != 0) cands.push_back(static_cast<int32_t>(i));
    }
    if (cands.empty()) {
        return map.nav_areas[rng_seed % map.nav_areas.size()].center;
    }
    return map.nav_areas[cands[rng_seed % cands.size()]].center;
}

std::vector<Vec3> SourceBspLoader::nav_find_path(const LoadedMap& map, const Vec3& from_pos, const Vec3& to_pos, uint32_t rng_seed) {
    std::vector<Vec3> path;
    if (map.nav_areas.empty()) return path;
    int32_t start = nav_find_nearest_area(map, from_pos);
    int32_t goal = nav_find_nearest_area(map, to_pos);
    if (start < 0 || goal < 0) return path;
    if (start == goal) {
        path.push_back(to_pos);
        return path;
    }

    const size_t n = map.nav_areas.size();
    std::vector<float> g_score(n, 1e30f);
    std::vector<int32_t> parent(n, -1);
    std::vector<uint8_t> closed(n, 0);

    using PQItem = std::pair<float, int32_t>;
    std::priority_queue<PQItem, std::vector<PQItem>, std::greater<PQItem>> pq;
    g_score[start] = 0.0f;
    pq.push({length(map.nav_areas[start].center - map.nav_areas[goal].center), start});

    auto edge_noise = [&](int32_t u, int32_t v) -> float {
        if (rng_seed == 0) return 1.0f;
        uint32_t h = rng_seed ^ (static_cast<uint32_t>(u) * 2654435761u) ^ (static_cast<uint32_t>(v) * 2246822519u);
        h ^= (h >> 13);
        return 0.85f + (static_cast<float>(h & 0xFFu) / 255.0f) * 0.40f;
    };

    int32_t closest_reached = start;
    float closest_d = length(map.nav_areas[start].center - map.nav_areas[goal].center);

    while (!pq.empty()) {
        int32_t u = pq.top().second;
        pq.pop();
        if (closed[u]) continue;
        closed[u] = 1;
        if (u == goal) {
            closest_reached = goal;
            break;
        }
        float dgoal = length(map.nav_areas[u].center - map.nav_areas[goal].center);
        if (dgoal < closest_d) {
            closest_d = dgoal;
            closest_reached = u;
        }
        for (int32_t v : map.nav_areas[u].neighbors) {
            if (closed[v]) continue;
            Vec3 diff = map.nav_areas[v].center - map.nav_areas[u].center;
            float step = length(diff) * edge_noise(u, v);
            // Penalize huge upward jumps slightly so bots prefer ramps/stairs
            if (diff.y > 1.35f) step += diff.y * 4.0f;
            float ng = g_score[u] + step;
            if (ng < g_score[v]) {
                g_score[v] = ng;
                parent[v] = u;
                float h = length(map.nav_areas[v].center - map.nav_areas[goal].center);
                pq.push({ng + h, v});
            }
        }
    }

    std::vector<Vec3> rev;
    for (int32_t cur = closest_reached; cur != -1; cur = parent[cur]) {
        rev.push_back(map.nav_areas[cur].center);
        if (cur == start) break;
    }
    std::reverse(rev.begin(), rev.end());
    // Simplify dense colinear waypoints (keep points >= 1.8m apart for crisp smooth movement)
    for (size_t i = 0; i < rev.size(); ++i) {
        if (path.empty() || i + 1 == rev.size() || length(rev[i] - path.back()) >= 1.8f) {
            path.push_back(rev[i]);
        }
    }
    if (path.empty() || length(path.back() - to_pos) > 1.2f) path.push_back(to_pos);
    return path;
}

} // namespace csgo
