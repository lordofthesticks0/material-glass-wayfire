#pragma once

#include <wayfire/scene-render.hpp>
#include <wayfire/util.hpp>
#include <wayfire/opengl.hpp>
#include <wayfire/render-manager.hpp>
#include <wayfire/util/duration.hpp>
#include <wayfire/plugins/common/cairo-util.hpp>

#include <cairo.h>
#include <pango/pango.h>
#include <pango/pangocairo.h>

namespace mg_decor
{
class decoration_theme_t;

enum button_type_t
{
    BUTTON_CLOSE           = 1 << 0,
    BUTTON_TOGGLE_MAXIMIZE = 1 << 1,
    BUTTON_MINIMIZE        = 1 << 2,
};

class button_t
{
  public:
    button_t(const decoration_theme_t& theme,
        std::function<void()> damage_callback);

    ~button_t();
    button_t(const button_t &) = delete;
    button_t(button_t &&) = delete;
    button_t& operator =(const button_t&) = delete;
    button_t& operator =(button_t&&) = delete;

    void set_button_type(button_type_t type);
    button_type_t get_button_type() const;

    void set_hover(bool is_hovered);
    void set_pressed(bool is_pressed);
    void set_active(bool is_active);
    void set_maximized(bool is_maximized);

    void render(const wf::scene::render_instruction_t& data, wf::geometry_t geometry);

  private:
    const decoration_theme_t& theme;

    button_type_t type = BUTTON_CLOSE;
    wf::owned_texture_t button_texture;

    bool is_hovered   = false;
    bool is_pressed   = false;
    bool is_active    = true;
    bool is_maximized = false;
    wf::animation::simple_animation_t hover{wf::create_option(130)};

    // Cached quantized render state to avoid redundant 2x Cairo surface rasterizations
    int last_quant_hover        = 9999;
    bool last_active            = false;
    bool last_maximized         = false;
    bool last_is_light          = false;
    wf::color_t last_font_color = {0, 0, 0, 0};
    double last_btn_w           = -1.0;
    double last_btn_h           = -1.0;
    button_type_t last_type     = BUTTON_CLOSE;
    bool has_texture            = false;

    std::function<void()> damage_callback;
    wf::wl_idle_call idle_damage;
    bool pending_damage = false;
    void add_idle_damage(bool force_damage = false);
    bool update_texture();
};
}
