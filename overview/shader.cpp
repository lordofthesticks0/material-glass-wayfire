#include "shader.hpp"
#include <algorithm>
#include <array>
#include <cmath>
#include <string>
#include <wayfire/debug.hpp>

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

// 4-tap area-averaged downsample (samples at +/-0.25 dst texel for clean pre-filtering across 1x..2x DPI).
const std::string BACKDROP_DOWN_FRAG_SRC = R"(
#version 100
@builtin_ext@
@builtin@

precision highp float;
varying highp vec2 uvpos;

uniform vec2 u_quarter_texel; // 0.25 / dst_size

vec4 sample_clamped(vec2 uv) {
    return get_pixel(clamp(uv, vec2(0.0005), vec2(0.9995)));
}

void main() {
    vec2 q = u_quarter_texel;
    vec4 sum = sample_clamped(uvpos + vec2(-q.x, -q.y));
    sum += sample_clamped(uvpos + vec2( q.x, -q.y));
    sum += sample_clamped(uvpos + vec2(-q.x,  q.y));
    sum += sample_clamped(uvpos + vec2( q.x,  q.y));
    gl_FragColor = vec4((sum * 0.25).rgb, 1.0);
}
)";

// Clean single-tap backdrop composite with Material Glass scrim & optional alpha blend.
const std::string BACKDROP_COMP_FRAG_SRC = R"(
#version 100
@builtin_ext@
@builtin@

precision highp float;
varying highp vec2 uvpos;

uniform vec4  u_scrim; // straight RGBA tint scrim
uniform float u_alpha; // composite opacity (premultiplied output)

void main() {
    vec2 c = clamp(uvpos, vec2(0.0005), vec2(0.9995));
    vec4 src = get_pixel(vec2(c.x, 1.0 - c.y));
    vec3 rgb = mix(src.rgb, u_scrim.rgb, clamp(u_scrim.a, 0.0, 1.0));
    float a = clamp(u_alpha, 0.0, 1.0);
    gl_FragColor = vec4(rgb * a, a);
}
)";

// GLES 3.00 ES 1D separable Gaussian blur with CPU-precomputed bilinear tap pairs.
const char *GAUSSIAN_1D_VERT_ES3 = R"(#version 300 es
precision highp float;
layout(location = 0) in vec2 a_pos;
layout(location = 1) in vec2 a_uv;
out vec2 v_uv;
void main() {
    gl_Position = vec4(a_pos, 0.0, 1.0);
    v_uv = a_uv;
}
)";

constexpr int MAX_GAUSS_PAIRS = 16;

const char *GAUSSIAN_1D_FRAG_ES3 = R"(#version 300 es
precision highp float;
in vec2 v_uv;
out vec4 fragColor;

uniform sampler2D u_tex;
uniform vec2  u_step;        // (1/w, 0) for horizontal or (0, 1/h) for vertical
uniform float u_w0;          // center weight
uniform int   u_pairs;       // number of symmetric bilinear tap pairs (0..16)
uniform float u_offsets[16]; // tap offsets in texels
uniform float u_weights[16]; // combined pair weights

void main() {
    vec3 sum = texture(u_tex, v_uv).rgb * u_w0;
    for (int i = 0; i < 16; ++i) {
        if (i >= u_pairs) break;
        vec2 d = u_step * u_offsets[i];
        sum += (texture(u_tex, clamp(v_uv + d, vec2(0.0005), vec2(0.9995))).rgb +
                texture(u_tex, clamp(v_uv - d, vec2(0.0005), vec2(0.9995))).rgb) * u_weights[i];
    }
    fragColor = vec4(sum, 1.0);
}
)";

// Saves and restores all GLES state mutated by our offscreen separable blur passes.
struct gl_state_guard_t
{
    GLint draw_fbo = 0;
    GLint read_fbo = 0;
    GLint viewport[4] = {0, 0, 0, 0};
    GLint scissor_box[4] = {0, 0, 0, 0};
    GLboolean scissor_enabled = GL_FALSE;
    GLboolean blend_enabled = GL_FALSE;
    GLint blend_src_rgb = GL_ONE;
    GLint blend_dst_rgb = GL_ONE_MINUS_SRC_ALPHA;
    GLint blend_src_a = GL_ONE;
    GLint blend_dst_a = GL_ONE_MINUS_SRC_ALPHA;
    GLint active_tex = GL_TEXTURE0;
    GLint tex0 = 0;
    GLint program = 0;
    GLint vao = 0;
    GLint array_buf = 0;

