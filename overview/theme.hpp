#pragma once

#include <glm/vec4.hpp>
#include <string>
#include <sys/types.h>
#include <wayfire/plugins/common/cairo-util.hpp>

namespace mg_overview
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
    glm::vec4 error              {1.000f, 0.706f, 0.671f, 1.0f}; // #ffb4ab
    glm::vec4 on_error           {0.412f, 0.000f, 0.020f, 1.0f};
    glm::vec4 error_container    {0.576f, 0.000f, 0.039f, 1.0f};

    // Derived glass UI tokens
    glm::vec4 scrim() const
    {
        return is_light
            ? glm::vec4(0.92f, 0.93f, 0.96f, 0.42f)
            : glm::vec4(surface_lowest.r * 0.75f, surface_lowest.g * 0.75f, surface_lowest.b * 0.82f, 0.56f);
    }

    glm::vec4 strip_bg() const
    {
        return is_light
            ? glm::vec4(1.0f, 1.0f, 1.0f, 0.56f)
            : glm::vec4(surface_low.r, surface_low.g, surface_low.b, 0.68f);
    }

    glm::vec4 glass_border(float alpha = 0.24f) const
    {
        return is_light
            ? glm::vec4(0.12f, 0.14f, 0.18f, alpha * 0.75f)
            : glm::vec4(1.0f, 1.0f, 1.0f, alpha);
    }
};

class overview_theme_t
{
  public:
    overview_theme_t();

    // Checks ~/.local/state/material-glass/theme.json mtime and reloads palette if changed.
    // Returns true if the palette changed (callers should invalidate cached text/icon textures).
    bool reload_if_changed();

    const palette_t& palette() const { return pal; }

    // Renders a crisp HiDPI pill label (window title or workspace name or empty hint).
    // Logical size of the rendered texture is written to out_logical_w/h.
    wf::owned_texture_t render_pill_label(
        const std::string& text,
        int font_px,
        int max_logical_w,
        float scale,
        bool emphasized,
        int& out_logical_w,
        int& out_logical_h) const;

    // Renders a crisp HiDPI circular close ('x') button texture.
    wf::owned_texture_t render_close_button(
        int logical_diameter,
        float scale,
        bool hovered) const;

    // Renders a crisp HiDPI '+' glyph texture for the New Workspace card.
    wf::owned_texture_t render_plus_icon(
        int logical_size,
        float scale,
        bool highlighted) const;

  private:
    palette_t pal;
    std::string theme_path;
    time_t last_mtime = 0;

    static bool parse_hex_color(const std::string& hex, glm::vec4& out);
};

} // namespace mg_overview
