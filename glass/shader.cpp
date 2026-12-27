#include "shader.hpp"

#include <algorithm>
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <fstream>
#include <sstream>
#include <sys/stat.h>

#include <wayfire/debug.hpp>
#include <wayfire/nonstd/json.hpp>

namespace mg_glass
{

namespace
{

// Saves and restores all OpenGL ES state mutated by our GLES 3.00 ES passes
// so Wayfire's GLES 2 renderer state is never corrupted.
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
    GLint tex1 = 0;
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
        glActiveTexture(GL_TEXTURE1);
        glGetIntegerv(GL_TEXTURE_BINDING_2D, &tex1);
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

        glActiveTexture(GL_TEXTURE1);
        glBindTexture(GL_TEXTURE_2D, static_cast<GLuint>(tex1));
        glActiveTexture(GL_TEXTURE0);
        glBindTexture(GL_TEXTURE_2D, static_cast<GLuint>(tex0));
        glActiveTexture(static_cast<GLenum>(active_tex));

        glBindFramebuffer(GL_DRAW_FRAMEBUFFER, static_cast<GLuint>(draw_fbo));
        glBindFramebuffer(GL_READ_FRAMEBUFFER, static_cast<GLuint>(read_fbo));
        glViewport(viewport[0], viewport[1], viewport[2], viewport[3]);
        glScissor(scissor_box[0], scissor_box[1], scissor_box[2], scissor_box[3]);
        if (scissor_enabled)
        {
            glEnable(GL_SCISSOR_TEST);
        }
        else
        {
            glDisable(GL_SCISSOR_TEST);
        }

        if (blend_enabled)
        {
            glEnable(GL_BLEND);
        }
        else
        {
            glDisable(GL_BLEND);
        }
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
        LOGE("mg-glass: shader compile error: ", log);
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
        LOGE("mg-glass: program link error: ", log);
        glDeleteProgram(prog);
        return 0;
    }
    return prog;
}

const char *FULLSCREEN_VERT_ES3 = R"(#version 300 es
precision highp float;
layout(location = 0) in vec2 a_pos;
layout(location = 1) in vec2 a_uv;
out vec2 v_uv;
void main() {
    gl_Position = vec4(a_pos, 0.0, 1.0);
    v_uv = a_uv;
}
)";

const char *KAWASE_DOWN_FRAG_ES3 = R"(#version 300 es
precision highp float;
in vec2 v_uv;
out vec4 fragColor;
uniform sampler2D u_tex;
uniform vec2 u_halfpixel;
uniform float u_offset;
void main() {
    vec2 o = u_halfpixel * u_offset;
    vec4 sum = texture(u_tex, v_uv) * 4.0;
    sum += texture(u_tex, clamp(v_uv - o, vec2(0.001), vec2(0.999)));
    sum += texture(u_tex, clamp(v_uv + o, vec2(0.001), vec2(0.999)));
    sum += texture(u_tex, clamp(v_uv + vec2(o.x, -o.y), vec2(0.001), vec2(0.999)));
    sum += texture(u_tex, clamp(v_uv - vec2(o.x, -o.y), vec2(0.001), vec2(0.999)));
    fragColor = vec4((sum / 8.0).rgb, 1.0);
}
)";

const char *KAWASE_UP_FRAG_ES3 = R"(#version 300 es
precision highp float;
in vec2 v_uv;
out vec4 fragColor;
uniform sampler2D u_tex;
uniform vec2 u_halfpixel;
uniform float u_offset;
void main() {
    vec2 o = u_halfpixel * u_offset;
    vec4 sum = texture(u_tex, clamp(v_uv + vec2(-o.x * 2.0, 0.0), vec2(0.001), vec2(0.999)));
    sum += texture(u_tex, clamp(v_uv + vec2(-o.x, o.y), vec2(0.001), vec2(0.999))) * 2.0;
    sum += texture(u_tex, clamp(v_uv + vec2(0.0, o.y * 2.0), vec2(0.001), vec2(0.999)));
    sum += texture(u_tex, clamp(v_uv + vec2(o.x, o.y), vec2(0.001), vec2(0.999))) * 2.0;
    sum += texture(u_tex, clamp(v_uv + vec2(o.x * 2.0, 0.0), vec2(0.001), vec2(0.999)));
    sum += texture(u_tex, clamp(v_uv + vec2(o.x, -o.y), vec2(0.001), vec2(0.999))) * 2.0;
    sum += texture(u_tex, clamp(v_uv + vec2(0.0, -o.y * 2.0), vec2(0.001), vec2(0.999)));
    sum += texture(u_tex, clamp(v_uv + vec2(-o.x, -o.y), vec2(0.001), vec2(0.999))) * 2.0;
    fragColor = vec4((sum / 12.0).rgb, 1.0);
}
)";

const char *GLASS_VERT_ES3 = R"(#version 300 es
precision highp float;
layout(location = 0) in vec2 a_pos;
layout(location = 1) in vec2 a_uv;
out vec2 v_uv;
uniform mat4 u_mvp;
void main() {
    gl_Position = u_mvp * vec4(a_pos, 0.0, 1.0);
    v_uv = a_uv;
}
)";

// Full GLSL ES 3.00 port of quickshell/shaders/liquid_glass.frag
// Preserves 100% of bilalgursen/liquid-glass & unzoid optics + adaptive 8/12-tap
// precomputed golden-angle faceFrost + analytical exterior squircle drop shadow.
const char *GLASS_FRAG_ES3 = R"(#version 300 es
precision highp float;

in vec2 v_uv;
out vec4 fragColor;

uniform float u_opacity;
uniform float u_cornerRadius;
uniform float u_squircleSmooth;
uniform float u_padPx;
uniform float u_outerPad;
uniform float u_topCornersOnly;
uniform float u_highQualityFrost;
uniform float u_flipY;

uniform vec2 u_itemSize;      // Logical card (W, H) without padding
uniform vec2 u_cardCenter;    // Logical screen-space center of card
uniform vec4 u_cropRect;      // Logical (x, y, w, h) covered by bgTex / blurredBgTex
uniform vec2 u_texelSize;     // 0.5 / sharp_tex_size (half-texel clamp inset)
uniform float u_hasBlurTex;

uniform vec4 u_tintColor;
uniform vec4 u_modeParams;    // x=surfaceMode, y=darkProgress, z=hasBackdrop, w=barMode
uniform vec4 u_faceTone;      // x=lift, y=gain, z=curve, w=saturation
uniform vec4 u_faceBend;      // x=bezelPx, y=pullStrength, z=dimAmount, w=frostGamma
uniform vec4 u_faceLight;     // x=shine, y=sheen, z=hairline, w=hairlineCap
uniform vec4 u_frostParams;   // x=blurSigmaPx, y=dispersion, z=adaptiveScrim, w=dpr
uniform vec4 u_liquidLight;   // x=kitLightMix, y=rimIntensity, z=innerShading, w=topReflection
uniform vec4 u_liquidExtra;   // x=fresnel, y=caustic, z=rimWidth, w=bezelShine
uniform vec4 u_mirrorParams;  // x=mirrorLine, y=mirrorBand, z=mirrorReachPx, w=mirrorGain
uniform vec4 u_aimParams;     // x=lightDirX, y=lightDirY, z=lightFollow, w=stepMode
uniform vec4 u_pressGlow;     // x=localX, y=localY, z=radiusPx, w=amount
uniform vec4 u_pressLight;    // x=localX, y=localY, z=radiusPx, w=strength
uniform vec4 u_lightTint;     // rgb=celestial tint, a=colorStrength
uniform vec4 u_accentRim;     // rgb=Theme.accent, a=accentRimStrength
uniform vec4 u_shadowParams;  // x=offsetX, y=offsetY, z=blurPx, w=opacity

uniform sampler2D u_bgTex;
uniform sampler2D u_blurredBgTex;

const float PI = 3.14159265359;
const float HALF_PI = 1.57079632679;
const float QUARTER_PI = 0.78539816339;

const vec3 K_FROST_8[8] = vec3[8](
    vec3( 0.212895,  0.547569, 0.311587),
    vec3(-0.912548, -0.450250, 0.220637),
    vec3( 1.261332, -0.367181, 0.156236),
    vec3(-0.807000,  1.328474, 0.110632),
    vec3(-0.342793, -1.728843, 0.078340),
    vec3( 1.570512,  1.153348, 0.055473),
    vec3(-2.105873,  0.228754, 0.039281),
    vec3( 1.501999, -1.709194, 0.027815)
);

const vec3 K_FROST_12[12] = vec3[12](
    vec3( 0.173828,  0.447088, 0.219419),
    vec3(-0.745092, -0.367627, 0.174318),
    vec3( 1.029874, -0.299802, 0.138487),
    vec3(-0.658913,  1.084695, 0.110021),
    vec3(-0.279889, -1.411595, 0.087406),
    vec3( 1.282318,  0.941705, 0.069440),
    vec3(-1.719438,  0.186777, 0.055167),
    vec3( 1.226377, -1.395551, 0.043827),
    vec3( 0.040868,  1.977397, 0.034819),
    vec3(-1.443958, -1.512271, 0.027662),
    vec3( 2.193310,  0.146892, 0.021976),
    vec3(-1.796382,  1.437152, 0.017459)
);

const vec3 K_FROST_16[16] = vec3[16](
    vec3( 0.150540,  0.387190, 0.169203),
    vec3(-0.645269, -0.318375, 0.142383),
    vec3( 0.891897, -0.259636, 0.119814),
    vec3(-0.570635,  0.939373, 0.100823),
    vec3(-0.242391, -1.222477, 0.084842),
    vec3( 1.110520,  0.815540, 0.071394),
    vec3(-1.489077,  0.161753, 0.060077),
    vec3( 1.062073, -1.208583, 0.050555),
    vec3( 0.035393,  1.712476, 0.042541),
    vec3(-1.250505, -1.309665, 0.035798),
    vec3( 1.899462,  0.127212, 0.030124),
    vec3(-1.555713,  1.244610, 0.025349),
    vec3( 0.319456, -2.052413, 0.021331),
    vec3( 1.195976,  1.797012, 0.017950),
    vec3(-2.171973, -0.536004, 0.015105),
    vec3( 2.030192, -1.108260, 0.012711)
);

