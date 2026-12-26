#include "shader.hpp"
#include <algorithm>
#include <cmath>
#include <string>

namespace mg_switcher
{

namespace
{
const std::string VERTEX_SRC = R"(
#version 100
attribute highp vec2 position;
attribute highp vec2 uvPosition;
varying highp vec2 uvpos;
varying highp vec2 screen_pos;
uniform mat4 MVP;

void main() {
    gl_Position = MVP * vec4(position.xy, 0.0, 1.0);
    uvpos = uvPosition;
    screen_pos = position.xy;
}
)";

// Anti-aliased SDF rounded-corner window card + soft drop shadow + crisp glass border + horizontal edge fade.
const std::string ROUNDED_TEX_FRAG_SRC = R"(
#version 100
@builtin_ext@
@builtin@

precision highp float;
varying highp vec2 uvpos;
varying highp vec2 screen_pos;

uniform vec2  u_size;
uniform float u_pad;
uniform float u_radius;
uniform float u_alpha;
uniform vec4  u_border_color;
uniform float u_border_width;
uniform float u_shadow_str;
uniform vec2  u_clip_x;
uniform float u_clip_fade;

float sd_rounded_box(vec2 p, vec2 b, float r) {
    vec2 q = abs(p) - b + vec2(r);
    return min(max(q.x, q.y), 0.0) + length(max(q, 0.0)) - r;
}

void main() {
    float clip_a = 1.0;
    if (u_clip_fade > 0.5) {
        float left_a  = smoothstep(u_clip_x.x, u_clip_x.x + u_clip_fade, screen_pos.x);
        float right_a = 1.0 - smoothstep(u_clip_x.y - u_clip_fade, u_clip_x.y, screen_pos.x);
        clip_a = left_a * right_a;
    } else {
        if (screen_pos.x < u_clip_x.x || screen_pos.x > u_clip_x.y) {
            discard;
        }
    }
    if (clip_a <= 0.001) {
        discard;
    }

    vec2 total_size = u_size + vec2(u_pad * 2.0);
    vec2 local_px   = uvpos * total_size - vec2(u_pad);
    vec2 half_sz    = u_size * 0.5;
    float r         = clamp(u_radius, 0.0, min(half_sz.x, half_sz.y));

    vec2 p = local_px - half_sz;
    float dist = sd_rounded_box(p, half_sz, r);

    float aa = 0.85;
    float inside = 1.0 - smoothstep(-aa * 0.5, aa * 0.5, dist);

    vec2 sp = p - vec2(0.0, min(u_pad * 0.28, 6.0));
    float sdist = sd_rounded_box(sp, half_sz, r);
    float blur_r = max(2.0, u_pad * 0.72);
    float shadow_falloff = exp(-max(sdist, 0.0) * 2.4 / blur_r) * (1.0 - smoothstep(0.0, blur_r, sdist));
    float shadow_a = clamp(shadow_falloff * u_shadow_str * 0.48, 0.0, 0.62) * (1.0 - inside);

    vec2 tex_uv = clamp(local_px / max(u_size, vec2(1.0)), vec2(0.0), vec2(1.0));
    vec4 tex = get_pixel(vec2(tex_uv.x, 1.0 - tex_uv.y));

    // Subtle top specular highlight along inner edge
    float top_sheen = smoothstep(half_sz.y * 0.2, -half_sz.y, p.y) * 0.05;
    tex.rgb += vec3(top_sheen) * tex.a;

    vec4 col = vec4(0.0, 0.0, 0.0, shadow_a);
    vec4 win = tex * inside;
    col = win + col * (1.0 - win.a);

    if (u_border_width > 0.01 && u_border_color.a > 0.001) {
        float bw = max(1.0, u_border_width);
        float outer_mask = 1.0 - smoothstep(-0.35, 0.65, dist - 0.35);
        float inner_mask = 1.0 - smoothstep(-0.45, 0.55, dist + bw);
        float ring = clamp(outer_mask - inner_mask, 0.0, 1.0);
        float ba = ring * u_border_color.a;
        vec4 bcol = vec4(u_border_color.rgb * ba, ba);
        col = bcol + col * (1.0 - bcol.a);
    }

    gl_FragColor = col * clamp(u_alpha * clip_a, 0.0, 1.0);
}
)";

