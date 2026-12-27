#pragma once

#include <algorithm>
#include <cmath>
#include <cstdint>
#include <cstdlib>
#include <string>
#include <vector>

#include <glm/vec2.hpp>
#include <glm/vec4.hpp>
#include <wayfire/geometry.hpp>

namespace mg_glass
{

struct card_params_t
{
    uint32_t id = 0;

    // Logical output-local coordinates (post-transform, without outward pad/shadow)
    float x = 0.0f;
    float y = 0.0f;
    float w = 0.0f;
    float h = 0.0f;

    float opacity = 1.0f;
    float corner_radius = 16.0f;
    float squircle_smooth = 1.0f;
    float pad_px = 4.0f;
    bool bar_mode = false;
    bool top_corners_only = false;
    bool high_quality_frost = false;

    // Resolved uniform vectors matching quickshell/shaders/liquid_glass.frag 1:1
    glm::vec4 tint_color{0.094f, 0.110f, 0.149f, 0.17f};      // Straight RGBA
    glm::vec4 mode_params{3.0f, 1.0f, 1.0f, 0.0f};            // x=style, y=darkP, z=hasBackdrop, w=barMode
    glm::vec4 face_tone{0.0f, 1.0f, 0.0f, 0.5f};              // lift, gain, curve, saturation
    glm::vec4 face_bend{22.0f, 0.8f, 0.0f, 0.8f};             // bezelPx, pullStrength, dimAmount, frostGamma
    glm::vec4 face_light{0.41f, 0.085f, 0.44f, 0.0f};         // shine, sheen, hairline, hairlineCap
    glm::vec4 frost_params{3.0f, 0.28f, 0.51f, 1.25f};        // blurSigmaPx, dispersion, adaptiveScrim, dpr
    glm::vec4 liquid_light{1.0f, 0.55f, 0.10f, 0.28f};        // kitLightMix, rimIntensity, innerShading, topReflection
    glm::vec4 liquid_extra{0.03f, 0.08f, 1.0f, 0.18f};        // fresnel, caustic, rimWidth, bezelShine
    glm::vec4 mirror_params{1.0f, 0.70f, 56.0f, 1.8f};        // mirrorLine, mirrorBand, mirrorReachPx, mirrorGain
    glm::vec4 aim_params{-0.55f, -0.835f, 0.55f, 9.0f};       // lightDirX, lightDirY, lightFollow, stepMode
    glm::vec4 press_glow{0.0f, 0.0f, 80.0f, 0.0f};            // localX, localY, radiusPx, amount
    glm::vec4 press_light{0.0f, 0.0f, 100.0f, 0.0f};          // localX, localY, radiusPx, strength
    glm::vec4 light_tint{0.96f, 0.99f, 1.0f, 0.35f};          // rgb=celestial tint, a=colorStrength
    glm::vec4 accent_rim{0.60f, 0.78f, 1.0f, 0.16f};          // rgb=Theme.accent, a=accentRimStrength

    // Exterior analytical drop shadow (rendered behind glass edge when !bar_mode)
    // x=offsetX, y=offsetY, z=blurPx, w=opacity
    glm::vec4 shadow_params{0.0f, 8.0f, 24.0f, 0.22f};

    float shadow_pad() const
    {
        if (bar_mode || shadow_params.w <= 0.004f)
        {
            return 0.0f;
        }
        float off = std::max(std::abs(shadow_params.x), std::abs(shadow_params.y));
        return std::ceil(std::max(2.0f, shadow_params.z) * 1.25f + off);
    }

    float outer_pad() const
    {
        if (bar_mode)
        {
            return 0.0f;
        }
        return std::max(std::max(0.0f, pad_px), shadow_pad());
    }

    wf::geometry_t draw_bbox() const
    {
        if (w < 1.0f || h < 1.0f || opacity <= 0.001f)
        {
            return {0, 0, 0, 0};
        }
        float pad = outer_pad();
        int x1 = static_cast<int>(std::floor(x - pad));
        int y1 = static_cast<int>(std::floor(y - pad));
        int x2 = static_cast<int>(std::ceil(x + w + pad));
        int y2 = static_cast<int>(std::ceil(y + h + pad));
        return {x1, y1, std::max(0, x2 - x1), std::max(0, y2 - y1)};
    }

    // Core glass + hairline bbox (without drop shadow — used for exterior reflection capture)
    wf::geometry_t glass_bbox() const
    {
        if (w < 1.0f || h < 1.0f || opacity <= 0.001f)
        {
            return {0, 0, 0, 0};
        }
        float pad = bar_mode ? 0.0f : std::max(0.0f, pad_px);
        int x1 = static_cast<int>(std::floor(x - pad));
        int y1 = static_cast<int>(std::floor(y - pad));
        int x2 = static_cast<int>(std::ceil(x + w + pad));
        int y2 = static_cast<int>(std::ceil(y + h + pad));
        return {x1, y1, std::max(0, x2 - x1), std::max(0, y2 - y1)};
    }

    // Optical reach margin in logical px beyond glass_bbox needed for live mirror, bezel pull & blur
    int optical_margin() const
    {
        float m_reach = ((mirror_params.x + mirror_params.y) > 0.001f && !bar_mode) ? mirror_params.z : 0.0f;
        float b_reach = std::max(0.0f, frost_params.x) * 2.5f;
        float bez_reach = std::max(0.0f, face_bend.x);
        float half_min = std::min(w, h) * 0.5f;
        float pull_reach = std::min(120.0f, half_min * std::max(0.0f, face_bend.y));
        float reach = std::max({m_reach, b_reach, bez_reach, pull_reach});
        return std::clamp(static_cast<int>(std::ceil(reach)) + 8, 12, 112);
    }

    bool needs_blur_pass() const
    {
        if (mode_params.z <= 0.5f) return false;
        if (frost_params.x > 6.5f) return true;
        if (!bar_mode && (mirror_params.x + mirror_params.y) > 0.001f && mirror_params.z > 1.0f) return true;
        if (!bar_mode && face_tone.x > 0.0001f) return true;
        if (frost_params.y > 0.001f && frost_params.x >= 3.5f) return true;
        return false;
    }

    bool needs_mipmaps() const
    {
        if (mode_params.z <= 0.5f) return false;
        if (frost_params.x > 0.05f && frost_params.x <= 12.0f) return true;
        if (frost_params.y > 0.001f && frost_params.x <= 0.05f) return true;
        return false;
    }
};

inline std::string default_socket_path()
{
    const char *xdg = std::getenv("XDG_RUNTIME_DIR");
    if (xdg && xdg[0] != '\0')
    {
        return std::string(xdg) + "/mg-glass.sock";
    }
    return "/tmp/mg-glass.sock";
}

} // namespace mg_glass
