#pragma once

#include <glm/vec4.hpp>
#include <string>
#include <sys/types.h>
#include <wayfire/plugins/common/cairo-util.hpp>

namespace mg_switcher
{

struct palette_t
{
    bool is_light = false;

    glm::vec4 primary            {0.675f, 0.788f, 0.918f, 1.0f}; // #acc9ea
    glm::vec4 on_primary         {0.075f, 0.196f, 0.302f, 1.0f};
    glm::vec4 primary_container  {0.051f, 0.180f, 0.282f, 1.0f};
    glm::vec4 surface_lowest     {0.051f, 0.055f, 0.063f, 1.0f}; // #0d0e10
    glm::vec4 surface_low        {0.102f, 0.110f, 0.118f, 1.0f}; // #1a1c1e
    glm::vec4 surface_container  {0.118f, 0.125f, 0.133f, 1.0f}; // #1e2022
    glm::vec4 surface_high       {0.161f, 0.165f, 0.173f, 1.0f}; // #292a2c
    glm::vec4 on_surface         {0.890f, 0.886f, 0.898f, 1.0f}; // #e3e2e5
    glm::vec4 on_surface_variant {0.765f, 0.780f, 0.808f, 1.0f}; // #c3c7ce
    glm::vec4 outline            {0.553f, 0.569f, 0.596f, 1.0f};

    // Derived Material Glass overlay tokens (matching mg-overview)
    glm::vec4 panel_bg() const
    {
        return is_light
            ? glm::vec4(0.97f, 0.98f, 1.00f, 0.70f)
            : glm::vec4(surface_low.r, surface_low.g, surface_low.b, 0.74f);
    }

    glm::vec4 selection_fill() const
    {
        return is_light
            ? glm::vec4(primary.r, primary.g, primary.b, 0.22f)
            : glm::vec4(primary.r, primary.g, primary.b, 0.18f);
    }

    glm::vec4 glass_border(float alpha = 0.26f) const
    {
        return is_light
            ? glm::vec4(0.12f, 0.14f, 0.18f, alpha * 0.72f)
            : glm::vec4(1.0f, 1.0f, 1.0f, alpha);
    }
};

class switcher_theme_t
{
  public:
    switcher_theme_t();

    // Checks ~/.local/state/material-glass/theme.json mtime and reloads palette if changed.
    bool reload_if_changed();

    const palette_t& palette() const { return pal; }

    // Renders a crisp HiDPI Material Glass capsule pill label (same visual language as mg-overview).
    wf::owned_texture_t render_pill_label(
        const std::string& text,
        int font_px,
        int max_logical_w,
        float scale,
        bool emphasized,
        int& out_logical_w,
        int& out_logical_h) const;

    // Renders a crisp HiDPI single-line text label (used for compact captions under each card).
    wf::owned_texture_t render_caption_label(
        const std::string& text,
        int font_px,
        int max_logical_w,
        float scale,
        bool selected,
        int& out_logical_w,
        int& out_logical_h) const;

  private:
    palette_t pal;
    std::string theme_path;
    time_t last_mtime = 0;

    static bool parse_hex_color(const std::string& hex, glm::vec4& out);
};

} // namespace mg_switcher