const vec3 K_WIDE_8[8] = vec3[8](
    vec3( 0.090594,  0.233008, 0.212318),
    vec3(-0.388318, -0.191596, 0.178480),
    vec3( 0.536737, -0.156247, 0.150034),
    vec3(-0.343404,  0.565308, 0.126122),
    vec3(-0.145869, -0.735678, 0.106022),
    vec3( 0.668303,  0.490786, 0.089124),
    vec3(-0.896116,  0.097342, 0.074920),
    vec3( 0.639148, -0.727317, 0.062979)
);

float faceLuma(vec3 c) {
    return dot(c, vec3(0.2126, 0.7152, 0.0722));
}

float dimCurve(float k) {
    return pow(clamp(k, 0.0, 1.0), 1.0 / 2.2);
}

vec3 dimCurve3(vec3 k) {
    return pow(clamp(k, 0.0, 1.0), vec3(1.0 / 2.2));
}

vec3 hsv2rgb(vec3 c) {
    vec4 K = vec4(1.0, 2.0 / 3.0, 1.0 / 3.0, 3.0);
    vec3 p = abs(fract(c.xxx + K.xyz) * 6.0 - K.www);
    return c.z * mix(K.xxx, clamp(p - K.xxx, 0.0, 1.0), c.y);
}

vec2 toTexUV(vec2 cropUv) {
    vec2 uv = vec2(cropUv.x, mix(cropUv.y, 1.0 - cropUv.y, u_flipY));
    return clamp(uv, u_texelSize, vec2(1.0) - u_texelSize);
}

vec3 sampleBg(vec2 cropUv, float lod) {
    return textureLod(u_bgTex, toTexUV(cropUv), lod).rgb;
}

vec3 sampleBlurred(vec2 cropUv) {
    vec2 uv = toTexUV(cropUv);
    if (u_hasBlurTex > 0.5) {
        return texture(u_blurredBgTex, uv).rgb;
    }
    return texture(u_bgTex, uv).rgb;
}

