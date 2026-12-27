#include "deco-button.hpp"
#include "deco-theme.hpp"
#include <wayfire/opengl.hpp>
#include <wayfire/plugins/common/cairo-util.hpp>
#include <algorithm>
#include <cmath>

#define HOVERED  1.0
#define NORMAL   0.0
#define PRESSED -0.7

namespace mg_decor
{
button_t::button_t(const decoration_theme_t& t, std::function<void()> damage) :
    theme(t), damage_callback(damage)
{}

void button_t::set_button_type(button_type_t type)
{
    this->type = type;
    this->hover.animate(0, 0);
    if (update_texture())
    {
        add_idle_damage(true);
    }
}

button_type_t button_t::get_button_type() const
{
    return this->type;
}

void button_t::set_hover(bool is_hovered)
{
    if (this->is_hovered == is_hovered)
    {
        return;
    }

    this->is_hovered = is_hovered;
    if (!this->is_pressed)
    {
        this->hover.animate(is_hovered ? HOVERED : NORMAL);
        add_idle_damage();
    }
}

void button_t::set_pressed(bool is_pressed)
{
    if (this->is_pressed == is_pressed)
    {
        return;
    }

    this->is_pressed = is_pressed;
    if (is_pressed)
    {
        this->hover.animate(PRESSED);
    } else
    {
        this->hover.animate(is_hovered ? HOVERED : NORMAL);
    }

    add_idle_damage();
}

void button_t::set_active(bool active)
{
    if (this->is_active != active)
    {
        this->is_active = active;
        if (update_texture())
        {
            add_idle_damage(true);
        }
    }
}

void button_t::set_maximized(bool maximized)
{
    if (this->is_maximized != maximized)
    {
        this->is_maximized = maximized;
        if (update_texture())
        {
            add_idle_damage(true);
        }
    }
}

void button_t::render(const wf::scene::render_instruction_t& data, wf::geometry_t geometry)
{
    update_texture();
    data.pass->add_texture(button_texture.get_texture(), data.target, geometry, data.damage);
    if (this->hover.running())
    {
        add_idle_damage();
    }
}

bool button_t::update_texture()
{
    const double btn_h    = std::max(22.0, std::min(28.0, static_cast<double>(theme.get_title_height() - 8)));
    const double btn_w    = std::round(btn_h * 1.24);
    const bool is_light   = theme.is_light_surface(is_active);
    const wf::color_t fc  = theme.get_font_color();
    const bool fc_changed =
        (std::fabs(last_font_color.r - fc.r) > 1e-4) ||
        (std::fabs(last_font_color.g - fc.g) > 1e-4) ||
        (std::fabs(last_font_color.b - fc.b) > 1e-4) ||
        (std::fabs(last_font_color.a - fc.a) > 1e-4);
    // Quantize hover animation to 16 steps per unit (smooth 130ms fade without redundant 144Hz Cairo redraws)
    const int quant_hover = static_cast<int>(std::lround(static_cast<double>(hover) * 16.0));
    if (has_texture &&
        quant_hover == last_quant_hover &&
        is_active == last_active &&
        is_maximized == last_maximized &&
        is_light == last_is_light &&
        !fc_changed &&
        type == last_type &&
        std::fabs(btn_w - last_btn_w) < 1e-3 &&
        std::fabs(btn_h - last_btn_h) < 1e-3)
    {
        return false;
    }

    decoration_theme_t::button_state_t state = {
        .width          = btn_w,
        .height         = btn_h,
        .border         = 1.0,
        .hover_progress = static_cast<double>(quant_hover) / 16.0,
        .active         = is_active,
        .maximized      = is_maximized,
    };

    auto surface = theme.get_button_surface(type, state);
    this->button_texture = wf::owned_texture_t{surface};
    cairo_surface_destroy(surface);

    has_texture      = true;
    last_quant_hover = quant_hover;
    last_active      = is_active;
    last_maximized   = is_maximized;
    last_is_light    = is_light;
    last_font_color  = fc;
    last_btn_w       = btn_w;
    last_btn_h       = btn_h;
    last_type        = type;
    return true;
}

void button_t::add_idle_damage(bool force_damage)
{
    if (force_damage)
    {
        this->pending_damage = true;
    }

    this->idle_damage.run_once([=] ()
    {
        const bool forced = this->pending_damage;
        this->pending_damage = false;
        if (update_texture() || forced || this->hover.running())
        {
            this->damage_callback();
        }
    });
}

button_t::~button_t()
{}
}
