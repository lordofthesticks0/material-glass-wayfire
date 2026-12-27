#include "shader.hpp"
#include <algorithm>
#include <cmath>
#include <string>

namespace mg_overview
{

namespace
{
const std::string VERTEX_SRC = R"(
#version 100
attribute highp vec2 position;
attribute highp vec2 uvPosition;
varying highp vec2 uvpos;
uniform mat4 MVP;

void main() {
    gl_Position = MVP * vec4(position.xy, 0.0, 1.0);
    uvpos = uvPosition;
}
)";

// Anti-aliased SDF rounded-corner window card + soft drop shadow + crisp glass border.
// Quad is expanded by `u_pad` around `u_size` so shadow renders seamlessly in one pass.
const std::string ROUNDED_TEX_FRAG_SRC = R"(
#version 100
@builtin_ext@
@builtin@

precision highp float;
varying highp vec2 uvpos;

uniform vec2  u_size;         // logical card width, height
uniform float u_pad;          // shadow padding around card in logical px
uniform float u_radius;       // corner radius in logical px
uniform float u_alpha;        // overall opacity
uniform vec4  u_border_color; // straight RGBA border color
uniform float u_border_width; // border thickness in logical px
uniform float u_shadow_str;   // shadow intensity 0..1

float sd_rounded_box(vec2 p, vec2 b, float r) {
    vec2 q = abs(p) - b + vec2(r);
    return min(max(q.x, q.y), 0.0) + length(max(q, 0.0)) - r;
}

void main() {
    vec2 total_size = u_size + vec2(u_pad * 2.0);
    vec2 local_px   = uvpos * total_size - vec2(u_pad);
    vec2 half_sz    = u_size * 0.5;
    float r         = clamp(u_radius, 0.0, min(half_sz.x, half_sz.y));

    vec2 p = local_px - half_sz;
    float dist = sd_rounded_box(p, half_sz, r);

    // Smooth 1px anti-aliased edge
    float aa = 0.85;
    float inside = 1.0 - smoothstep(-aa * 0.5, aa * 0.5, dist);

    // Soft downward-offset ambient drop shadow outside the rounded card
    vec2 sp = p - vec2(0.0, min(u_pad * 0.28, 7.0));
    float sdist = sd_rounded_box(sp, half_sz, r);
    float blur_r = max(2.0, u_pad * 0.72);
    float shadow_falloff = exp(-max(sdist, 0.0) * 2.4 / blur_r) * (1.0 - smoothstep(0.0, blur_r, sdist));
    float shadow_a = clamp(shadow_falloff * u_shadow_str * 0.48, 0.0, 0.65) * (1.0 - inside);

    // Sample window texture (already premultiplied RGBA from Wayfire; flip Y to match GL texture origin)
    vec2 tex_uv = clamp(local_px / max(u_size, vec2(1.0)), vec2(0.0), vec2(1.0));
    vec4 tex = get_pixel(vec2(tex_uv.x, 1.0 - tex_uv.y));

    // Subtle top specular highlight along the inner edge
    float top_sheen = smoothstep(half_sz.y * 0.2, -half_sz.y, p.y) * 0.05;
    tex.rgb += vec3(top_sheen) * tex.a;

    // Composite window over shadow (premultiplied)
    vec4 col = vec4(0.0, 0.0, 0.0, shadow_a);
    vec4 win = tex * inside;
    col = win + col * (1.0 - win.a);

    // Crisp inner/outer glass border ring
    if (u_border_width > 0.01 && u_border_color.a > 0.001) {
        float bw = max(1.0, u_border_width);
        float outer_mask = 1.0 - smoothstep(-0.35, 0.65, dist - 0.35);
        float inner_mask = 1.0 - smoothstep(-0.45, 0.55, dist + bw);
        float ring = clamp(outer_mask - inner_mask, 0.0, 1.0);
        float ba = ring * u_border_color.a;
        vec4 bcol = vec4(u_border_color.rgb * ba, ba);
        col = bcol + col * (1.0 - bcol.a);
    }

    gl_FragColor = col * clamp(u_alpha, 0.0, 1.0);
}
)";

// Lush single-pass 13-tap disc blur + Material Glass scrim over wallpaper texture.
const std::string BACKDROP_BLUR_FRAG_SRC = R"(
#version 100
@builtin_ext@
@builtin@

precision highp float;
varying highp vec2 uvpos;

uniform vec2  u_texel;   // 1.0 / output_size
uniform float u_blur;    // blur radius in px
uniform vec4  u_scrim;   // straight RGBA tint scrim

vec4 sample_clamped(vec2 uv) {
    vec2 c = clamp(uv, vec2(0.001), vec2(0.999));
    return get_pixel(vec2(c.x, 1.0 - c.y));
}