float roundRect(vec2 p, vec2 b, float r) {
    vec2 q = abs(p) - b + r;
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

vec2 squircleTurn(float s, float psi) {
    float from = HALF_PI - QUARTER_PI * s;
    if (s < 1e-3 || psi <= from) return vec2(1.0, 0.0);
    float span = HALF_PI + atan(s) - from;
    float root = sqrt(1.0 + s * s);
    float m1 = s * root * span;
    float k1 = s * s * (-0.76417 + s * (0.00658 + s * (1.63745 - 0.77474 * s)));
    float k2 = s * s * (0.29963 + s * (-0.15395 + s * (0.60184 + 0.57503 * s)));
    float u = clamp((psi - from) / span, 0.0, 1.0);
    float v = 1.0 - u;
    float bump = u * u * v * v;
    float bumps = 2.0 * u * v * v - 2.0 * u * u * v;
    float at = 1.0 + u * u * ((3.0 - 2.0 * u) * (root - 1.0) + (u - 1.0) * m1) + k1 * bump + k2 * bump * u;
    float slope = u * (6.0 * v * (root - 1.0) + (3.0 * u - 2.0) * m1) + k1 * bumps + k2 * (bumps * u + bump);
    return vec2(at, slope / span);
}

float squircle(vec2 p, vec2 b, float r, float much) {
    r = min(r, min(b.x, b.y));
    vec2 q = abs(p) - b + r;
    float edge = max(q.x, q.y) - r;
    if (r < 1e-3) return edge;
    vec2 s = clamp(b / r - 1.0, 0.0, 0.8125 * much);
    float span = length(q);
    if (span < 1e-4 || q.y < -s.y * q.x || q.x < -s.x * q.y) return edge;
    float phi = atan(q.y, q.x);
    bool top = phi > QUARTER_PI;
    vec2 turn = squircleTurn(top ? s.x : s.y, top ? phi : HALF_PI - phi);
    float slope = turn.y / turn.x;
    return max((span - r * turn.x) * inversesqrt(1.0 + slope * slope), edge);
}

float topCapSDF(vec2 p, vec2 b, float r, float much) {
    float padB = max(r, b.y) + 64.0;
    vec2 bp = vec2(b.x, b.y + padB);
    vec2 pp = vec2(p.x, p.y - padB);
    if (much > 0.001) return squircle(pp, bp, r, much);
    return roundRect(pp, bp, r);
}

float shapeSDF(vec2 p, vec2 halfSize, float cr, float smoothAmt, bool isBar, bool topOnly) {
    if (isBar) return p.y - halfSize.y;
    if (topOnly) return topCapSDF(p, halfSize, cr, smoothAmt);
    if (smoothAmt > 0.001) return squircle(p, halfSize, cr, smoothAmt);
    return roundRect(p, halfSize, cr);
}

float fieldSDF(vec2 p, vec2 halfSize, float minCornerR, float smoothAmt, bool isBar, bool topOnly) {
    if (isBar) return p.y - halfSize.y;
    if (topOnly) return topCapSDF(p, halfSize, minCornerR, smoothAmt);
    if (smoothAmt > 0.001) return squircle(p, halfSize, minCornerR, smoothAmt);
    return roundRect(p, halfSize, minCornerR);
}

float tabProfile(float within, float band) {
    float t = clamp(within / max(band, 1e-4), 0.0, 1.0);
    return 1.0 - sqrt(t * (2.0 - t));
}

float faceCover(float d, float px) {
    return 1.0 - smoothstep(-0.8 * px, 0.8 * px, d);
}

float faceLine(float d, float width, float px) {
    float line = 7.0 * (faceCover(d - width * 0.173, px) + faceCover(d - width * 0.827, px))
               + 16.0 * faceCover(d - width * 0.5, px);
    return max(line / 30.0 - faceCover(d, px), 0.0);
}

float faceHairline(vec3 page, vec2 n, float d, float px, vec2 dark) {
    return faceLine(d, 0.85, px) * min(dark.x * mix(dark.y, 1.0, 1.0 - abs(n.y)) / max(faceLuma(page), 0.35), 0.9);
}

float bevelHeight(float d, float bezelPx) {
    float t = pow(clamp(-d / max(bezelPx, 1.0), 0.0, 1.0), 1.0 / 1.4);
    return sqrt(max(1.0 - (1.0 - t) * (1.0 - t), 0.0));
}

vec3 faceFrost(vec2 centerCropUv, float sigmaPx, float gamma, vec2 cropSize, float safeDpr) {
    if (sigmaPx <= 0.05) {
        return sampleBg(centerCropUv, 0.0);
    }

    float g = max(gamma, 0.25);
    float invG = 1.0 / g;
    vec2 invCrop = 1.0 / cropSize;
    bool hasBlurTex = (u_hasBlurTex > 0.5);

    if (hasBlurTex && sigmaPx > 12.0) {
        float rMax = clamp(sigmaPx * 0.55, 4.0, 26.0);
        vec2 scaleUv = rMax * invCrop;
        vec3 sum = vec3(0.0);
        for (int i = 0; i < 8; i++) {
            vec3 k = K_WIDE_8[i];
            vec3 c = sampleBlurred(centerCropUv + k.xy * scaleUv);
            sum += pow(max(c, vec3(0.0)), vec3(g)) * k.z;
        }
        return pow(max(sum, vec3(0.0)), vec3(invG));
    }

    float lod = max(log2(max(sigmaPx * 0.8 * safeDpr, 1.0)) - 0.5, 0.0);
    vec2 scaleUv = sigmaPx * invCrop;
    vec3 sum = vec3(0.0);

    if (u_highQualityFrost > 0.5) {
        for (int i = 0; i < 16; i++) {
            vec3 k = K_FROST_16[i];
            vec3 c = sampleBg(centerCropUv + k.xy * scaleUv, lod);
            sum += pow(max(c, vec3(0.0)), vec3(g)) * k.z;
        }
    } else if (sigmaPx <= 4.0) {
        for (int i = 0; i < 8; i++) {
            vec3 k = K_FROST_8[i];
            vec3 c = sampleBg(centerCropUv + k.xy * scaleUv, lod);
            sum += pow(max(c, vec3(0.0)), vec3(g)) * k.z;
        }
    } else {
        for (int i = 0; i < 12; i++) {
            vec3 k = K_FROST_12[i];
            vec3 c = sampleBg(centerCropUv + k.xy * scaleUv, lod);
            sum += pow(max(c, vec3(0.0)), vec3(g)) * k.z;
        }
    }

    vec3 spiralCol = pow(max(sum, vec3(0.0)), vec3(invG));

    if (hasBlurTex && sigmaPx > 8.0) {
        float handoff = smoothstep(8.0, 12.0, sigmaPx);
        vec3 blurCol = sampleBlurred(centerCropUv);
        return mix(spiralCol, blurCol, handoff * 0.55);
    }
    return spiralCol;
}

vec3 faceFinish(vec3 seen, vec2 n, float d, float px, float cover, vec2 light, vec2 aimDir, float follow, vec3 lightCol) {
    if (d <= -18.0) return seen;
    float depth = max(-d, 0.0);
    vec2 from = normalize(mix(vec2(0.0, -1.0), aimDir, follow) + vec2(1e-4, 0.0));
    float facing = (follow > 0.001) ? dot(n, from) : -n.y;
    float flank = 1.0 - abs(facing);
    float bump = (depth < 7.0) ? smoothstep(0.0, 7.0, depth) : (1.0 - smoothstep(7.0, 18.0, depth));
    seen *= 1.0 - 0.019 * (max(facing, 0.0) * bump + flank * (1.0 - smoothstep(5.0, 17.0, depth)));
    float shine = abs(facing * facing * facing);
    shine *= mix(1.0, (facing > 0.0) ? 2.4 : 0.6, follow);
    seen += (1.0 - seen) * lightCol * light.y * shine * max(1.0 - depth / 6.0, 0.0);
    return min(seen + lightCol * light.x * shine * faceLine(-d, 1.02, px) / max(cover, 1e-4), vec3(1.0));
}

void main() {
    vec2 safeSize = max(u_itemSize, vec2(2.0));
    vec2 halfSize = safeSize * 0.5;
    vec2 quadSize = safeSize + vec2(u_outerPad * 2.0);
    // Centered logical pixel coordinates (Y-down: top = -halfSize.y, bottom = +halfSize.y)
    vec2 local = (v_uv - 0.5) * quadSize;

    float halfMin = min(halfSize.x, halfSize.y);
    float cr = min(u_cornerRadius, halfMin);
    bool isBar = (u_modeParams.w > 0.5);
    bool topOnly = (u_topCornersOnly > 0.5);
    int stepInt = int(u_aimParams.w + 0.5);

    vec2 cropSize = max(u_cropRect.zw, vec2(1.0));
    float safeDpr = max(u_frostParams.w, 1.0);
    float px = 1.0 / safeDpr;

    vec2 screenPx = u_cardCenter + local;
    vec2 bgUV = (screenPx - u_cropRect.xy) / cropSize;

    float dist = shapeSDF(local, halfSize, cr, u_squircleSmooth, isBar, topOnly);
    float cover = isBar ? 1.0 : faceCover(dist, px);

    // Exterior analytical drop shadow + dark hairline + press glow halo
    vec4 outsidePremul = vec4(0.0);
    if (!isBar && cover < 1.0) {
        if (u_shadowParams.w > 0.004) {
            float sBlur = max(2.0, u_shadowParams.z);
            float sDist = shapeSDF(local - u_shadowParams.xy, halfSize, cr, u_squircleSmooth, false, topOnly);
            float sFall = (1.0 - smoothstep(-sBlur * 0.25, sBlur * 1.15, sDist)) * exp(-max(sDist, 0.0) * 1.35 / sBlur);
            float sAlpha = clamp(sFall * u_shadowParams.w, 0.0, 0.85);
            outsidePremul = vec4(0.0, 0.0, 0.0, sAlpha);
        }

        vec4 rimOut = vec4(0.0);
        if (dist < 2.5 && u_faceLight.z > 0.001 && u_modeParams.z > 0.5) {
            float e = 0.5;
            vec2 nOut = normalize(vec2(
                shapeSDF(local + vec2(e, 0.0), halfSize, cr, u_squircleSmooth, false, topOnly) - dist,
                shapeSDF(local + vec2(0.0, e), halfSize, cr, u_squircleSmooth, false, topOnly) - dist
            ) + 1e-6);
            float hAlpha = faceHairline(sampleBg(bgUV, 0.0), nOut, dist, px, u_faceLight.zw);
            rimOut = vec4(0.0, 0.0, 0.0, clamp(hAlpha, 0.0, 0.95));
        }
        if (u_pressGlow.w > 0.001 && u_padPx > 0.5 && dist > -1.0 && dist < u_padPx) {
            vec2 gd = (local - u_pressGlow.xy) / max(u_pressGlow.z, 1.0);
            float gAt = u_pressGlow.w * exp(-dot(gd, gd));
            float halo = clamp(gAt * 0.14 * exp(-max(dist, 0.0) / 3.0) * smoothstep(u_padPx, 0.5, dist), 0.0, 0.45);
            if (halo > 0.001) {
                rimOut = vec4(vec3(1.0), halo) + rimOut * (1.0 - halo);
            }
        }
        vec4 rimPremul = vec4(rimOut.rgb * rimOut.a, rimOut.a);
        outsidePremul = rimPremul + outsidePremul * (1.0 - rimPremul.a);
    }

    if (cover <= 0.0005) {
        fragColor = outsidePremul * u_opacity;
        return;
    }

    float within = max(-dist, 0.0);
    float bezelPx = clamp(u_faceBend.x, 1.0, halfMin);
    float kitLightMix = clamp(u_liquidLight.x, 0.0, 1.0);
    float mirrorReach = u_mirrorParams.z;
    float maxRimReach = max(bezelPx, max(18.0, (kitLightMix > 0.001) ? min(halfMin * 0.58, max(mirrorReach, 24.0)) : 14.0));

    vec2 n = vec2(0.0, -1.0);
    if (isBar) {
        n = vec2(0.0, 1.0);
    } else if (within < maxRimReach || stepInt <= 2) {
        float e = 0.5;
        vec2 g = vec2(
            shapeSDF(local + vec2(e, 0.0), halfSize, cr, u_squircleSmooth, false, topOnly) - shapeSDF(local - vec2(e, 0.0), halfSize, cr, u_squircleSmooth, false, topOnly),
            shapeSDF(local + vec2(0.0, e), halfSize, cr, u_squircleSmooth, false, topOnly) - shapeSDF(local - vec2(0.0, e), halfSize, cr, u_squircleSmooth, false, topOnly)
        );
        float len = length(g);
        n = (len > 1e-6) ? (g / len) : vec2(0.0, -1.0);
    }

    vec2 bendDir = n;
    if (!isBar && within < bezelPx && cr < bezelPx * 0.98) {
        float fieldR = min(max(cr, bezelPx), max(halfMin - 0.5, 0.5));
        float e = 0.5;
        float fd = fieldSDF(local, halfSize, fieldR, u_squircleSmooth, false, topOnly);
        vec2 fg = vec2(
            fieldSDF(local + vec2(e, 0.0), halfSize, fieldR, u_squircleSmooth, false, topOnly) - fd,
            fieldSDF(local + vec2(0.0, e), halfSize, fieldR, u_squircleSmooth, false, topOnly) - fd
        );
        float flen = length(fg);
        if (flen > 1e-6) bendDir = fg / flen;
    }

    float pullPx = (within < bezelPx) ? (halfMin * u_faceBend.y * tabProfile(within, bezelPx)) : 0.0;
    vec2 baseUV = bgUV - (bendDir * pullPx) / cropSize;

    if (stepInt == 0) {
        vec3 col = vec3(within / max(halfMin, 1.0)) * 2.0;
        col = mix(col, vec3(1.0), 1.0 - smoothstep(0.0, 1.5, abs(dist)));
        fragColor = vec4(col * cover, cover) * u_opacity;
        return;
    } else if (stepInt == 1) {
        float hue = fract(atan(n.y, n.x) / (2.0 * PI) + 1.0);
        vec3 col = hsv2rgb(vec3(hue, 1.0, 1.0));
        fragColor = vec4(col * cover, cover) * u_opacity;
        return;
    } else if (stepInt == 2) {
        vec3 col = vec3(clamp(pullPx / max(bezelPx, 1.0), 0.0, 1.0));
        fragColor = vec4(col * cover, cover) * u_opacity;
        return;
    }

    float blurSigma = max(u_frostParams.x, 0.0);
    float dispAmt = max(u_frostParams.y, 0.0);
    vec3 tintRGB = u_tintColor.rgb;
    float tintA = clamp(u_tintColor.a, 0.0, 1.0);

    vec3 glass;
    float outAlpha = 1.0;

    if (u_modeParams.z > 0.5) {
        vec2 spreadPx = bendDir * pullPx * dispAmt * 0.45;
        float spreadDevSq = dot(spreadPx, spreadPx) * safeDpr * safeDpr;
        bool doSplit = (dispAmt > 0.001 && spreadDevSq >= 0.04);

        vec3 frost;
        if (blurSigma <= 0.05) {
            if (doSplit) {
                vec2 spUV = spreadPx / cropSize;
                float wideLod = max(log2(max(length(spreadPx) * safeDpr / 3.0, 1.0)), 0.0);
                vec3 a = sampleBg(baseUV + spUV, wideLod);
                vec3 b = sampleBg(baseUV + spUV * 0.6667, wideLod);
                vec3 c = sampleBg(baseUV + spUV * 0.3333, wideLod);
                vec3 d = sampleBg(baseUV, wideLod);
                vec3 f = sampleBg(baseUV - spUV * 0.3333, wideLod);
                vec3 g = sampleBg(baseUV - spUV * 0.6667, wideLod);
                vec3 k = sampleBg(baseUV - spUV, wideLod);
                frost = vec3(
                    (a.r + b.r * 0.6667 + c.r * 0.3333) * 0.5,
                    (b.g * 0.3333 + c.g * 0.6667 + d.g + f.g * 0.6667 + g.g * 0.3333) / 3.0,
                    (f.b * 0.3333 + g.b * 0.6667 + k.b) * 0.5
                );
            } else {
                frost = sampleBg(baseUV, 0.0);
            }
        } else {
            frost = faceFrost(baseUV, blurSigma, u_faceBend.w, cropSize, safeDpr);
            if (doSplit && within < bezelPx) {
                vec2 spUV = (spreadPx * 0.78) / cropSize;
                vec3 cR = (blurSigma < 3.5) ? sampleBg(baseUV + spUV, 0.5) : sampleBlurred(baseUV + spUV);
                vec3 cG = (blurSigma < 3.5) ? sampleBg(baseUV, 0.5) : sampleBlurred(baseUV);
                vec3 cB = (blurSigma < 3.5) ? sampleBg(baseUV - spUV, 0.5) : sampleBlurred(baseUV - spUV);
                frost = clamp(vec3(frost.r + (cR.r - cG.r), frost.g, frost.b + (cB.b - cG.b)), 0.0, 1.0);
            }
        }

        if (stepInt == 3) {
            fragColor = vec4(frost * cover, cover) * u_opacity;
            return;
        }

        if (u_faceBend.z > 0.001) {
            frost *= (1.0 - clamp(u_faceBend.z, 0.0, 0.85));
        }

        vec3 seen;
        if (u_faceTone.x > 0.0001) {
            float luma = faceLuma(frost);
            float most = max(max(frost.r, frost.g), frost.b);
            float chroma = most - min(min(frost.r, frost.g), frost.b);
            float sat = u_faceTone.w * (1.0 - 0.38 * smoothstep(0.12, 0.72, chroma));
            seen = clamp(vec3(u_faceTone.x + luma * (u_faceTone.y - u_faceTone.z * luma)) + (frost - luma) * sat, 0.0, 1.0);
            if (!isBar && within < 1.0) {
                float outer = max(16.0, halfMin * 0.5) * tabProfile(within, max(16.0, halfMin * 0.4));
                vec3 outerCol = sampleBlurred(bgUV + (n * outer) / cropSize);
                seen = mix(seen, outerCol, 0.6 * (1.0 - within));
            }
        } else {
            seen = max(mix(vec3(faceLuma(frost)), frost, u_faceTone.w), 0.0);
        }

        if (tintA > 0.001) {
            seen = mix(seen, clamp(tintRGB * (0.75 + 0.5 * faceLuma(seen)), 0.0, 1.0), tintA);
        }

        if (u_frostParams.z > 0.001) {
            float bgL = faceLuma(seen);
            float darkP = clamp(u_modeParams.y, 0.0, 1.0);
            float darkScrim = smoothstep(0.45, 0.95, bgL) * u_frostParams.z * 0.65;
            float lightScrim = smoothstep(0.32, 0.04, bgL) * u_frostParams.z * 0.32;
            seen = mix(seen, vec3(0.06, 0.07, 0.10), darkScrim * darkP);
            seen = mix(seen, vec3(0.96, 0.97, 0.99), lightScrim * (1.0 - darkP));
        }

        if (stepInt == 4) {
            fragColor = vec4(seen * cover, cover) * u_opacity;
            return;
        }

        vec3 lightCol = mix(vec3(1.0), u_lightTint.rgb, clamp(u_lightTint.a, 0.0, 1.0) * 0.55);
        vec2 aimDir = u_aimParams.xy;
        float aimFollow = clamp(u_aimParams.z, 0.0, 1.0);

        vec3 faceLit = seen;
        if (kitLightMix < 0.999) {
            faceLit = faceFinish(seen, n, dist, px, cover, u_faceLight.xy, aimDir, aimFollow, lightCol);

            bool crisp = (blurSigma <= 0.05);
            float spillReach = min(crisp ? 5.0 : 12.0, 0.6 * halfMin);
            if (!isBar && within < spillReach && mirrorReach > 1.0 && u_mirrorParams.w > 0.01) {
                float wash = 1.0 - within / max(spillReach, 1e-4);
                vec2 edgeUV = bgUV - (n * dist) / cropSize;
                vec2 rayUV = (n * mirrorReach) / cropSize;
                vec3 farC = sampleBlurred(edgeUV + rayUV);
                vec3 nearby = max(
                    0.42 * sampleBlurred(edgeUV + rayUV * 0.33) +
                    0.34 * sampleBlurred(edgeUV + rayUV * 0.66) +
                    0.24 * farC,
                    0.62 * farC
                );
                float hue = max(max(nearby.r, nearby.g), nearby.b) - min(min(nearby.r, nearby.g), nearby.b);
                if (hue > 0.008) {
                    vec3 delta = max(nearby - sampleBlurred(edgeUV), vec3(0.0));
                    float peak = max(max(delta.r, delta.g), delta.b);
                    if (peak > 0.0) {
                        float bevelLine = faceLine(-dist, 1.2, px) / max(cover, 1e-4);
                        vec2 off = (local - n * dist) / max(halfSize, vec2(1.0));
                        float glint = 1.0 - smoothstep(0.0, 0.75, abs(dot(off, vec2(-n.y, n.x))));
                        faceLit += (1.0 - faceLit) * delta * (crisp ? 0.55 : inversesqrt(0.05 + peak))
                                 * smoothstep(0.008, 0.075, hue)
                                 * (0.3 * wash * wash + (0.66 + 0.2 * glint) * bevelLine)
                                 * clamp(u_mirrorParams.x, 0.0, 1.5);
                    }
                }
            }
        }

        vec3 kitLit = seen;
        if (kitLightMix > 0.001) {
            float scale = clamp(min(safeSize.x, safeSize.y) / 120.0, 0.35, 1.4);
            float ny = local.y / max(halfSize.y, 1.0);
            float nx = local.x / max(halfSize.x, 1.0);

            float topRefl = (1.0 - smoothstep(-0.05, 0.75, ny)) * (1.0 - nx * 0.12) * u_liquidLight.w * 0.6;
            kitLit *= dimCurve3(1.0 - vec3(1.0, 1.0, 0.72) * topRefl);

            if (within < maxRimReach) {
                float up = clamp(-n.y, 0.0, 1.0);
                float right = clamp(n.x, 0.0, 1.0);
                float left = clamp(-n.x, 0.0, 1.0);
                float down = clamp(n.y, 0.0, 1.0);

                if (!isBar && u_liquidLight.z > 0.001) {
                    float inner = u_liquidLight.z;
                    float innerBand = smoothstep(-bezelPx * 0.19, -bezelPx * 0.024, dist);
                    kitLit *= dimCurve(1.0 - innerBand * (up + left * 0.6 + right * 0.3 + down * 0.15) * inner * 2.2);
                    float deepBand = smoothstep(-bezelPx * 0.73, -bezelPx * 0.13, dist);
                    kitLit *= dimCurve(1.0 - deepBand * left * inner * 2.0);
                    float hx = (dist + bezelPx * 0.45) / max(bezelPx * 0.26, 0.5);
                    float ring = exp(-hx * hx);
                    kitLit *= dimCurve(1.0 - ring * (right * 0.9 + up * 0.5 + left * 0.4 + down * 0.3) * inner * 1.5);
                }

                float h0 = bevelHeight(dist, bezelPx);
                float depth = clamp(1.0 - h0, 0.0, 1.0);
                float fresnel = 0.0;
                if (u_liquidExtra.x > 0.001 && within < bezelPx) {
                    float eH = 1.25 * scale;
                    float dX = shapeSDF(local + vec2(eH, 0.0), halfSize, cr, u_squircleSmooth, isBar, topOnly);
                    float dY = shapeSDF(local + vec2(0.0, eH), halfSize, cr, u_squircleSmooth, isBar, topOnly);
                    vec2 gradH = vec2(bevelHeight(dX, bezelPx) - h0, bevelHeight(dY, bezelPx) - h0) / max(eH, 1e-4);
                    vec3 n3 = normalize(vec3(-gradH * 42.0 * scale, 1.0));
                    fresnel = pow(clamp(1.0 - n3.z, 0.0, 1.0), 6.0);
                }

                float rimW = max(px * 1.1, 0.85) * max(u_liquidExtra.z, 0.2);
                float rimLine = 1.0 - smoothstep(0.0, rimW * 1.6, abs(dist + rimW * 1.8));
                float fall = exp(-(local.y / (30.0 * max(scale, 0.5))) * (local.y / (30.0 * max(scale, 0.5))));
                float studio = right * right * fall * 0.9 + down * down * 0.2 + left * left * 0.55;
                float lightCos = dot(n, aimDir);
                float facing = clamp(lightCos, 0.0, 1.0);
                float away = clamp(-lightCos, 0.0, 1.0);
                float aimed = facing * facing * 0.9 + away * away * 0.55;
                float lean = aimFollow * 0.45;
                float rimDir = mix(studio, aimed, lean);
                float front = mix(right, facing, lean);
                float back = mix(left, away, lean);

                vec3 seenOut = vec3(0.0);
                vec3 underIn = vec3(0.0);
                float mirrorDepth = max(0.58 * min(halfMin, max(mirrorReach, 24.0)), 1.0);
                float into = clamp(within / mirrorDepth, 0.0, 1.0);
                bool doMirror = (!isBar && (u_mirrorParams.x + u_mirrorParams.y) > 0.001 && mirrorReach > 1.0 && into < 1.0);
                if (doMirror) {
                    float look = mirrorReach * (1.0 - into);
                    vec2 rimUV = bgUV - (n * dist) / cropSize;
                    vec2 dirUV = n / cropSize;
                    const float w3[3] = float[3](0.25, 0.35, 0.40);
                    for (int i = 0; i < 3; i++) {
                        float ahead = look * (0.4 + 0.3 * float(i));
                        seenOut += sampleBlurred(rimUV + dirUV * ahead) * w3[i];
                        underIn += sampleBlurred(rimUV - dirUV * min(ahead, halfMin)) * w3[i];
                    }
                }

                float seenMax = max(max(seenOut.r, seenOut.g), seenOut.b);
                vec3 bounce = doMirror
                    ? mix(vec3(1.0), seenOut / max(seenMax, 1e-3), smoothstep(0.08, 0.5, seenMax))
                    : vec3(1.0);
                vec3 rimCol = mix(lightCol, bounce, down * 0.6);
                rimCol = mix(rimCol, bounce * 0.6, back * 0.85);
                kitLit += rimCol * (rimLine * rimDir * u_liquidLight.y + fresnel * front * u_liquidExtra.x);

                if (doMirror) {
                    vec3 differs = (seenOut - underIn) * u_mirrorParams.w;
                    float much = max(max(abs(differs.r), abs(differs.g)), abs(differs.b));
                    vec3 hue = differs / max(much, 1e-4);
                    much = min(much, 1.0);
                    float band = (1.0 - into) * u_mirrorParams.y * smoothstep(0.0, rimW * 1.8, within);
                    float mirror = min(max(rimLine * u_mirrorParams.x, band), 1.0) * much;
                    kitLit *= 1.0 - max(-hue, 0.0) * mirror * 0.65;
                    kitLit += max(clamp(underIn + hue, 0.0, 1.0) - kitLit, 0.0) * mirror;
                }

                if (!isBar && u_liquidExtra.y > 0.001) {
                    kitLit += vec3(1.0, 0.92, 0.86) * smoothstep(0.72, 0.98, depth) * down * u_liquidExtra.y;
                }

                if (!isBar && u_liquidExtra.w > 0.001) {
                    float toLight = abs(n.x + n.y);
                    float along = within / (1.22 * sqrt(max(1.0, toLight)));
                    if (along < 1.0) {
                        kitLit = mix(kitLit, lightCol, u_liquidExtra.w * pow(min(1.0, toLight), 1.5) * (1.0 - pow(along, 1.5)));
                    }
                }
            }
        }

        glass = mix(faceLit, kitLit, kitLightMix);

        if (u_accentRim.a > 0.001 && within < 14.0) {
            float accMask = max(dot(n, normalize(-aimDir + vec2(0.0, 0.25))), 0.0);
            float accBand = (1.0 - smoothstep(0.0, 12.0, within)) * accMask * accMask;
            vec3 accPastel = mix(u_accentRim.rgb, vec3(1.0), 0.35);
            glass += (1.0 - glass) * accPastel * accBand * u_accentRim.a * 0.55;
        }

        if (stepInt == 5) {
            fragColor = vec4(abs(glass - seen) * 3.0 * cover, cover) * u_opacity;
            return;
        }
    } else {
        glass = tintRGB;
        outAlpha = clamp(tintA + 0.15, 0.0, 1.0);
    }

    if (u_pressGlow.w > 0.001) {
        vec2 gd = (local - u_pressGlow.xy) / max(u_pressGlow.z, 1.0);
        float gAt = u_pressGlow.w * exp(-dot(gd, gd));
        float gL = max(faceLuma(glass), 1e-4);
        glass *= pow(gL, 1.0 / (1.0 + gAt)) / gL;
    }

    if (u_pressLight.w > 0.001) {
        float wAt = u_pressLight.w * max(1.0 - length(local - u_pressLight.xy) / max(u_pressLight.z, 1.0), 0.0);
        glass = mix(glass, vec3(1.0), clamp(wAt, 0.0, 1.0));
    }

    vec4 insidePremul = vec4(clamp(glass, 0.0, 1.0) * outAlpha, outAlpha);
    fragColor = (insidePremul * cover + outsidePremul * (1.0 - cover)) * u_opacity;
}
)";

