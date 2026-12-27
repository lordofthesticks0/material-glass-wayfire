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

    // Renders the blurred & tinted overview wallpaper backdrop cleanly in a single pass.
    void draw_blurred_backdrop(
        const wf::render_target_t& target,
        const wf::region_t& damage,
        const wf::gles_texture_t& bg_tex,
        const frect_t& output_rect,
        float blur_amount,
        const glm::vec4& scrim_color);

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
    bool compiled = false;
    OpenGL::program_t rounded_tex_prog;
    OpenGL::program_t backdrop_blur_prog;
    OpenGL::program_t panel_prog;
    mg_glass::liquid_glass_renderer_t liquid_glass;
};

} // namespace mg_overview