void main() {
    float r = max(0.0, u_blur);
    vec4 sum = sample_clamped(uvpos) * 0.12;

    if (r > 0.25) {
        vec2 o1 = u_texel * r * 0.35;
        vec2 o2 = u_texel * r * 0.72;
        vec2 o3 = u_texel * r * 1.12;

        // Inner ring (4 taps, weight 0.30)
        sum += sample_clamped(uvpos + vec2( o1.x,  0.0)) * 0.075;
        sum += sample_clamped(uvpos + vec2(-o1.x,  0.0)) * 0.075;
        sum += sample_clamped(uvpos + vec2( 0.0,  o1.y)) * 0.075;
        sum += sample_clamped(uvpos + vec2( 0.0, -o1.y)) * 0.075;

        // Mid ring (8 taps at 0/45 deg, weight 0.36)
        sum += sample_clamped(uvpos + vec2( o2.x,  0.0)) * 0.045;
        sum += sample_clamped(uvpos + vec2(-o2.x,  0.0)) * 0.045;
        sum += sample_clamped(uvpos + vec2( 0.0,  o2.y)) * 0.045;
        sum += sample_clamped(uvpos + vec2( 0.0, -o2.y)) * 0.045;
        sum += sample_clamped(uvpos + vec2( o2.x * 0.7071,  o2.y * 0.7071)) * 0.045;
        sum += sample_clamped(uvpos + vec2(-o2.x * 0.7071,  o2.y * 0.7071)) * 0.045;
        sum += sample_clamped(uvpos + vec2( o2.x * 0.7071, -o2.y * 0.7071)) * 0.045;
        sum += sample_clamped(uvpos + vec2(-o2.x * 0.7071, -o2.y * 0.7071)) * 0.045;

        // Outer ring (8 taps interleaved at 22.5/67.5 deg, weight 0.22)
        sum += sample_clamped(uvpos + vec2( o3.x * 0.9239,  o3.y * 0.3827)) * 0.0275;
        sum += sample_clamped(uvpos + vec2(-o3.x * 0.9239,  o3.y * 0.3827)) * 0.0275;
        sum += sample_clamped(uvpos + vec2( o3.x * 0.9239, -o3.y * 0.3827)) * 0.0275;
        sum += sample_clamped(uvpos + vec2(-o3.x * 0.9239, -o3.y * 0.3827)) * 0.0275;
        sum += sample_clamped(uvpos + vec2( o3.x * 0.3827,  o3.y * 0.9239)) * 0.0275;
        sum += sample_clamped(uvpos + vec2(-o3.x * 0.3827,  o3.y * 0.9239)) * 0.0275;
        sum += sample_clamped(uvpos + vec2( o3.x * 0.3827, -o3.y * 0.9239)) * 0.0275;
        sum += sample_clamped(uvpos + vec2(-o3.x * 0.3827, -o3.y * 0.9239)) * 0.0275;
    } else {
        sum = sample_clamped(uvpos);
    }

    // Blend tint scrim (premultiplied output, fully opaque background)
    vec3 rgb = mix(sum.rgb, u_scrim.rgb, clamp(u_scrim.a, 0.0, 1.0));
    gl_FragColor = vec4(rgb, 1.0);
}
)";

// Pure procedural SDF rounded glass panel shader (no texture required).
const std::string PANEL_FRAG_SRC = R"(
#version 100
precision highp float;
varying highp vec2 uvpos;

uniform vec2  u_size;
uniform float u_pad;
uniform float u_radius;
uniform vec4  u_fill_color;
uniform vec4  u_border_color;
uniform float u_border_width;
uniform float u_shadow_str;

float sd_rounded_box(vec2 p, vec2 b, float r) {
    vec2 q = abs(p) - b + vec2(r);
    return min(max(q.x, q.y), 0.0) + length(max(q, 0.0)) - r;
}