// Helpers for JSON reading
std::string read_file_str(const std::string& path)
{
    std::ifstream f(path);
    if (!f.is_open()) return {};
    std::ostringstream ss;
    ss << f.rdbuf();
    return ss.str();
}

float json_num(const wf::json_reference_t& obj, const char *key, float fallback)
{
    if (!obj.is_object() || !obj.has_member(key)) return fallback;
    auto v = obj[key];
    if (v.is_double()) return static_cast<float>(v.as_double());
    if (v.is_int64()) return static_cast<float>(v.as_int64());
    if (v.is_int()) return static_cast<float>(v.as_int());
    return fallback;
}

bool json_bool(const wf::json_reference_t& obj, const char *key, bool fallback)
{
    if (!obj.is_object() || !obj.has_member(key)) return fallback;
    auto v = obj[key];
    if (v.is_bool()) return v.as_bool();
    return fallback;
}

std::string json_str(const wf::json_reference_t& obj, const char *key, const std::string& fallback)
{
    if (!obj.is_object() || !obj.has_member(key)) return fallback;
    auto v = obj[key];
    if (v.is_string()) return v.as_string();
    return fallback;
}

bool parse_hex_color(const std::string& hex, glm::vec4& out)
{
    if (hex.empty()) return false;
    size_t start = (hex[0] == '#') ? 1 : 0;
    if (hex.size() - start < 6) return false;
    auto nibble = [](char c) -> int {
        if (c >= '0' && c <= '9') return c - '0';
        if (c >= 'a' && c <= 'f') return 10 + (c - 'a');
        if (c >= 'A' && c <= 'F') return 10 + (c - 'A');
        return -1;
    };
    auto byte_at = [&](size_t idx) -> int {
        int hi = nibble(hex[idx]);
        int lo = nibble(hex[idx + 1]);
        return (hi < 0 || lo < 0) ? -1 : ((hi << 4) | lo);
    };
    int r = byte_at(start);
    int g = byte_at(start + 2);
    int b = byte_at(start + 4);
    if (r < 0 || g < 0 || b < 0) return false;
    out = glm::vec4(r / 255.0f, g / 255.0f, b / 255.0f, 1.0f);
    return true;
}

} // namespace