// Frosted Material Glass floating overlay panel:
// Single-pass 13-tap disc blur of the live desktop texture clipped strictly inside the SDF rounded panel,
// layered with Material 3 surface tint, subtle top specular sheen, crisp glass border & drop shadow.
const std::string FROSTED_PANEL_FRAG_SRC = R"(
#version 100
@builtin_ext@
@builtin@

precision highp float;
varying highp vec2 uvpos;
varying highp vec2 screen_pos;

uniform vec2  u_size;
uniform float u_pad;
uniform float u_radius;
uniform vec2  u_screen_size;
uniform float u_blur;
uniform float u_alpha;
uniform vec4  u_fill_color;
uniform vec4  u_border_color;
uniform float u_border_width;
uniform float u_shadow_str;

float sd_rounded_box(vec2 p, vec2 b, float r) {
    vec2 q = abs(p) - b + vec2(r);
    return min(max(q.x, q.y), 0.0) + length(max(q, 0.0)) - r;
}

vec4 sample_bg(vec2 uv) {
    vec2 c = clamp(uv, vec2(0.002), vec2(0.998));
    return get_pixel(vec2(c.x, 1.0 - c.y));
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

    // Soft downward ambient drop shadow outside panel
    vec2 sp = p - vec2(0.0, min(u_pad * 0.28, 8.0));
    float sdist = sd_rounded_box(sp, half_sz, r);
    float blur_r = max(2.0, u_pad * 0.72);
    float shadow_falloff = exp(-max(sdist, 0.0) * 2.2 / blur_r) * (1.0 - smoothstep(0.0, blur_r, sdist));
    float shadow_a = clamp(shadow_falloff * u_shadow_str * 0.50, 0.0, 0.62) * (1.0 - inside);

    vec4 col = vec4(0.0, 0.0, 0.0, shadow_a);

    if (inside > 0.001) {
        vec2 bg_uv = screen_pos / max(u_screen_size, vec2(1.0));
        vec2 texel = 1.0 / max(u_screen_size, vec2(1.0));
        float br = max(0.0, u_blur);

        vec4 blurred = sample_bg(bg_uv) * 0.12;
        if (br > 0.25) {
            vec2 o1 = texel * br * 0.35;
            vec2 o2 = texel * br * 0.72;
            vec2 o3 = texel * br * 1.12;

            // Inner ring (4 taps, weight 0.30)
            blurred += sample_bg(bg_uv + vec2( o1.x,  0.0)) * 0.075;
            blurred += sample_bg(bg_uv + vec2(-o1.x,  0.0)) * 0.075;
            blurred += sample_bg(bg_uv + vec2( 0.0,  o1.y)) * 0.075;
            blurred += sample_bg(bg_uv + vec2( 0.0, -o1.y)) * 0.075;

            // Mid ring (8 taps at 0/45 deg, weight 0.36)
            blurred += sample_bg(bg_uv + vec2( o2.x,  0.0)) * 0.045;
            blurred += sample_bg(bg_uv + vec2(-o2.x,  0.0)) * 0.045;
            blurred += sample_bg(bg_uv + vec2( 0.0,  o2.y)) * 0.045;
            blurred += sample_bg(bg_uv + vec2( 0.0, -o2.y)) * 0.045;
            blurred += sample_bg(bg_uv + vec2( o2.x * 0.7071,  o2.y * 0.7071)) * 0.045;
            blurred += sample_bg(bg_uv + vec2(-o2.x * 0.7071,  o2.y * 0.7071)) * 0.045;
            blurred += sample_bg(bg_uv + vec2( o2.x * 0.7071, -o2.y * 0.7071)) * 0.045;
            blurred += sample_bg(bg_uv + vec2(-o2.x * 0.7071, -o2.y * 0.7071)) * 0.045;

            // Outer ring (8 taps interleaved at 22.5/67.5 deg, weight 0.22)
            blurred += sample_bg(bg_uv + vec2( o3.x * 0.9239,  o3.y * 0.3827)) * 0.0275;
            blurred += sample_bg(bg_uv + vec2(-o3.x * 0.9239,  o3.y * 0.3827)) * 0.0275;
            blurred += sample_bg(bg_uv + vec2( o3.x * 0.9239, -o3.y * 0.3827)) * 0.0275;
            blurred += sample_bg(bg_uv + vec2(-o3.x * 0.9239, -o3.y * 0.3827)) * 0.0275;
            blurred += sample_bg(bg_uv + vec2( o3.x * 0.3827,  o3.y * 0.9239)) * 0.0275;
            blurred += sample_bg(bg_uv + vec2(-o3.x * 0.3827,  o3.y * 0.9239)) * 0.0275;
            blurred += sample_bg(bg_uv + vec2( o3.x * 0.3827, -o3.y * 0.9239)) * 0.0275;
            blurred += sample_bg(bg_uv + vec2(-o3.x * 0.3827, -o3.y * 0.9239)) * 0.0275;
        } else {
            blurred = sample_bg(bg_uv);
        }

        // Composite translucent Material 3 tint over blurred desktop + subtle top sheen
        float sheen = smoothstep(half_sz.y, -half_sz.y, p.y) * 0.045;
        vec3 tinted = mix(blurred.rgb, u_fill_color.rgb, clamp(u_fill_color.a, 0.0, 1.0));
        tinted = clamp(tinted + vec3(sheen), vec3(0.0), vec3(1.0));

        vec4 panel_col = vec4(tinted * inside, inside);
        col = panel_col + col * (1.0 - panel_col.a);
    }

    if (u_border_width > 0.01 && u_border_color.a > 0.001) {
        float bw = max(1.0, u_border_width);
        float outer_mask = 1.0 - smoothstep(-0.35, 0.65, dist - 0.25);
        float inner_mask = 1.0 - smoothstep(-0.45, 0.55, dist + bw);
        float ring = clamp(outer_mask - inner_mask, 0.0, 1.0);
        float ba = ring * u_border_color.a;
        vec4 bcol = vec4(u_border_color.rgb * ba, ba);
        col = bcol + col * (1.0 - bcol.a);
    }

    gl_FragColor = col * clamp(u_alpha, 0.0, 1.0);
}
)";

