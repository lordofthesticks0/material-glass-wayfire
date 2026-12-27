#include "wayfire/geometry.hpp"
#include "wayfire/scene-input.hpp"
#include "wayfire/scene-operations.hpp"
#include "wayfire/scene-render.hpp"
#include "wayfire/scene.hpp"
#include "wayfire/signal-provider.hpp"
#include "wayfire/toplevel.hpp"
#include <cmath>
#include <memory>
#define GLM_FORCE_RADIANS
#include <glm/gtc/matrix_transform.hpp>

#include <linux/input-event-codes.h>

#include <wayfire/nonstd/wlroots.hpp>
#include <wayfire/output.hpp>
#include <wayfire/output-layout.hpp>
#include <wayfire/opengl.hpp>
#include <wayfire/core.hpp>
#include <wayfire/render-manager.hpp>
#include <wayfire/view-transform.hpp>
#include <wayfire/signal-definitions.hpp>
#include <wayfire/toplevel-view.hpp>
#include "deco-subsurface.hpp"
#include "deco-layout.hpp"
#include "deco-theme.hpp"
#include <wayfire/window-manager.hpp>
#include <wayfire/plugins/common/cairo-util.hpp>

#include <cairo.h>

namespace mg_decor
{
mg_glass::card_params_t glass_context_t::make_titlebar_card(
    float x, float y, float w, float h,
    float dpr, bool active, bool rounded) const
{
    const float cr = rounded ? std::min(12.0f, std::min(w * 0.5f, h * 0.85f)) : 0.0f;
    auto card = config.make_card(x, y, w, h, w, h, dpr, cr, 1.0f);
    card.top_corners_only = true;
    card.pad_px = 0.0f;
    card.shadow_params = glm::vec4(0.0f);
    // Keep optical reach snappy during window drag while retaining rich top/side reflection
    card.mirror_params.z = std::min(card.mirror_params.z, 36.0f);

    const bool is_light = config.is_light_mode();
    if (!active)
    {
        // Slightly calmer, more frosted glass on unfocused windows so focus stays clear
        card.tint_color.a = std::min(0.65f, card.tint_color.a + (is_light ? 0.14f : 0.16f));
        card.frost_params.x = std::max(card.frost_params.x, 3.0f) * 1.15f;
        card.face_light.x *= 0.65f;
        card.face_light.y *= 0.65f;
        card.liquid_light.y *= 0.55f;
        card.liquid_extra.w *= 0.55f;
        card.accent_rim.a *= 0.35f;
        card.mirror_params.x *= 0.60f;
        card.mirror_params.y *= 0.60f;
    }

    return card;
}

class glass_decoration_node_t : public wf::scene::node_t, public wf::pointer_interaction_t,
    public wf::touch_interaction_t
{
    std::weak_ptr<wf::toplevel_view_interface_t> _view;
    std::weak_ptr<glass_context_t> _glass_ctx;
    wf::signal::connection_t<wf::view_title_changed_signal> title_set =
        [=] (wf::view_title_changed_signal *)
    {
        if (auto view = _view.lock())
        {
            if (current_titlebar > 0 && size.width > 0 && view->get_title() != title_texture.current_text)
            {
                if (auto self = weak_from_this().lock())
                {
                    auto origin = get_offset();
                    wf::scene::damage_node(self,
                        wf::geometry_t{origin.x, origin.y, size.width, current_titlebar});
                }
            }
        }
    };

    void update_title(int width, int height, double scale, bool activated, int right_reserve)
    {
        if (auto view = _view.lock())
        {
            wf::dimensions_t target_size = {
                std::max(1, static_cast<int32_t>(std::ceil(width * scale))),
                std::max(1, static_cast<int32_t>(std::ceil(height * scale)))
            };

            const std::string title = view->get_title();
            const wf::color_t fc    = theme.get_font_color();
            const bool fc_changed   =
                (std::fabs(title_texture.font_color.r - fc.r) > 1e-4) ||
                (std::fabs(title_texture.font_color.g - fc.g) > 1e-4) ||
                (std::fabs(title_texture.font_color.b - fc.b) > 1e-4) ||
                (std::fabs(title_texture.font_color.a - fc.a) > 1e-4);
            if ((title_texture.tex.get_size() != target_size) ||
                (title_texture.current_text != title) ||
                (title_texture.active != activated) ||
                (title_texture.right_reserve != right_reserve) ||
                fc_changed)
            {
                auto surface = theme.render_text(title, width, height, scale, activated, right_reserve);
                title_texture.tex           = wf::owned_texture_t{surface};
                title_texture.current_text  = title;
                title_texture.active        = activated;
                title_texture.right_reserve = right_reserve;
                title_texture.font_color    = fc;
                cairo_surface_destroy(surface);
            }
        }
    }

    void update_titlebar_bg(int width, int height, double scale, bool activated, bool rounded)
    {
        wf::dimensions_t target_size = {
            std::max(1, static_cast<int32_t>(std::ceil(width * scale))),
            std::max(1, static_cast<int32_t>(std::ceil(height * scale)))
        };

        wf::color_t col = activated ? theme.get_active_color() : theme.get_inactive_color();
        const bool col_changed =
            (std::fabs(bg_texture.color.r - col.r) > 1e-4) ||
            (std::fabs(bg_texture.color.g - col.g) > 1e-4) ||
            (std::fabs(bg_texture.color.b - col.b) > 1e-4) ||
            (std::fabs(bg_texture.color.a - col.a) > 1e-4);

        if ((bg_texture.tex.get_size() != target_size) ||
            (bg_texture.active != activated) ||
            (bg_texture.rounded != rounded) ||
            col_changed)
        {
            auto surface = theme.render_titlebar(width, height, scale, activated, rounded);
            bg_texture.tex     = wf::owned_texture_t{surface};
            bg_texture.active  = activated;
            bg_texture.rounded = rounded;
            bg_texture.color   = col;
            cairo_surface_destroy(surface);
        }
    }

    struct
    {
        wf::owned_texture_t tex;
        std::string current_text = "";
        bool active              = false;
        int right_reserve        = -1;
        wf::color_t font_color   = {0, 0, 0, 0};
    } title_texture;

    struct
    {
        wf::owned_texture_t tex;
        bool active       = false;
        bool rounded      = true;
        wf::color_t color = {0, 0, 0, 0};
    } bg_texture;

    bool is_direct_output_target(const wf::render_target_t& target) const
    {
        wlr_buffer *buf = target.get_buffer();
        if (!buf)
        {
            return false;
        }

        if (auto view = _view.lock())
        {
            if (auto *o = view->get_output(); o && o->render)
            {
                auto out_fb = o->render->get_target_framebuffer();
                if (out_fb.get_buffer() == buf && out_fb.get_size() == target.get_size())
                {
                    return true;
                }
            }
        }

        for (auto *o : wf::get_core().output_layout->get_outputs())
        {
            if (!o || !o->render)
            {
                continue;
            }
            auto out_fb = o->render->get_target_framebuffer();
            if (out_fb.get_buffer() == buf && out_fb.get_size() == target.get_size())
            {
                return true;
            }
        }

        return false;
    }

  public:
    mg_decor::decoration_theme_t theme;
    mg_decor::decoration_layout_t layout;
    wf::region_t cached_region;

    wf::dimensions_t size{0, 0};

    int current_thickness = 0;
    int current_titlebar  = 0;
    bool current_rounded  = true;

    glass_decoration_node_t(wayfire_toplevel_view view, std::shared_ptr<glass_context_t> glass_ctx) :
        node_t(false),
        _glass_ctx(std::move(glass_ctx)),
        theme{},
        layout{theme, [=] (wlr_box box)
        {
            if (auto self = weak_from_this().lock())
            {
                wf::scene::damage_node(self, box + get_offset());
            }
        }}
    {
        this->_view = view->weak_from_this();
        view->connect(&title_set);
        theme.set_color_changed_callback([=] ()
        {
            if (auto self = weak_from_this().lock())
            {
                wf::scene::damage_node(self, self->get_bounding_box());
            }
        });
        if (view->parent)
        {
            theme.set_buttons(mg_decor::button_type_t(mg_decor::BUTTON_TOGGLE_MAXIMIZE |
                mg_decor::BUTTON_CLOSE));
        } else
        {
            theme.set_buttons(mg_decor::button_type_t(mg_decor::BUTTON_MINIMIZE |
                mg_decor::BUTTON_TOGGLE_MAXIMIZE | mg_decor::BUTTON_CLOSE));
        }

        layout.set_active(view->activated);
        update_decoration_size();
    }

    wf::point_t get_offset()
    {
        return {-current_thickness, -current_titlebar};
    }

    void render(const wf::scene::render_instruction_t& data)
    {
        auto origin = get_offset();
        wlr_box geometry{origin.x, origin.y, size.width, size.height};

        bool activated = false;
        if (auto view = _view.lock())
        {
            activated = view->activated;
        }

        // 1. Live Liquid Glass titlebar (GLES 3.00 ES shader) with seamless Cairo fallback for offscreen passes
        if ((current_titlebar > 0) && (size.width > 0))
        {
            wlr_box titlebar_box{origin.x, origin.y, size.width, current_titlebar};
            bool drew_live_glass = false;

            if (auto ctx = _glass_ctx.lock(); ctx && ctx->alive && is_direct_output_target(data.target))
            {
                wf::region_t tb_damage = data.damage & titlebar_box;
                if (!tb_damage.empty())
                {
                    const auto card = ctx->make_titlebar_card(
                        static_cast<float>(titlebar_box.x),
                        static_cast<float>(titlebar_box.y),
                        static_cast<float>(titlebar_box.width),
                        static_cast<float>(titlebar_box.height),
                        data.target.scale,
                        activated,
                        current_rounded);

                    bool subpass_ok = false;
                    data.pass->custom_gles_subpass([&] {
                        if (ctx->renderer.ensure_compiled())
                        {
                            ctx->renderer.draw_card_from_target(data.target, tb_damage, card);
                            subpass_ok = true;
                        }
                    });
                    drew_live_glass = subpass_ok;
                } else
                {
                    drew_live_glass = true;
                }

                if (drew_live_glass)
                {
                    // Crisp 1px bottom hairline separating Liquid Glass header from client window
                    const bool is_light = ctx->config.is_light_mode();
                    wf::color_t sep = is_light
                        ? wf::color_t{0.0f, 0.0f, 0.0f, activated ? 0.12f : 0.07f}
                        : wf::color_t{1.0f, 1.0f, 1.0f, activated ? 0.10f : 0.05f};
                    wlr_box sep_box{titlebar_box.x, titlebar_box.y + titlebar_box.height - 1,
                        titlebar_box.width, 1};
                    data.pass->add_rect(sep, data.target, sep_box, data.damage);
                }
            }

            if (!drew_live_glass)
            {
                update_titlebar_bg(size.width, current_titlebar, data.target.scale, activated, current_rounded);
                if (bg_texture.tex.get_texture().texture != NULL)
                {
                    data.pass->add_texture(bg_texture.tex.get_texture(), data.target,
                        titlebar_box, data.damage);
                }
            }
        }

        // 2. Crisp side and bottom glass border strips
        theme.render_borders(data, geometry, current_titlebar, current_thickness, activated);

        // 3. Centered HiDPI title text + HiDPI window buttons
        auto renderables = layout.get_renderable_areas();
        for (auto item : renderables)
        {
            if (item->get_type() == mg_decor::DECORATION_AREA_TITLE)
            {
                wf::geometry_t title_geometry = item->get_geometry() + origin;
                update_title(title_geometry.width, title_geometry.height, data.target.scale,
                    activated, layout.get_buttons_reserved_width());
                if (title_texture.tex.get_texture().texture != NULL)
                {
                    data.pass->add_texture(title_texture.tex.get_texture(), data.target,
                        title_geometry, data.damage);
                }
            } else
            {
                item->as_button().render(data, item->get_geometry() + origin);
            }
        }
    }

    std::optional<wf::scene::input_node_t> find_node_at(const wf::pointf_t& at) override
    {
        if (auto view = _view.lock())
        {
            wf::pointf_t local = at - wf::pointf_t{get_offset()};
            if (cached_region.contains_pointf(local) && view->is_mapped())
            {
                return wf::scene::input_node_t{
                    .node         = this,
                    .local_coords = local,
                };
            }
        }

        return {};
    }

    pointer_interaction_t& pointer_interaction() override
    {
        return *this;
    }

    touch_interaction_t& touch_interaction() override
    {
        return *this;
    }

    class decoration_render_instance_t : public wf::scene::render_instance_t
    {
        std::shared_ptr<glass_decoration_node_t> self;
        wf::scene::damage_callback push_damage;

        wf::signal::connection_t<wf::scene::node_damage_signal> on_surface_damage =
            [=] (wf::scene::node_damage_signal *data)
        {
            push_damage(data->region);
        };

      public:
        decoration_render_instance_t(glass_decoration_node_t *self, wf::scene::damage_callback push_damage)
        {
            this->self        = std::dynamic_pointer_cast<glass_decoration_node_t>(self->shared_from_this());
            this->push_damage = push_damage;
            self->connect(&on_surface_damage);
        }

        void schedule_instructions(std::vector<wf::scene::render_instruction_t>& instructions,
            const wf::render_target_t& target, wf::region_t& damage) override
        {
            auto our_region         = self->cached_region + self->get_offset();
            wf::region_t our_damage = damage & our_region;
            if (!our_damage.empty())
            {
                instructions.push_back(wf::scene::render_instruction_t{
                    .instance = this,
                    .target   = target,
                    .damage   = std::move(our_damage),
                });
            }
        }

        void render(const wf::scene::render_instruction_t& data) override
        {
            self->render(data);
        }
    };

    void gen_render_instances(std::vector<wf::scene::render_instance_uptr>& instances,
        wf::scene::damage_callback push_damage, wf::output_t *output = nullptr) override
    {
        instances.push_back(std::make_unique<decoration_render_instance_t>(this, push_damage));
    }

    wf::geometry_t get_bounding_box() override
    {
        return wf::construct_box(get_offset(), size);
    }

    void handle_pointer_enter(wf::pointf_t point) override
    {
        point -= wf::pointf_t{get_offset()};
        layout.handle_motion(point.x, point.y);
    }

    void handle_pointer_leave() override
    {
        layout.handle_focus_lost();
    }

    void handle_pointer_motion(wf::pointf_t to, uint32_t) override
    {
        to -= wf::pointf_t{get_offset()};
        handle_action(layout.handle_motion(to.x, to.y));
    }

    void handle_pointer_button(const wlr_pointer_button_event& ev) override
    {
        if (ev.button != BTN_LEFT)
        {
            return;
        }

        handle_action(layout.handle_press_event(ev.state == WL_POINTER_BUTTON_STATE_PRESSED));
    }

    void handle_action(mg_decor::decoration_layout_t::action_response_t action)
    {
        if (auto view = _view.lock())
        {
            switch (action.action)
            {
              case mg_decor::DECORATION_ACTION_MOVE:
                return wf::get_core().default_wm->move_request(view);

              case mg_decor::DECORATION_ACTION_RESIZE:
                return wf::get_core().default_wm->resize_request(view, action.edges);

              case mg_decor::DECORATION_ACTION_CLOSE:
                return view->close();

              case mg_decor::DECORATION_ACTION_TOGGLE_MAXIMIZE:
                if (view->pending_tiled_edges())
                {
                    return wf::get_core().default_wm->tile_request(view, 0);
                } else
                {
                    return wf::get_core().default_wm->tile_request(view, wf::TILED_EDGES_ALL);
                }

                break;

              case mg_decor::DECORATION_ACTION_MINIMIZE:
                return wf::get_core().default_wm->minimize_request(view, true);
                break;

              default:
                break;
            }
        }
    }

    void handle_touch_down(uint32_t time_ms, int finger_id, wf::pointf_t position) override
    {
        handle_touch_motion(time_ms, finger_id, position);
        handle_action(layout.handle_press_event());
    }

    void handle_touch_up(uint32_t time_ms, int finger_id, wf::pointf_t lift_off_position) override
    {
        handle_action(layout.handle_press_event(false));
        layout.handle_focus_lost();
    }

    void handle_touch_motion(uint32_t time_ms, int finger_id, wf::pointf_t position) override
    {
        position -= wf::pointf_t{get_offset()};
        handle_action(layout.handle_motion(position.x, position.y));
    }

    void resize(wf::dimensions_t dims)
    {
        if (auto view = _view.lock())
        {
            view->damage();
            size = dims;
            layout.resize(size.width, size.height, current_thickness);
            if (!view->toplevel()->current().fullscreen)
            {
                this->cached_region = layout.calculate_region();
            }

            view->damage();
        }
    }

    void update_decoration_size(bool rebuild_layout = true)
    {
        auto view = _view.lock();
        if (!view)
        {
            return;
        }

        const auto& cur = view->toplevel()->current();
        if (cur.fullscreen)
        {
            current_thickness = 0;
            current_titlebar  = 0;
            current_rounded   = false;
            this->cached_region.clear();
        } else if (cur.tiled_edges == wf::TILED_EDGES_ALL)
        {
            // Maximized: flush headerbar, no side/bottom border clutter, square corners
            current_thickness = 0;
            current_titlebar  = theme.get_title_height();
            current_rounded   = false;
            if (rebuild_layout)
            {
                layout.resize(size.width, size.height, 0);
                this->cached_region = layout.calculate_region();
            }
        } else
        {
            current_thickness = theme.get_border_size();
            current_titlebar  = theme.get_title_height() + current_thickness;
            current_rounded   = (cur.tiled_edges == 0);
            if (rebuild_layout)
            {
                layout.resize(size.width, size.height, current_thickness);
                this->cached_region = layout.calculate_region();
            }
        }
    }
};

glass_decorator_t::glass_decorator_t(wayfire_toplevel_view view, std::shared_ptr<glass_context_t> glass_ctx)
{
    this->view = view;
    deco = std::make_shared<glass_decoration_node_t>(view, std::move(glass_ctx));
    deco->resize(wf::dimensions(view->get_pending_geometry()));
    wf::scene::add_back(view->get_surface_root_node(), deco);

    view->connect(&on_view_activated);
    view->connect(&on_view_geometry_changed);
    view->connect(&on_view_fullscreen);
    view->connect(&on_view_tiled);

    on_view_activated = [this] (auto)
    {
        deco->layout.set_active(this->view->activated);
        wf::scene::damage_node(deco, deco->get_bounding_box());
    };

    on_view_geometry_changed = [this] (auto)
    {
        deco->update_decoration_size(false);
        deco->resize(wf::dimensions(this->view->get_geometry()));
    };

    on_view_fullscreen = [this] (auto)
    {
        const bool is_fs = this->view->toplevel()->current().fullscreen;
        deco->update_decoration_size(is_fs);
        if (!is_fs)
        {
            deco->resize(wf::dimensions(this->view->get_geometry()));
        }
    };

    on_view_tiled = [this] (auto)
    {
        deco->update_decoration_size(false);
        deco->resize(wf::dimensions(this->view->get_geometry()));
    };
}

glass_decorator_t::~glass_decorator_t()
{
    wf::scene::remove_child(deco);
}

wf::decoration_margins_t glass_decorator_t::get_margins(const wf::toplevel_state_t& state)
{
    if (state.fullscreen)
    {
        return {0, 0, 0, 0};
    }

    if (state.tiled_edges == wf::TILED_EDGES_ALL)
    {
        return wf::decoration_margins_t{
            .left   = 0,
            .right  = 0,
            .bottom = 0,
            .top    = deco->theme.get_title_height(),
        };
    }

    const int thickness = deco->theme.get_border_size();
    const int titlebar  = deco->theme.get_title_height() + thickness;
    return wf::decoration_margins_t{
        .left   = thickness,
        .right  = thickness,
        .bottom = thickness,
        .top    = titlebar,
    };
}

int glass_decorator_t::get_titlebar_height() const
{
    return deco ? deco->current_titlebar : 0;
}

bool glass_decorator_t::is_rounded() const
{
    return deco ? deco->current_rounded : false;
}

void glass_decorator_t::damage_titlebar()
{
    if (deco && deco->current_titlebar > 0 && deco->size.width > 0)
    {
        auto origin = deco->get_offset();
        wf::scene::damage_node(deco, wf::geometry_t{origin.x, origin.y, deco->size.width, deco->current_titlebar});
    }
}
}
