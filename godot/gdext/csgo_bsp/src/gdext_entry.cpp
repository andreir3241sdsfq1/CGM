#include "gdextension_interface.h"
#include "bsp_types.hpp"
#include "source_bsp.hpp"
#include "csgomap_io.hpp"

#include <cstring>
#include <string>
#include <vector>
#include <new>

namespace {

// Godot 4.4 - 4.7 x86_64 builtin opaque storage sizes (verified against extension_api.json)
struct alignas(8) GdVariant { uint8_t data[24]; };
struct alignas(8) GdString { uint8_t data[8]; };
struct alignas(8) GdStringName { uint8_t data[8]; };
struct alignas(8) GdArray { uint8_t data[8]; };
struct alignas(8) GdDictionary { uint8_t data[8]; };
struct alignas(8) GdPackedArray { uint8_t data[16]; };
struct GdVec2 { float x, y; };
struct GdVec3 { float x, y, z; };

struct GdApi {
    GDExtensionClassLibraryPtr library = nullptr;

    GDExtensionInterfaceVariantNewNil variant_new_nil = nullptr;
    GDExtensionInterfaceVariantDestroy variant_destroy = nullptr;
    GDExtensionInterfaceGetVariantFromTypeConstructor get_v_from_t = nullptr;
    GDExtensionInterfaceGetVariantToTypeConstructor get_t_from_v = nullptr;
    GDExtensionInterfaceVariantGetPtrConstructor get_ptr_ctor = nullptr;
    GDExtensionInterfaceVariantGetPtrDestructor get_ptr_dtor = nullptr;
    GDExtensionInterfaceVariantGetPtrBuiltinMethod get_ptr_builtin = nullptr;

    GDExtensionInterfaceStringNewWithUtf8CharsAndLen string_new_utf8 = nullptr;
    GDExtensionInterfaceStringToUtf8Chars string_to_utf8 = nullptr;
    GDExtensionInterfaceStringNameNewWithLatin1Chars string_name_new = nullptr;

    GDExtensionInterfaceArrayOperatorIndex array_op_idx = nullptr;
    GDExtensionInterfaceDictionaryOperatorIndex dict_op_idx = nullptr;
    GDExtensionInterfacePackedByteArrayOperatorIndex pba_op_idx = nullptr;
    GDExtensionInterfacePackedByteArrayOperatorIndexConst pba_op_idx_const = nullptr;
    GDExtensionInterfacePackedInt32ArrayOperatorIndex pi32_op_idx = nullptr;
    GDExtensionInterfacePackedVector2ArrayOperatorIndex pv2_op_idx = nullptr;
    GDExtensionInterfacePackedVector3ArrayOperatorIndex pv3_op_idx = nullptr;

    GDExtensionInterfaceClassdbConstructObject2 construct_obj2 = nullptr;
    GDExtensionInterfaceObjectSetInstance obj_set_inst = nullptr;
    GDExtensionInterfaceClassdbRegisterExtensionClass4 reg_class4 = nullptr;
    GDExtensionInterfaceClassdbRegisterExtensionClassMethod reg_method = nullptr;

    // Cached constructors/destructors/converters
    GDExtensionVariantFromTypeConstructorFunc v_from_bool = nullptr;
    GDExtensionVariantFromTypeConstructorFunc v_from_int = nullptr;
    GDExtensionVariantFromTypeConstructorFunc v_from_float = nullptr;
    GDExtensionVariantFromTypeConstructorFunc v_from_string = nullptr;
    GDExtensionVariantFromTypeConstructorFunc v_from_vec3 = nullptr;
    GDExtensionVariantFromTypeConstructorFunc v_from_array = nullptr;
    GDExtensionVariantFromTypeConstructorFunc v_from_dict = nullptr;
    GDExtensionVariantFromTypeConstructorFunc v_from_pba = nullptr;
    GDExtensionVariantFromTypeConstructorFunc v_from_pi32 = nullptr;
    GDExtensionVariantFromTypeConstructorFunc v_from_pv2 = nullptr;
    GDExtensionVariantFromTypeConstructorFunc v_from_pv3 = nullptr;

    GDExtensionTypeFromVariantConstructorFunc t_from_v_int = nullptr;
    GDExtensionTypeFromVariantConstructorFunc t_from_v_string = nullptr;
    GDExtensionTypeFromVariantConstructorFunc t_from_v_vec3 = nullptr;
    GDExtensionTypeFromVariantConstructorFunc t_from_v_pba = nullptr;

    GDExtensionPtrConstructor ctor_array = nullptr;
    GDExtensionPtrConstructor ctor_dict = nullptr;
    GDExtensionPtrConstructor ctor_pba = nullptr;
    GDExtensionPtrConstructor ctor_pi32 = nullptr;
    GDExtensionPtrConstructor ctor_pv2 = nullptr;
    GDExtensionPtrConstructor ctor_pv3 = nullptr;

    GDExtensionPtrDestructor dtor_string = nullptr;
    GDExtensionPtrDestructor dtor_string_name = nullptr;
    GDExtensionPtrDestructor dtor_array = nullptr;
    GDExtensionPtrDestructor dtor_dict = nullptr;
    GDExtensionPtrDestructor dtor_pba = nullptr;
    GDExtensionPtrDestructor dtor_pi32 = nullptr;
    GDExtensionPtrDestructor dtor_pv2 = nullptr;
    GDExtensionPtrDestructor dtor_pv3 = nullptr;

