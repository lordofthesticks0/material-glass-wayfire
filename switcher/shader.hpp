#pragma once

#include "spring.hpp"
#include "../glass/shader.hpp"
#include <glm/mat4x4.hpp>
#include <glm/vec4.hpp>
#include <wayfire/opengl.hpp>
#include <wayfire/region.hpp>
#include <wayfire/render.hpp>

namespace mg_switcher
{

class switcher_shaders_t
{
  public:
    switcher_shaders_t() = default;
    ~switcher_shaders_t();

    switcher_shaders_t(const switcher_shaders_t&) = delete;
    switcher_shaders_t& operator=(const switcher_shaders_t&) = delete;

    bool ensure_compiled();
    void free_resources();

    // Renders a window thumbnail with anti-aliased SDF rounded corners, soft drop shadow,
    // crisp glass/accent border, and optional horizontal viewport clipping with soft edge fade.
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
        float shadow_pad_px,
        float clip_min_x = -1e6f,
        float clip_max_x = 1e6f,
        float clip_fade_px = 0.0f);

    // Renders the floating Material Glass overlay panel using the shared GLES 3.00 ES
    // live Liquid Glass shader (squircle, quarter-lens bezel refraction, dispersion,
    // gamma-weighted faceFrost, curved 3-point mirror, lighting & drop shadow).
    void draw_liquid_glass_panel(
        const wf::render_target_t& target,
        const wf::region_t& damage,
        const mg_glass::card_params_t& card);

    // Renders a procedural anti-aliased SDF rounded glass panel (selection highlight plate / fallback).
    void draw_rounded_panel(
        const wf::render_target_t& target,
        const wf::region_t& damage,
        const frect_t& rect,
        float radius_px,
        float alpha,
        const glm::vec4& fill_color,
        const glm::vec4& border_color,
        float border_width_px,
        float shadow_strength,
        float shadow_pad_px,
        float clip_min_x = -1e6f,
        float clip_max_x = 1e6f,
        float clip_fade_px = 0.0f);

  private:
    bool compiled = false;
    OpenGL::program_t rounded_tex_prog;
    OpenGL::program_t panel_prog;
    mg_glass::liquid_glass_renderer_t liquid_glass;
};

} // namespace mg_switcher
