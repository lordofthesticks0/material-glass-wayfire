#include <algorithm>
#include <cmath>
#include <memory>
#include <vector>

#include <wayfire/per-output-plugin.hpp>
#include <wayfire/view.hpp>
#include <wayfire/workarea.hpp>
#include <wayfire/matcher.hpp>
#include <wayfire/workspace-set.hpp>
#include <wayfire/output.hpp>
#include <wayfire/output-layout.hpp>
#include <wayfire/render.hpp>
#include <wayfire/render-manager.hpp>
#include <wayfire/signal-definitions.hpp>
#include <wayfire/txn/transaction-manager.hpp>

#include "deco-subsurface.hpp"
#include "wayfire/core.hpp"
#include "wayfire/plugin.hpp"
#include "wayfire/signal-provider.hpp"
#include "wayfire/toplevel-view.hpp"
#include "wayfire/toplevel.hpp"

namespace
{
wlr_box expand_box_asym(const wlr_box& b, int left, int top, int right, int bottom)
{
    return {
        b.x - left,
        b.y - top,
        b.width + left + right,
        b.height + top + bottom,
    };
}

wf::region_t expand_region_asym(const wf::region_t& r, int left, int top, int right, int bottom)
{
    wf::region_t out;
    if (left <= 0 && top <= 0 && right <= 0 && bottom <= 0)
    {
        return r;
    }
    for (const auto& box : r)
    {
        wlr_box b = wlr_box_from_pixman_box(box);
        out |= expand_box_asym(b, left, top, right, bottom);
    }
    return out;
}
} // namespace

class material_glass_decoration : public wf::plugin_interface_t
{
    wf::view_matcher_t ignore_views{"decoration/ignore_views"};
    wf::view_matcher_t forced_views{"decoration/forced_views"};

    std::shared_ptr<mg_decor::glass_context_t> glass_ctx =
        std::make_shared<mg_decor::glass_context_t>();

    wf::signal::connection_t<wf::txn::new_transaction_signal> on_new_tx =
        [=] (wf::txn::new_transaction_signal *ev)
    {
        for (const auto& obj : ev->tx->get_objects())
        {
            if (auto toplevel = std::dynamic_pointer_cast<wf::toplevel_t>(obj))
            {
                if (auto deco = toplevel->get_data<mg_decor::glass_decorator_t>())
                {
                    toplevel->pending().margins = deco->get_margins(toplevel->pending());
                    continue;
                }

                if (toplevel->current().mapped || !toplevel->pending().mapped)
                {
                    continue;
                }

                auto view = wf::find_view_for_toplevel(toplevel);
                wf::dassert(view != nullptr, "Mapping a toplevel means there must be a corresponding view!");
                if (should_decorate_view(view))
                {
                    adjust_new_decorations(view);
                }
            }
        }
    };

    wf::signal::connection_t<wf::view_decoration_state_updated_signal> on_decoration_state_changed =
        [=] (wf::view_decoration_state_updated_signal *ev)
    {
        update_view_decoration(ev->view);
    };

    wf::signal::connection_t<wf::view_tiled_signal> on_view_tiled =
        [=] (wf::view_tiled_signal *ev)
    {
        update_view_decoration(ev->view);
    };

    wf::signal::connection_t<wf::render_pass_begin_signal> on_render_pass_begin =
        [=] (wf::render_pass_begin_signal *ev)
    {
        if (ev)
        {
            handle_render_pass_begin(ev->pass, ev->damage);
        }
    };

    void handle_render_pass_begin(wf::render_pass_t& pass, wf::region_t& damage)
    {
        if (!glass_ctx || !glass_ctx->alive)
        {
            return;
        }

        const bool cfg_changed = glass_ctx->config.reload_if_changed();
        if (damage.empty() && !cfg_changed)
        {
            return;
        }

        const auto target = pass.get_target();
        wf::output_t *matched_out = nullptr;
        for (auto *o : wf::get_core().output_layout->get_outputs())
        {
            if (!o || !o->render)
            {
                continue;
            }
            auto out_fb = o->render->get_target_framebuffer();
            if (out_fb.get_buffer() == target.get_buffer() &&
                out_fb.geometry.width == target.geometry.width &&
                out_fb.geometry.height == target.geometry.height)
            {
                matched_out = o;
                break;
            }
        }

        if (!matched_out)
        {
            return;
        }

        if (cfg_changed)
        {
            // Also refresh decorated windows on any other outputs
            for (auto& view : wf::get_core().get_all_views())
            {
                auto tl = wf::toplevel_cast(view);
                if (!tl || !tl->is_mapped() || tl->minimized || tl->get_output() == matched_out)
                {
                    continue;
                }
                if (auto deco = tl->toplevel()->get_data<mg_decor::glass_decorator_t>())
                {
                    deco->damage_titlebar();
                }
            }
        }

        const wf::geometry_t out_box = target.geometry;

        struct tb_info_t
        {
            wf::geometry_t box;
            int margin;
            int bottom_margin;
        };

        std::vector<tb_info_t> titlebars;
        for (auto& view : wf::get_core().get_all_views())
        {
            auto tl = wf::toplevel_cast(view);
            if (!tl || !tl->is_mapped() || tl->minimized || tl->get_output() != matched_out)
            {
                continue;
            }
            auto deco = tl->toplevel()->get_data<mg_decor::glass_decorator_t>();
            if (!deco)
            {
                continue;
            }
            const int tb_h = deco->get_titlebar_height();
            if (tb_h <= 0)
            {
                continue;
            }

            const wf::geometry_t vg = tl->get_geometry();
            if (vg.width <= 0)
            {
                continue;
            }

            const wf::geometry_t tb{vg.x, vg.y, vg.width, tb_h};
            if (!(wf::region_t{tb} & out_box).empty())
            {
                const auto card = glass_ctx->make_titlebar_card(
                    static_cast<float>(tb.x),
                    static_cast<float>(tb.y),
                    static_cast<float>(tb.width),
                    static_cast<float>(tb.height),
                    target.scale,
                    tl->activated,
                    deco->is_rounded());
                const int margin = card.optical_margin();
                const int bottom_margin = std::clamp(
                    static_cast<int>(std::ceil(std::max(card.frost_params.x, 4.0f) * 2.5f)) + 6,
                    12, margin);
                titlebars.push_back({tb, margin, bottom_margin});
            }
        }

        if (titlebars.empty())
        {
            return;
        }

        // Two-way exterior <-> titlebar damage propagation (2 passes handle overlapping SSD windows)
        for (int iter = 0; iter < 2; ++iter)
        {
            wf::region_t extra;
            for (const auto& t : titlebars)
            {
                wf::region_t card_dirty;
                if (cfg_changed && iter == 0)
                {
                    card_dirty = wf::region_t{t.box} & out_box;
                } else
                {
                    const wf::geometry_t reach_box = expand_box_asym(
                        t.box, t.margin, t.margin, t.margin, t.bottom_margin);
                    wf::region_t hit = damage & reach_box;
                    if (hit.empty())
                    {
                        continue;
                    }
                    card_dirty = expand_region_asym(
                        hit, t.margin, t.margin, t.margin, t.bottom_margin) & t.box;
                }

                if (card_dirty.empty())
                {
                    continue;
                }

                wf::region_t sample_needed = expand_region_asym(
                    card_dirty, t.margin, t.margin, t.margin, t.bottom_margin) & out_box;
                extra |= card_dirty;
                extra |= sample_needed;
            }

            if (extra.empty())
            {
                break;
            }
            wf::region_t before = damage;
            damage |= extra;
            damage &= out_box;
            if ((damage ^ before).empty())
            {
                break;
            }
        }
    }

