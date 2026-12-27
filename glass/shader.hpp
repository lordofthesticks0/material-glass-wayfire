#pragma once

#include "protocol.hpp"

#include <GLES3/gl3.h>
#include <array>
#include <cstdint>
#include <string>
#include <sys/types.h>
#include <vector>

#include <glm/mat4x4.hpp>
#include <glm/vec4.hpp>
#include <wayfire/geometry.hpp>
#include <wayfire/opengl.hpp>
#include <wayfire/region.hpp>
#include <wayfire/render.hpp>

namespace mg_glass
{

// Reusable GLES 3.00 ES Liquid Glass renderer shared by mg-glass, mg-switcher, and mg-overview.
// Features:
// - Full GLSL ES 3.00 port of quickshell/shaders/liquid_glass.frag (100% uniform & optical parity)
// - Adaptive 8/12-tap precomputed golden-angle faceFrost (with optional 16-tap override)
// - Cropped 2-iteration Dual-Kawase blur pyramid + exact-size 4-slot LRU FBO/texture pool
// - Analytical squircle drop shadow composited cleanly behind glass edge
// - Full GL state save/restore guard so Wayfire's GLES2 renderer state is never disturbed
class liquid_glass_renderer_t
{
  public:
    liquid_glass_renderer_t() = default;
    ~liquid_glass_renderer_t();

    liquid_glass_renderer_t(const liquid_glass_renderer_t&) = delete;
    liquid_glass_renderer_t& operator=(const liquid_glass_renderer_t&) = delete;

    // Must be called inside a valid GLES context (lazy-called automatically by draw methods).
    bool ensure_compiled();
    void free_resources();

    // Renders a Liquid Glass card directly onto the currently bound target framebuffer,
    // sampling live underlying pixels from the target framebuffer itself (zero self-capture).
    // Must be called inside wf::render_pass_t::custom_gles_subpass().
    void draw_card_from_target(
        const wf::render_target_t& target,
        const wf::region_t& damage,
        const card_params_t& card);

    // Renders a Liquid Glass card using an external RGBA GL texture covering `backdrop_geom`
    // in logical coordinates (useful when a plugin already holds a live backdrop texture).
    // If `flip_y` is false, tex v=0 is logical top (standard Wayfire auxilliary_buffer_t).
    void draw_card_from_texture(
        const wf::render_target_t& target,
        const wf::region_t& damage,
        GLuint backdrop_tex,
        const wlr_fbox& backdrop_geom,
        bool flip_y,
        const card_params_t& card);

  private:
    struct fbo_slot_t
    {
        GLuint fbo = 0;
        GLuint tex = 0;
        int w = 0;
        int h = 0;
        uint64_t last_used = 0;
        bool has_mips = false;
    };

    static constexpr int POOL_SLOTS = 4;

    bool compiled = false;
    bool compile_failed = false;

    GLuint vao = 0;
    GLuint vbo = 0;

    GLuint glass_prog = 0;
    GLuint kawase_down_prog = 0;
    GLuint kawase_up_prog = 0;

    // Cached uniform locations for glass_prog
    struct glass_locs_t
    {
        GLint u_mvp = -1;
        GLint u_opacity = -1;
        GLint u_cornerRadius = -1;
        GLint u_squircleSmooth = -1;
        GLint u_padPx = -1;
        GLint u_outerPad = -1;
        GLint u_topCornersOnly = -1;
        GLint u_highQualityFrost = -1;
        GLint u_flipY = -1;
        GLint u_itemSize = -1;
        GLint u_cardCenter = -1;
        GLint u_cropRect = -1;
        GLint u_texelSize = -1;
        GLint u_hasBlurTex = -1;
        GLint u_tintColor = -1;
        GLint u_modeParams = -1;
        GLint u_faceTone = -1;
        GLint u_faceBend = -1;
        GLint u_faceLight = -1;
        GLint u_frostParams = -1;
        GLint u_liquidLight = -1;
        GLint u_liquidExtra = -1;
        GLint u_mirrorParams = -1;
        GLint u_aimParams = -1;
        GLint u_pressGlow = -1;
        GLint u_pressLight = -1;
        GLint u_lightTint = -1;
        GLint u_accentRim = -1;
        GLint u_shadowParams = -1;
        GLint u_bgTex = -1;
        GLint u_blurredBgTex = -1;
    } locs;

