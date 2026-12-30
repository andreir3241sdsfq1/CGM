#include "source_vpk.hpp"

#include <cstring>
#include <fstream>
#include <sstream>
#include <cctype>
#include <sys/stat.h>

#ifndef S_ISREG
#define S_ISREG(m) (((m) & _S_IFMT) == _S_IFREG)
#endif

namespace csgo {

static bool file_exists_disk(const std::string& p) {
    struct stat st{};
    return stat(p.c_str(), &st) == 0 && S_ISREG(st.st_mode);
}

static bool read_disk_file(const std::string& p, std::vector<uint8_t>& out) {
    std::ifstream ifs(p, std::ios::binary | std::ios::ate);
    if (!ifs) return false;
    auto sz = ifs.tellg();
    if (sz < 0) return false;
    out.resize(static_cast<size_t>(sz));
    ifs.seekg(0, std::ios::beg);
    if (sz > 0) ifs.read(reinterpret_cast<char*>(out.data()), sz);
    return true;
}

static std::string strip_quotes(const std::string& s) {
    size_t a = 0, b = s.size();
    while (a < b && (s[a] == ' ' || s[a] == '\t' || s[a] == '\r' || s[a] == '\n' || s[a] == '"')) ++a;
    while (b > a && (s[b - 1] == ' ' || s[b - 1] == '\t' || s[b - 1] == '\r' || s[b - 1] == '\n' || s[b - 1] == '"')) --b;
    return s.substr(a, b - a);
}

// ============================================================
// SurfacePropTable (scripts/surfaceproperties_cs.txt)
// ============================================================
bool SurfacePropTable::load_from_file(const std::string& path) {
    std::vector<uint8_t> raw;
    if (!read_disk_file(path, raw)) return false;
    return load_from_text(std::string(reinterpret_cast<const char*>(raw.data()), raw.size()));
}

bool SurfacePropTable::load_from_text(const std::string& text) {
    // Seed sensible CS:GO defaults first in case any material uses an unlisted base
    auto add_def = [&](const std::string& n, char gm, float pen, float dmg) {
        SurfacePropDef d;
        d.name = n;
        d.game_material = gm;
        d.penetration_modifier = pen;
        d.damage_modifier = dmg;
        props_[n] = d;
    };
    add_def("default", 'C', 0.45f, 0.50f);
    add_def("concrete", 'C', 0.45f, 0.50f);
    add_def("brick", 'R', 0.45f, 0.50f);
    add_def("rock", 'C', 0.40f, 0.45f);
    add_def("plaster", 'P', 0.80f, 0.85f);
    add_def("wood", 'W', 0.90f, 0.90f);
    add_def("wood_solid", 'W', 0.85f, 0.85f);
    add_def("wood_plank", 'W', 0.90f, 0.90f);
    add_def("wood_panel", 'W', 0.95f, 0.95f);
    add_def("wood_crate", 'W', 0.90f, 0.90f);
    add_def("wood_box", 'W', 0.90f, 0.90f);
    add_def("cardboard", 'U', 0.98f, 0.98f);
    add_def("glass", 'Y', 0.99f, 0.99f);
    add_def("metal", 'M', 0.25f, 0.35f);
    add_def("solidmetal", 'M', 0.22f, 0.30f);
    add_def("metal_box", 'M', 0.40f, 0.55f);
    add_def("metalvent", 'V', 0.70f, 0.75f);
    add_def("metalgrate", 'G', 0.95f, 0.95f);
    add_def("chainlink", 'G', 0.98f, 0.98f);
    add_def("plastic", 'L', 0.85f, 0.85f);
    add_def("tile", 'T', 0.65f, 0.70f);
    add_def("sand", 'N', 0.55f, 0.60f);
    add_def("dirt", 'D', 0.55f, 0.60f);
    add_def("grass", 'J', 0.65f, 0.70f);
    add_def("foliage", 'O', 0.98f, 0.98f);
    add_def("carpet", 'C', 0.80f, 0.85f);

    std::istringstream iss(text);
    std::string line;
    std::string cur_name;
    SurfacePropDef cur_def;
    int brace_depth = 0;

    while (std::getline(iss, line)) {
        auto cpos = line.find("//");
        if (cpos != std::string::npos) line = line.substr(0, cpos);
        std::string trimmed = strip_quotes(line);
        if (trimmed.empty()) continue;

        if (trimmed == "{") {
            ++brace_depth;
            continue;
        }
        if (trimmed == "}") {
            if (brace_depth == 1 && !cur_name.empty()) {
                props_[cur_name] = cur_def;
                cur_name.clear();
            }
            if (brace_depth > 0) --brace_depth;
            continue;
        }

        if (brace_depth == 0) {
            cur_name = to_lower_ascii(strip_quotes(line));
            cur_def = props_.count("default") ? props_["default"] : SurfacePropDef{};
            cur_def.name = cur_name;
        } else if (brace_depth == 1 && !cur_name.empty()) {
            // Parse "key" "value"
            std::vector<std::string> toks;
            size_t i = 0;
            while (i < line.size()) {
                while (i < line.size() && std::isspace(static_cast<unsigned char>(line[i]))) ++i;
                if (i >= line.size()) break;
                if (line[i] == '"') {
                    ++i;
                    size_t start = i;
                    while (i < line.size() && line[i] != '"') ++i;
                    toks.push_back(line.substr(start, i - start));
                    if (i < line.size()) ++i;
                } else {
                    size_t start = i;
                    while (i < line.size() && !std::isspace(static_cast<unsigned char>(line[i]))) ++i;
                    toks.push_back(line.substr(start, i - start));
                }
            }
            if (toks.size() >= 2) {
                std::string k = to_lower_ascii(toks[0]);
                std::string v = toks[1];
                if (k == "base") {
                    std::string bk = to_lower_ascii(v);
                    auto it = props_.find(bk);
                    if (it != props_.end()) {
                        cur_def = it->second;
                        cur_def.name = cur_name;
                    }
                } else if (k == "penetrationmodifier") {
                    cur_def.penetration_modifier = std::clamp(std::strtof(v.c_str(), nullptr), 0.05f, 1.0f);
                } else if (k == "damagemodifier") {
                    cur_def.damage_modifier = std::clamp(std::strtof(v.c_str(), nullptr), 0.05f, 1.0f);
                } else if (k == "gamematerial" && !v.empty()) {
                    cur_def.game_material = v[0];
                }
            }
        }
    }
    return !props_.empty();
}

SurfacePropDef SurfacePropTable::get(const std::string& prop_name) const {
    auto safe_get = [&](const char* key) -> SurfacePropDef {
        auto it = props_.find(key);
        if (it != props_.end()) return it->second;
        auto dit = props_.find("default");
        return dit != props_.end() ? dit->second : SurfacePropDef{};
    };
    std::string k = to_lower_ascii(prop_name);
    auto it = props_.find(k);
    if (it != props_.end()) return it->second;
    // Substring heuristic fallback for custom surfaceprops
    if (k.find("wood") != std::string::npos || k.find("plank") != std::string::npos || k.find("crate") != std::string::npos)
        return safe_get("wood");
    if (k.find("glass") != std::string::npos) return safe_get("glass");
    if (k.find("grate") != std::string::npos || k.find("fence") != std::string::npos) return safe_get("metalgrate");
    if (k.find("vent") != std::string::npos) return safe_get("metalvent");
    if (k.find("metal") != std::string::npos || k.find("steel") != std::string::npos) return safe_get("metal");
    if (k.find("plaster") != std::string::npos || k.find("sheetrock") != std::string::npos) return safe_get("plaster");
    if (k.find("cardboard") != std::string::npos || k.find("paper") != std::string::npos) return safe_get("cardboard");
    if (k.find("plastic") != std::string::npos) return safe_get("plastic");
    if (k.find("sand") != std::string::npos || k.find("dirt") != std::string::npos) return safe_get("sand");
    return safe_get("default");
}

// ============================================================
// VirtualFileSystem (BSP Pakfile ZIP + Loose Dirs + VPK v2)
// ============================================================
VirtualFileSystem::~VirtualFileSystem() {
    for (auto& kv : vpk_handles_) {
        if (kv.second) std::fclose(kv.second);
    }
    vpk_handles_.clear();
}

void VirtualFileSystem::add_loose_dir(const std::string& dir_path) {
    if (!dir_path.empty()) {
        std::string p = dir_path;
        while (!p.empty() && p.back() == '/') p.pop_back();
        loose_dirs_.push_back(p);
    }
}

bool VirtualFileSystem::mount_zip_memory(const uint8_t* zip_data, size_t zip_len) {
    pak_zip_blob_.clear();
    pak_entries_.clear();
    if (!zip_data || zip_len < 22) return false;
    pak_zip_blob_.assign(zip_data, zip_data + zip_len);

    // Locate End Of Central Directory (EOCD 0x06054b50)
    size_t search_start = zip_len > 65558 ? zip_len - 65558 : 0;
    size_t eocd = std::string::npos;
    for (size_t i = zip_len - 22; ; --i) {
        if (pak_zip_blob_[i] == 0x50 && pak_zip_blob_[i + 1] == 0x4b &&
            pak_zip_blob_[i + 2] == 0x05 && pak_zip_blob_[i + 3] == 0x06) {
            eocd = i;
            break;
        }
        if (i == search_start) break;
    }
    if (eocd == std::string::npos) return false;

    uint16_t num_entries = 0;
    uint32_t cd_size = 0, cd_off = 0;
    std::memcpy(&num_entries, pak_zip_blob_.data() + eocd + 10, 2);
    std::memcpy(&cd_size, pak_zip_blob_.data() + eocd + 12, 4);
    std::memcpy(&cd_off, pak_zip_blob_.data() + eocd + 16, 4);

    size_t pos = cd_off;
    for (uint16_t e = 0; e < num_entries && pos + 46 <= zip_len; ++e) {
        uint32_t sig = 0;
        std::memcpy(&sig, pak_zip_blob_.data() + pos, 4);
        if (sig != 0x02014b50) break;
        uint16_t method = 0, name_len = 0, extra_len = 0, comm_len = 0;
        uint32_t comp_sz = 0, uncomp_sz = 0, local_off = 0;
        std::memcpy(&method, pak_zip_blob_.data() + pos + 10, 2);
        std::memcpy(&comp_sz, pak_zip_blob_.data() + pos + 20, 4);
        std::memcpy(&uncomp_sz, pak_zip_blob_.data() + pos + 24, 4);
        std::memcpy(&name_len, pak_zip_blob_.data() + pos + 28, 2);
        std::memcpy(&extra_len, pak_zip_blob_.data() + pos + 30, 2);
        std::memcpy(&comm_len, pak_zip_blob_.data() + pos + 32, 2);
        std::memcpy(&local_off, pak_zip_blob_.data() + pos + 42, 4);
        if (pos + 46 + name_len > zip_len) break;
        std::string name(reinterpret_cast<const char*>(pak_zip_blob_.data() + pos + 46), name_len);
        std::string key = to_lower_ascii(name);
        pak_entries_[key] = ZipEntry{method, comp_sz, uncomp_sz, local_off};
        pos += 46 + name_len + extra_len + comm_len;
    }
    return !pak_entries_.empty();
}

bool VirtualFileSystem::mount_vpk(const std::string& path) {
    std::string dir_vpk = path;
    if (!file_exists_disk(dir_vpk)) {
        std::string cand = path + "/pak01_dir.vpk";
        if (file_exists_disk(cand)) dir_vpk = cand;
        else return false;
    }
    FILE* f = std::fopen(dir_vpk.c_str(), "rb");
    if (!f) return false;

    uint32_t sig = 0, ver = 0, tree_sz = 0;
    if (std::fread(&sig, 4, 1, f) != 1 || std::fread(&ver, 4, 1, f) != 1 || std::fread(&tree_sz, 4, 1, f) != 1) {
        std::fclose(f);
        return false;
    }
    if (sig != 0x55AA1234 || (ver != 1 && ver != 2)) {
        std::fclose(f);
        return false;
    }
    if (ver == 2) std::fseek(f, 16, SEEK_CUR);
    uint64_t hdr_end = static_cast<uint64_t>(std::ftell(f));
    vpk_data_base_ = hdr_end + tree_sz;
    vpk_dir_file_ = dir_vpk;
    auto slash = dir_vpk.find_last_of('/');
    vpk_base_dir_ = (slash != std::string::npos) ? dir_vpk.substr(0, slash) : ".";

    std::vector<uint8_t> tree(tree_sz);
    if (std::fread(tree.data(), 1, tree_sz, f) != tree_sz) {
        std::fclose(f);
        return false;
    }
    std::fclose(f);

    size_t pos = 0;
    auto read_cstr = [&]() -> std::string {
        size_t start = pos;
        while (pos < tree.size() && tree[pos] != 0) ++pos;
        std::string s(reinterpret_cast<const char*>(tree.data() + start), pos - start);
        if (pos < tree.size()) ++pos;
        return s;
    };

    while (pos < tree.size()) {
        std::string ext = read_cstr();
        if (ext.empty()) break;
        while (pos < tree.size()) {
            std::string dir = read_cstr();
            if (dir.empty()) break;
            while (pos < tree.size()) {
                std::string name = read_cstr();
                if (name.empty()) break;
                if (pos + 18 > tree.size()) break;
                uint16_t preload_len = 0, arch_idx = 0;
                uint32_t entry_off = 0, entry_len = 0;
                std::memcpy(&preload_len, tree.data() + pos + 4, 2);
                std::memcpy(&arch_idx, tree.data() + pos + 6, 2);
                std::memcpy(&entry_off, tree.data() + pos + 8, 4);
                std::memcpy(&entry_len, tree.data() + pos + 12, 4);
                pos += 18;
                VpkEntry ve;
                ve.archive_idx = arch_idx;
                ve.offset = entry_off;
                ve.length = entry_len;
                if (preload_len > 0 && pos + preload_len <= tree.size()) {
                    ve.preload.assign(tree.data() + pos, tree.data() + pos + preload_len);
                    pos += preload_len;
                }
                std::string rel = (dir == " ") ? (name + "." + ext) : (dir + "/" + name + "." + ext);
                vpk_entries_[to_lower_ascii(rel)] = std::move(ve);
            }
        }
    }
    return !vpk_entries_.empty();
}

bool VirtualFileSystem::exists(const std::string& rel_path) const {
    std::string k = to_lower_ascii(rel_path);
    if (pak_entries_.count(k)) return true;
    for (const auto& d : loose_dirs_) {
        if (file_exists_disk(d + "/" + k)) return true;
    }
    return vpk_entries_.count(k) > 0;
}

bool VirtualFileSystem::read_file(const std::string& rel_path, std::vector<uint8_t>& out) const {
    std::string k = to_lower_ascii(rel_path);

    // 1. BSP Embedded Pakfile (highest priority, exact Source behavior)
    auto pit = pak_entries_.find(k);
    if (pit != pak_entries_.end()) {
        const ZipEntry& ze = pit->second;
        if (ze.local_header_off + 30 <= pak_zip_blob_.size()) {
            uint16_t nl = 0, el = 0;
            std::memcpy(&nl, pak_zip_blob_.data() + ze.local_header_off + 26, 2);
            std::memcpy(&el, pak_zip_blob_.data() + ze.local_header_off + 28, 2);
            size_t data_off = ze.local_header_off + 30 + nl + el;
            if (data_off + ze.comp_size <= pak_zip_blob_.size()) {
                const uint8_t* ptr = pak_zip_blob_.data() + data_off;
                if (ze.comp_method == 0) {
                    out.assign(ptr, ptr + ze.comp_size);
                    return true;
                } else if (ze.comp_method == 8) {
                    return DynCompression::inflate_bytes(ptr, ze.comp_size, out, ze.uncomp_size, -15);
                }
            }
        }
    }

    // 2. Loose folders (extracted VPK / csgo root)
    for (const auto& d : loose_dirs_) {
        if (read_disk_file(d + "/" + k, out)) return true;
    }

    // 3. Mounted VPK v2 archive
    auto vit = vpk_entries_.find(k);
    if (vit != vpk_entries_.end()) {
        const VpkEntry& ve = vit->second;
        out = ve.preload;
        if (ve.length == 0) return true;
        int idx = ve.archive_idx;
        FILE* fh = nullptr;
        auto hit = vpk_handles_.find(idx);
        if (hit != vpk_handles_.end()) {
            fh = hit->second;
        } else {
            std::string ap;
            if (idx == 0x7FFF) {
                ap = vpk_dir_file_;
            } else {
                char buf[64];
                std::snprintf(buf, sizeof(buf), "/pak01_%03d.vpk", idx);
                ap = vpk_base_dir_ + buf;
            }
            fh = std::fopen(ap.c_str(), "rb");
            vpk_handles_[idx] = fh;
        }
        if (!fh) return false;
        uint64_t real_off = (idx == 0x7FFF) ? (vpk_data_base_ + ve.offset) : static_cast<uint64_t>(ve.offset);
        std::fseek(fh, static_cast<long>(real_off), SEEK_SET);
        size_t old_sz = out.size();
        out.resize(old_sz + ve.length);
        size_t got = std::fread(out.data() + old_sz, 1, ve.length, fh);
        out.resize(old_sz + got);
        return got > 0;
    }
    return false;
}

static std::string clean_mat_path(std::string s) {
    s = to_lower_ascii(strip_quotes(s));
    if (s.rfind("materials/", 0) == 0) s = s.substr(10);
    if (s.size() > 4 && s.substr(s.size() - 4) == ".vmt") s = s.substr(0, s.size() - 4);
    if (s.size() > 4 && s.substr(s.size() - 4) == ".vtf") s = s.substr(0, s.size() - 4);
    return s;
}

MaterialDef VirtualFileSystem::parse_vmt(const std::string& mat_name, const SurfacePropTable& surf_table, int depth) const {
    MaterialDef def;
    def.name = clean_mat_path(mat_name);
    if (depth > 4) return def;

    std::vector<uint8_t> raw;
    std::string rel = "materials/" + def.name + ".vmt";
    if (!read_file(rel, raw)) {
        // Cubemap-patched BSP material fallback: maps/<map>/<real_path>_x_y_z
        if (def.name.rfind("maps/", 0) == 0) {
            auto s1 = def.name.find('/', 5);
            if (s1 != std::string::npos) {
                std::string sub = def.name.substr(s1 + 1);
                // Strip trailing _num_num_num
                for (int k = 0; k < 3; ++k) {
                    auto u = sub.rfind('_');
                    if (u != std::string::npos) {
                        bool is_num = (u + 1 < sub.size());
                        for (size_t j = u + 1; j < sub.size(); ++j) {
                            char c = sub[j];
                            if (!(std::isdigit(static_cast<unsigned char>(c)) || (j == u + 1 && c == '-'))) {
                                is_num = false;
                                break;
                            }
                        }
                        if (is_num) sub = sub.substr(0, u);
                    }
                }
                if (!sub.empty() && sub != def.name) {
                    MaterialDef fb = parse_vmt(sub, surf_table, depth + 1);
                    fb.name = def.name;
                    return fb;
                }
            }
        }
        // Fallback: maybe direct VTF exists
        if (exists("materials/" + def.name + ".vtf")) {
            def.base_tex = def.name;
        }
        return def;
    }

    std::string txt(reinterpret_cast<const char*>(raw.data()), raw.size());
    std::istringstream iss(txt);
    std::string line;
    std::string include_path;
    bool first_shader_read = false;

    while (std::getline(iss, line)) {
        auto cpos = line.find("//");
        if (cpos != std::string::npos) line = line.substr(0, cpos);
        std::vector<std::string> toks;
        size_t i = 0;
        while (i < line.size()) {
            while (i < line.size() && std::isspace(static_cast<unsigned char>(line[i]))) ++i;
            if (i >= line.size()) break;
            if (line[i] == '"') {
                ++i;
                size_t start = i;
                while (i < line.size() && line[i] != '"') ++i;
                toks.push_back(line.substr(start, i - start));
                if (i < line.size()) ++i;
            } else {
                size_t start = i;
                while (i < line.size() && !std::isspace(static_cast<unsigned char>(line[i]))) ++i;
                toks.push_back(line.substr(start, i - start));
            }
        }
        if (toks.empty()) continue;
        std::string k = to_lower_ascii(toks[0]);
        if (!first_shader_read && k != "{" && k != "}") {
            first_shader_read = true;
            if (k.find("worldvertextransition") != std::string::npos) def.is_displacement = true;
            if (k.find("unlitgeneric") != std::string::npos) def.use_lightmap = false;
        }
        if (toks.size() < 2) continue;
        std::string v = strip_quotes(toks[1]);
        if (k == "include") {
            include_path = clean_mat_path(v);
        } else if (k == "$basetexture" || k == "$basetexture1" || k == "$hdrcompressedtexture") {
            if (def.base_tex.empty() || k == "$basetexture") def.base_tex = clean_mat_path(v);
        } else if ((k == "$basetexture2" || k == "$basetexture3" || k == "$basetexture4") && def.base_tex.empty()) {
            def.base_tex = clean_mat_path(v);
        } else if (k == "$bumpmap" || k == "$normalmap" || k == "$bumpmap2") {
            if (def.bump_tex.empty() || k == "$bumpmap") def.bump_tex = clean_mat_path(v);
        } else if (k == "$surfaceprop") {
            def.surface_prop = to_lower_ascii(v);
        } else if (k == "$alphatest") {
            def.alpha_test = (v == "1" || v == "true");
        } else if (k == "$translucent") {
            def.translucent = (v == "1" || v == "true");
        } else if (k == "$nocull") {
            def.nocull = (v == "1" || v == "true");
        }
    }

    if (!include_path.empty() && include_path != def.name) {
        MaterialDef base_def = parse_vmt(include_path, surf_table, depth + 1);
        if (def.base_tex.empty()) def.base_tex = base_def.base_tex;
        if (def.bump_tex.empty()) def.bump_tex = base_def.bump_tex;
        if (def.surface_prop == "concrete" && !base_def.surface_prop.empty()) def.surface_prop = base_def.surface_prop;
        def.alpha_test = def.alpha_test || base_def.alpha_test;
        def.translucent = def.translucent || base_def.translucent;
        def.nocull = def.nocull || base_def.nocull;
    }

    // Fallback: if VMT didn't specify a resolvable $basetexture, check matching VTF directly
    if (def.base_tex.empty()) {
        if (exists("materials/" + def.name + ".vtf")) {
            def.base_tex = def.name;
        } else {
            // Strip _blend suffix or map prefix (e.g. de_mirage/ground/de_mirage_ground_tileh_blend_diffuse -> de_mirage/ground/ground_tileh_diffuse)
            std::string alt = def.name;
            auto bpos = alt.find("_blend");
            if (bpos != std::string::npos) alt.erase(bpos, 6);
            if (exists("materials/" + alt + ".vtf")) {
                def.base_tex = alt;
            } else {
                auto slash = alt.rfind('/');
                if (slash != std::string::npos) {
                    std::string dir = alt.substr(0, slash + 1);
                    std::string file = alt.substr(slash + 1);
                    static const char* kPrefixes[] = {"de_mirage_", "de_dust2_", "de_dust_", "de_inferno_", "de_nuke_"};
                    for (const char* pref : kPrefixes) {
                        size_t plen = std::strlen(pref);
                        if (file.rfind(pref, 0) == 0) {
                            std::string cand = dir + file.substr(plen);
                            if (exists("materials/" + cand + ".vtf")) {
                                def.base_tex = cand;
                                break;
                            }
                        }
                    }
                }
            }
        }
    }

    SurfacePropDef sp = surf_table.get(def.surface_prop);
    def.surface_prop = sp.name;
    def.pen_mod = sp.penetration_modifier;
    def.dmg_mod = sp.damage_modifier;
    return def;
}

// ============================================================
// Native VTF 7.0..7.5 Decoder (Direct GPU DXT1/DXT5 + Full Mip Chain!)
// ============================================================
static size_t vtf_mip_size(uint32_t w, uint32_t h, int32_t fmt) {
    uint32_t bw = std::max<uint32_t>(1, (w + 3) / 4);
    uint32_t bh = std::max<uint32_t>(1, (h + 3) / 4);
    switch (fmt) {
        case 13: case 20: return bw * bh * 8;   // DXT1 / DXT1_ONEBITALPHA
        case 14: case 15: return bw * bh * 16;  // DXT3 / DXT5
        case 0: case 1: case 12: case 16: return w * h * 4; // RGBA8 / ABGR8 / BGRA8 / BGRX8
        case 2: case 3: return w * h * 3;       // RGB8 / BGR8
        case 5: case 8: case 27: return w * h;  // I8 / A8
        case 6: case 11: case 4: case 17: case 18: case 19: return w * h * 2; // IA88 / UV88 / RGB565
        case 24: return w * h * 8;              // RGBA16161616F
        case 25: return w * h * 8;              // RGBA16161616
        default: return 0;
    }
}

bool VirtualFileSystem::decode_vtf(const std::string& tex_name, TextureAsset& out, uint16_t max_dim, bool prefer_uncompressed) const {
    std::string clean = clean_mat_path(tex_name);
    std::vector<uint8_t> raw;
    if (!read_file("materials/" + clean + ".vtf", raw)) return false;
    if (raw.size() < 64 || std::memcmp(raw.data(), "VTF\0", 4) != 0) return false;

    uint32_t ver_maj = 0, ver_min = 0, hdr_sz = 0;
    uint16_t width = 0, height = 0, frames = 1;
    uint32_t flags = 0;
    int32_t high_fmt = -1, low_fmt = -1;
    uint8_t mip_cnt = 1, low_w = 0, low_h = 0;
    uint16_t depth = 1;

    std::memcpy(&ver_maj, raw.data() + 4, 4);
    std::memcpy(&ver_min, raw.data() + 8, 4);
    std::memcpy(&hdr_sz, raw.data() + 12, 4);
    std::memcpy(&width, raw.data() + 16, 2);
    std::memcpy(&height, raw.data() + 18, 2);
    std::memcpy(&flags, raw.data() + 20, 4);
    std::memcpy(&frames, raw.data() + 24, 2);
    std::memcpy(&high_fmt, raw.data() + 52, 4);
    mip_cnt = raw[56];
    std::memcpy(&low_fmt, raw.data() + 57, 4);
    low_w = raw[61];
    low_h = raw[62];
    if (ver_min >= 2 && raw.size() >= 65) std::memcpy(&depth, raw.data() + 63, 2);
    if (depth == 0) depth = 1;
    if (frames == 0) frames = 1;
    if (mip_cnt == 0) mip_cnt = 1;
    if (width == 0 || height == 0) return false;

    uint32_t faces = (flags & 0x4000u) ? 6u : 1u; // TEXTUREFLAGS_ENVMAP
    size_t data_off = hdr_sz;

    // VTF 7.3+ resource directory gives exact offset for high-res image data (tag 0x30 0x00 0x00)
    bool found_res_off = false;
    if (ver_min >= 3 && raw.size() >= 80) {
        uint32_t num_res = 0;
        std::memcpy(&num_res, raw.data() + 68, 4);
        size_t rpos = 80;
        for (uint32_t r = 0; r < num_res && rpos + 8 <= raw.size(); ++r) {
            if (raw[rpos] == 0x30 && raw[rpos + 1] == 0x00 && raw[rpos + 2] == 0x00) {
                uint32_t roff = 0;
                std::memcpy(&roff, raw.data() + rpos + 4, 4);
                data_off = roff;
                found_res_off = true;
                break;
            }
            rpos += 8;
        }
    }
    if (!found_res_off && low_w > 0 && low_h > 0 && low_fmt >= 0) {
        data_off += vtf_mip_size(low_w, low_h, low_fmt);
    }

    // Compute offsets of all mip levels (VTF stores smallest -> largest)
    struct MipRec { uint16_t w, h; size_t off; size_t slice_sz; };
    std::vector<MipRec> mips(mip_cnt);
    size_t cur = data_off;
    for (int m = static_cast<int>(mip_cnt) - 1; m >= 0; --m) {
        uint16_t mw = std::max<uint16_t>(1, width >> m);
        uint16_t mh = std::max<uint16_t>(1, height >> m);
        size_t ssz = vtf_mip_size(mw, mh, high_fmt);
        if (ssz == 0) return false;
        mips[m] = MipRec{mw, mh, cur, ssz};
        cur += ssz * frames * faces * depth;
    }

    // Pick sharpest mip <= max_dim
    int start_mip = 0;
    while (start_mip + 1 < static_cast<int>(mip_cnt) &&
           (mips[start_mip].w > max_dim || mips[start_mip].h > max_dim)) {
        ++start_mip;
    }

    const MipRec& top = mips[start_mip];
    if (top.off + top.slice_sz > raw.size()) return false;

    out.name = clean;
    out.width = top.w;
    out.height = top.h;
    out.data.clear();

    // Direct GPU DXT1/DXT3/DXT5 with full mipmap chain (from top down to 1x1) -> zero blur, zero JPEG artifacts!
    if (!prefer_uncompressed && (high_fmt == 13 || high_fmt == 20 || high_fmt == 14 || high_fmt == 15)) {
        out.format = (high_fmt == 13 || high_fmt == 20) ? TEX_DXT1 : (high_fmt == 14 ? TEX_DXT3 : TEX_DXT5);
        // Check whether we have a complete power-of-two mip chain down to 1x1
        bool full_chain = (mips.back().w == 1 && mips.back().h == 1);
        if (full_chain && (top.w & (top.w - 1)) == 0 && (top.h & (top.h - 1)) == 0) {
            out.mip_count = static_cast<uint8_t>(mip_cnt - start_mip);
            for (int m = start_mip; m < static_cast<int>(mip_cnt); ++m) {
                if (mips[m].off + mips[m].slice_sz > raw.size()) return false;
                out.data.insert(out.data.end(), raw.data() + mips[m].off, raw.data() + mips[m].off + mips[m].slice_sz);
            }
        } else {
            out.mip_count = 1;
            out.data.assign(raw.data() + top.off, raw.data() + top.off + top.slice_sz);
        }
        return true;
    }

    // Uncompressed formats -> convert cleanly to RGBA8 or RGB8 (single base mip; Godot generates GPU mipmaps)
    const uint8_t* p = raw.data() + top.off;
    size_t npx = static_cast<size_t>(top.w) * top.h;
    out.mip_count = 1;

    if (high_fmt == 0) { // RGBA8888
        out.format = TEX_RGBA8;
        out.data.assign(p, p + npx * 4);
        return true;
    } else if (high_fmt == 12 || high_fmt == 16) { // BGRA8888 / BGRX8888
        out.format = TEX_RGBA8;
        out.data.resize(npx * 4);
        for (size_t i = 0; i < npx; ++i) {
            out.data[i * 4 + 0] = p[i * 4 + 2];
            out.data[i * 4 + 1] = p[i * 4 + 1];
            out.data[i * 4 + 2] = p[i * 4 + 0];
            out.data[i * 4 + 3] = (high_fmt == 16) ? 255 : p[i * 4 + 3];
        }
        return true;
    } else if (high_fmt == 1) { // ABGR8888
        out.format = TEX_RGBA8;
        out.data.resize(npx * 4);
        for (size_t i = 0; i < npx; ++i) {
            out.data[i * 4 + 0] = p[i * 4 + 3];
            out.data[i * 4 + 1] = p[i * 4 + 2];
            out.data[i * 4 + 2] = p[i * 4 + 1];
            out.data[i * 4 + 3] = p[i * 4 + 0];
        }
        return true;
    } else if (high_fmt == 2) { // RGB888
        out.format = TEX_RGB8;
        out.data.assign(p, p + npx * 3);
        return true;
    } else if (high_fmt == 3) { // BGR888
        out.format = TEX_RGB8;
        out.data.resize(npx * 3);
        for (size_t i = 0; i < npx; ++i) {
            out.data[i * 3 + 0] = p[i * 3 + 2];
            out.data[i * 3 + 1] = p[i * 3 + 1];
            out.data[i * 3 + 2] = p[i * 3 + 0];
        }
        return true;
    } else if (high_fmt == 5) { // I8
        out.format = TEX_RGB8;
        out.data.resize(npx * 3);
        for (size_t i = 0; i < npx; ++i) {
            out.data[i * 3 + 0] = p[i];
            out.data[i * 3 + 1] = p[i];
            out.data[i * 3 + 2] = p[i];
        }
        return true;
    } else if (high_fmt == 6) { // IA88
        out.format = TEX_RGBA8;
        out.data.resize(npx * 4);
        for (size_t i = 0; i < npx; ++i) {
            out.data[i * 4 + 0] = p[i * 2];
            out.data[i * 4 + 1] = p[i * 2];
            out.data[i * 4 + 2] = p[i * 2];
            out.data[i * 4 + 3] = p[i * 2 + 1];
        }
        return true;
    } else if (high_fmt == 11) { // UV88 normal/dudv
        out.format = TEX_RGB8;
        out.data.resize(npx * 3);
        for (size_t i = 0; i < npx; ++i) {
            int8_t u = static_cast<int8_t>(p[i * 2 + 0]);
            int8_t v = static_cast<int8_t>(p[i * 2 + 1]);
            out.data[i * 3 + 0] = static_cast<uint8_t>(std::clamp(128 + u, 0, 255));
            out.data[i * 3 + 1] = static_cast<uint8_t>(std::clamp(128 + v, 0, 255));
            out.data[i * 3 + 2] = 255;
        }
        return true;
    } else if (high_fmt == 24) { // RGBA16161616F (HDR Skybox!) -> Filmic tonemapped RGB8
        auto half_to_float = [](uint16_t h) -> float {
            uint32_t s = (h >> 15) & 1u;
            uint32_t e = (h >> 10) & 0x1Fu;
            uint32_t m = h & 0x3FFu;
            if (e == 0) return (s ? -1.0f : 1.0f) * std::ldexp(static_cast<float>(m), -24);
            if (e == 31) return 0.0f;
            return (s ? -1.0f : 1.0f) * std::ldexp(static_cast<float>(m + 1024u), static_cast<int>(e) - 25);
        };
        out.format = TEX_RGB8;
        out.data.resize(npx * 3);
        for (size_t i = 0; i < npx; ++i) {
            uint16_t hr, hg, hb;
            std::memcpy(&hr, p + i * 8 + 0, 2);
            std::memcpy(&hg, p + i * 8 + 2, 2);
            std::memcpy(&hb, p + i * 8 + 4, 2);
            float r = std::max(0.0f, half_to_float(hr));
            float g = std::max(0.0f, half_to_float(hg));
            float b = std::max(0.0f, half_to_float(hb));
            // Reinhard + sRGB gamma
            r = std::pow(r / (1.0f + r), 1.0f / 2.2f);
            g = std::pow(g / (1.0f + g), 1.0f / 2.2f);
            b = std::pow(b / (1.0f + b), 1.0f / 2.2f);
            out.data[i * 3 + 0] = static_cast<uint8_t>(std::clamp(r * 255.0f, 0.0f, 255.0f));
            out.data[i * 3 + 1] = static_cast<uint8_t>(std::clamp(g * 255.0f, 0.0f, 255.0f));
            out.data[i * 3 + 2] = static_cast<uint8_t>(std::clamp(b * 255.0f, 0.0f, 255.0f));
        }
        return true;
    } else if (high_fmt == 13 || high_fmt == 20 || high_fmt == 15) {
        // DXT when prefer_uncompressed=true (e.g. small skybox fallback) -> still pass DXT directly!
        out.format = (high_fmt == 15) ? TEX_DXT5 : TEX_DXT1;
        out.data.assign(p, p + top.slice_sz);
        return true;
    }

    return false;
}

} // namespace csgo