    gl_state_guard_t()
    {
        glGetIntegerv(GL_DRAW_FRAMEBUFFER_BINDING, &draw_fbo);
        glGetIntegerv(GL_READ_FRAMEBUFFER_BINDING, &read_fbo);
        glGetIntegerv(GL_VIEWPORT, viewport);
        glGetIntegerv(GL_SCISSOR_BOX, scissor_box);
        scissor_enabled = glIsEnabled(GL_SCISSOR_TEST);
        blend_enabled = glIsEnabled(GL_BLEND);
        glGetIntegerv(GL_BLEND_SRC_RGB, &blend_src_rgb);
        glGetIntegerv(GL_BLEND_DST_RGB, &blend_dst_rgb);
        glGetIntegerv(GL_BLEND_SRC_ALPHA, &blend_src_a);
        glGetIntegerv(GL_BLEND_DST_ALPHA, &blend_dst_a);
        glGetIntegerv(GL_ACTIVE_TEXTURE, &active_tex);
        glActiveTexture(GL_TEXTURE0);
        glGetIntegerv(GL_TEXTURE_BINDING_2D, &tex0);
        glActiveTexture(active_tex);
        glGetIntegerv(GL_CURRENT_PROGRAM, &program);
        glGetIntegerv(GL_VERTEX_ARRAY_BINDING, &vao);
        glGetIntegerv(GL_ARRAY_BUFFER_BINDING, &array_buf);
    }

    ~gl_state_guard_t()
    {
        glBindVertexArray(static_cast<GLuint>(vao));
        glBindBuffer(GL_ARRAY_BUFFER, static_cast<GLuint>(array_buf));
        glUseProgram(static_cast<GLuint>(program));
        glActiveTexture(GL_TEXTURE0);
        glBindTexture(GL_TEXTURE_2D, static_cast<GLuint>(tex0));
        glActiveTexture(static_cast<GLenum>(active_tex));
        glBindFramebuffer(GL_DRAW_FRAMEBUFFER, static_cast<GLuint>(draw_fbo));
        glBindFramebuffer(GL_READ_FRAMEBUFFER, static_cast<GLuint>(read_fbo));
        glViewport(viewport[0], viewport[1], viewport[2], viewport[3]);
        glScissor(scissor_box[0], scissor_box[1], scissor_box[2], scissor_box[3]);
        if (scissor_enabled) glEnable(GL_SCISSOR_TEST);
        else glDisable(GL_SCISSOR_TEST);
        if (blend_enabled) glEnable(GL_BLEND);
        else glDisable(GL_BLEND);
        glBlendFuncSeparate(
            static_cast<GLenum>(blend_src_rgb),
            static_cast<GLenum>(blend_dst_rgb),
            static_cast<GLenum>(blend_src_a),
            static_cast<GLenum>(blend_dst_a));
    }
};

GLuint compile_es3_shader(GLenum type, const char *src)
{
    GLuint sh = glCreateShader(type);
    glShaderSource(sh, 1, &src, nullptr);
    glCompileShader(sh);
    GLint ok = 0;
    glGetShaderiv(sh, GL_COMPILE_STATUS, &ok);
    if (!ok)
    {
        GLint len = 0;
        glGetShaderiv(sh, GL_INFO_LOG_LENGTH, &len);
        std::string log(static_cast<size_t>(std::max(1, len)), '\0');
        glGetShaderInfoLog(sh, len, nullptr, log.data());
        LOGE("mg-overview: gaussian shader compile error: ", log);
        glDeleteShader(sh);
        return 0;
    }
    return sh;
}

