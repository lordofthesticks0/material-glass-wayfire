#pragma once

#include "spring.hpp"
#include "../glass/shader.hpp"
#include <glm/mat4x4.hpp>
#include <glm/vec4.hpp>
#include <wayfire/opengl.hpp>
#include <wayfire/region.hpp>
#include <wayfire/render.hpp>

namespace mg_overview
{

class overview_shaders_t
{
  public:
    overview_shaders_t() = default;
    ~overview_shaders_t();

    overview_shaders_t(const overview_shaders_t&) = delete;
    overview_shaders_t& operator=(const overview_shaders_t&) = delete;

    // Must be called inside a valid GLES context (lazy-initialized on first draw).
    bool ensure_compiled();
    void free_resources();

    // Renders a textured quad (window or wallpaper) with anti-aliased SDF rounded corners,
    // soft drop shadow, crisp specular border, and optional hover/selection glow ring.
    void draw_rounded_texture(
        const wf::render_target_t& target,
        const wf::region_t& damage,
        const wf::gles_texture_t& tex,
        const frect_t& rect,
        float radius_px,
        float alpha,
        const glm::vec4& border_color,
        float border_width_px,
        float shadow_strength,
        float shadow_pad_px);

    // Renders the blurred & tinted overview wallpaper backdrop via a cached
    // half-res 2-pass separable Gaussian blur (smooth across all radii, zero ringing).
    void draw_blurred_backdrop(
        const wf::render_target_t& target,
        const wf::region_t& damage,
        const wf::gles_texture_t& bg_tex,
        const frect_t& output_rect,
        float blur_amount,
        const glm::vec4& scrim_color);

    // Invalidates the cached blurred wallpaper FBO (call when bg_buf is updated or freed).
    void invalidate_backdrop_blur();

    // Renders a procedural anti-aliased SDF rounded glass panel (strip bar, workspace frame, '+' card).
    void draw_rounded_panel(
        const wf::render_target_t& target,
        const wf::region_t& damage,
        const frect_t& rect,
        float radius_px,
        const glm::vec4& fill_color,
        const glm::vec4& border_color,
        float border_width_px,
        float shadow_strength,
        float shadow_pad_px);

    // Renders a live Liquid Glass panel using the shared GLES 3.00 ES shader pass.
    void draw_liquid_glass_panel(
        const wf::render_target_t& target,
        const wf::region_t& damage,
        const mg_glass::card_params_t& card);

  private:
    struct blur_fbo_t
    {
        GLuint fbo = 0;
        GLuint tex = 0;
        int w = 0;
        int h = 0;
    };

    bool ensure_blur_fbo(blur_fbo_t& slot, int w, int h);
    void free_blur_fbo(blur_fbo_t& slot);
    bool run_separable_gaussian(
        const wf::gles_texture_t& bg_tex,
        int bw,
        int bh,
        float sigma_texels);
    void draw_backdrop_quad(
        const wf::render_target_t& target,
        const wf::region_t& damage,
        const wf::gles_texture_t& tex,
        const frect_t& output_rect,
        const glm::vec4& scrim_color,
        float alpha);

    bool compiled = false;
    OpenGL::program_t rounded_tex_prog;
    OpenGL::program_t backdrop_down_prog;
    OpenGL::program_t backdrop_comp_prog;
    OpenGL::program_t panel_prog;
    mg_glass::liquid_glass_renderer_t liquid_glass;

    // GLES 3.00 ES 1D separable Gaussian pass resources
    GLuint gaussian_prog = 0;
    GLuint blur_vao = 0;
    GLuint blur_vbo = 0;
    GLint loc_g_tex = -1;
    GLint loc_g_step = -1;
    GLint loc_g_w0 = -1;
    GLint loc_g_pairs = -1;
    GLint loc_g_offsets = -1;
    GLint loc_g_weights = -1;

    blur_fbo_t blur_fbo_a{};
    blur_fbo_t blur_fbo_b{};

    bool blur_cache_valid = false;
    GLuint cached_bg_tex_id = 0;
    int cached_blur_w = 0;
    int cached_blur_h = 0;
    float cached_blur_sigma = -1.0f;
};

} // namespace mg_overview