liquid_glass_renderer_t::~liquid_glass_renderer_t()
{
    free_resources();
}

bool liquid_glass_renderer_t::ensure_compiled()
{
    if (compiled) return true;
    if (compile_failed) return false;

    gl_state_guard_t guard;

    glass_prog = link_es3_program(GLASS_VERT_ES3, GLASS_FRAG_ES3);
    kawase_down_prog = link_es3_program(FULLSCREEN_VERT_ES3, KAWASE_DOWN_FRAG_ES3);
    kawase_up_prog = link_es3_program(FULLSCREEN_VERT_ES3, KAWASE_UP_FRAG_ES3);

    if (!glass_prog || !kawase_down_prog || !kawase_up_prog)
    {
        compile_failed = true;
        if (glass_prog) { glDeleteProgram(glass_prog); glass_prog = 0; }
        if (kawase_down_prog) { glDeleteProgram(kawase_down_prog); kawase_down_prog = 0; }
        if (kawase_up_prog) { glDeleteProgram(kawase_up_prog); kawase_up_prog = 0; }
        return false;
    }

    locs.u_mvp = glGetUniformLocation(glass_prog, "u_mvp");
    locs.u_opacity = glGetUniformLocation(glass_prog, "u_opacity");
    locs.u_cornerRadius = glGetUniformLocation(glass_prog, "u_cornerRadius");
    locs.u_squircleSmooth = glGetUniformLocation(glass_prog, "u_squircleSmooth");
    locs.u_padPx = glGetUniformLocation(glass_prog, "u_padPx");
    locs.u_outerPad = glGetUniformLocation(glass_prog, "u_outerPad");
    locs.u_topCornersOnly = glGetUniformLocation(glass_prog, "u_topCornersOnly");
    locs.u_highQualityFrost = glGetUniformLocation(glass_prog, "u_highQualityFrost");
    locs.u_flipY = glGetUniformLocation(glass_prog, "u_flipY");
    locs.u_itemSize = glGetUniformLocation(glass_prog, "u_itemSize");
    locs.u_cardCenter = glGetUniformLocation(glass_prog, "u_cardCenter");
    locs.u_cropRect = glGetUniformLocation(glass_prog, "u_cropRect");
    locs.u_texelSize = glGetUniformLocation(glass_prog, "u_texelSize");
    locs.u_hasBlurTex = glGetUniformLocation(glass_prog, "u_hasBlurTex");
    locs.u_tintColor = glGetUniformLocation(glass_prog, "u_tintColor");
    locs.u_modeParams = glGetUniformLocation(glass_prog, "u_modeParams");
    locs.u_faceTone = glGetUniformLocation(glass_prog, "u_faceTone");
    locs.u_faceBend = glGetUniformLocation(glass_prog, "u_faceBend");
    locs.u_faceLight = glGetUniformLocation(glass_prog, "u_faceLight");
    locs.u_frostParams = glGetUniformLocation(glass_prog, "u_frostParams");
    locs.u_liquidLight = glGetUniformLocation(glass_prog, "u_liquidLight");
    locs.u_liquidExtra = glGetUniformLocation(glass_prog, "u_liquidExtra");
    locs.u_mirrorParams = glGetUniformLocation(glass_prog, "u_mirrorParams");
    locs.u_aimParams = glGetUniformLocation(glass_prog, "u_aimParams");
    locs.u_pressGlow = glGetUniformLocation(glass_prog, "u_pressGlow");
    locs.u_pressLight = glGetUniformLocation(glass_prog, "u_pressLight");
    locs.u_lightTint = glGetUniformLocation(glass_prog, "u_lightTint");
    locs.u_accentRim = glGetUniformLocation(glass_prog, "u_accentRim");
    locs.u_shadowParams = glGetUniformLocation(glass_prog, "u_shadowParams");
    locs.u_bgTex = glGetUniformLocation(glass_prog, "u_bgTex");
    locs.u_blurredBgTex = glGetUniformLocation(glass_prog, "u_blurredBgTex");

    kd_tex = glGetUniformLocation(kawase_down_prog, "u_tex");
    kd_halfpixel = glGetUniformLocation(kawase_down_prog, "u_halfpixel");
    kd_offset = glGetUniformLocation(kawase_down_prog, "u_offset");

    ku_tex = glGetUniformLocation(kawase_up_prog, "u_tex");
    ku_halfpixel = glGetUniformLocation(kawase_up_prog, "u_halfpixel");
    ku_offset = glGetUniformLocation(kawase_up_prog, "u_offset");

    glGenVertexArrays(1, &vao);
    glGenBuffers(1, &vbo);
    glBindVertexArray(vao);
    glBindBuffer(GL_ARRAY_BUFFER, vbo);
    glBufferData(GL_ARRAY_BUFFER, sizeof(float) * 16, nullptr, GL_STREAM_DRAW);
    glEnableVertexAttribArray(0);
    glVertexAttribPointer(0, 2, GL_FLOAT, GL_FALSE, sizeof(float) * 4, reinterpret_cast<const void*>(0));
    glEnableVertexAttribArray(1);
    glVertexAttribPointer(1, 2, GL_FLOAT, GL_FALSE, sizeof(float) * 4, reinterpret_cast<const void*>(sizeof(float) * 2));

    compiled = true;
    return true;
}

void liquid_glass_renderer_t::free_fbo(fbo_slot_t& slot)
{
    if (slot.fbo)
    {
        glDeleteFramebuffers(1, &slot.fbo);
        slot.fbo = 0;
    }
    if (slot.tex)
    {
        glDeleteTextures(1, &slot.tex);
        slot.tex = 0;
    }
    slot.w = 0;
    slot.h = 0;
    slot.last_used = 0;
    slot.has_mips = false;
}

void liquid_glass_renderer_t::free_resources()
{
    if (!compiled && !vao && !vbo && !glass_prog)
    {
        return;
    }

    wf::gles::run_in_context_if_gles([&] {
        gl_state_guard_t guard;
        for (auto& s : sharp_pool) free_fbo(s);
        free_fbo(kawase_half);
        free_fbo(kawase_quarter);
        free_fbo(kawase_out);
        if (vao) { glDeleteVertexArrays(1, &vao); vao = 0; }
        if (vbo) { glDeleteBuffers(1, &vbo); vbo = 0; }
        if (glass_prog) { glDeleteProgram(glass_prog); glass_prog = 0; }
        if (kawase_down_prog) { glDeleteProgram(kawase_down_prog); kawase_down_prog = 0; }
        if (kawase_up_prog) { glDeleteProgram(kawase_up_prog); kawase_up_prog = 0; }
    });
    compiled = false;
    compile_failed = false;
}