    GDExtensionPtrBuiltInMethod fn_array_resize = nullptr;
    GDExtensionPtrBuiltInMethod fn_pba_resize = nullptr;
    GDExtensionPtrBuiltInMethod fn_pba_size = nullptr;
    GDExtensionPtrBuiltInMethod fn_pi32_resize = nullptr;
    GDExtensionPtrBuiltInMethod fn_pv2_resize = nullptr;
    GDExtensionPtrBuiltInMethod fn_pv3_resize = nullptr;
};

static GdApi g_api;

// RAII helpers for Godot String / StringName / Variant
struct ScopedString {
    GdString s{};
    explicit ScopedString(const std::string& str) {
        g_api.string_new_utf8(&s, str.c_str(), static_cast<GDExtensionInt>(str.size()));
    }
    explicit ScopedString(const char* str) {
        g_api.string_new_utf8(&s, str, static_cast<GDExtensionInt>(std::strlen(str)));
    }
    ~ScopedString() { g_api.dtor_string(&s); }
    GDExtensionStringPtr ptr() { return &s; }
    GDExtensionConstStringPtr cptr() const { return &s; }
};

struct ScopedStringName {
    GdStringName sn{};
    explicit ScopedStringName(const char* name) {
        g_api.string_name_new(&sn, name, 0);
    }
    ~ScopedStringName() { g_api.dtor_string_name(&sn); }
    GDExtensionStringNamePtr ptr() { return &sn; }
    GDExtensionConstStringNamePtr cptr() const { return &sn; }
};

static std::string variant_to_std_string(GDExtensionConstVariantPtr v) {
    GdString s{};
    g_api.t_from_v_string(&s, const_cast<GDExtensionVariantPtr>(v));
    GDExtensionInt len = g_api.string_to_utf8(&s, nullptr, 0);
    std::string out;
    if (len > 0) {
        out.resize(static_cast<size_t>(len));
        g_api.string_to_utf8(&s, out.data(), len);
    }
    g_api.dtor_string(&s);
    return out;
}

static int64_t variant_to_int(GDExtensionConstVariantPtr v) {
    int64_t out = 0;
    g_api.t_from_v_int(&out, const_cast<GDExtensionVariantPtr>(v));
    return out;
}

static csgo::Vec3 variant_to_vec3(GDExtensionConstVariantPtr v) {
    GdVec3 gv{0, 0, 0};
    g_api.t_from_v_vec3(&gv, const_cast<GDExtensionVariantPtr>(v));
    return {gv.x, gv.y, gv.z};
}

static void set_variant_bool(GDExtensionVariantPtr dst, bool b) {
    GDExtensionBool gb = b ? 1 : 0;
    g_api.v_from_bool(dst, &gb);
}

static void set_variant_int(GDExtensionVariantPtr dst, int64_t v) {
    g_api.v_from_int(dst, &v);
}

static void set_variant_float(GDExtensionVariantPtr dst, double v) {
    g_api.v_from_float(dst, &v);
}

static void set_variant_string(GDExtensionVariantPtr dst, const std::string& str) {
    ScopedString s(str);
    g_api.v_from_string(dst, s.ptr());
}

static void set_variant_vec3(GDExtensionVariantPtr dst, const csgo::Vec3& v) {
    GdVec3 gv{v.x, v.y, v.z};
    g_api.v_from_vec3(dst, &gv);
}

static GDExtensionVariantPtr dict_slot(GdDictionary& d, const char* key) {
    GdVariant kv{};
    set_variant_string(&kv, key);
    GDExtensionVariantPtr slot = g_api.dict_op_idx(&d, &kv);
    g_api.variant_destroy(&kv);
    // Destroy previous value (nil or existing) before placement-constructing new Variant
    g_api.variant_destroy(slot);
    return slot;
}

static void dict_set_str(GdDictionary& d, const char* k, const std::string& v) {
    set_variant_string(dict_slot(d, k), v);
}
static void dict_set_int(GdDictionary& d, const char* k, int64_t v) {
    set_variant_int(dict_slot(d, k), v);
}
static void dict_set_float(GdDictionary& d, const char* k, double v) {
    set_variant_float(dict_slot(d, k), v);
}
static void dict_set_bool(GdDictionary& d, const char* k, bool v) {
    set_variant_bool(dict_slot(d, k), v);
}
static void dict_set_vec3(GdDictionary& d, const char* k, const csgo::Vec3& v) {
    set_variant_vec3(dict_slot(d, k), v);
}

static void make_packed_bytes_into_variant(GDExtensionVariantPtr dst, const uint8_t* bytes, size_t count) {
    GdPackedArray arr{};
    g_api.ctor_pba(&arr, nullptr);
    if (count > 0) {
        int64_t sz = static_cast<int64_t>(count);
        const void* args[1] = {&sz};
        int64_t ret = 0;
        g_api.fn_pba_resize(&arr, args, &ret, 1);
        uint8_t* ptr = g_api.pba_op_idx(&arr, 0);
        if (ptr) std::memcpy(ptr, bytes, count);
    }
    g_api.v_from_pba(dst, &arr);
    g_api.dtor_pba(&arr);
}

static void make_packed_int32_into_variant(GDExtensionVariantPtr dst, const int32_t* vals, size_t count) {
    GdPackedArray arr{};
    g_api.ctor_pi32(&arr, nullptr);
    if (count > 0) {
        int64_t sz = static_cast<int64_t>(count);
        const void* args[1] = {&sz};
        int64_t ret = 0;
        g_api.fn_pi32_resize(&arr, args, &ret, 1);
        int32_t* ptr = g_api.pi32_op_idx(&arr, 0);
        if (ptr) std::memcpy(ptr, vals, count * sizeof(int32_t));
    }
    g_api.v_from_pi32(dst, &arr);
    g_api.dtor_pi32(&arr);
}

static void make_packed_vec2_into_variant(GDExtensionVariantPtr dst, const csgo::Vec2* vals, size_t count) {
    GdPackedArray arr{};
    g_api.ctor_pv2(&arr, nullptr);
    if (count > 0) {
        int64_t sz = static_cast<int64_t>(count);
        const void* args[1] = {&sz};
        int64_t ret = 0;
        g_api.fn_pv2_resize(&arr, args, &ret, 1);
        void* ptr = g_api.pv2_op_idx(&arr, 0);
        if (ptr) std::memcpy(ptr, vals, count * sizeof(csgo::Vec2));
    }
    g_api.v_from_pv2(dst, &arr);
    g_api.dtor_pv2(&arr);
}

static void make_packed_vec3_into_variant(GDExtensionVariantPtr dst, const csgo::Vec3* vals, size_t count) {
    GdPackedArray arr{};
    g_api.ctor_pv3(&arr, nullptr);
    if (count > 0) {
        int64_t sz = static_cast<int64_t>(count);
        const void* args[1] = {&sz};
        int64_t ret = 0;
        g_api.fn_pv3_resize(&arr, args, &ret, 1);
        void* ptr = g_api.pv3_op_idx(&arr, 0);
        if (ptr) std::memcpy(ptr, vals, count * sizeof(csgo::Vec3));
    }
    g_api.v_from_pv3(dst, &arr);
    g_api.dtor_pv3(&arr);
}

static void fill_tex_dict(GdDictionary& d, const csgo::TextureAsset& t) {
    dict_set_str(d, "name", t.name);
    dict_set_int(d, "width", t.width);
    dict_set_int(d, "height", t.height);
    dict_set_int(d, "format", static_cast<int64_t>(t.format));
    dict_set_int(d, "mip_count", t.mip_count);
    make_packed_bytes_into_variant(dict_slot(d, "data"), t.data.data(), t.data.size());
}

// =========================================================================
// CsgoBspParser C++ Instance
// =========================================================================
struct CsgoBspParserInstance {
    csgo::LoadedMap map;
    bool loaded = false;
};

static GDExtensionObjectPtr create_instance(void* /*userdata*/, GDExtensionBool /*notify_postinit*/) {
    ScopedStringName parent_name("RefCounted");
    ScopedStringName class_name("CsgoBspParser");
    GDExtensionObjectPtr obj = g_api.construct_obj2(parent_name.cptr());
    auto* inst = new CsgoBspParserInstance();
    g_api.obj_set_inst(obj, class_name.cptr(), inst);
    return obj;
}

static void free_instance(void* /*userdata*/, GDExtensionClassInstancePtr p_instance) {
    delete static_cast<CsgoBspParserInstance*>(p_instance);
}

// Method: bool load_map(String path, String vpk_or_dir, String surface_props_path)
static void m_load_map(void*, GDExtensionClassInstancePtr p_inst, const GDExtensionConstVariantPtr* p_args,
                       GDExtensionInt argc, GDExtensionVariantPtr r_ret, GDExtensionCallError* r_err) {
    r_err->error = GDEXTENSION_CALL_OK;
    auto* self = static_cast<CsgoBspParserInstance*>(p_inst);
    std::string path = (argc >= 1) ? variant_to_std_string(p_args[0]) : "";
    std::string vpk_dir = (argc >= 2) ? variant_to_std_string(p_args[1]) : "";
    std::string surf_path = (argc >= 3) ? variant_to_std_string(p_args[2]) : "";

    std::string lower = csgo::to_lower_ascii(path);
    bool ok = false;
    if (lower.size() >= 8 && lower.substr(lower.size() - 8) == ".csgomap") {
        ok = csgo::CsgoMapIO::load_csgomap(path, self->map);
    } else {
        ok = csgo::SourceBspLoader::load_bsp(path, vpk_dir, surf_path, self->map, 512, true);
    }
    self->loaded = ok;
    set_variant_bool(r_ret, ok);
}

// Method: bool load_csgomap_bytes(PackedByteArray bytes)
static void m_load_csgomap_bytes(void*, GDExtensionClassInstancePtr p_inst, const GDExtensionConstVariantPtr* p_args,
                                 GDExtensionInt argc, GDExtensionVariantPtr r_ret, GDExtensionCallError* r_err) {
    r_err->error = GDEXTENSION_CALL_OK;
    auto* self = static_cast<CsgoBspParserInstance*>(p_inst);
    bool ok = false;
    if (argc >= 1 && g_api.t_from_v_pba && g_api.fn_pba_size && g_api.pba_op_idx_const) {
        GdPackedArray arr{};
        g_api.t_from_v_pba(&arr, const_cast<GDExtensionVariantPtr>(p_args[0]));
        int64_t sz = 0;
        g_api.fn_pba_size(&arr, nullptr, &sz, 0);
        if (sz > 0) {
            const uint8_t* ptr = g_api.pba_op_idx_const(&arr, 0);
            if (ptr) {
                ok = csgo::CsgoMapIO::load_csgomap_memory(ptr, static_cast<size_t>(sz), self->map);
            }
        }
        g_api.dtor_pba(&arr);
    }
    self->loaded = ok;
    set_variant_bool(r_ret, ok);
}

// Method: Dictionary get_map_info()
static void m_get_map_info(void*, GDExtensionClassInstancePtr p_inst, const GDExtensionConstVariantPtr*,
                           GDExtensionInt, GDExtensionVariantPtr r_ret, GDExtensionCallError* r_err) {
    r_err->error = GDEXTENSION_CALL_OK;
    auto* self = static_cast<CsgoBspParserInstance*>(p_inst);
    GdDictionary d{};
    g_api.ctor_dict(&d, nullptr);

    const auto& m = self->map;
    dict_set_bool(d, "loaded", self->loaded);
    dict_set_str(d, "map_id", m.map_id);
    dict_set_str(d, "sky_name", m.sky_name);
    dict_set_vec3(d, "sun_color", m.sun_color);
    dict_set_float(d, "sun_pitch", m.sun_pitch);
    dict_set_float(d, "sun_yaw", m.sun_yaw);
    dict_set_float(d, "radar_pos_x", m.radar_pos_x);
    dict_set_float(d, "radar_pos_y", m.radar_pos_y);
    dict_set_float(d, "radar_scale", m.radar_scale);
    dict_set_float(d, "radar_lower_z", m.radar_lower_z);
    dict_set_vec3(d, "showcase_agent_pos", m.showcase_agent_pos);
    dict_set_vec3(d, "showcase_cam_focus", m.showcase_cam_focus);

    make_packed_vec3_into_variant(dict_slot(d, "t_spawns"), m.t_spawns.data(), m.t_spawns.size());
    make_packed_vec3_into_variant(dict_slot(d, "ct_spawns"), m.ct_spawns.data(), m.ct_spawns.size());
    make_packed_vec3_into_variant(dict_slot(d, "dm_spawns"), m.dm_spawns.data(), m.dm_spawns.size());

    // duel_arenas Array[Dictionary]
    {
        GdArray arr{};
        g_api.ctor_array(&arr, nullptr);
        int64_t n = static_cast<int64_t>(m.duel_arenas.size());
        if (n > 0) {
            const void* args[1] = {&n};
            int64_t ret = 0;
            g_api.fn_array_resize(&arr, args, &ret, 1);
            for (int64_t i = 0; i < n; ++i) {
                const auto& a = m.duel_arenas[static_cast<size_t>(i)];
                GdDictionary ad{};
                g_api.ctor_dict(&ad, nullptr);
                dict_set_str(ad, "name", a.name);
                dict_set_vec3(ad, "t_pos", a.t_pos);
                dict_set_vec3(ad, "ct_pos", a.ct_pos);
                dict_set_float(ad, "t_yaw", a.t_yaw);
                dict_set_float(ad, "ct_yaw", a.ct_yaw);
                GDExtensionVariantPtr slot = g_api.array_op_idx(&arr, i);
                g_api.variant_destroy(slot);
                g_api.v_from_dict(slot, &ad);
                g_api.dtor_dict(&ad);
            }
        }
        g_api.v_from_array(dict_slot(d, "duel_arenas"), &arr);
        g_api.dtor_array(&arr);
    }

    // lights Array[Dictionary]
    {
        GdArray arr{};
        g_api.ctor_array(&arr, nullptr);
        int64_t n = static_cast<int64_t>(m.lights.size());
        if (n > 0) {
            const void* args[1] = {&n};
            int64_t ret = 0;
            g_api.fn_array_resize(&arr, args, &ret, 1);
            for (int64_t i = 0; i < n; ++i) {
                const auto& l = m.lights[static_cast<size_t>(i)];
                GdDictionary ld{};
                g_api.ctor_dict(&ld, nullptr);
                dict_set_vec3(ld, "pos", l.pos);
                dict_set_vec3(ld, "color", l.color);
                dict_set_float(ld, "range", l.range);
                dict_set_float(ld, "energy", l.energy);
                GDExtensionVariantPtr slot = g_api.array_op_idx(&arr, i);
                g_api.variant_destroy(slot);
                g_api.v_from_dict(slot, &ld);
                g_api.dtor_dict(&ld);
            }
        }
        g_api.v_from_array(dict_slot(d, "lights"), &arr);
        g_api.dtor_array(&arr);
    }

    dict_set_int(d, "texture_count", static_cast<int64_t>(m.textures.size()));
    dict_set_int(d, "bucket_count", static_cast<int64_t>(m.buckets.size()));
    dict_set_int(d, "nav_area_count", static_cast<int64_t>(m.nav_areas.size()));

    g_api.v_from_dict(r_ret, &d);
    g_api.dtor_dict(&d);
}

// Method: int get_texture_count()
static void m_get_texture_count(void*, GDExtensionClassInstancePtr p_inst, const GDExtensionConstVariantPtr*,
                                GDExtensionInt, GDExtensionVariantPtr r_ret, GDExtensionCallError* r_err) {
    r_err->error = GDEXTENSION_CALL_OK;
    auto* self = static_cast<CsgoBspParserInstance*>(p_inst);
    set_variant_int(r_ret, static_cast<int64_t>(self->map.textures.size()));
}

// Method: Dictionary get_texture_data(int index)
static void m_get_texture_data(void*, GDExtensionClassInstancePtr p_inst, const GDExtensionConstVariantPtr* p_args,
                               GDExtensionInt argc, GDExtensionVariantPtr r_ret, GDExtensionCallError* r_err) {
    r_err->error = GDEXTENSION_CALL_OK;
    auto* self = static_cast<CsgoBspParserInstance*>(p_inst);
    GdDictionary d{};
    g_api.ctor_dict(&d, nullptr);
    int64_t idx = (argc >= 1) ? variant_to_int(p_args[0]) : -1;
    if (idx >= 0 && static_cast<size_t>(idx) < self->map.textures.size()) {
        fill_tex_dict(d, self->map.textures[static_cast<size_t>(idx)]);
    }
    g_api.v_from_dict(r_ret, &d);
    g_api.dtor_dict(&d);
}

// Method: Dictionary get_lightmap_atlas()
static void m_get_lightmap_atlas(void*, GDExtensionClassInstancePtr p_inst, const GDExtensionConstVariantPtr*,
                                 GDExtensionInt, GDExtensionVariantPtr r_ret, GDExtensionCallError* r_err) {
    r_err->error = GDEXTENSION_CALL_OK;
    auto* self = static_cast<CsgoBspParserInstance*>(p_inst);
    GdDictionary d{};
    g_api.ctor_dict(&d, nullptr);
    dict_set_int(d, "width", self->map.lightmap_w);
    dict_set_int(d, "height", self->map.lightmap_h);
    make_packed_bytes_into_variant(dict_slot(d, "data"), self->map.lightmap_rgb.data(), self->map.lightmap_rgb.size());
    g_api.v_from_dict(r_ret, &d);
    g_api.dtor_dict(&d);
}

// Method: Array get_skybox_faces()
static void m_get_skybox_faces(void*, GDExtensionClassInstancePtr p_inst, const GDExtensionConstVariantPtr*,
                               GDExtensionInt, GDExtensionVariantPtr r_ret, GDExtensionCallError* r_err) {
    r_err->error = GDEXTENSION_CALL_OK;
    auto* self = static_cast<CsgoBspParserInstance*>(p_inst);
    GdArray arr{};
    g_api.ctor_array(&arr, nullptr);
    int64_t n = static_cast<int64_t>(self->map.sky_faces.size());
    if (n > 0) {
        const void* args[1] = {&n};
        int64_t ret = 0;
        g_api.fn_array_resize(&arr, args, &ret, 1);
        for (int64_t i = 0; i < n; ++i) {
            GdDictionary fd{};
            g_api.ctor_dict(&fd, nullptr);
            fill_tex_dict(fd, self->map.sky_faces[static_cast<size_t>(i)]);
            GDExtensionVariantPtr slot = g_api.array_op_idx(&arr, i);
            g_api.variant_destroy(slot);
            g_api.v_from_dict(slot, &fd);
            g_api.dtor_dict(&fd);
        }
    }
    g_api.v_from_array(r_ret, &arr);
    g_api.dtor_array(&arr);
}

// Method: int get_mesh_bucket_count()
static void m_get_mesh_bucket_count(void*, GDExtensionClassInstancePtr p_inst, const GDExtensionConstVariantPtr*,
                                    GDExtensionInt, GDExtensionVariantPtr r_ret, GDExtensionCallError* r_err) {
    r_err->error = GDEXTENSION_CALL_OK;
    auto* self = static_cast<CsgoBspParserInstance*>(p_inst);
    set_variant_int(r_ret, static_cast<int64_t>(self->map.buckets.size()));
}

// Method: Dictionary get_mesh_bucket(int index)
static void m_get_mesh_bucket(void*, GDExtensionClassInstancePtr p_inst, const GDExtensionConstVariantPtr* p_args,
                              GDExtensionInt argc, GDExtensionVariantPtr r_ret, GDExtensionCallError* r_err) {
    r_err->error = GDEXTENSION_CALL_OK;
    auto* self = static_cast<CsgoBspParserInstance*>(p_inst);
    GdDictionary d{};
    g_api.ctor_dict(&d, nullptr);
    int64_t idx = (argc >= 1) ? variant_to_int(p_args[0]) : -1;
    if (idx >= 0 && static_cast<size_t>(idx) < self->map.buckets.size()) {
        const auto& b = self->map.buckets[static_cast<size_t>(idx)];
        dict_set_str(d, "mat_name", b.mat_name);
        dict_set_str(d, "base_tex", b.base_tex);
        dict_set_str(d, "bump_tex", b.bump_tex);
        dict_set_str(d, "surface_prop", b.surface_prop);
        dict_set_float(d, "pen_mod", b.pen_mod);
        dict_set_float(d, "dmg_mod", b.dmg_mod);
        dict_set_bool(d, "is_solid", b.is_solid);
        dict_set_bool(d, "is_prop", b.is_prop);
        dict_set_bool(d, "alpha_test", b.alpha_test);
        dict_set_bool(d, "translucent", b.translucent);
        dict_set_bool(d, "nocull", b.nocull);
        dict_set_bool(d, "use_lightmap", b.use_lightmap);
        make_packed_vec3_into_variant(dict_slot(d, "positions"), b.positions.data(), b.positions.size());
        make_packed_vec3_into_variant(dict_slot(d, "normals"), b.normals.data(), b.normals.size());
        make_packed_vec2_into_variant(dict_slot(d, "uv1"), b.uv1.data(), b.uv1.size());
        make_packed_vec2_into_variant(dict_slot(d, "uv2"), b.uv2.data(), b.uv2.size());
        make_packed_int32_into_variant(dict_slot(d, "indices"), b.indices.data(), b.indices.size());
    }
    g_api.v_from_dict(r_ret, &d);
    g_api.dtor_dict(&d);
}

// Method: int nav_get_area_count()
static void m_nav_get_area_count(void*, GDExtensionClassInstancePtr p_inst, const GDExtensionConstVariantPtr*,
                                 GDExtensionInt, GDExtensionVariantPtr r_ret, GDExtensionCallError* r_err) {
    r_err->error = GDEXTENSION_CALL_OK;
    auto* self = static_cast<CsgoBspParserInstance*>(p_inst);
    set_variant_int(r_ret, static_cast<int64_t>(self->map.nav_areas.size()));
}

// Method: String nav_get_callout(Vector3 pos)
static void m_nav_get_callout(void*, GDExtensionClassInstancePtr p_inst, const GDExtensionConstVariantPtr* p_args,
                              GDExtensionInt argc, GDExtensionVariantPtr r_ret, GDExtensionCallError* r_err) {
    r_err->error = GDEXTENSION_CALL_OK;
    auto* self = static_cast<CsgoBspParserInstance*>(p_inst);
    csgo::Vec3 pos = (argc >= 1) ? variant_to_vec3(p_args[0]) : csgo::Vec3{};
    set_variant_string(r_ret, csgo::SourceBspLoader::nav_get_callout(self->map, pos));
}

// Method: PackedVector3Array nav_find_path(Vector3 from_pos, Vector3 to_pos, int rng_seed)
static void m_nav_find_path(void*, GDExtensionClassInstancePtr p_inst, const GDExtensionConstVariantPtr* p_args,
                            GDExtensionInt argc, GDExtensionVariantPtr r_ret, GDExtensionCallError* r_err) {
    r_err->error = GDEXTENSION_CALL_OK;
    auto* self = static_cast<CsgoBspParserInstance*>(p_inst);
    csgo::Vec3 from_pos = (argc >= 1) ? variant_to_vec3(p_args[0]) : csgo::Vec3{};
    csgo::Vec3 to_pos = (argc >= 2) ? variant_to_vec3(p_args[1]) : csgo::Vec3{};
    uint32_t seed = (argc >= 3) ? static_cast<uint32_t>(variant_to_int(p_args[2])) : 0u;
    std::vector<csgo::Vec3> path = csgo::SourceBspLoader::nav_find_path(self->map, from_pos, to_pos, seed);
    make_packed_vec3_into_variant(r_ret, path.data(), path.size());
}

// Method: Vector3 nav_get_random_point_by_tag(int tag_mask, int rng_seed)
static void m_nav_get_random_point_by_tag(void*, GDExtensionClassInstancePtr p_inst, const GDExtensionConstVariantPtr* p_args,
                                          GDExtensionInt argc, GDExtensionVariantPtr r_ret, GDExtensionCallError* r_err) {
    r_err->error = GDEXTENSION_CALL_OK;
    auto* self = static_cast<CsgoBspParserInstance*>(p_inst);
    uint8_t mask = (argc >= 1) ? static_cast<uint8_t>(variant_to_int(p_args[0])) : 0xFFu;
    uint32_t seed = (argc >= 2) ? static_cast<uint32_t>(variant_to_int(p_args[1])) : 1u;
    csgo::Vec3 p = csgo::SourceBspLoader::nav_get_random_point_by_tag(self->map, mask, seed);
    set_variant_vec3(r_ret, p);
}

// Helper to register a method with simple Variant types
static void register_method(const char* class_name_c, const char* method_name_c,
                            GDExtensionClassMethodCall call_fn,
                            GDExtensionVariantType ret_type,
                            const std::vector<std::pair<const char*, GDExtensionVariantType>>& args) {
    ScopedStringName cls(class_name_c);
    ScopedStringName mname(method_name_c);
    ScopedStringName empty_sn("");
    ScopedString empty_s("");

    GDExtensionPropertyInfo ret_info{};
    ret_info.type = ret_type;
    ret_info.name = empty_sn.ptr();
    ret_info.class_name = empty_sn.ptr();
    ret_info.hint = 0;
    ret_info.hint_string = empty_s.ptr();
    ret_info.usage = 6; // PROPERTY_USAGE_DEFAULT

    std::vector<ScopedStringName*> arg_names;
    std::vector<GDExtensionPropertyInfo> arg_infos(args.size());
    std::vector<GDExtensionClassMethodArgumentMetadata> arg_metas(args.size(), GDEXTENSION_METHOD_ARGUMENT_METADATA_NONE);
    for (size_t i = 0; i < args.size(); ++i) {
        auto* sn = new ScopedStringName(args[i].first);
        arg_names.push_back(sn);
        arg_infos[i].type = args[i].second;
        arg_infos[i].name = sn->ptr();
        arg_infos[i].class_name = empty_sn.ptr();
        arg_infos[i].hint = 0;
        arg_infos[i].hint_string = empty_s.ptr();
        arg_infos[i].usage = 6;
    }

    GDExtensionClassMethodInfo mi{};
    mi.name = mname.ptr();
    mi.method_userdata = nullptr;
    mi.call_func = call_fn;
    mi.ptrcall_func = nullptr;
    mi.method_flags = GDEXTENSION_METHOD_FLAGS_DEFAULT;
    mi.has_return_value = (ret_type != GDEXTENSION_VARIANT_TYPE_NIL) ? 1 : 0;
    mi.return_value_info = mi.has_return_value ? &ret_info : nullptr;
    mi.return_value_metadata = GDEXTENSION_METHOD_ARGUMENT_METADATA_NONE;
    mi.argument_count = static_cast<uint32_t>(args.size());
    mi.arguments_info = args.empty() ? nullptr : arg_infos.data();
    mi.arguments_metadata = args.empty() ? nullptr : arg_metas.data();
    mi.default_argument_count = 0;
    mi.default_arguments = nullptr;

    g_api.reg_method(g_api.library, cls.cptr(), &mi);

    for (auto* sn : arg_names) delete sn;
}

static void initialize_module(void* /*userdata*/, GDExtensionInitializationLevel p_level) {
    if (p_level != GDEXTENSION_INITIALIZATION_SCENE) return;

    ScopedStringName class_name("CsgoBspParser");
    ScopedStringName parent_name("RefCounted");

    GDExtensionClassCreationInfo4 info{};
    info.is_virtual = 0;
    info.is_abstract = 0;
    info.is_exposed = 1;
    info.is_runtime = 0;
    info.create_instance_func = create_instance;
    info.free_instance_func = free_instance;

    g_api.reg_class4(g_api.library, class_name.cptr(), parent_name.cptr(), &info);

    register_method("CsgoBspParser", "load_map", m_load_map, GDEXTENSION_VARIANT_TYPE_BOOL, {
        {"path", GDEXTENSION_VARIANT_TYPE_STRING},
        {"vpk_or_dir", GDEXTENSION_VARIANT_TYPE_STRING},
        {"surface_props_path", GDEXTENSION_VARIANT_TYPE_STRING},
    });
    register_method("CsgoBspParser", "load_csgomap_bytes", m_load_csgomap_bytes, GDEXTENSION_VARIANT_TYPE_BOOL, {
        {"bytes", GDEXTENSION_VARIANT_TYPE_PACKED_BYTE_ARRAY},
    });
    register_method("CsgoBspParser", "get_map_info", m_get_map_info, GDEXTENSION_VARIANT_TYPE_DICTIONARY, {});
    register_method("CsgoBspParser", "get_texture_count", m_get_texture_count, GDEXTENSION_VARIANT_TYPE_INT, {});
    register_method("CsgoBspParser", "get_texture_data", m_get_texture_data, GDEXTENSION_VARIANT_TYPE_DICTIONARY, {
        {"index", GDEXTENSION_VARIANT_TYPE_INT},
    });
    register_method("CsgoBspParser", "get_lightmap_atlas", m_get_lightmap_atlas, GDEXTENSION_VARIANT_TYPE_DICTIONARY, {});
    register_method("CsgoBspParser", "get_skybox_faces", m_get_skybox_faces, GDEXTENSION_VARIANT_TYPE_ARRAY, {});
    register_method("CsgoBspParser", "get_mesh_bucket_count", m_get_mesh_bucket_count, GDEXTENSION_VARIANT_TYPE_INT, {});
    register_method("CsgoBspParser", "get_mesh_bucket", m_get_mesh_bucket, GDEXTENSION_VARIANT_TYPE_DICTIONARY, {
        {"index", GDEXTENSION_VARIANT_TYPE_INT},
    });
    register_method("CsgoBspParser", "nav_get_area_count", m_nav_get_area_count, GDEXTENSION_VARIANT_TYPE_INT, {});
    register_method("CsgoBspParser", "nav_get_callout", m_nav_get_callout, GDEXTENSION_VARIANT_TYPE_STRING, {
        {"pos", GDEXTENSION_VARIANT_TYPE_VECTOR3},
    });
    register_method("CsgoBspParser", "nav_find_path", m_nav_find_path, GDEXTENSION_VARIANT_TYPE_PACKED_VECTOR3_ARRAY, {
        {"from_pos", GDEXTENSION_VARIANT_TYPE_VECTOR3},
        {"to_pos", GDEXTENSION_VARIANT_TYPE_VECTOR3},
        {"rng_seed", GDEXTENSION_VARIANT_TYPE_INT},
    });
    register_method("CsgoBspParser", "nav_get_random_point_by_tag", m_nav_get_random_point_by_tag, GDEXTENSION_VARIANT_TYPE_VECTOR3, {
        {"tag_mask", GDEXTENSION_VARIANT_TYPE_INT},
        {"rng_seed", GDEXTENSION_VARIANT_TYPE_INT},
    });
}

static void deinitialize_module(void* /*userdata*/, GDExtensionInitializationLevel /*p_level*/) {
    // Nothing global to free; Godot destroys all instances prior to deinit
}

} // namespace

