#pragma once

#include <wayfire/render-manager.hpp>
#include <wayfire/scene-render.hpp>
#include "deco-button.hpp"

namespace mg_decor
{
class decoration_theme_t
{
  public:
    decoration_theme_t();

    int get_title_height() const;
    int get_border_size() const;
    void set_buttons(button_type_t flags);
    button_type_t button_flags = BUTTON_CLOSE;

    wf::color_t get_active_color() const;
    wf::color_t get_inactive_color() const;
    wf::color_t get_font_color() const;
    bool is_light_surface(bool active) const;
    void set_color_changed_callback(std::function<void()> cb);

    /**
     * Render the Material Glass titlebar background with rounded top corners
     * (when rounded == true), vertical depth gradient, top specular sheen,
     * outer 1px glass rim, and bottom hairline divider.
     */
    cairo_surface_t *render_titlebar(int width, int height, double scale,
        bool active, bool rounded) const;

    /**
     * Render side and bottom glass border strips below the titlebar.
     */
    void render_borders(const wf::scene::render_instruction_t& data,
        wf::geometry_t frame_rect, int titlebar_height, int border_thickness,
        bool active) const;

    /**
     * Render crisp centered (or left-padded when narrow) title text.
     */
    cairo_surface_t *render_text(const std::string& text, int width, int height,
        double scale, bool active, int right_reserve) const;

    struct button_state_t
    {
        double width;
        double height;
        double border;
        double hover_progress;
        bool active;
        bool maximized;
    };

    cairo_surface_t *get_button_surface(button_type_t button,
        const button_state_t& state) const;

  private:
    wf::option_wrapper_t<std::string> font{"decoration/font"};
    wf::option_wrapper_t<wf::color_t> font_color{"decoration/font_color"};
    wf::option_wrapper_t<int> title_height{"decoration/title_height"};
    wf::option_wrapper_t<int> border_size{"decoration/border_size"};
    wf::option_wrapper_t<wf::color_t> active_color{"decoration/active_color"};
    wf::option_wrapper_t<wf::color_t> inactive_color{"decoration/inactive_color"};
};
}