    GLint kd_tex = -1;
    GLint kd_halfpixel = -1;
    GLint kd_offset = -1;

    GLint ku_tex = -1;
    GLint ku_halfpixel = -1;
    GLint ku_offset = -1;

    std::array<fbo_slot_t, POOL_SLOTS> sharp_pool{};
    fbo_slot_t kawase_half{};
    fbo_slot_t kawase_quarter{};
    fbo_slot_t kawase_out{};
    uint64_t use_counter = 0;

    fbo_slot_t& acquire_sharp_slot(int w, int h, bool with_mips);
    bool ensure_fbo(fbo_slot_t& slot, int w, int h, bool mipmap_filter);
    void free_fbo(fbo_slot_t& slot);
    void run_kawase_blur(GLuint src_tex, int src_w, int src_h, float blur_sigma);
    void draw_glass_quad(
        const wf::render_target_t& target,
        const wf::region_t& damage,
        GLuint sharp_tex,
        int sharp_w,
        int sharp_h,
        GLuint blur_tex,
        const wlr_fbox& crop_logic,
        bool flip_y,
        const card_params_t& card);
};

// Hot-reloading reader for ~/.config/material-glass/liquid-glass.json and
// ~/.local/state/material-glass/theme.json so native Wayfire plugins (mg-switcher,
// mg-overview) render with the exact same Liquid Glass optics as Quickshell.
class liquid_glass_config_t
{
  public:
    liquid_glass_config_t();

    bool reload_if_changed();

    // Populate a card_params_t for a panel of logical rect (x, y, w, h) on a screen
    // of size (screen_w, screen_h) and scale `dpr`, resolving Dark/Light mode identically
    // to quickshell/components/GlassCard.qml.
    card_params_t make_card(
        float x, float y, float w, float h,
        float screen_w, float screen_h, float dpr,
        float corner_radius, float opacity = 1.0f,
        const std::string& surface_override = "") const;

    bool is_light_mode() const { return light_mode; }

  private:
    struct profile_t
    {
        std::string surface_style = "liquid";
        float squircle_smoothing = 100.0f;
        float tint_amount = 0.48f;
        float bezel_width = 22.0f;
        float refraction = 0.8f;
        float dispersion = 0.28f;
        float blur_radius = 3.0f;
        float frost_gamma = 0.8f;
        float saturation = 0.5f;
        glm::vec4 tint{24.0f / 255.0f, 28.0f / 255.0f, 38.0f / 255.0f, 0.17f};
        float adaptive_scrim = 0.51f;
        float tone_lift = 0.118f;
        float tone_gain = 0.62f;
        float tone_curve = 0.34f;
        float shine = 0.41f;
        float sheen = 0.085f;
        float hairline = 0.44f;
        float hairline_cap = 0.0f;
        float rim_intensity = 0.55f;
        float inner_shading = 0.10f;
        float top_reflection = 0.28f;
        float fresnel = 0.03f;
        float caustic = 0.08f;
        float bezel_shine = 0.18f;
        float accent_rim = 0.16f;
        bool mirror_enabled = true;
        float mirror_line = 1.0f;
        float mirror_band = 0.70f;
        float mirror_reach = 56.0f;
        float mirror_gain = 1.8f;
        float shadow_opacity = 0.22f;
        float shadow_blur = 24.0f;
        float shadow_offset_y = 8.0f;
        bool high_quality_frost = false;
        int step = 9;
    };

    std::string config_path;
    std::string example_path;
    std::string theme_path;
    time_t last_config_mtime = 0;
    time_t last_theme_mtime = 0;

    bool light_mode = false;
    glm::vec4 m3_surface_container{0.11f, 0.12f, 0.16f, 1.0f};
    glm::vec4 m3_accent{0.58f, 0.78f, 1.0f, 1.0f};

    profile_t dark_profile;
    profile_t light_profile;

    void load_config_file(const std::string& path);
    void load_theme_file(const std::string& path);
};

} // namespace mg_glass