#ifdef _WIN32
#define CSGO_GDEXT_EXPORT __declspec(dllexport)
#else
#define CSGO_GDEXT_EXPORT __attribute__((visibility("default")))
#endif

extern "C" {

CSGO_GDEXT_EXPORT GDExtensionBool csgo_bsp_gdext_init(
    GDExtensionInterfaceGetProcAddress p_get_proc_address,
    GDExtensionClassLibraryPtr p_library,
    GDExtensionInitialization* r_initialization
) {
    g_api.library = p_library;

    auto load = [&](auto& fn, const char* name) {
        fn = reinterpret_cast<std::remove_reference_t<decltype(fn)>>(p_get_proc_address(name));
    };

    load(g_api.variant_new_nil, "variant_new_nil");
    load(g_api.variant_destroy, "variant_destroy");
    load(g_api.get_v_from_t, "get_variant_from_type_constructor");
    load(g_api.get_t_from_v, "get_variant_to_type_constructor");
    load(g_api.get_ptr_ctor, "variant_get_ptr_constructor");
    load(g_api.get_ptr_dtor, "variant_get_ptr_destructor");
    load(g_api.get_ptr_builtin, "variant_get_ptr_builtin_method");

    load(g_api.string_new_utf8, "string_new_with_utf8_chars_and_len");
    load(g_api.string_to_utf8, "string_to_utf8_chars");
    load(g_api.string_name_new, "string_name_new_with_latin1_chars");

    load(g_api.array_op_idx, "array_operator_index");
    load(g_api.dict_op_idx, "dictionary_operator_index");
    load(g_api.pba_op_idx, "packed_byte_array_operator_index");
    load(g_api.pba_op_idx_const, "packed_byte_array_operator_index_const");
    load(g_api.pi32_op_idx, "packed_int32_array_operator_index");
    load(g_api.pv2_op_idx, "packed_vector2_array_operator_index");
    load(g_api.pv3_op_idx, "packed_vector3_array_operator_index");

    load(g_api.construct_obj2, "classdb_construct_object2");
    load(g_api.obj_set_inst, "object_set_instance");
    load(g_api.reg_class4, "classdb_register_extension_class4");
    load(g_api.reg_method, "classdb_register_extension_class_method");

    g_api.v_from_bool = g_api.get_v_from_t(GDEXTENSION_VARIANT_TYPE_BOOL);
    g_api.v_from_int = g_api.get_v_from_t(GDEXTENSION_VARIANT_TYPE_INT);
    g_api.v_from_float = g_api.get_v_from_t(GDEXTENSION_VARIANT_TYPE_FLOAT);
    g_api.v_from_string = g_api.get_v_from_t(GDEXTENSION_VARIANT_TYPE_STRING);
    g_api.v_from_vec3 = g_api.get_v_from_t(GDEXTENSION_VARIANT_TYPE_VECTOR3);
    g_api.v_from_array = g_api.get_v_from_t(GDEXTENSION_VARIANT_TYPE_ARRAY);
    g_api.v_from_dict = g_api.get_v_from_t(GDEXTENSION_VARIANT_TYPE_DICTIONARY);
    g_api.v_from_pba = g_api.get_v_from_t(GDEXTENSION_VARIANT_TYPE_PACKED_BYTE_ARRAY);
    g_api.v_from_pi32 = g_api.get_v_from_t(GDEXTENSION_VARIANT_TYPE_PACKED_INT32_ARRAY);
    g_api.v_from_pv2 = g_api.get_v_from_t(GDEXTENSION_VARIANT_TYPE_PACKED_VECTOR2_ARRAY);
    g_api.v_from_pv3 = g_api.get_v_from_t(GDEXTENSION_VARIANT_TYPE_PACKED_VECTOR3_ARRAY);

    g_api.t_from_v_int = g_api.get_t_from_v(GDEXTENSION_VARIANT_TYPE_INT);
    g_api.t_from_v_string = g_api.get_t_from_v(GDEXTENSION_VARIANT_TYPE_STRING);
    g_api.t_from_v_vec3 = g_api.get_t_from_v(GDEXTENSION_VARIANT_TYPE_VECTOR3);
    g_api.t_from_v_pba = g_api.get_t_from_v(GDEXTENSION_VARIANT_TYPE_PACKED_BYTE_ARRAY);

    g_api.ctor_array = g_api.get_ptr_ctor(GDEXTENSION_VARIANT_TYPE_ARRAY, 0);
    g_api.ctor_dict = g_api.get_ptr_ctor(GDEXTENSION_VARIANT_TYPE_DICTIONARY, 0);
    g_api.ctor_pba = g_api.get_ptr_ctor(GDEXTENSION_VARIANT_TYPE_PACKED_BYTE_ARRAY, 0);
    g_api.ctor_pi32 = g_api.get_ptr_ctor(GDEXTENSION_VARIANT_TYPE_PACKED_INT32_ARRAY, 0);
    g_api.ctor_pv2 = g_api.get_ptr_ctor(GDEXTENSION_VARIANT_TYPE_PACKED_VECTOR2_ARRAY, 0);
    g_api.ctor_pv3 = g_api.get_ptr_ctor(GDEXTENSION_VARIANT_TYPE_PACKED_VECTOR3_ARRAY, 0);

    g_api.dtor_string = g_api.get_ptr_dtor(GDEXTENSION_VARIANT_TYPE_STRING);
    g_api.dtor_string_name = g_api.get_ptr_dtor(GDEXTENSION_VARIANT_TYPE_STRING_NAME);
    g_api.dtor_array = g_api.get_ptr_dtor(GDEXTENSION_VARIANT_TYPE_ARRAY);
    g_api.dtor_dict = g_api.get_ptr_dtor(GDEXTENSION_VARIANT_TYPE_DICTIONARY);
    g_api.dtor_pba = g_api.get_ptr_dtor(GDEXTENSION_VARIANT_TYPE_PACKED_BYTE_ARRAY);
    g_api.dtor_pi32 = g_api.get_ptr_dtor(GDEXTENSION_VARIANT_TYPE_PACKED_INT32_ARRAY);
    g_api.dtor_pv2 = g_api.get_ptr_dtor(GDEXTENSION_VARIANT_TYPE_PACKED_VECTOR2_ARRAY);
    g_api.dtor_pv3 = g_api.get_ptr_dtor(GDEXTENSION_VARIANT_TYPE_PACKED_VECTOR3_ARRAY);

    {
        ScopedStringName sn_resize("resize");
        ScopedStringName sn_size("size");
        constexpr GDExtensionInt kResizeHash = 848867239;
        constexpr GDExtensionInt kSizeHash = 3173160232;
        g_api.fn_array_resize = g_api.get_ptr_builtin(GDEXTENSION_VARIANT_TYPE_ARRAY, sn_resize.cptr(), kResizeHash);
        g_api.fn_pba_resize = g_api.get_ptr_builtin(GDEXTENSION_VARIANT_TYPE_PACKED_BYTE_ARRAY, sn_resize.cptr(), kResizeHash);
        g_api.fn_pba_size = g_api.get_ptr_builtin(GDEXTENSION_VARIANT_TYPE_PACKED_BYTE_ARRAY, sn_size.cptr(), kSizeHash);
        g_api.fn_pi32_resize = g_api.get_ptr_builtin(GDEXTENSION_VARIANT_TYPE_PACKED_INT32_ARRAY, sn_resize.cptr(), kResizeHash);
        g_api.fn_pv2_resize = g_api.get_ptr_builtin(GDEXTENSION_VARIANT_TYPE_PACKED_VECTOR2_ARRAY, sn_resize.cptr(), kResizeHash);
        g_api.fn_pv3_resize = g_api.get_ptr_builtin(GDEXTENSION_VARIANT_TYPE_PACKED_VECTOR3_ARRAY, sn_resize.cptr(), kResizeHash);
    }

    r_initialization->minimum_initialization_level = GDEXTENSION_INITIALIZATION_SCENE;
    r_initialization->userdata = nullptr;
    r_initialization->initialize = initialize_module;
    r_initialization->deinitialize = deinitialize_module;
    return 1;
}

} // extern "C"