void main() {
    vec2 total_size = u_size + vec2(u_pad * 2.0);
    vec2 local_px   = uvpos * total_size - vec2(u_pad);
    vec2 half_sz    = u_size * 0.5;
    float r         = clamp(u_radius, 0.0, min(half_sz.x, half_sz.y));

    vec2 p = local_px - half_sz;
    float dist = sd_rounded_box(p, half_sz, r);

    float aa = 0.85;
    float inside = 1.0 - smoothstep(-aa * 0.5, aa * 0.5, dist);

    vec2 sp = p - vec2(0.0, min(u_pad * 0.25, 5.0));
    float sdist = sd_rounded_box(sp, half_sz, r);
    float blur_r = max(2.0, u_pad * 0.72);
    float shadow_falloff = exp(-max(sdist, 0.0) * 2.5 / blur_r) * (1.0 - smoothstep(0.0, blur_r, sdist));
    float shadow_a = clamp(shadow_falloff * u_shadow_str * 0.42, 0.0, 0.55) * (1.0 - inside);

    vec4 col = vec4(0.0, 0.0, 0.0, shadow_a);

    float fa = inside * u_fill_color.a;
    // Gentle top-to-bottom glass sheen lift
    float sheen = smoothstep(half_sz.y, -half_sz.y, p.y) * 0.04;
    vec3 frgb = clamp(u_fill_color.rgb + vec3(sheen), vec3(0.0), vec3(1.0));
    vec4 fcol = vec4(frgb * fa, fa);
    col = fcol + col * (1.0 - fcol.a);

    if (u_border_width > 0.01 && u_border_color.a > 0.001) {
        float bw = max(1.0, u_border_width);
        float outer_mask = 1.0 - smoothstep(-0.35, 0.65, dist - 0.25);
        float inner_mask = 1.0 - smoothstep(-0.45, 0.55, dist + bw);
        float ring = clamp(outer_mask - inner_mask, 0.0, 1.0);
        float ba = ring * u_border_color.a;
        vec4 bcol = vec4(u_border_color.rgb * ba, ba);
        col = bcol + col * (1.0 - bcol.a);
    }

    gl_FragColor = col;
}
)";
} // namespace

overview_shaders_t::~overview_shaders_t()
{
    free_resources();
}

bool overview_shaders_t::ensure_compiled()
{
    if (compiled)
    {
        return true;
    }

    rounded_tex_prog.compile(VERTEX_SRC, ROUNDED_TEX_FRAG_SRC);
    backdrop_blur_prog.compile(VERTEX_SRC, BACKDROP_BLUR_FRAG_SRC);
    GLuint panel_id = OpenGL::compile_program(VERTEX_SRC, PANEL_FRAG_SRC);
    panel_prog.set_simple(panel_id, wf::TEXTURE_TYPE_RGBA);
    liquid_glass.ensure_compiled();
    compiled = true;
    return true;
}

void overview_shaders_t::free_resources()
{
    if (!compiled)
    {
        return;
    }

    wf::gles::run_in_context_if_gles([&] {
        rounded_tex_prog.free_resources();
        backdrop_blur_prog.free_resources();
        panel_prog.free_resources();
    });
    liquid_glass.free_resources();
    compiled = false;
}

void overview_shaders_t::draw_liquid_glass_panel(
    const wf::render_target_t& target,
    const wf::region_t& damage,
    const mg_glass::card_params_t& card)
{
    ensure_compiled();
    liquid_glass.draw_card_from_target(target, damage, card);
}

void overview_shaders_t::draw_rounded_texture(
    const wf::render_target_t& target,
    const wf::region_t& damage,
    const wf::gles_texture_t& tex,
    const frect_t& rect,
    float radius_px,
    float alpha,
    const glm::vec4& border_color,
    float border_width_px,
    float shadow_strength,
    float shadow_pad_px)
{
    if (rect.w < 1.0 || rect.h < 1.0 || alpha <= 0.001f || tex.tex_id == 0)
    {
        return;
    }

    ensure_compiled();

    const float pad = std::max(0.0f, shadow_pad_px);
    const float x1 = static_cast<float>(rect.x) - pad;
    const float y1 = static_cast<float>(rect.y) - pad;
    const float x2 = static_cast<float>(rect.x + rect.w) + pad;
    const float y2 = static_cast<float>(rect.y + rect.h) + pad;

    const float verts[8] = {
        x1, y1,
        x2, y1,
        x2, y2,
        x1, y2,
    };
    const float uvs[8] = {
        0.0f, 0.0f,
        1.0f, 0.0f,
        1.0f, 1.0f,
        0.0f, 1.0f,
    };

    glm::mat4 ortho = wf::gles::render_target_orthographic_projection(target);

    rounded_tex_prog.use(tex.type);
    rounded_tex_prog.set_active_texture(tex);
    rounded_tex_prog.uniformMatrix4f("MVP", ortho);
    rounded_tex_prog.uniform2f("u_size", static_cast<float>(rect.w), static_cast<float>(rect.h));
    rounded_tex_prog.uniform1f("u_pad", pad);
    rounded_tex_prog.uniform1f("u_radius", radius_px);
    rounded_tex_prog.uniform1f("u_alpha", alpha);
    rounded_tex_prog.uniform4f("u_border_color", border_color);
    rounded_tex_prog.uniform1f("u_border_width", border_width_px);
    rounded_tex_prog.uniform1f("u_shadow_str", shadow_strength);

    rounded_tex_prog.attrib_pointer("position", 2, 0, verts);
    rounded_tex_prog.attrib_pointer("uvPosition", 2, 0, uvs);

    GL_CALL(glEnable(GL_SCISSOR_TEST));
    for (const auto& box : damage)
    {
        wf::gles::render_target_logic_scissor(target, wlr_box_from_pixman_box(box));
        GL_CALL(glDrawArrays(GL_TRIANGLE_FAN, 0, 4));
    }
    GL_CALL(glDisable(GL_SCISSOR_TEST));
    rounded_tex_prog.deactivate();
}