  public:
    void init() override
    {
        wf::get_core().connect(&on_decoration_state_changed);
        wf::get_core().tx_manager->connect(&on_new_tx);
        wf::get_core().connect(&on_view_tiled);
        wf::get_core().connect(&on_render_pass_begin);

        for (auto& view : wf::get_core().get_all_views())
        {
            update_view_decoration(view);
        }
    }

    void fini() override
    {
        on_render_pass_begin.disconnect();
        on_decoration_state_changed.disconnect();
        on_new_tx.disconnect();
        on_view_tiled.disconnect();

        for (auto view : wf::get_core().get_all_views())
        {
            if (auto toplevel = wf::toplevel_cast(view))
            {
                remove_decoration(toplevel);
                wf::get_core().tx_manager->schedule_object(toplevel->toplevel());
            }
        }

        if (glass_ctx)
        {
            glass_ctx->alive = false;
            glass_ctx->renderer.free_resources();
        }
    }

    bool ignore_decoration_of_view(wayfire_view view)
    {
        return ignore_views.matches(view);
    }

    bool force_decoration_of_view(wayfire_view view)
    {
        return forced_views.matches(view);
    }

    bool should_decorate_view(wayfire_toplevel_view view)
    {
        return !ignore_decoration_of_view(view) &&
               (force_decoration_of_view(view) || view->should_be_decorated());
    }

    void adjust_new_decorations(wayfire_toplevel_view view)
    {
        auto toplevel = view->toplevel();

        toplevel->store_data(std::make_unique<mg_decor::glass_decorator_t>(view, glass_ctx));
        auto deco     = toplevel->get_data<mg_decor::glass_decorator_t>();
        auto& pending = toplevel->pending();
        pending.margins = deco->get_margins(pending);

        if (!pending.fullscreen && !pending.tiled_edges)
        {
            pending.geometry = wf::expand_geometry_by_margins(pending.geometry, pending.margins);
            if (view->get_output())
            {
                pending.geometry = wf::clamp(pending.geometry, view->get_output()->workarea->get_workarea());
            }
        }
    }

    void remove_decoration(wayfire_toplevel_view view)
    {
        view->toplevel()->erase_data<mg_decor::glass_decorator_t>();
        auto& pending = view->toplevel()->pending();
        if (!pending.fullscreen && !pending.tiled_edges)
        {
            pending.geometry = wf::shrink_geometry_by_margins(pending.geometry, pending.margins);
        }

        pending.margins = {0, 0, 0, 0};
    }

    bool is_toplevel_decorated(const std::shared_ptr<wf::toplevel_t>& toplevel)
    {
        return toplevel->has_data<mg_decor::glass_decorator_t>();
    }

    void update_view_decoration(wayfire_view view)
    {
        if (auto toplevel = wf::toplevel_cast(view))
        {
            const bool wants_decoration = should_decorate_view(toplevel);
            if (wants_decoration != is_toplevel_decorated(toplevel->toplevel()))
            {
                if (wants_decoration)
                {
                    adjust_new_decorations(toplevel);
                } else
                {
                    remove_decoration(toplevel);
                }

                wf::get_core().tx_manager->schedule_object(toplevel->toplevel());
            }
        }
    }
};

extern "C"
{
    __attribute__((visibility("default"))) wf::plugin_interface_t *newInstance()
    {
        return new material_glass_decoration;
    }
    __attribute__((visibility("default"))) uint32_t getWayfireVersion()
    {
        return WAYFIRE_API_ABI_VERSION;
    }
}
