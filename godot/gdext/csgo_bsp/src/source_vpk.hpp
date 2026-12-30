#pragma once

#include "bsp_types.hpp"
#include <cstdio>
#include <unordered_map>

namespace csgo {

class SurfacePropTable {
public:
    bool load_from_file(const std::string& path);
    bool load_from_text(const std::string& text);
    SurfacePropDef get(const std::string& prop_name) const;

private:
    std::unordered_map<std::string, SurfacePropDef> props_;
};

class VirtualFileSystem {
public:
    ~VirtualFileSystem();

    // Mount loose folder (e.g. extracted VPK assets or csgo/ root)
    void add_loose_dir(const std::string& dir_path);

    // Mount Source VPK v2 archive (path to pak01_dir.vpk or csgo dir containing pak01_dir.vpk)
    bool mount_vpk(const std::string& dir_vpk_path);

    // Mount BSP Lump 40 embedded ZIP Pakfile (highest priority, matches Source Engine search order)
    bool mount_zip_memory(const uint8_t* zip_data, size_t zip_len);

    bool exists(const std::string& rel_path) const;
    bool read_file(const std::string& rel_path, std::vector<uint8_t>& out) const;

    // Parse VMT with recursive "include" / "insert" resolution
    MaterialDef parse_vmt(const std::string& mat_name, const SurfacePropTable& surf_table, int depth = 0) const;

    // Decode VTF (v7.0..v7.5) into GPU-ready TextureAsset (keeps DXT1/DXT5 native when possible!)
    bool decode_vtf(const std::string& tex_name, TextureAsset& out, uint16_t max_dim = 1024, bool prefer_uncompressed = false) const;

private:
    struct ZipEntry {
        uint32_t comp_method = 0;
        uint32_t comp_size = 0;
        uint32_t uncomp_size = 0;
        uint32_t local_header_off = 0;
    };
    struct VpkEntry {
        uint16_t archive_idx = 0;
        uint32_t offset = 0;
        uint32_t length = 0;
        std::vector<uint8_t> preload;
    };

    std::vector<std::string> loose_dirs_;
    std::vector<uint8_t> pak_zip_blob_;
    std::unordered_map<std::string, ZipEntry> pak_entries_;

    std::string vpk_base_dir_;
    std::string vpk_dir_file_;
    uint64_t vpk_data_base_ = 0;
    std::unordered_map<std::string, VpkEntry> vpk_entries_;
    mutable std::unordered_map<int, FILE*> vpk_handles_;
};

} // namespace csgo
