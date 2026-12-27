#ifndef MG_DECO_SUBSURFACE_HPP
#define MG_DECO_SUBSURFACE_HPP

#include <memory>
#include "wayfire/object.hpp"
#include "wayfire/toplevel.hpp"
#include <wayfire/signal-definitions.hpp>
#include <wayfire/toplevel-view.hpp>
#include "../glass/shader.hpp"

namespace mg_decor
{
class glass_decoration_node_t;

struct glass_context_t
{
    mg_glass::liquid_glass_renderer_t renderer;
    mg_glass::liquid_glass_config_t config;
    bool alive = true;

    mg_glass::card_params_t make_titlebar_card(
        float x, float y, float w, float h,
        float dpr, bool active, bool rounded) const;
};

class glass_decorator_t : public wf::custom_data_t
{
    wayfire_toplevel_view view;
    std::shared_ptr<glass_decoration_node_t> deco;

    wf::signal::connection_t<wf::view_activated_state_signal> on_view_activated;
    wf::signal::connection_t<wf::view_geometry_changed_signal> on_view_geometry_changed;
    wf::signal::connection_t<wf::view_fullscreen_signal> on_view_fullscreen;
    wf::signal::connection_t<wf::view_tiled_signal> on_view_tiled;

  public:
    glass_decorator_t(wayfire_toplevel_view view, std::shared_ptr<glass_context_t> glass_ctx);
    ~glass_decorator_t();
    wf::decoration_margins_t get_margins(const wf::toplevel_state_t& state);

    int get_titlebar_height() const;
    bool is_rounded() const;
    void damage_titlebar();
};
}

#endif