GLuint link_es3_program(const char *vert_src, const char *frag_src)
{
    GLuint vs = compile_es3_shader(GL_VERTEX_SHADER, vert_src);
    if (!vs) return 0;
    GLuint fs = compile_es3_shader(GL_FRAGMENT_SHADER, frag_src);
    if (!fs)
    {
        glDeleteShader(vs);
        return 0;
    }
    GLuint prog = glCreateProgram();
    glAttachShader(prog, vs);
    glAttachShader(prog, fs);
    glLinkProgram(prog);
    glDeleteShader(vs);
    glDeleteShader(fs);

    GLint ok = 0;
    glGetProgramiv(prog, GL_LINK_STATUS, &ok);
    if (!ok)
    {
        GLint len = 0;
        glGetProgramiv(prog, GL_INFO_LOG_LENGTH, &len);
        std::string log(static_cast<size_t>(std::max(1, len)), '\0');
        glGetProgramInfoLog(prog, len, nullptr, log.data());
        LOGE("mg-overview: gaussian program link error: ", log);
        glDeleteProgram(prog);
        return 0;
    }
    return prog;
}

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
    backdrop_down_prog.compile(VERTEX_SRC, BACKDROP_DOWN_FRAG_SRC);
    backdrop_comp_prog.compile(VERTEX_SRC, BACKDROP_COMP_FRAG_SRC);
    GLuint panel_id = OpenGL::compile_program(VERTEX_SRC, PANEL_FRAG_SRC);
    panel_prog.set_simple(panel_id, wf::TEXTURE_TYPE_RGBA);

    gaussian_prog = link_es3_program(GAUSSIAN_1D_VERT_ES3, GAUSSIAN_1D_FRAG_ES3);
    if (gaussian_prog)
    {
        loc_g_tex = glGetUniformLocation(gaussian_prog, "u_tex");
        loc_g_step = glGetUniformLocation(gaussian_prog, "u_step");
        loc_g_w0 = glGetUniformLocation(gaussian_prog, "u_w0");
        loc_g_pairs = glGetUniformLocation(gaussian_prog, "u_pairs");
        loc_g_offsets = glGetUniformLocation(gaussian_prog, "u_offsets[0]");
        loc_g_weights = glGetUniformLocation(gaussian_prog, "u_weights[0]");

        gl_state_guard_t guard;
        static constexpr float fs_quad[16] = {
            -1.0f, -1.0f, 0.0f, 0.0f,
             1.0f, -1.0f, 1.0f, 0.0f,
             1.0f,  1.0f, 1.0f, 1.0f,
            -1.0f,  1.0f, 0.0f, 1.0f,
        };
        glGenVertexArrays(1, &blur_vao);
        glGenBuffers(1, &blur_vbo);
        glBindVertexArray(blur_vao);
        glBindBuffer(GL_ARRAY_BUFFER, blur_vbo);
        glBufferData(GL_ARRAY_BUFFER, sizeof(fs_quad), fs_quad, GL_STATIC_DRAW);
        glEnableVertexAttribArray(0);
        glVertexAttribPointer(0, 2, GL_FLOAT, GL_FALSE, 4 * sizeof(float), reinterpret_cast<void*>(0));
        glEnableVertexAttribArray(1);
        glVertexAttribPointer(1, 2, GL_FLOAT, GL_FALSE, 4 * sizeof(float), reinterpret_cast<void*>(2 * sizeof(float)));
    }

    liquid_glass.ensure_compiled();
    compiled = true;
    return true;
}

void overview_shaders_t::free_blur_fbo(blur_fbo_t& slot)
{
    if (slot.fbo) { glDeleteFramebuffers(1, &slot.fbo); slot.fbo = 0; }
    if (slot.tex) { glDeleteTextures(1, &slot.tex); slot.tex = 0; }
    slot.w = 0;
    slot.h = 0;
}

bool overview_shaders_t::ensure_blur_fbo(blur_fbo_t& slot, int w, int h)
{
    w = std::max(1, w);
    h = std::max(1, h);
    if (slot.fbo && slot.tex && slot.w == w && slot.h == h)
    {
        return true;
    }

    free_blur_fbo(slot);

    glGenTextures(1, &slot.tex);
    glBindTexture(GL_TEXTURE_2D, slot.tex);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_LINEAR);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_LINEAR);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_S, GL_CLAMP_TO_EDGE);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_T, GL_CLAMP_TO_EDGE);
    glTexImage2D(GL_TEXTURE_2D, 0, GL_RGBA, w, h, 0, GL_RGBA, GL_UNSIGNED_BYTE, nullptr);

    glGenFramebuffers(1, &slot.fbo);
    glBindFramebuffer(GL_FRAMEBUFFER, slot.fbo);
    glFramebufferTexture2D(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_TEXTURE_2D, slot.tex, 0);

    if (glCheckFramebufferStatus(GL_FRAMEBUFFER) != GL_FRAMEBUFFER_COMPLETE)
    {
        free_blur_fbo(slot);
        return false;
    }

    slot.w = w;
    slot.h = h;
    return true;
}

void overview_shaders_t::invalidate_backdrop_blur()
{
    blur_cache_valid = false;
    cached_bg_tex_id = 0;
    cached_blur_sigma = -1.0f;
}