bool liquid_glass_renderer_t::ensure_fbo(fbo_slot_t& slot, int w, int h, bool mipmap_filter)
{
    w = std::max(1, w);
    h = std::max(1, h);
    if (slot.fbo && slot.tex && slot.w == w && slot.h == h && slot.has_mips == mipmap_filter)
    {
        return true;
    }

    if (!slot.tex) glGenTextures(1, &slot.tex);
    if (!slot.fbo) glGenFramebuffers(1, &slot.fbo);

    glBindTexture(GL_TEXTURE_2D, slot.tex);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_S, GL_CLAMP_TO_EDGE);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_T, GL_CLAMP_TO_EDGE);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_LINEAR);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, mipmap_filter ? GL_LINEAR_MIPMAP_LINEAR : GL_LINEAR);
    glTexImage2D(GL_TEXTURE_2D, 0, GL_RGBA8, w, h, 0, GL_RGBA, GL_UNSIGNED_BYTE, nullptr);

    glBindFramebuffer(GL_FRAMEBUFFER, slot.fbo);
    glFramebufferTexture2D(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_TEXTURE_2D, slot.tex, 0);
    GLenum status = glCheckFramebufferStatus(GL_FRAMEBUFFER);
    if (status != GL_FRAMEBUFFER_COMPLETE)
    {
        LOGE("mg-glass: incomplete FBO (", w, "x", h, "): ", status);
        return false;
    }

    slot.w = w;
    slot.h = h;
    slot.has_mips = mipmap_filter;
    return true;
}

liquid_glass_renderer_t::fbo_slot_t& liquid_glass_renderer_t::acquire_sharp_slot(int w, int h, bool with_mips)
{
    ++use_counter;
    for (auto& s : sharp_pool)
    {
        if (s.fbo && s.w == w && s.h == h && s.has_mips == with_mips)
        {
            s.last_used = use_counter;
            return s;
        }
    }
    // Evict least-recently-used slot
    int best = 0;
    for (int i = 1; i < POOL_SLOTS; ++i)
    {
        if (sharp_pool[i].last_used < sharp_pool[best].last_used)
        {
            best = i;
        }
    }
    ensure_fbo(sharp_pool[best], w, h, with_mips);
    sharp_pool[best].last_used = use_counter;
    return sharp_pool[best];
}

void liquid_glass_renderer_t::run_kawase_blur(GLuint src_tex, int src_w, int src_h, float blur_sigma)
{
    int hw = std::max(8, (src_w + 1) / 2);
    int hh = std::max(8, (src_h + 1) / 2);
    int qw = std::max(4, (hw + 1) / 2);
    int qh = std::max(4, (hh + 1) / 2);

    if (!ensure_fbo(kawase_half, hw, hh, false) ||
        !ensure_fbo(kawase_quarter, qw, qh, false) ||
        !ensure_fbo(kawase_out, hw, hh, false))
    {
        return;
    }

    static constexpr float fs_quad[16] = {
        -1.0f, -1.0f, 0.0f, 0.0f,
         1.0f, -1.0f, 1.0f, 0.0f,
         1.0f,  1.0f, 1.0f, 1.0f,
        -1.0f,  1.0f, 0.0f, 1.0f,
    };

    glDisable(GL_SCISSOR_TEST);
    glDisable(GL_BLEND);

    glBindVertexArray(vao);
    glBindBuffer(GL_ARRAY_BUFFER, vbo);
    glBufferSubData(GL_ARRAY_BUFFER, 0, sizeof(fs_quad), fs_quad);

    float offset = std::clamp(blur_sigma * 0.22f, 1.0f, 3.0f);

    // Downsample 1: src -> half
    glBindFramebuffer(GL_FRAMEBUFFER, kawase_half.fbo);
    glViewport(0, 0, hw, hh);
    glUseProgram(kawase_down_prog);
    glActiveTexture(GL_TEXTURE0);
    glBindTexture(GL_TEXTURE_2D, src_tex);
    glUniform1i(kd_tex, 0);
    glUniform2f(kd_halfpixel, 0.5f / static_cast<float>(src_w), 0.5f / static_cast<float>(src_h));
    glUniform1f(kd_offset, offset);
    glDrawArrays(GL_TRIANGLE_FAN, 0, 4);

    // Downsample 2: half -> quarter
    glBindFramebuffer(GL_FRAMEBUFFER, kawase_quarter.fbo);
    glViewport(0, 0, qw, qh);
    glBindTexture(GL_TEXTURE_2D, kawase_half.tex);
    glUniform2f(kd_halfpixel, 0.5f / static_cast<float>(hw), 0.5f / static_cast<float>(hh));
    glUniform1f(kd_offset, offset);
    glDrawArrays(GL_TRIANGLE_FAN, 0, 4);

    // Upsample 1: quarter -> out (half res)
    glBindFramebuffer(GL_FRAMEBUFFER, kawase_out.fbo);
    glViewport(0, 0, hw, hh);
    glUseProgram(kawase_up_prog);
    glBindTexture(GL_TEXTURE_2D, kawase_quarter.tex);
    glUniform1i(ku_tex, 0);
    glUniform2f(ku_halfpixel, 0.5f / static_cast<float>(qw), 0.5f / static_cast<float>(qh));
    glUniform1f(ku_offset, offset);
    glDrawArrays(GL_TRIANGLE_FAN, 0, 4);
}

void liquid_glass_renderer_t::draw_glass_quad(
    const wf::render_target_t& target,
    const wf::region_t& damage,
    GLuint sharp_tex,
    int sharp_w,
    int sharp_h,
    GLuint blur_tex,
    const wlr_fbox& crop_logic,
    bool flip_y,
    const card_params_t& card)
{
    const float outer_pad = card.outer_pad();
    const float x1 = card.x - outer_pad;
    const float y1 = card.y - outer_pad;
    const float x2 = card.x + card.w + outer_pad;
    const float y2 = card.y + card.h + outer_pad;

    const float verts[16] = {
        x1, y1, 0.0f, 0.0f,
        x2, y1, 1.0f, 0.0f,
        x2, y2, 1.0f, 1.0f,
        x1, y2, 0.0f, 1.0f,
    };

    glm::mat4 mvp = wf::gles::render_target_orthographic_projection(target);

    glUseProgram(glass_prog);
    glUniformMatrix4fv(locs.u_mvp, 1, GL_FALSE, &mvp[0][0]);
    glUniform1f(locs.u_opacity, std::clamp(card.opacity, 0.0f, 1.0f));
    glUniform1f(locs.u_cornerRadius, card.corner_radius);
    glUniform1f(locs.u_squircleSmooth, card.squircle_smooth);
    glUniform1f(locs.u_padPx, card.bar_mode ? 0.0f : card.pad_px);
    glUniform1f(locs.u_outerPad, outer_pad);
    glUniform1f(locs.u_topCornersOnly, card.top_corners_only ? 1.0f : 0.0f);
    glUniform1f(locs.u_highQualityFrost, card.high_quality_frost ? 1.0f : 0.0f);
    glUniform1f(locs.u_flipY, flip_y ? 1.0f : 0.0f);

    glUniform2f(locs.u_itemSize, std::max(2.0f, card.w), std::max(2.0f, card.h));
    glUniform2f(locs.u_cardCenter, card.x + card.w * 0.5f, card.y + card.h * 0.5f);
    glUniform4f(locs.u_cropRect,
        static_cast<float>(crop_logic.x),
        static_cast<float>(crop_logic.y),
        std::max(1.0f, static_cast<float>(crop_logic.width)),
        std::max(1.0f, static_cast<float>(crop_logic.height)));
    glUniform2f(locs.u_texelSize,
        0.5f / static_cast<float>(std::max(1, sharp_w)),
        0.5f / static_cast<float>(std::max(1, sharp_h)));
    glUniform1f(locs.u_hasBlurTex, blur_tex ? 1.0f : 0.0f);

    glUniform4fv(locs.u_tintColor, 1, &card.tint_color[0]);
    glUniform4fv(locs.u_modeParams, 1, &card.mode_params[0]);
    glUniform4fv(locs.u_faceTone, 1, &card.face_tone[0]);
    glUniform4fv(locs.u_faceBend, 1, &card.face_bend[0]);
    glUniform4fv(locs.u_faceLight, 1, &card.face_light[0]);
    glUniform4fv(locs.u_frostParams, 1, &card.frost_params[0]);
    glUniform4fv(locs.u_liquidLight, 1, &card.liquid_light[0]);
    glUniform4fv(locs.u_liquidExtra, 1, &card.liquid_extra[0]);
    glUniform4fv(locs.u_mirrorParams, 1, &card.mirror_params[0]);
    glUniform4fv(locs.u_aimParams, 1, &card.aim_params[0]);
    glUniform4fv(locs.u_pressGlow, 1, &card.press_glow[0]);
    glUniform4fv(locs.u_pressLight, 1, &card.press_light[0]);
    glUniform4fv(locs.u_lightTint, 1, &card.light_tint[0]);
    glUniform4fv(locs.u_accentRim, 1, &card.accent_rim[0]);
    glUniform4fv(locs.u_shadowParams, 1, &card.shadow_params[0]);

    glActiveTexture(GL_TEXTURE0);
    glBindTexture(GL_TEXTURE_2D, sharp_tex);
    glUniform1i(locs.u_bgTex, 0);

    glActiveTexture(GL_TEXTURE1);
    glBindTexture(GL_TEXTURE_2D, blur_tex ? blur_tex : sharp_tex);
    glUniform1i(locs.u_blurredBgTex, 1);

    glEnable(GL_BLEND);
    glBlendFuncSeparate(GL_ONE, GL_ONE_MINUS_SRC_ALPHA, GL_ONE, GL_ONE_MINUS_SRC_ALPHA);

    glBindVertexArray(vao);
    glBindBuffer(GL_ARRAY_BUFFER, vbo);
    glBufferSubData(GL_ARRAY_BUFFER, 0, sizeof(verts), verts);

    glEnable(GL_SCISSOR_TEST);
    for (const auto& box : damage)
    {
        wf::gles::render_target_logic_scissor(target, wlr_box_from_pixman_box(box));
        glDrawArrays(GL_TRIANGLE_FAN, 0, 4);
    }
    glDisable(GL_SCISSOR_TEST);
}