void overview_shaders_t::draw_blurred_backdrop(
    const wf::render_target_t& target,
    const wf::region_t& damage,
    const wf::gles_texture_t& bg_tex,
    const frect_t& output_rect,
    float blur_amount,
    const glm::vec4& scrim_color)
{
    if (output_rect.w < 1.0 || output_rect.h < 1.0 || bg_tex.tex_id == 0)
    {
        return;
    }

    ensure_compiled();

    const float x1 = static_cast<float>(output_rect.x);
    const float y1 = static_cast<float>(output_rect.y);
    const float x2 = static_cast<float>(output_rect.x + output_rect.w);
    const float y2 = static_cast<float>(output_rect.y + output_rect.h);

    const float verts[8] = {
        x1, y1,
        x2, y1,
        x2, y2,
        x1, y2,
    };
    const float uvs[8] = {
        0.0f, 0.0f,
        1.0f, 0.0f,
        1.0f, 1.0f,
        0.0f, 1.0f,
    };

    glm::mat4 ortho = wf::gles::render_target_orthographic_projection(target);

    backdrop_blur_prog.use(bg_tex.type);
    backdrop_blur_prog.set_active_texture(bg_tex);
    backdrop_blur_prog.uniformMatrix4f("MVP", ortho);
    backdrop_blur_prog.uniform2f("u_texel",
        1.0f / std::max(1.0f, static_cast<float>(output_rect.w)),
        1.0f / std::max(1.0f, static_cast<float>(output_rect.h)));
    backdrop_blur_prog.uniform1f("u_blur", blur_amount);
    backdrop_blur_prog.uniform4f("u_scrim", scrim_color);

    backdrop_blur_prog.attrib_pointer("position", 2, 0, verts);
    backdrop_blur_prog.attrib_pointer("uvPosition", 2, 0, uvs);

    GL_CALL(glEnable(GL_SCISSOR_TEST));
    for (const auto& box : damage)
    {
        wf::gles::render_target_logic_scissor(target, wlr_box_from_pixman_box(box));
        GL_CALL(glDrawArrays(GL_TRIANGLE_FAN, 0, 4));
    }
    GL_CALL(glDisable(GL_SCISSOR_TEST));
    backdrop_blur_prog.deactivate();
}

void overview_shaders_t::draw_rounded_panel(
    const wf::render_target_t& target,
    const wf::region_t& damage,
    const frect_t& rect,
    float radius_px,
    const glm::vec4& fill_color,
    const glm::vec4& border_color,
    float border_width_px,
    float shadow_strength,
    float shadow_pad_px)
{
    if (rect.w < 1.0 || rect.h < 1.0)
    {
        return;
    }

    ensure_compiled();

    const float pad = std::max(0.0f, shadow_pad_px);
    const float x1 = static_cast<float>(rect.x) - pad;
    const float y1 = static_cast<float>(rect.y) - pad;
    const float x2 = static_cast<float>(rect.x + rect.w) + pad;
    const float y2 = static_cast<float>(rect.y + rect.h) + pad;

    const float verts[8] = {
        x1, y1,
        x2, y1,
        x2, y2,
        x1, y2,
    };
    const float uvs[8] = {
        0.0f, 0.0f,
        1.0f, 0.0f,
        1.0f, 1.0f,
        0.0f, 1.0f,
    };

    glm::mat4 ortho = wf::gles::render_target_orthographic_projection(target);

    panel_prog.use(wf::TEXTURE_TYPE_RGBA);
    panel_prog.uniformMatrix4f("MVP", ortho);
    panel_prog.uniform2f("u_size", static_cast<float>(rect.w), static_cast<float>(rect.h));
    panel_prog.uniform1f("u_pad", pad);
    panel_prog.uniform1f("u_radius", radius_px);
    panel_prog.uniform4f("u_fill_color", fill_color);
    panel_prog.uniform4f("u_border_color", border_color);
    panel_prog.uniform1f("u_border_width", border_width_px);
    panel_prog.uniform1f("u_shadow_str", shadow_strength);

    panel_prog.attrib_pointer("position", 2, 0, verts);
    panel_prog.attrib_pointer("uvPosition", 2, 0, uvs);

    GL_CALL(glEnable(GL_SCISSOR_TEST));
    for (const auto& box : damage)
    {
        wf::gles::render_target_logic_scissor(target, wlr_box_from_pixman_box(box));
        GL_CALL(glDrawArrays(GL_TRIANGLE_FAN, 0, 4));
    }
    GL_CALL(glDisable(GL_SCISSOR_TEST));
    panel_prog.deactivate();
}

} // namespace mg_overview
