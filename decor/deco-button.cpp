#include "deco-button.hpp"
#include "deco-theme.hpp"
#include <wayfire/opengl.hpp>
#include <wayfire/plugins/common/cairo-util.hpp>
#include <algorithm>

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
    update_texture();
    add_idle_damage();
}

button_type_t button_t::get_button_type() const
{
    return this->type;
}

void button_t::set_hover(bool is_hovered)
{
    this->is_hovered = is_hovered;
    if (!this->is_pressed)
    {
        this->hover.animate(is_hovered ? HOVERED : NORMAL);
    }

    add_idle_damage();
}

void button_t::set_pressed(bool is_pressed)
{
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
        update_texture();
        add_idle_damage();
    }
}

void button_t::render(const wf::scene::render_instruction_t& data, wf::geometry_t geometry)
{
    data.pass->add_texture(button_texture.get_texture(), data.target, geometry, data.damage);
    if (this->hover.running())
    {
        add_idle_damage();
    }
}

void button_t::update_texture()
{
    const double btn_size = std::max(18.0, std::min(24.0, theme.get_title_height() * 0.65));
    decoration_theme_t::button_state_t state = {
        .width          = btn_size,
        .height         = btn_size,
        .border         = 1.0,
        .hover_progress = hover,
        .active         = is_active,
    };

    auto surface = theme.get_button_surface(type, state);
    this->button_texture = wf::owned_texture_t{surface};
    cairo_surface_destroy(surface);
}

void button_t::add_idle_damage()
{
    this->idle_damage.run_once([=] ()
    {
        this->damage_callback();
        update_texture();
    });
}

button_t::~button_t()
{}
}