void liquid_glass_renderer_t::draw_card_from_target(
    const wf::render_target_t& target,
    const wf::region_t& damage,
    const card_params_t& card)
{
    if (card.w < 1.0f || card.h < 1.0f || card.opacity <= 0.001f)
    {
        return;
    }

    wf::geometry_t draw_box = card.draw_bbox();
    wf::region_t card_dmg = damage & draw_box;
    if (card_dmg.empty())
    {
        return;
    }

    if (!ensure_compiled())
    {
        return;
    }

    gl_state_guard_t guard;

    const GLuint target_fbo = static_cast<GLuint>(guard.draw_fbo);
    const auto fb_size = target.get_size();
    if (fb_size.width <= 0 || fb_size.height <= 0)
    {
        return;
    }

    // Compute cropped backdrop capture box around the card's glass area + optical margin,
    // clamped cleanly to the render target's logical geometry.
    wf::geometry_t gbox = card.glass_bbox();
    int margin = card.optical_margin();
    int sx1 = std::max(target.geometry.x, gbox.x - margin);
    int sy1 = std::max(target.geometry.y, gbox.y - margin);
    int sx2 = std::min(target.geometry.x + target.geometry.width, gbox.x + gbox.width + margin);
    int sy2 = std::min(target.geometry.y + target.geometry.height, gbox.y + gbox.height + margin);

    if (sx2 <= sx1 || sy2 <= sy1)
    {
        return;
    }

    wlr_box sample_logic{sx1, sy1, sx2 - sx1, sy2 - sy1};
    wlr_box fb_box = target.framebuffer_box_from_geometry_box(sample_logic);

    // Clamp physical framebuffer rect strictly within [0, fb_size]
    int fx1 = std::clamp(fb_box.x, 0, fb_size.width);
    int fy1 = std::clamp(fb_box.y, 0, fb_size.height);
    int fx2 = std::clamp(fb_box.x + fb_box.width, 0, fb_size.width);
    int fy2 = std::clamp(fb_box.y + fb_box.height, 0, fb_size.height);
    int cap_w = fx2 - fx1;
    int cap_h = fy2 - fy1;
    if (cap_w <= 0 || cap_h <= 0)
    {
        return;
    }

    // Project back to exact sub-pixel logical rect for pixel-locked 1.25x fractional UV alignment
    wlr_fbox clamped_fb{
        static_cast<double>(fx1),
        static_cast<double>(fy1),
        static_cast<double>(cap_w),
        static_cast<double>(cap_h),
    };
    wlr_fbox crop_logic = target.geometry_fbox_from_framebuffer_box(clamped_fb);

    const bool want_mips = card.needs_mipmaps();
    fbo_slot_t& sharp = acquire_sharp_slot(cap_w, cap_h, want_mips);
    if (!sharp.fbo || !sharp.tex)
    {
        return;
    }

    // Blit live underlying framebuffer region into sharp scratch FBO (zero self-capture)
    glDisable(GL_SCISSOR_TEST);
    glDisable(GL_BLEND);
    glBindFramebuffer(GL_READ_FRAMEBUFFER, target_fbo);
    glBindFramebuffer(GL_DRAW_FRAMEBUFFER, sharp.fbo);
    glBlitFramebuffer(
        fx1, fy1, fx2, fy2,
        0, 0, cap_w, cap_h,
        GL_COLOR_BUFFER_BIT, GL_NEAREST);

    if (want_mips)
    {
        glActiveTexture(GL_TEXTURE0);
        glBindTexture(GL_TEXTURE_2D, sharp.tex);
        glGenerateMipmap(GL_TEXTURE_2D);
    }

    GLuint blur_tex = 0;
    if (card.needs_blur_pass())
    {
        run_kawase_blur(sharp.tex, cap_w, cap_h, std::max(card.frost_params.x, 4.0f));
        blur_tex = kawase_out.tex;
    }

    // Restore target FBO & full target viewport before drawing the Liquid Glass card
    glBindFramebuffer(GL_FRAMEBUFFER, target_fbo);
    glViewport(0, 0, fb_size.width, fb_size.height);

    // Note: Wayfire's wlroots GLES2 render targets have gl_y = 0 at logical top (flip_y = false).
    draw_glass_quad(target, card_dmg, sharp.tex, cap_w, cap_h, blur_tex, crop_logic, false, card);
}

void liquid_glass_renderer_t::draw_card_from_texture(
    const wf::render_target_t& target,
    const wf::region_t& damage,
    GLuint backdrop_tex,
    const wlr_fbox& backdrop_geom,
    bool flip_y,
    const card_params_t& card)
{
    if (!backdrop_tex || card.w < 1.0f || card.h < 1.0f || card.opacity <= 0.001f)
    {
        return;
    }

    wf::geometry_t draw_box = card.draw_bbox();
    wf::region_t card_dmg = damage & draw_box;
    if (card_dmg.empty())
    {
        return;
    }

    if (!ensure_compiled())
    {
        return;
    }

    gl_state_guard_t guard;

    const GLuint target_fbo = static_cast<GLuint>(guard.draw_fbo);
    const auto fb_size = target.get_size();
    int tex_w = std::max(1, static_cast<int>(std::round(backdrop_geom.width * target.scale)));
    int tex_h = std::max(1, static_cast<int>(std::round(backdrop_geom.height * target.scale)));

    GLuint blur_tex = 0;
    if (card.needs_blur_pass())
    {
        run_kawase_blur(backdrop_tex, tex_w, tex_h, std::max(card.frost_params.x, 4.0f));
        blur_tex = kawase_out.tex;
    }

    glBindFramebuffer(GL_FRAMEBUFFER, target_fbo);
    glViewport(0, 0, fb_size.width, fb_size.height);

    draw_glass_quad(target, card_dmg, backdrop_tex, tex_w, tex_h, blur_tex, backdrop_geom, flip_y, card);
}

// =============================================================================
// Hot-reloading liquid-glass.json + theme.json profile loader
// =============================================================================
liquid_glass_config_t::liquid_glass_config_t()
{
    const char *home = std::getenv("HOME");
    std::string home_str = home ? home : "/home/lordofthesticks";
    config_path = home_str + "/.config/material-glass/liquid-glass.json";
    example_path = home_str + "/.config/material-glass/liquid-glass.json.example";
    theme_path = home_str + "/.local/state/material-glass/theme.json";

    // Default light overrides matching GlassConfig.qml
    light_profile = dark_profile;
    light_profile.surface_style = "frosted";
    light_profile.dispersion = 0.40f;
    light_profile.blur_radius = 2.0f;
    light_profile.frost_gamma = 1.4f;
    light_profile.saturation = 1.2f;
    light_profile.tint = glm::vec4(1.0f, 1.0f, 1.0f, 0.08f);
    light_profile.adaptive_scrim = 0.34f;
    light_profile.tone_lift = 0.39f;
    light_profile.tone_gain = 0.55f;
    light_profile.tone_curve = 0.06f;
    light_profile.shine = 0.297f;
    light_profile.sheen = 0.099f;
    light_profile.hairline = 0.38f;
    light_profile.hairline_cap = 0.30f;
    light_profile.bezel_shine = 0.14f;
    light_profile.accent_rim = 0.12f;
    light_profile.shadow_opacity = 0.12f;

    reload_if_changed();
}