// Pure procedural SDF rounded glass panel (used for sliding selection plate & fallback panel).
const std::string PANEL_FRAG_SRC = R"(
#version 100
precision highp float;
varying highp vec2 uvpos;
varying highp vec2 screen_pos;

uniform vec2  u_size;
uniform float u_pad;
uniform float u_radius;
uniform float u_alpha;
uniform vec4  u_fill_color;
uniform vec4  u_border_color;
uniform float u_border_width;
uniform float u_shadow_str;
uniform vec2  u_clip_x;
uniform float u_clip_fade;

float sd_rounded_box(vec2 p, vec2 b, float r) {
    vec2 q = abs(p) - b + vec2(r);
    return min(max(q.x, q.y), 0.0) + length(max(q, 0.0)) - r;
}

void main() {
    float clip_a = 1.0;
    if (u_clip_fade > 0.5) {
        float left_a  = smoothstep(u_clip_x.x, u_clip_x.x + u_clip_fade, screen_pos.x);
        float right_a = 1.0 - smoothstep(u_clip_x.y - u_clip_fade, u_clip_x.y, screen_pos.x);
        clip_a = left_a * right_a;
    } else {
        if (screen_pos.x < u_clip_x.x || screen_pos.x > u_clip_x.y) {
            discard;
        }
    }
    if (clip_a <= 0.001) {
        discard;
    }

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

    gl_FragColor = col * clamp(u_alpha * clip_a, 0.0, 1.0);
}
)";
} // namespace

switcher_shaders_t::~switcher_shaders_t()
{
    free_resources();
}