void overview_shaders_t::free_resources()
{
    if (!compiled)
    {
        return;
    }

    wf::gles::run_in_context_if_gles([&] {
        rounded_tex_prog.free_resources();
        backdrop_down_prog.free_resources();
        backdrop_comp_prog.free_resources();
        panel_prog.free_resources();
        free_blur_fbo(blur_fbo_a);
        free_blur_fbo(blur_fbo_b);
        if (blur_vao) { glDeleteVertexArrays(1, &blur_vao); blur_vao = 0; }
        if (blur_vbo) { glDeleteBuffers(1, &blur_vbo); blur_vbo = 0; }
        if (gaussian_prog) { glDeleteProgram(gaussian_prog); gaussian_prog = 0; }
    });
    invalidate_backdrop_blur();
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

bool overview_shaders_t::run_separable_gaussian(
    const wf::gles_texture_t& bg_tex,
    int bw,
    int bh,
    float sigma_texels)
{
    if (!gaussian_prog || !blur_vao)
    {
        return false;
    }

    gl_state_guard_t guard;

    if (!ensure_blur_fbo(blur_fbo_a, bw, bh) ||
        !ensure_blur_fbo(blur_fbo_b, bw, bh))
    {
        return false;
    }

    // Build exact discrete 1D Gaussian kernel & fold symmetric taps into hardware bilinear pairs.
    const float sigma = std::clamp(sigma_texels, 0.35f, 11.0f);
    const int radius = std::clamp(static_cast<int>(std::ceil(sigma * 3.0f)), 1, MAX_GAUSS_PAIRS * 2);

    std::array<float, MAX_GAUSS_PAIRS * 2 + 1> raw{};
    const float inv_2s2 = 0.5f / (sigma * sigma);
    raw[0] = 1.0f;
    float norm = 1.0f;
    for (int i = 1; i <= radius; ++i)
    {
        float w = std::exp(-static_cast<float>(i * i) * inv_2s2);
        raw[i] = w;
        norm += 2.0f * w;
    }
    const float inv_norm = 1.0f / norm;
    for (int i = 0; i <= radius; ++i)
    {
        raw[i] *= inv_norm;
    }

    std::array<float, MAX_GAUSS_PAIRS> offsets{};
    std::array<float, MAX_GAUSS_PAIRS> weights{};
    int pair_count = 0;
    for (int i = 1; i <= radius && pair_count < MAX_GAUSS_PAIRS; i += 2)
    {
        if (i + 1 <= radius)
        {
            float w_sum = raw[i] + raw[i + 1];
            offsets[pair_count] = (w_sum > 1e-7f)
                ? (static_cast<float>(i) * raw[i] + static_cast<float>(i + 1) * raw[i + 1]) / w_sum
                : static_cast<float>(i);
            weights[pair_count] = w_sum;
        }
        else
        {
            offsets[pair_count] = static_cast<float>(i);
            weights[pair_count] = raw[i];
        }
        ++pair_count;
    }

    glDisable(GL_SCISSOR_TEST);
    glDisable(GL_BLEND);

    // Pass 1: 4-tap area-averaged downsample (bg_tex -> blur_fbo_a) using Wayfire's program_t
    // so any wlroots texture type (RGBA/RGBX/EXT) is decoded cleanly.
    glBindVertexArray(0);
    glBindBuffer(GL_ARRAY_BUFFER, 0);
    glBindFramebuffer(GL_FRAMEBUFFER, blur_fbo_a.fbo);
    glViewport(0, 0, bw, bh);

    static constexpr float ndc_verts[8] = {
        -1.0f, -1.0f,
         1.0f, -1.0f,
         1.0f,  1.0f,
        -1.0f,  1.0f,
    };
    static constexpr float ndc_uvs[8] = {
        0.0f, 0.0f,
        1.0f, 0.0f,
        1.0f, 1.0f,
        0.0f, 1.0f,
    };
    glm::mat4 identity(1.0f);

    backdrop_down_prog.use(bg_tex.type);
    backdrop_down_prog.set_active_texture(bg_tex);
    backdrop_down_prog.uniformMatrix4f("MVP", identity);
    backdrop_down_prog.uniform2f("u_quarter_texel",
        0.25f / static_cast<float>(bw),
        0.25f / static_cast<float>(bh));
    backdrop_down_prog.attrib_pointer("position", 2, 0, ndc_verts);
    backdrop_down_prog.attrib_pointer("uvPosition", 2, 0, ndc_uvs);
    GL_CALL(glDrawArrays(GL_TRIANGLE_FAN, 0, 4));
    backdrop_down_prog.deactivate();

    // Pass 2 & 3: Separable 1D Gaussian (Horizontal: a -> b, Vertical: b -> a)
    glUseProgram(gaussian_prog);
    glBindVertexArray(blur_vao);
    glActiveTexture(GL_TEXTURE0);
    glUniform1i(loc_g_tex, 0);
    glUniform1f(loc_g_w0, raw[0]);
    glUniform1i(loc_g_pairs, pair_count);
    glUniform1fv(loc_g_offsets, MAX_GAUSS_PAIRS, offsets.data());
    glUniform1fv(loc_g_weights, MAX_GAUSS_PAIRS, weights.data());

    // Pass 2: Horizontal blur (blur_fbo_a -> blur_fbo_b)
    glBindFramebuffer(GL_FRAMEBUFFER, blur_fbo_b.fbo);
    glViewport(0, 0, bw, bh);
    glBindTexture(GL_TEXTURE_2D, blur_fbo_a.tex);
    glUniform2f(loc_g_step, 1.0f / static_cast<float>(bw), 0.0f);
    glDrawArrays(GL_TRIANGLE_FAN, 0, 4);

    // Pass 3: Vertical blur (blur_fbo_b -> blur_fbo_a)
    glBindFramebuffer(GL_FRAMEBUFFER, blur_fbo_a.fbo);
    glViewport(0, 0, bw, bh);
    glBindTexture(GL_TEXTURE_2D, blur_fbo_b.tex);
    glUniform2f(loc_g_step, 0.0f, 1.0f / static_cast<float>(bh));
    glDrawArrays(GL_TRIANGLE_FAN, 0, 4);

    return true;
}

void overview_shaders_t::draw_backdrop_quad(
    const wf::render_target_t& target,
    const wf::region_t& damage,
    const wf::gles_texture_t& tex,
    const frect_t& output_rect,
    const glm::vec4& scrim_color,
    float alpha)
{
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

    backdrop_comp_prog.use(tex.type);
    backdrop_comp_prog.set_active_texture(tex);
    backdrop_comp_prog.uniformMatrix4f("MVP", ortho);
    backdrop_comp_prog.uniform4f("u_scrim", scrim_color);
    backdrop_comp_prog.uniform1f("u_alpha", alpha);

    backdrop_comp_prog.attrib_pointer("position", 2, 0, verts);
    backdrop_comp_prog.attrib_pointer("uvPosition", 2, 0, uvs);

    GL_CALL(glEnable(GL_SCISSOR_TEST));
    for (const auto& box : damage)
    {
        wf::gles::render_target_logic_scissor(target, wlr_box_from_pixman_box(box));
        GL_CALL(glDrawArrays(GL_TRIANGLE_FAN, 0, 4));
    }
    GL_CALL(glDisable(GL_SCISSOR_TEST));
    backdrop_comp_prog.deactivate();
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

    const float sigma_logical = std::max(0.0f, blur_amount);
    if (sigma_logical <= 0.15f)
    {
        draw_backdrop_quad(target, damage, bg_tex, output_rect, scrim_color, 1.0f);
        return;
    }

    // Half logical resolution gives a DPI-independent 0.5 texel/logical-px ratio
    // and clean 4-tap area-averaged downsampling across 1x..2x HiDPI scaling.
    const int bw = std::max(64, static_cast<int>(std::round(output_rect.w * 0.5)));
    const int bh = std::max(64, static_cast<int>(std::round(output_rect.h * 0.5)));
    const float sigma_texels = sigma_logical * 0.5f;

    if (!blur_cache_valid ||
        cached_bg_tex_id != bg_tex.tex_id ||
        cached_blur_w != bw ||
        cached_blur_h != bh ||
        std::abs(cached_blur_sigma - sigma_texels) >= 0.04f)
    {
        if (run_separable_gaussian(bg_tex, bw, bh, sigma_texels))
        {
            blur_cache_valid = true;
            cached_bg_tex_id = bg_tex.tex_id;
            cached_blur_w = bw;
            cached_blur_h = bh;
            cached_blur_sigma = sigma_texels;
        }
        else
        {
            draw_backdrop_quad(target, damage, bg_tex, output_rect, scrim_color, 1.0f);
            return;
        }
    }

    wf::gles_texture_t blurred_tex(blur_fbo_a.tex);
    if (sigma_logical < 2.0f)
    {
        // Smoothly crossfade from sharp native wallpaper at tiny open/close radii (zero pop)
        draw_backdrop_quad(target, damage, bg_tex, output_rect, scrim_color, 1.0f);
        float blend_a = std::clamp(sigma_logical / 2.0f, 0.0f, 1.0f);
        draw_backdrop_quad(target, damage, blurred_tex, output_rect, scrim_color, blend_a);
    }
    else
    {
        draw_backdrop_quad(target, damage, blurred_tex, output_rect, scrim_color, 1.0f);
    }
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