void liquid_glass_config_t::load_config_file(const std::string& path)
{
    std::string raw = read_file_str(path);
    if (raw.empty()) return;

    wf::json_t root;
    if (wf::json_t::parse_string(raw, root).has_value() || !root.is_object())
    {
        return;
    }

    auto apply_block = [](profile_t& p, const wf::json_reference_t& obj) {
        if (!obj.is_object()) return;
        if (obj.has_member("surface") && obj["surface"].is_object())
        {
            auto s = obj["surface"];
            p.surface_style = json_str(s, "style", json_str(s, "surfaceStyle", p.surface_style));
            p.squircle_smoothing = std::clamp(json_num(s, "squircleSmoothing", p.squircle_smoothing), 0.0f, 100.0f);
            p.tint_amount = std::clamp(json_num(s, "tintAmount", p.tint_amount), 0.0f, 1.0f);
        }
        if (obj.has_member("material") && obj["material"].is_object())
        {
            auto m = obj["material"];
            p.bezel_width = std::clamp(json_num(m, "bezelWidth", p.bezel_width), 4.0f, 48.0f);
            p.refraction = std::clamp(json_num(m, "refraction", p.refraction), 0.0f, 2.0f);
            p.dispersion = std::clamp(json_num(m, "dispersion", p.dispersion), 0.0f, 1.0f);
            p.blur_radius = std::clamp(json_num(m, "blurRadius", p.blur_radius), 0.0f, 32.0f);
            p.frost_gamma = std::clamp(json_num(m, "frostGamma", p.frost_gamma), 0.4f, 2.2f);
            p.saturation = std::clamp(json_num(m, "saturation", p.saturation), 0.5f, 2.2f);
            p.adaptive_scrim = std::clamp(json_num(m, "adaptiveScrim", p.adaptive_scrim), 0.0f, 0.8f);
            p.high_quality_frost = json_bool(m, "highQualityFrost", p.high_quality_frost);
            if (m.has_member("tint") && m["tint"].is_object())
            {
                auto t = m["tint"];
                p.tint.r = std::clamp(json_num(t, "r", p.tint.r * 255.0f), 0.0f, 255.0f) / 255.0f;
                p.tint.g = std::clamp(json_num(t, "g", p.tint.g * 255.0f), 0.0f, 255.0f) / 255.0f;
                p.tint.b = std::clamp(json_num(t, "b", p.tint.b * 255.0f), 0.0f, 255.0f) / 255.0f;
                p.tint.a = std::clamp(json_num(t, "a", p.tint.a), 0.0f, 1.0f);
            }
        }
        if (obj.has_member("tone") && obj["tone"].is_object())
        {
            auto tn = obj["tone"];
            p.tone_lift = std::clamp(json_num(tn, "lift", p.tone_lift), 0.0f, 0.85f);
            p.tone_gain = std::clamp(json_num(tn, "gain", p.tone_gain), 0.1f, 1.4f);
            p.tone_curve = std::clamp(json_num(tn, "curve", p.tone_curve), 0.0f, 0.8f);
        }
        if (obj.has_member("lighting") && obj["lighting"].is_object())
        {
            auto l = obj["lighting"];
            p.shine = std::clamp(json_num(l, "shine", p.shine), 0.0f, 1.0f);
            p.sheen = std::clamp(json_num(l, "sheen", p.sheen), 0.0f, 0.5f);
            p.hairline = std::clamp(json_num(l, "hairline", p.hairline), 0.0f, 1.0f);
            p.hairline_cap = std::clamp(json_num(l, "hairlineCap", p.hairline_cap), 0.0f, 1.0f);
            p.rim_intensity = std::clamp(json_num(l, "rimIntensity", p.rim_intensity), 0.0f, 1.5f);
            p.inner_shading = std::clamp(json_num(l, "innerShading", p.inner_shading), 0.0f, 0.5f);
            p.top_reflection = std::clamp(json_num(l, "topReflection", p.top_reflection), 0.0f, 1.0f);
            p.fresnel = std::clamp(json_num(l, "fresnel", p.fresnel), 0.0f, 0.4f);
            p.caustic = std::clamp(json_num(l, "caustic", p.caustic), 0.0f, 0.4f);
            p.bezel_shine = std::clamp(json_num(l, "bezelShine", p.bezel_shine), 0.0f, 1.0f);
            p.accent_rim = std::clamp(json_num(l, "accentRim", p.accent_rim), 0.0f, 0.5f);
        }
        if (obj.has_member("mirror") && obj["mirror"].is_object())
        {
            auto mr = obj["mirror"];
            p.mirror_enabled = json_bool(mr, "enabled", p.mirror_enabled);
            p.mirror_line = std::clamp(json_num(mr, "line", p.mirror_line), 0.0f, 1.5f);
            p.mirror_band = std::clamp(json_num(mr, "band", p.mirror_band), 0.0f, 1.5f);
            p.mirror_reach = std::clamp(json_num(mr, "reach", p.mirror_reach), 12.0f, 96.0f);
            p.mirror_gain = std::clamp(json_num(mr, "gain", p.mirror_gain), 0.0f, 3.0f);
        }
        if (obj.has_member("shadow") && obj["shadow"].is_object())
        {
            auto sh = obj["shadow"];
            p.shadow_opacity = std::clamp(json_num(sh, "opacity", p.shadow_opacity), 0.0f, 0.6f);
            p.shadow_blur = std::clamp(json_num(sh, "blur", p.shadow_blur), 2.0f, 64.0f);
            p.shadow_offset_y = std::clamp(json_num(sh, "offsetY", p.shadow_offset_y), 0.0f, 32.0f);
        }
        if (obj.has_member("debug") && obj["debug"].is_object())
        {
            p.step = std::clamp(static_cast<int>(std::round(json_num(obj["debug"], "step", static_cast<float>(p.step)))), 0, 9);
        }
    };

    profile_t base_dark;
    apply_block(base_dark, root);
    dark_profile = base_dark;

    profile_t base_light = base_dark;
    if (root.has_member("light") && root["light"].is_object())
    {
        apply_block(base_light, root["light"]);
    }
    light_profile = base_light;
}

void liquid_glass_config_t::load_theme_file(const std::string& path)
{
    std::string raw = read_file_str(path);
    if (raw.empty()) return;

    wf::json_t root;
    if (wf::json_t::parse_string(raw, root).has_value() || !root.is_object())
    {
        return;
    }

    light_mode = (json_str(root, "mode", "dark") == "light");
    if (root.has_member("colors") && root["colors"].is_object())
    {
        auto c = root["colors"];
        parse_hex_color(json_str(c, "surface_container", ""), m3_surface_container);
        parse_hex_color(json_str(c, "primary", ""), m3_accent);
    }
}

bool liquid_glass_config_t::reload_if_changed()
{
    bool changed = false;

    struct stat st{};
    std::string active_cfg = config_path;
    if (stat(active_cfg.c_str(), &st) != 0)
    {
        active_cfg = example_path;
        if (stat(active_cfg.c_str(), &st) != 0)
        {
            active_cfg.clear();
        }
    }
    if (!active_cfg.empty() && st.st_mtime != last_config_mtime)
    {
        last_config_mtime = st.st_mtime;
        load_config_file(active_cfg);
        changed = true;
    }

    struct stat tst{};
    if (stat(theme_path.c_str(), &tst) == 0 && tst.st_mtime != last_theme_mtime)
    {
        last_theme_mtime = tst.st_mtime;
        load_theme_file(theme_path);
        changed = true;
    }

    return changed;
}

card_params_t liquid_glass_config_t::make_card(
    float x, float y, float w, float h,
    float /*screen_w*/, float /*screen_h*/, float dpr,
    float corner_radius, float opacity,
    const std::string& surface_override) const
{
    const profile_t& p = light_mode ? light_profile : dark_profile;
    const float lp = light_mode ? 1.0f : 0.0f;
    const float dark_p = 1.0f - lp;

    const std::string& style = surface_override.empty() ? p.surface_style : surface_override;
    int style_int = 0;
    if (style == "frosted") style_int = 1;
    else if (style == "clear") style_int = 2;
    else if (style == "liquid") style_int = 3;

    const bool is_frosted = (style_int == 1);
    const bool is_clear = (style_int == 2);
    const bool is_liquid = (style_int == 3);

    const float shorter = std::max(2.0f, std::min(w, h));
    const float frosted_more = is_frosted ? (std::clamp(p.tint_amount, 0.0f, 1.0f) - 0.5f) : 0.0f;
    const float frosted_range = 1.0f - (dark_p > 0.5f ? 0.3f : 0.5f) * frosted_more;

    const float eff_bezel = std::min(
        p.bezel_width * (is_clear ? 1.4f : (is_liquid ? 1.35f : 1.0f)),
        shorter * (is_clear ? 0.36f : 0.25f));
    const float eff_pull = std::min(
        p.refraction * (is_clear ? 1.3f : 1.0f),
        120.0f / shorter);
    const float eff_blur = is_clear
        ? (p.blur_radius * 0.15f)
        : (is_frosted ? std::max(0.0f, p.blur_radius * (1.0f + 0.8f * frosted_more)) : p.blur_radius);
    const float eff_disp = is_clear ? std::max(p.dispersion, 0.22f) : p.dispersion;
    const float eff_dim = is_clear ? (p.adaptive_scrim * 0.6f) : 0.0f;
    const float eff_kit_mix = is_liquid ? 1.0f : ((style_int == 0) ? dark_p : 0.0f);
    const float eff_hairline = (style_int == 0) ? (p.hairline * lp) : p.hairline;

    const float eff_lift = (is_clear || is_liquid) ? 0.0f
        : (is_frosted && frosted_more != 0.0f && lp > 0.5f
            ? std::clamp(p.tone_lift * (1.0f + 0.5f * frosted_more), 0.0f, 0.9f)
            : p.tone_lift);
    const float eff_gain = (is_clear || is_liquid) ? 1.0f : (p.tone_gain * frosted_range);
    const float eff_curve = (is_clear || is_liquid) ? 0.0f : (p.tone_curve * frosted_range);
    const float eff_sat = is_clear ? 1.0f : (p.saturation * (1.0f - 0.4f * frosted_more));

    // Blend configured tint with subtle Material 3 surface container harmony (exact GlassCard.qml formula)
    glm::vec4 blended_tint(
        p.tint.r * 0.65f + m3_surface_container.r * 0.35f,
        p.tint.g * 0.65f + m3_surface_container.g * 0.35f,
        p.tint.b * 0.65f + m3_surface_container.b * 0.35f,
        p.tint.a);

    card_params_t c;
    c.x = x;
    c.y = y;
    c.w = w;
    c.h = h;
    c.opacity = opacity;
    c.corner_radius = corner_radius;
    c.squircle_smooth = p.squircle_smoothing / 100.0f;
    c.pad_px = 4.0f;
    c.bar_mode = false;
    c.high_quality_frost = p.high_quality_frost;

    c.tint_color = blended_tint;
    c.mode_params = glm::vec4(static_cast<float>(style_int), dark_p, 1.0f, 0.0f);
    c.face_tone = glm::vec4(eff_lift, eff_gain, eff_curve, eff_sat);
    c.face_bend = glm::vec4(eff_bezel, eff_pull, eff_dim, p.frost_gamma);
    c.face_light = glm::vec4(p.shine, p.sheen, eff_hairline, p.hairline_cap);
    c.frost_params = glm::vec4(eff_blur, eff_disp, p.adaptive_scrim, std::max(1.0f, dpr));
    c.liquid_light = glm::vec4(eff_kit_mix, p.rim_intensity, p.inner_shading, p.top_reflection);
    c.liquid_extra = glm::vec4(p.fresnel, p.caustic, 1.0f, p.bezel_shine);
    c.mirror_params = p.mirror_enabled
        ? glm::vec4(p.mirror_line, p.mirror_band, p.mirror_reach, p.mirror_gain)
        : glm::vec4(0.0f);
    c.aim_params = glm::vec4(-0.55f, -0.835f, 0.35f, static_cast<float>(p.step));
    c.press_glow = glm::vec4(0.0f, 0.0f, 80.0f, 0.0f);
    c.press_light = glm::vec4(0.0f, 0.0f, 100.0f, 0.0f);
    c.light_tint = glm::vec4(0.96f, 0.99f, 1.0f, 0.25f);
    c.accent_rim = glm::vec4(m3_accent.r, m3_accent.g, m3_accent.b, p.accent_rim);
    c.shadow_params = glm::vec4(0.0f, p.shadow_offset_y, p.shadow_blur, p.shadow_opacity);
    return c;
}

} // namespace mg_glass