bool switcher_shaders_t::ensure_compiled()
{
    if (compiled)
    {
        return true;
    }

    rounded_tex_prog.compile(VERTEX_SRC, ROUNDED_TEX_FRAG_SRC);
    frosted_panel_prog.compile(VERTEX_SRC, FROSTED_PANEL_FRAG_SRC);
    GLuint panel_id = OpenGL::compile_program(VERTEX_SRC, PANEL_FRAG_SRC);
    panel_prog.set_simple(panel_id, wf::TEXTURE_TYPE_RGBA);
    compiled = true;
    return true;
}

void switcher_shaders_t::free_resources()
{
    if (!compiled)
    {
        return;
    }

    wf::gles::run_in_context_if_gles([&] {
        rounded_tex_prog.free_resources();
        frosted_panel_prog.free_resources();
        panel_prog.free_resources();
    });
    compiled = false;
}

void switcher_shaders_t::draw_rounded_texture(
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
    float clip_min_x,
    float clip_max_x,
    float clip_fade_px)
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
    rounded_tex_prog.uniform2f("u_clip_x", clip_min_x, clip_max_x);
    rounded_tex_prog.uniform1f("u_clip_fade", clip_fade_px);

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

void switcher_shaders_t::draw_frosted_panel(
    const wf::render_target_t& target,
    const wf::region_t& damage,
    const wf::gles_texture_t& backdrop_tex,
    const frect_t& rect,
    float screen_w,
    float screen_h,
    float radius_px,
    float blur_px,
    float alpha,
    const glm::vec4& fill_color,
    const glm::vec4& border_color,
    float border_width_px,
    float shadow_strength,
    float shadow_pad_px)
{
    if (rect.w < 1.0 || rect.h < 1.0 || alpha <= 0.001f || backdrop_tex.tex_id == 0)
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

    frosted_panel_prog.use(backdrop_tex.type);
    frosted_panel_prog.set_active_texture(backdrop_tex);
    frosted_panel_prog.uniformMatrix4f("MVP", ortho);
    frosted_panel_prog.uniform2f("u_size", static_cast<float>(rect.w), static_cast<float>(rect.h));
    frosted_panel_prog.uniform1f("u_pad", pad);
    frosted_panel_prog.uniform1f("u_radius", radius_px);
    frosted_panel_prog.uniform2f("u_screen_size", std::max(1.0f, screen_w), std::max(1.0f, screen_h));
    frosted_panel_prog.uniform1f("u_blur", blur_px);
    frosted_panel_prog.uniform1f("u_alpha", alpha);
    frosted_panel_prog.uniform4f("u_fill_color", fill_color);
    frosted_panel_prog.uniform4f("u_border_color", border_color);
    frosted_panel_prog.uniform1f("u_border_width", border_width_px);
    frosted_panel_prog.uniform1f("u_shadow_str", shadow_strength);

    frosted_panel_prog.attrib_pointer("position", 2, 0, verts);
    frosted_panel_prog.attrib_pointer("uvPosition", 2, 0, uvs);

    GL_CALL(glEnable(GL_SCISSOR_TEST));
    for (const auto& box : damage)
    {
        wf::gles::render_target_logic_scissor(target, wlr_box_from_pixman_box(box));
        GL_CALL(glDrawArrays(GL_TRIANGLE_FAN, 0, 4));
    }
    GL_CALL(glDisable(GL_SCISSOR_TEST));
    frosted_panel_prog.deactivate();
}

void switcher_shaders_t::draw_rounded_panel(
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
    float clip_min_x,
    float clip_max_x,
    float clip_fade_px)
{
    if (rect.w < 1.0 || rect.h < 1.0 || alpha <= 0.001f)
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
    panel_prog.uniform1f("u_alpha", alpha);
    panel_prog.uniform4f("u_fill_color", fill_color);
    panel_prog.uniform4f("u_border_color", border_color);
    panel_prog.uniform1f("u_border_width", border_width_px);
    panel_prog.uniform1f("u_shadow_str", shadow_strength);
    panel_prog.uniform2f("u_clip_x", clip_min_x, clip_max_x);
    panel_prog.uniform1f("u_clip_fade", clip_fade_px);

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

} // namespace mg_switcher
