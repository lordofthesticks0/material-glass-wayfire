#include "layout.hpp"
#include "shader.hpp"
#include "spring.hpp"
#include "theme.hpp"

#include <algorithm>
#include <chrono>
#include <cmath>
#include <cstdint>
#include <linux/input-event-codes.h>
#include <map>
#include <memory>
#include <optional>
#include <string>
#include <vector>

#include <wayfire/config/config-manager.hpp>
#include <wayfire/core.hpp>
#include <wayfire/geometry.hpp>
#include <wayfire/nonstd/json.hpp>
#include <wayfire/opengl.hpp>
#include <wayfire/output-layout.hpp>
#include <wayfire/output.hpp>
#include <wayfire/per-output-plugin.hpp>
#include <wayfire/plugin.hpp>
#include <wayfire/plugins/common/input-grab.hpp>
#include <wayfire/plugins/common/shared-core-data.hpp>
#include <wayfire/plugins/ipc/ipc-helpers.hpp>
#include <wayfire/plugins/ipc/ipc-method-repository.hpp>
#include <wayfire/render-manager.hpp>
#include <wayfire/render.hpp>
#include <wayfire/scene-input.hpp>
#include <wayfire/scene-operations.hpp>
#include <wayfire/scene-render.hpp>
#include <wayfire/scene.hpp>
#include <wayfire/seat.hpp>
#include <wayfire/signal-definitions.hpp>
#include <wayfire/toplevel-view.hpp>
#include <wayfire/toplevel.hpp>
#include <wayfire/view-transform.hpp>
#include <wayfire/view.hpp>
#include <wayfire/window-manager.hpp>
#include <wayfire/workspace-set.hpp>

namespace mg_overview
{

static constexpr int MAX_WORKSPACES = 9;
static constexpr double DRAG_THRESHOLD_PX = 8.0;
static constexpr double CARD_CORNER_RADIUS_PX = 18.0;
static constexpr double THUMB_CORNER_RADIUS_PX = 12.0;
static constexpr double MINI_WIN_CORNER_RADIUS_PX = 5.0;
static constexpr int CLOSE_BTN_DIAMETER = 28;
static constexpr int CLOSE_BTN_PAD = 4; // matches theme.cpp shadow pad

using clock_type = std::chrono::steady_clock;

struct cached_label_t
{
    std::string text;
    int max_w = 0;
    bool emphasized = false;
    float scale = 0.0f;
    int logical_w = 0;
    int logical_h = 0;
    wf::owned_texture_t tex;
};

struct view_card_t
{
    uint64_t id = 0;
    std::weak_ptr<wf::toplevel_view_interface_t> view;
    int ws_x = 0;
    bool minimized = false;
    bool sticky = false;
    bool closing = false;
    bool unmapped = false;
    double close_elapsed = 0.0;

    // Workspace-local real geometry (relative to its own workspace origin)
    frect_t ws_local_geom{0, 0, 800, 600};

    // Animated spread geometry in workspace-local stage coordinates
    spring_rect_t rect_spring;
    spring_t hover_scale{1.0};
    spring_t close_hover_scale{1.0};
    spring_t alpha{1.0};
    spring_t drag_scale{1.0};

    // Live offscreen capture of the window surface
    wf::auxilliary_buffer_t aux_buf;
    std::unique_ptr<wf::scene::render_instance_manager_t> instance_mgr;
    bool dirty = true;
    int capture_w = 0;
    int capture_h = 0;

    // Cached title pill texture
    cached_label_t title_label;
};

struct ws_slot_anim_t
{
    spring_t hover_scale{1.0};
    spring_t highlight{0.0};
    cached_label_t label;
};

class overview_output_t;

// Custom scene node placed on wf::scene::layer::OVERLAY while overview is active.
class overview_render_node_t : public wf::scene::node_t
{
  public:
    overview_output_t *owner = nullptr;

    explicit overview_render_node_t(overview_output_t *o) : node_t(false), owner(o) {}

    std::string stringify() const override
    {
        return "material-glass-overview-node";
    }

    wf::geometry_t get_bounding_box() override;
    void gen_render_instances(
        std::vector<wf::scene::render_instance_uptr>& instances,
        wf::scene::damage_callback push_damage,
        wf::output_t *output) override;
};

class overview_output_t
    : public wf::per_output_plugin_instance_t
    , public wf::pointer_interaction_t
    , public wf::keyboard_interaction_t
    , public wf::touch_interaction_t
{
  public:
    enum class state_t
    {
        INACTIVE,
        OPENING_OR_ACTIVE,
        CLOSING,
    };

    state_t state = state_t::INACTIVE;
    wf::plugin_activation_data_t grab_interface;
    std::unique_ptr<wf::input_grab_t> input_grab;
    std::shared_ptr<overview_render_node_t> render_node;

    overview_theme_t theme;
    overview_shaders_t shaders;
    mg_glass::liquid_glass_config_t glass_config;

    // Output & workspace state
    double screen_w = 1920.0;
    double screen_h = 1080.0;
    float output_scale = 1.0f;
    int ws_count = 2;
    int orig_ws_x = 0;
    int viewed_ws_x = 0;
    int closing_target_ws_x = 0;
    uint64_t active_entry_card_id = 0;
    uint64_t closing_focus_card_id = 0;
    std::weak_ptr<wf::toplevel_view_interface_t> closing_focus_view;
    double closing_elapsed = 0.0;

    // Layout & global springs
    strip_layout_t strip_layout;
    spring_t open_progress{0.0};   // 0 = desktop, 1 = full overview
    spring_t strip_progress{0.0};  // 0 = slid above screen, 1 = settled
    spring_t stage_scroll_x{0.0};  // horizontal pixel offset for active workspace
    spring_t add_btn_scale{1.0};
    spring_t add_btn_highlight{0.0};

    std::vector<ws_slot_anim_t> ws_anims;
    std::vector<std::unique_ptr<view_card_t>> cards;
    uint64_t next_card_id = 1;

    // Background wallpaper capture
    wf::auxilliary_buffer_t bg_buf;
    std::unique_ptr<wf::scene::render_instance_manager_t> bg_instance_mgr;
    bool bg_dirty = true;

    // Cached shared UI textures (invalidated on theme/scale change)
    wf::owned_texture_t close_tex_normal;
    wf::owned_texture_t close_tex_hover;
    wf::owned_texture_t plus_tex_normal;
    wf::owned_texture_t plus_tex_hover;
    float ui_tex_scale = 0.0f;
    cached_label_t empty_hint_label;

    // Pointer / hover / selection / drag state
    wf::pointf_t cursor_pos{0.0, 0.0};
    uint64_t hovered_card_id = 0;
    uint64_t hovered_close_id = 0;
    uint64_t selected_card_id = 0;
    int hovered_ws_idx = -1;
    bool hovered_add_btn = false;

    uint64_t pressed_card_id = 0;
    uint64_t pressed_close_id = 0;
    int pressed_ws_idx = -1;
    bool pressed_add_btn = false;
    wf::pointf_t press_pos{0.0, 0.0};

    bool dragging = false;
    uint64_t dragged_card_id = 0;
    wf::pointf_t drag_cursor_pos{0.0, 0.0};
    wf::pointf_t drag_grab_offset_frac{0.5, 0.5}; // cursor relative to card size
    int drop_target_ws = -1;
    bool drop_target_add = false;

    // Edge auto-switch timer during drag
    int edge_dwell_dir = 0; // -1 left, +1 right, 0 none
    double edge_dwell_sec = 0.0;

    // Scroll / touchpad swipe accumulators while overview is open
    double scroll_acc = 0.0;
    double swipe_acc_x = 0.0;
    double swipe_acc_y = 0.0;
    uint32_t swipe_fingers = 0;
    bool swipe_acted = false;

    // Timing & hooks
    clock_type::time_point last_frame_time = clock_type::now();
    bool pre_hook_active = false;
    wf::effect_hook_t pre_hook;

    wf::shared_data::ref_ptr_t<wf::ipc::method_repository_t> ipc_repo;

    // Core/output signals while active
    wf::signal::connection_t<wf::view_unmapped_signal> on_view_unmapped;
    wf::signal::connection_t<wf::view_mapped_signal> on_view_mapped;
    wf::signal::connection_t<wf::workspace_grid_changed_signal> on_grid_changed;
    wf::signal::connection_t<wf::input_event_signal<wlr_pointer_swipe_begin_event>> on_swipe_begin;
    wf::signal::connection_t<wf::input_event_signal<wlr_pointer_swipe_update_event>> on_swipe_update;
    wf::signal::connection_t<wf::input_event_signal<wlr_pointer_swipe_end_event>> on_swipe_end;

    void init() override
    {
        grab_interface.name = "material-glass-overview";
        grab_interface.capabilities = wf::CAPABILITY_MANAGE_COMPOSITOR;
        grab_interface.cancel = [this] () {
            force_deactivate();
        };

        input_grab = std::make_unique<wf::input_grab_t>(
            "material-glass-overview", output, this, this, this);

        pre_hook = [this] () {
            step_frame();
        };

        on_view_unmapped = [this] (wf::view_unmapped_signal *ev) {
            handle_view_unmapped(ev->view);
        };

        on_view_mapped = [this] (wf::view_mapped_signal *ev) {
            handle_view_mapped(ev->view);
        };

        on_grid_changed = [this] (wf::workspace_grid_changed_signal *ev) {
            if (state == state_t::INACTIVE) return;
            ws_count = std::max(1, ev->new_grid_size.width);
            viewed_ws_x = std::clamp(viewed_ws_x, 0, ws_count - 1);
            ensure_ws_anims();
            recompute_all_layouts(false);
            output->render->damage_whole_idle();
        };

        on_swipe_begin = [this] (wf::input_event_signal<wlr_pointer_swipe_begin_event> *ev) {
            if (state != state_t::OPENING_OR_ACTIVE) return;
            swipe_acc_x = 0.0;
            swipe_acc_y = 0.0;
            swipe_fingers = ev->event->fingers;
            swipe_acted = false;
        };

        on_swipe_update = [this] (wf::input_event_signal<wlr_pointer_swipe_update_event> *ev) {
            if (state != state_t::OPENING_OR_ACTIVE || swipe_acted) return;
            if (ev->event->fingers != 3) return;
            swipe_acc_x += ev->event->dx;
            swipe_acc_y += ev->event->dy;

            // 3-finger swipe DOWN closes overview smoothly
            if (swipe_acc_y > 26.0 && std::abs(swipe_acc_y) > std::abs(swipe_acc_x) * 1.35)
            {
                swipe_acted = true;
                begin_close(viewed_ws_x, nullptr);
            }
            // 3-finger horizontal swipe switches workspaces inside overview
            else if (std::abs(swipe_acc_x) > 34.0 && std::abs(swipe_acc_x) > std::abs(swipe_acc_y) * 1.35)
            {
                swipe_acted = true;
                // Natural scroll direction matches vswipe: swipe left moves to next ws (+1)
                int delta = (swipe_acc_x < 0.0) ? 1 : -1;
                switch_viewed_workspace(viewed_ws_x + delta);
            }
        };

        on_swipe_end = [this] (wf::input_event_signal<wlr_pointer_swipe_end_event> *) {
            swipe_acc_x = 0.0;
            swipe_acc_y = 0.0;
            swipe_fingers = 0;
            swipe_acted = false;
        };
    }

    void fini() override
    {
        force_deactivate();
        shaders.free_resources();
        input_grab.reset();
    }

    void toggle()
    {
        if (state == state_t::INACTIVE)
        {
            activate();
        }
        else if (state == state_t::OPENING_OR_ACTIVE)
        {
            begin_close(viewed_ws_x, nullptr);
        }
        else if (state == state_t::CLOSING)
        {
            // Reverse back into open seamlessly
            state = state_t::OPENING_OR_ACTIVE;
            open_progress.set_target(1.0);
            strip_progress.set_target(1.0);
            recompute_all_layouts(false);
            output->render->damage_whole();
        }
    }

    void open()
    {
        if (state == state_t::INACTIVE)
        {
            activate();
        }
        else if (state == state_t::CLOSING)
        {
            state = state_t::OPENING_OR_ACTIVE;
            open_progress.set_target(1.0);
            strip_progress.set_target(1.0);
            recompute_all_layouts(false);
            output->render->damage_whole();
        }
    }

    void close()
    {
        if (state == state_t::OPENING_OR_ACTIVE)
        {
            begin_close(viewed_ws_x, nullptr);
        }
    }

    void ensure_ui_textures()
    {
        bool palette_changed = theme.reload_if_changed();
        float sc = std::max(1.0f, output->handle ? output->handle->scale : 1.0f);
        if (!palette_changed && std::abs(sc - ui_tex_scale) < 1e-3f &&
            close_tex_normal.get_texture().texture != nullptr)
        {
            return;
        }

        ui_tex_scale = sc;
        close_tex_normal = theme.render_close_button(CLOSE_BTN_DIAMETER, sc, false);
        close_tex_hover  = theme.render_close_button(CLOSE_BTN_DIAMETER, sc, true);
        plus_tex_normal  = theme.render_plus_icon(30, sc, false);
        plus_tex_hover   = theme.render_plus_icon(30, sc, true);

        // Invalidate cached pill labels so colors/scale stay fresh
        empty_hint_label = cached_label_t{};
        for (auto& wa : ws_anims) wa.label = cached_label_t{};
        for (auto& c : cards) c->title_label = cached_label_t{};
    }

    void ensure_ws_anims()
    {
        if (static_cast<int>(ws_anims.size()) != ws_count)
        {
            ws_anims.resize(ws_count);
        }
    }

    static frect_t geom_to_frect(const wf::geometry_t& g)
    {
        return frect_t{
            static_cast<double>(g.x),
            static_cast<double>(g.y),
            static_cast<double>(std::max(1, g.width)),
            static_cast<double>(std::max(1, g.height))
        };
    }

    void collect_initial_views()
    {
        cards.clear();
        active_entry_card_id = 0;
        auto wset = output->wset();
        if (!wset) return;

        auto cur_ws = wset->get_current_workspace();
        auto views = wset->get_views(wf::WSET_MAPPED_ONLY | wf::WSET_SORT_STACKING);
        auto active_view = wf::toplevel_cast(wf::get_core().seat->get_active_view());
        uint64_t fallback_activated_id = 0;

        // WSET_SORT_STACKING returns topmost first so most-recently-focused windows appear first.
        for (auto& v : views)
        {
            if (!v || !v->is_mapped()) continue;
            if (v->parent != nullptr) continue; // skip transient dialogs

            auto card = std::make_unique<view_card_t>();
            card->id = next_card_id++;
            card->view = v->weak_from_this();
            card->minimized = v->minimized;
            card->sticky = v->sticky;

            wf::point_t vws = wset->get_view_main_workspace(v);
            card->ws_x = std::clamp(vws.x, 0, ws_count - 1);

            bool on_orig_ws = (card->ws_x == orig_ws_x || card->sticky);
            if (on_orig_ws && !card->minimized)
            {
                if (active_view && active_view.get() == v.get())
                {
                    active_entry_card_id = card->id;
                }
                else if (fallback_activated_id == 0 && v->activated)
                {
                    fallback_activated_id = card->id;
                }
            }

            wf::geometry_t g = v->get_geometry();
            if (g.width <= 0 || g.height <= 0)
            {
                g = v->get_transformed_node()->get_bounding_box();
            }
            if (g.width <= 0 || g.height <= 0)
            {
                g = {100, 100, 800, 600};
            }

            // Convert from current-workspace-relative coords into view's own workspace-local coords
            double local_x = g.x - (card->ws_x - cur_ws.x) * screen_w;
            double local_y = g.y - (vws.y - cur_ws.y) * screen_h;
            card->ws_local_geom = frect_t{
                local_x, local_y,
                static_cast<double>(g.width),
                static_cast<double>(g.height)
            };

            card->alpha.snap(1.0);
            card->hover_scale.snap(1.0);
            card->close_hover_scale.snap(1.0);
            card->drag_scale.snap(1.0);

            setup_card_capture(*card, v);
            cards.push_back(std::move(card));
        }

        if (active_entry_card_id == 0)
        {
            active_entry_card_id = fallback_activated_id;
        }
    }

    void setup_card_capture(view_card_t& card, wayfire_toplevel_view v)
    {
        uint64_t cid = card.id;
        card.dirty = true;
        auto node = v->get_transformed_node();
        if (!node) return;

        card.instance_mgr = std::make_unique<wf::scene::render_instance_manager_t>(
            std::vector<wf::scene::node_ptr>{node},
            [this, cid] (const wf::region_t&) {
                if (state == state_t::INACTIVE) return;
                for (auto& c : cards)
                {
                    if (c->id == cid)
                    {
                        c->dirty = true;
                        break;
                    }
                }
                output->render->damage_whole_idle();
            },
            output);
    }

    void setup_background_capture()
    {
        bg_dirty = true;
        auto bg_node = output->node_for_layer(wf::scene::layer::BACKGROUND);
        if (!bg_node) return;

        bg_instance_mgr = std::make_unique<wf::scene::render_instance_manager_t>(
            std::vector<wf::scene::node_ptr>{bg_node},
            [this] (const wf::region_t&) {
                if (state == state_t::INACTIVE) return;
                bg_dirty = true;
                output->render->damage_whole_idle();
            },
            output);
    }

    void recompute_all_layouts(bool snap_initial)
    {
        auto sz = output->get_screen_size();
        screen_w = std::max(1, sz.width);
        screen_h = std::max(1, sz.height);
        output_scale = std::max(1.0f, output->handle ? output->handle->scale : 1.0f);

        strip_layout = compute_strip_and_stage(screen_w, screen_h, ws_count, MAX_WORKSPACES);

        for (int wx = 0; wx < ws_count; ++wx)
        {
            std::vector<view_card_t*> ws_cards;
            std::vector<layout_item_input_t> inputs;
            for (auto& c : cards)
            {
                if (c->closing || c->unmapped) continue;
                if (c->sticky || c->ws_x == wx)
                {
                    // Sticky views show on the currently viewed workspace so they don't duplicate
                    if (c->sticky && wx != viewed_ws_x) continue;
                    ws_cards.push_back(c.get());
                    inputs.push_back(layout_item_input_t{
                        std::max(160.0, c->ws_local_geom.w),
                        std::max(120.0, c->ws_local_geom.h)
                    });
                }
            }

            auto slots = compute_workspace_spread(inputs, strip_layout.stage_rect, 34.0);
            for (size_t i = 0; i < ws_cards.size(); ++i)
            {
                auto *c = ws_cards[i];
                if (dragging && c->id == dragged_card_id)
                {
                    continue;
                }
                if (snap_initial)
                {
                    if (c->id == active_entry_card_id)
                    {
                        // Only the active visible window springs/bounces from its desktop geometry
                        c->rect_spring.snap(c->ws_local_geom);
                        c->rect_spring.set_target(slots[i]);

                        // Ensure a subtle tactile bounce even if a floating active window already sits near its slot
                        const double rel_scale_delta = std::max(
                            std::abs(c->ws_local_geom.w - slots[i].w) / std::max(1.0, slots[i].w),
                            std::abs(c->ws_local_geom.h - slots[i].h) / std::max(1.0, slots[i].h));
                        const double center_dist = std::hypot(
                            c->ws_local_geom.cx() - slots[i].cx(),
                            c->ws_local_geom.cy() - slots[i].cy());
                        if (rel_scale_delta < 0.16 && center_dist < 60.0)
                        {
                            double boost = (0.16 - rel_scale_delta) * 14.0;
                            c->rect_spring.w.vel -= slots[i].w * boost;
                            c->rect_spring.h.vel -= slots[i].h * boost;
                        }
                    }
                    else
                    {
                        // All other windows (background, minimized, off-workspace) appear in place with no bounce
                        c->rect_spring.snap(slots[i]);
                        c->rect_spring.set_target(slots[i]);
                    }
                }
                else
                {
                    c->rect_spring.set_target(slots[i]);
                }
            }
        }
    }

    void activate()
    {
        if (state != state_t::INACTIVE) return;
        if (!output->activate_plugin(&grab_interface))
        {
            return;
        }

        auto sz = output->get_screen_size();
        screen_w = std::max(1, sz.width);
        screen_h = std::max(1, sz.height);
        output_scale = std::max(1.0f, output->handle ? output->handle->scale : 1.0f);

        auto wset = output->wset();
        auto grid = wset ? wset->get_workspace_grid_size() : wf::dimensions_t{2, 1};
        auto cur  = wset ? wset->get_current_workspace() : wf::point_t{0, 0};

        ws_count = std::max(1, grid.width);
        orig_ws_x = std::clamp(cur.x, 0, ws_count - 1);
        viewed_ws_x = orig_ws_x;

        // Reset transient interaction state
        hovered_card_id = 0;
        hovered_close_id = 0;
        selected_card_id = 0;
        active_entry_card_id = 0;
        closing_focus_card_id = 0;
        hovered_ws_idx = -1;
        hovered_add_btn = false;
        pressed_card_id = 0;
        pressed_close_id = 0;
        pressed_ws_idx = -1;
        pressed_add_btn = false;
        dragging = false;
        dragged_card_id = 0;
        drop_target_ws = -1;
        drop_target_add = false;
        edge_dwell_dir = 0;
        edge_dwell_sec = 0.0;
        scroll_acc = 0.0;
        swipe_acted = false;

        ensure_ws_anims();
        ensure_ui_textures();
        setup_background_capture();
        collect_initial_views();

        open_progress.snap(0.0);
        open_progress.set_target(1.0);
        strip_progress.snap(0.0);
        strip_progress.set_target(1.0);
        stage_scroll_x.snap(viewed_ws_x * screen_w);
        stage_scroll_x.set_target(viewed_ws_x * screen_w);
        add_btn_scale.snap(1.0);
        add_btn_highlight.snap(0.0);
        for (int i = 0; i < static_cast<int>(ws_anims.size()); ++i)
        {
            ws_anims[i].hover_scale.snap(1.0);
            ws_anims[i].highlight.snap(i == viewed_ws_x ? 0.45 : 0.0);
        }

        recompute_all_layouts(true);

        // Attach render node on OVERLAY layer & grab input
        render_node = std::make_shared<overview_render_node_t>(this);
        wf::scene::add_front(output->node_for_layer(wf::scene::layer::OVERLAY), render_node);

        input_grab->grab_input(wf::scene::layer::OVERLAY);

        // Connect live signals
        wf::get_core().connect(&on_view_unmapped);
        wf::get_core().connect(&on_view_mapped);
        if (wset)
        {
            wset->connect(&on_grid_changed);
        }
        wf::get_core().connect(&on_swipe_begin);
        wf::get_core().connect(&on_swipe_update);
        wf::get_core().connect(&on_swipe_end);

        state = state_t::OPENING_OR_ACTIVE;
        last_frame_time = clock_type::now();
        if (!pre_hook_active)
        {
            output->render->add_effect(&pre_hook, wf::OUTPUT_EFFECT_PRE);
            pre_hook_active = true;
        }

        cursor_pos = output->get_cursor_position();
        output->render->damage_whole();
    }

    void begin_close(int target_ws_x, wayfire_toplevel_view focus_view)
    {
        if (state != state_t::OPENING_OR_ACTIVE) return;

        dragging = false;
        dragged_card_id = 0;
        active_entry_card_id = 0;
        closing_focus_card_id = 0;
        drop_target_ws = -1;
        drop_target_add = false;
        wf::get_core().set_cursor("default");

        closing_target_ws_x = std::clamp(target_ws_x, 0, ws_count - 1);
        closing_focus_view = focus_view ? focus_view->weak_from_this() : std::weak_ptr<wf::toplevel_view_interface_t>{};
        closing_elapsed = 0.0;

        viewed_ws_x = closing_target_ws_x;
        stage_scroll_x.set_target(viewed_ws_x * screen_w);
        open_progress.set_target(0.0);
        strip_progress.set_target(0.0);

        // Animate cards on the target workspace back to their real screen positions
        for (auto& c : cards)
        {
            if (c->closing || c->unmapped) continue;
            c->hover_scale.set_target(1.0);
            c->close_hover_scale.set_target(1.0);

            bool is_focus = (focus_view && c->view.lock().get() == focus_view.get());
            if (is_focus)
            {
                closing_focus_card_id = c->id;
                c->alpha.set_target(1.0);
            }

            if (c->ws_x == closing_target_ws_x || c->sticky)
            {
                if (!c->minimized || is_focus)
                {
                    c->rect_spring.set_target(c->ws_local_geom);
                }
                else
                {
                    c->alpha.set_target(0.0);
                }
            }
        }

        state = state_t::CLOSING;
        output->render->damage_whole();
    }

    void finish_close()
    {
        int target_ws = closing_target_ws_x;
        auto focus_v = closing_focus_view.lock();

        force_deactivate();

        auto wset = output->wset();
        if (wset)
        {
            auto cur = wset->get_current_workspace();
            if (target_ws >= 0 && target_ws < wset->get_workspace_grid_size().width && cur.x != target_ws)
            {
                wset->set_workspace({target_ws, cur.y});
            }
        }

        if (focus_v && focus_v->is_mapped())
        {
            if (focus_v->minimized)
            {
                // Unminimize directly (skipping minimize_request/animate) because
                // overview already animated the card into its resting screen geometry.
                focus_v->set_minimized(false);
            }
            wf::get_core().default_wm->focus_raise_view(focus_v, true);
        }
    }

    void force_deactivate()
    {
        if (state == state_t::INACTIVE) return;
        state = state_t::INACTIVE;

        if (pre_hook_active)
        {
            output->render->rem_effect(&pre_hook);
            pre_hook_active = false;
        }

        on_view_unmapped.disconnect();
        on_view_mapped.disconnect();
        on_grid_changed.disconnect();
        on_swipe_begin.disconnect();
        on_swipe_update.disconnect();
        on_swipe_end.disconnect();

        if (input_grab && input_grab->is_grabbed())
        {
            input_grab->ungrab_input();
        }

        if (render_node)
        {
            wf::scene::remove_child(render_node);
            render_node.reset();
        }

        cards.clear();
        bg_instance_mgr.reset();
        bg_buf.free();
        shaders.invalidate_backdrop_blur();

        dragging = false;
        dragged_card_id = 0;
        active_entry_card_id = 0;
        closing_focus_card_id = 0;
        wf::get_core().set_cursor("default");

        output->deactivate_plugin(&grab_interface);
        output->render->damage_whole();
    }

    void switch_viewed_workspace(int new_ws_x)
    {
        int clamped = std::clamp(new_ws_x, 0, ws_count - 1);
        if (clamped == viewed_ws_x)
        {
            // Small tactile rubber-band kick at workspace edges
            stage_scroll_x.vel += (new_ws_x < 0 ? -240.0 : (new_ws_x >= ws_count ? 240.0 : 0.0));
            output->render->damage_whole();
            return;
        }

        viewed_ws_x = clamped;
        stage_scroll_x.set_target(viewed_ws_x * screen_w);
        selected_card_id = 0;
        recompute_all_layouts(false);
        update_hover_state();
        output->render->damage_whole();
    }

    int create_new_workspace()
    {
        if (ws_count >= MAX_WORKSPACES)
        {
            return ws_count - 1;
        }
        int new_count = ws_count + 1;

        // Update Wayfire core/vwidth via IPC method so config & WayfireService stay in sync
        wf::json_t payload;
        payload["core/vwidth"] = std::to_string(new_count);
        ipc_repo->call_method("wayfire/set-config-options", payload);

        // Also ensure workspace_set grid immediately reflects the new column
        auto wset = output->wset();
        if (wset)
        {
            auto g = wset->get_workspace_grid_size();
            if (g.width < new_count)
            {
                wset->set_workspace_grid_size({new_count, g.height});
            }
            ws_count = std::max(new_count, wset->get_workspace_grid_size().width);
        }
        else
        {
            ws_count = new_count;
        }

        ensure_ws_anims();
        recompute_all_layouts(false);
        return ws_count - 1;
    }

    void move_card_to_workspace(view_card_t& card, int target_ws_x)
    {
        target_ws_x = std::clamp(target_ws_x, 0, ws_count - 1);
        auto v = card.view.lock();
        if (!v || !v->is_mapped()) return;

        auto wset = output->wset();
        if (!wset) return;

        if (card.sticky)
        {
            v->set_sticky(false);
            card.sticky = false;
        }

        if (card.ws_x != target_ws_x)
        {
            wset->move_to_workspace(v, {target_ws_x, 0});
            card.ws_x = target_ws_x;

            // Refresh ws_local_geom after move
            auto cur_ws = wset->get_current_workspace();
            wf::geometry_t g = v->get_geometry();
            if (g.width > 0 && g.height > 0)
            {
                card.ws_local_geom = frect_t{
                    g.x - (card.ws_x - cur_ws.x) * screen_w,
                    static_cast<double>(g.y),
                    static_cast<double>(g.width),
                    static_cast<double>(g.height)
                };
            }
            card.dirty = true;
        }
    }

    void close_card(uint64_t card_id)
    {
        view_card_t *target = find_card(card_id);
        if (!target || target->closing) return;

        target->closing = true;
        target->close_elapsed = 0.0;
        target->alpha.set_target(0.0);
        target->drag_scale.set_target(0.76);

        if (auto v = target->view.lock())
        {
            if (v->is_mapped())
            {
                v->close();
            }
        }

        if (hovered_card_id == card_id) hovered_card_id = 0;
        if (hovered_close_id == card_id) hovered_close_id = 0;
        if (selected_card_id == card_id) selected_card_id = 0;

        recompute_all_layouts(false);
        update_hover_state();
        output->render->damage_whole();
    }

    void handle_view_unmapped(wayfire_view v)
    {
        if (state == state_t::INACTIVE || !v) return;
        bool changed = false;
        for (auto& c : cards)
        {
            auto lv = c->view.lock();
            if (lv && lv.get() == v.get())
            {
                c->unmapped = true;
                c->instance_mgr.reset();
                if (!c->closing)
                {
                    c->closing = true;
                    c->close_elapsed = 0.0;
                    c->alpha.set_target(0.0);
                    c->drag_scale.set_target(0.78);
                }
                if (active_entry_card_id == c->id)
                {
                    active_entry_card_id = 0;
                }
                if (dragging && dragged_card_id == c->id)
                {
                    dragging = false;
                    dragged_card_id = 0;
                    wf::get_core().set_cursor("default");
                }
                changed = true;
            }
        }
        if (changed)
        {
            recompute_all_layouts(false);
            update_hover_state();
            output->render->damage_whole_idle();
        }
    }

    void handle_view_mapped(wayfire_view v)
    {
        if (state != state_t::OPENING_OR_ACTIVE || !v) return;
        auto tv = wf::toplevel_cast(v);
        if (!tv || tv->parent != nullptr || tv->get_output() != output) return;

        // Avoid duplicates
        for (auto& c : cards)
        {
            auto lv = c->view.lock();
            if (lv && lv.get() == tv.get()) return;
        }

        auto wset = output->wset();
        if (!wset) return;

        auto cur_ws = wset->get_current_workspace();
        auto vws = wset->get_view_main_workspace(tv);
        wf::geometry_t g = tv->get_geometry();
        if (g.width <= 0 || g.height <= 0) g = {100, 100, 800, 600};

        auto card = std::make_unique<view_card_t>();
        card->id = next_card_id++;
        card->view = tv->weak_from_this();
        card->ws_x = std::clamp(vws.x, 0, ws_count - 1);
        card->minimized = tv->minimized;
        card->sticky = tv->sticky;
        card->ws_local_geom = frect_t{
            g.x - (card->ws_x - cur_ws.x) * screen_w,
            static_cast<double>(g.y),
            static_cast<double>(g.width),
            static_cast<double>(g.height)
        };
        card->alpha.snap(0.0);
        card->alpha.set_target(1.0);
        card->rect_spring.snap(card->ws_local_geom);
        setup_card_capture(*card, tv);
        cards.push_back(std::move(card));

        recompute_all_layouts(false);
        output->render->damage_whole_idle();
    }

    view_card_t *find_card(uint64_t id)
    {
        if (id == 0) return nullptr;
        for (auto& c : cards)
        {
            if (c->id == id) return c.get();
        }
        return nullptr;
    }

    // Computes the currently drawn screen rectangle of a card (including workspace scroll & hover scale).
    frect_t card_screen_rect(const view_card_t& c) const
    {
        if (dragging && c.id == dragged_card_id)
        {
            frect_t base = c.rect_spring.current();
            double sc = c.drag_scale.value;
            double w = base.w * sc;
            double h = base.h * sc;
            double x = drag_cursor_pos.x - w * drag_grab_offset_frac.x;
            double y = drag_cursor_pos.y - h * drag_grab_offset_frac.y;
            return frect_t{x, y, w, h};
        }

        frect_t r = c.rect_spring.current();
        int eff_ws = c.sticky ? viewed_ws_x : c.ws_x;
        double offset_x = eff_ws * screen_w - stage_scroll_x.value;
        double sc = c.hover_scale.value * (c.closing ? c.drag_scale.value : 1.0);
        double cx = r.cx() + offset_x;
        double cy = r.cy();
        double w = r.w * sc;
        double h = r.h * sc;
        return frect_t{cx - w * 0.5, cy - h * 0.5, w, h};
    }

    // Top-right circular close button rect (hit box) for a given card screen rect.
    frect_t close_button_rect(const frect_t& card_r, double scale_mult = 1.0) const
    {
        double d = CLOSE_BTN_DIAMETER * scale_mult;
        // Inset neatly at top-right corner of the rounded card
        double cx = card_r.x + card_r.w - 14.0;
        double cy = card_r.y + 14.0;
        return frect_t{cx - d * 0.5, cy - d * 0.5, d, d};
    }

    double strip_y_offset() const
    {
        double hide_dist = strip_layout.strip_bar_rect.y + strip_layout.strip_bar_rect.h + 24.0;
        return (strip_progress.value - 1.0) * hide_dist;
    }

    frect_t animated_strip_rect(const frect_t& r, double extra_scale = 1.0) const
    {
        double dy = strip_y_offset();
        double cx = r.cx();
        double cy = r.cy() + dy;
        double w = r.w * extra_scale;
        double h = r.h * extra_scale;
        return frect_t{cx - w * 0.5, cy - h * 0.5, w, h};
    }

    void update_hover_state()
    {
        hovered_card_id = 0;
        hovered_close_id = 0;
        hovered_ws_idx = -1;
        hovered_add_btn = false;
        drop_target_ws = -1;
        drop_target_add = false;

        if (state != state_t::OPENING_OR_ACTIVE) return;

        // 1. Check workspace strip cards (with generous drop padding while dragging)
        const double pad = dragging ? 10.0 : 2.0;
        for (int i = 0; i < static_cast<int>(strip_layout.ws_rects.size()); ++i)
        {
            frect_t r = animated_strip_rect(strip_layout.ws_rects[i], 1.0);
            frect_t hit{r.x - pad, r.y - pad, r.w + pad * 2.0, r.h + pad * 2.0 + 22.0};
            if (hit.contains(cursor_pos.x, cursor_pos.y))
            {
                hovered_ws_idx = i;
                if (dragging) drop_target_ws = i;
                break;
            }
        }

        if (hovered_ws_idx < 0 && strip_layout.has_add_btn)
        {
            frect_t r = animated_strip_rect(strip_layout.add_btn_rect, 1.0);
            frect_t hit{r.x - pad, r.y - pad, r.w + pad * 2.0, r.h + pad * 2.0 + 22.0};
            if (hit.contains(cursor_pos.x, cursor_pos.y))
            {
                hovered_add_btn = true;
                if (dragging) drop_target_add = true;
            }
        }

        // 2. If not dragging and not over the strip, check cards in viewed workspace (topmost first)
        if (!dragging && hovered_ws_idx < 0 && !hovered_add_btn)
        {
            for (auto& c : cards)
            {
                if (c->closing || c->unmapped) continue;
                if (!c->sticky && c->ws_x != viewed_ws_x) continue;

                frect_t r = card_screen_rect(*c);
                frect_t cb = close_button_rect(r, 1.15);
                // Slightly expand close button hit box for easy clicking
                frect_t cb_hit{cb.x - 4.0, cb.y - 4.0, cb.w + 8.0, cb.h + 8.0};

                if (cb_hit.contains(cursor_pos.x, cursor_pos.y))
                {
                    hovered_card_id = c->id;
                    hovered_close_id = c->id;
                    break;
                }
                if (r.contains(cursor_pos.x, cursor_pos.y))
                {
                    hovered_card_id = c->id;
                    break;
                }
            }
        }

        // Set spring targets for smooth hover / drop-target bounce
        for (int i = 0; i < static_cast<int>(ws_anims.size()); ++i)
        {
            bool is_drop = (dragging && drop_target_ws == i);
            bool is_hov  = (!dragging && hovered_ws_idx == i);
            ws_anims[i].hover_scale.set_target(is_drop ? 1.09 : (is_hov ? 1.045 : 1.0));
            ws_anims[i].highlight.set_target(is_drop ? 1.0 : (is_hov ? 0.65 : (i == viewed_ws_x ? 0.45 : 0.0)));
        }

        add_btn_scale.set_target(drop_target_add ? 1.10 : (hovered_add_btn ? 1.06 : 1.0));
        add_btn_highlight.set_target(drop_target_add ? 1.0 : (hovered_add_btn ? 0.75 : 0.0));

        for (auto& c : cards)
        {
            if (c->closing) continue;
            bool is_hov = (!dragging && c->id == hovered_card_id);
            bool is_sel = (!dragging && c->id == selected_card_id);
            bool is_cb  = (!dragging && c->id == hovered_close_id);
            c->hover_scale.set_target((is_hov || is_sel) ? 1.030 : 1.0);
            c->close_hover_scale.set_target(is_cb ? 1.18 : 1.0);
        }

        if (!dragging)
        {
            bool pointer_hand = (hovered_card_id != 0 || hovered_ws_idx >= 0 || hovered_add_btn);
            wf::get_core().set_cursor(pointer_hand ? "pointer" : "default");
        }
    }

    // Called before every frame while overview is active; advances analytical springs.
    void step_frame()
    {
        if (state == state_t::INACTIVE) return;

        auto now = clock_type::now();
        double dt = std::chrono::duration<double>(now - last_frame_time).count();
        last_frame_time = now;
        dt = std::clamp(dt, 0.001, 0.045);

        bool moving = false;

        if (state == state_t::CLOSING)
        {
            closing_elapsed += dt;
            moving |= open_progress.step(dt, springs::close_pos, 1e-3);
            moving |= strip_progress.step(dt, springs::strip_close, 1e-3);
            moving |= stage_scroll_x.step(dt, springs::close_pos, 1e-3);
        }
        else
        {
            moving |= open_progress.step(dt, springs::smooth_fade, 5e-4);
            moving |= strip_progress.step(dt, springs::strip_open, 5e-4);
            moving |= stage_scroll_x.step(dt, springs::ws_slide, 4e-4);
        }

        for (auto& wa : ws_anims)
        {
            moving |= wa.hover_scale.step(dt, springs::card_hover, 5e-4);
            moving |= wa.highlight.step(dt, springs::smooth_fade, 1e-3);
        }
        moving |= add_btn_scale.step(dt, springs::card_hover, 5e-4);
        moving |= add_btn_highlight.step(dt, springs::smooth_fade, 1e-3);

        // Edge auto-switch while dragging a window near left/right screen borders
        if (dragging && state == state_t::OPENING_OR_ACTIVE && drop_target_ws < 0 && !drop_target_add)
        {
            int dir = 0;
            if (cursor_pos.x < 38.0 && viewed_ws_x > 0) dir = -1;
            else if (cursor_pos.x > screen_w - 38.0 && viewed_ws_x + 1 < ws_count) dir = 1;

            if (dir != 0 && dir == edge_dwell_dir)
            {
                edge_dwell_sec += dt;
                moving = true;
                if (edge_dwell_sec >= 0.38)
                {
                    edge_dwell_sec = 0.0;
                    switch_viewed_workspace(viewed_ws_x + dir);
                }
            }
            else
            {
                edge_dwell_dir = dir;
                edge_dwell_sec = 0.0;
            }
        }
        else
        {
            edge_dwell_dir = 0;
            edge_dwell_sec = 0.0;
        }

        // Update card springs and purge finished closing ghosts
        const auto& pos_p  = (state == state_t::CLOSING) ? springs::close_pos  : springs::open_pos;
        const auto& size_p = (state == state_t::CLOSING) ? springs::close_size : springs::open_size;

        for (auto it = cards.begin(); it != cards.end(); )
        {
            auto& c = *it;
            moving |= c->rect_spring.step(dt, pos_p, size_p);
            moving |= c->hover_scale.step(dt, springs::hover_bounce, 5e-4);
            moving |= c->close_hover_scale.step(dt, springs::hover_bounce, 5e-4);
            moving |= c->alpha.step(dt, springs::smooth_fade, 1e-3);
            moving |= c->drag_scale.step(dt, springs::drag_scale, 5e-4);

            if (c->closing)
            {
                c->close_elapsed += dt;
                // Remove once faded out (or unmapped after brief fade)
                if ((c->alpha.value < 0.025 && c->unmapped) || c->close_elapsed > 0.35)
                {
                    if (!c->unmapped && c->close_elapsed > 0.35)
                    {
                        // View refused close (e.g., unsaved changes dialog) — keep alive if still mapped
                        auto lv = c->view.lock();
                        if (lv && lv->is_mapped())
                        {
                            c->closing = false;
                            c->alpha.set_target(1.0);
                            c->drag_scale.set_target(1.0);
                            recompute_all_layouts(false);
                            ++it;
                            continue;
                        }
                    }
                    it = cards.erase(it);
                    continue;
                }
                moving = true;
            }
            ++it;
        }

        if (state == state_t::CLOSING)
        {
            bool done = (!moving && open_progress.value < 0.02) || closing_elapsed >= 0.34;
            if (done)
            {
                finish_close();
                return;
            }
            output->render->damage_whole();
        }
        else if (moving)
        {
            output->render->damage_whole();
        }
    }

    // Sub-pass phase: captures background and dirty live views BEFORE main wlroots render pass begins.
    void prepare_offscreen_buffers()
    {
        if (state == state_t::INACTIVE) return;
        ensure_ui_textures();

        // 1. Background wallpaper capture at full native output_scale
        if (bg_dirty && bg_instance_mgr)
        {
            // output->node_for_layer(BACKGROUND) is a wf::scene::output_node_t whose
            // render instances render in output-layout coordinates (offset by output x,y),
            // so bg_target.geometry must match output->get_layout_geometry() for multi-monitor.
            auto og = output->get_layout_geometry();
            int bw = std::max(1, og.width);
            int bh = std::max(1, og.height);
            float bg_scale = output_scale;
            bg_buf.allocate({bw, bh}, bg_scale);

            wf::render_target_t bg_target{bg_buf};
            bg_target.geometry = {og.x, og.y, bw, bh};
            bg_target.scale = bg_scale;

            auto& pal = theme.palette();
            wf::render_pass_params_t params;
            params.instances = &bg_instance_mgr->get_instances();
            params.target = bg_target;
            params.damage = wf::region_t{bg_target.geometry};
            params.background_color = {pal.surface_lowest.r, pal.surface_lowest.g, pal.surface_lowest.b, 1.0};
            params.reference_output = output;
            params.flags = wf::RPASS_CLEAR_BACKGROUND;
            wf::render_pass_t::run(params);
            bg_dirty = false;
            shaders.invalidate_backdrop_blur();
        }

        // 2. Capture any dirty live toplevel view into its auxiliary buffer
        for (auto& c : cards)
        {
            if (c->unmapped || !c->dirty || !c->instance_mgr) continue;
            auto v = c->view.lock();
            if (!v || !v->is_mapped())
            {
                c->dirty = false;
                continue;
            }

            wf::geometry_t geom = v->get_geometry();
            if (geom.width <= 0 || geom.height <= 0)
            {
                geom = v->get_transformed_node()->get_bounding_box();
            }
            if (geom.width <= 0 || geom.height <= 0)
            {
                c->dirty = false;
                continue;
            }

            // Capture live windows at full native output_scale
            float cap_scale = output_scale;
            c->aux_buf.allocate({geom.width, geom.height}, cap_scale);
            c->capture_w = geom.width;
            c->capture_h = geom.height;

            wf::render_target_t v_target{c->aux_buf};
            v_target.geometry = geom;
            v_target.scale = cap_scale;

            wf::render_pass_params_t params;
            params.instances = &c->instance_mgr->get_instances();
            params.target = v_target;
            params.damage = wf::region_t{geom};
            params.background_color = {0.0, 0.0, 0.0, 0.0};
            params.reference_output = output;
            params.flags = wf::RPASS_CLEAR_BACKGROUND;
            wf::render_pass_t::run(params);
            c->dirty = false;
        }
    }

    void ensure_pill_label(
        cached_label_t& slot,
        const std::string& text,
        int font_px,
        int max_w,
        bool emphasized)
    {
        if (slot.tex.get_texture().texture != nullptr &&
            slot.text == text &&
            slot.max_w == max_w &&
            slot.emphasized == emphasized &&
            std::abs(slot.scale - output_scale) < 1e-3f)
        {
            return;
        }

        slot.text = text;
        slot.max_w = max_w;
        slot.emphasized = emphasized;
        slot.scale = output_scale;
        slot.tex = theme.render_pill_label(
            text, font_px, max_w, output_scale, emphasized, slot.logical_w, slot.logical_h);
    }

    void draw_texture_centered(
        const wf::scene::render_instruction_t& data,
        const wf::texture_t& tex,
        double cx, double cy, double w, double h,
        float alpha)
    {
        if (!tex.texture || w < 1.0 || h < 1.0 || alpha <= 0.005f) return;
        wlr_fbox box{cx - w * 0.5, cy - h * 0.5, w, h};
        data.pass->add_texture(tex, data.target, box, data.damage, alpha);
    }

    void render_card_body(
        const wf::scene::render_instruction_t& data,
        const view_card_t& c,
        const frect_t& r,
        float corner_r,
        float alpha,
        bool is_highlighted,
        bool is_dragged)
    {
        if (!c.aux_buf.get_buffer()) return;
        auto& pal = theme.palette();

        glm::vec4 border_col = is_highlighted
            ? glm::vec4(pal.primary.r, pal.primary.g, pal.primary.b, 0.94f)
            : pal.glass_border(0.24f);
        float border_w = is_highlighted ? 2.4f : 1.1f;
        float shadow_str = is_dragged ? 1.15f : (is_highlighted ? 0.92f : 0.72f);
        float shadow_pad = is_dragged ? 30.0f : (is_highlighted ? 22.0f : 16.0f);

        auto gles_tex = wf::gles_texture_t::from_aux(const_cast<wf::auxilliary_buffer_t&>(c.aux_buf));
        shaders.draw_rounded_texture(
            data.target, data.damage, gles_tex, r,
            corner_r, alpha, border_col, border_w, shadow_str, shadow_pad);
    }

    void render_card_chrome(
        const wf::scene::render_instruction_t& data,
        view_card_t& c,
        const frect_t& r,
        float ui_alpha)
    {
        if (ui_alpha <= 0.02f || c.closing) return;

        bool is_hov = (!dragging && (c.id == hovered_card_id || c.id == selected_card_id));
        bool is_cb_hov = (!dragging && c.id == hovered_close_id);

        // 1. Title pill centered neatly below the card
        std::string title;
        if (auto v = c.view.lock())
        {
            title = v->get_title();
            if (title.empty()) title = v->get_app_id();
        }
        int max_label_w = std::clamp(static_cast<int>(r.w * 0.92), 80, 380);
        ensure_pill_label(c.title_label, title, 12, max_label_w, is_hov);
        if (c.title_label.tex.get_texture().texture != nullptr)
        {
            draw_texture_centered(
                data,
                c.title_label.tex.get_texture(),
                r.cx(),
                r.y + r.h + 17.0,
                c.title_label.logical_w,
                c.title_label.logical_h,
                ui_alpha * static_cast<float>(c.alpha.value));
        }

        // 2. Circular close ('x') button at top-right corner of the card
        double cb_scale = c.close_hover_scale.value;
        frect_t cb = close_button_rect(r, cb_scale);
        double total_d = (CLOSE_BTN_DIAMETER + CLOSE_BTN_PAD * 2.0) * cb_scale;
        const auto& cb_tex = is_cb_hov ? close_tex_hover : close_tex_normal;
        float cb_alpha = ui_alpha * static_cast<float>(c.alpha.value) * (is_hov ? 1.0f : 0.72f);
        draw_texture_centered(
            data, cb_tex.get_texture(), cb.cx(), cb.cy(), total_d, total_d, cb_alpha);
    }

    void render_overview(const wf::scene::render_instruction_t& data)
    {
        if (state == state_t::INACTIVE) return;

        const float open_t = std::clamp(static_cast<float>(open_progress.value), 0.0f, 1.0f);
        const float strip_t = std::clamp(static_cast<float>(strip_progress.value), 0.0f, 1.0f);
        const float chrome_alpha = std::clamp((open_t - 0.15f) / 0.75f, 0.0f, 1.0f);
        const float card_radius = static_cast<float>(CARD_CORNER_RADIUS_PX) * open_t;
        const auto& pal = theme.palette();

        // ---------------------------------------------------------------------
        // PASS 1 (GLES): Blurred frosted wallpaper backdrop + Main window spread
        // ---------------------------------------------------------------------
        data.pass->custom_gles_subpass([&] {
            frect_t full_out{0.0, 0.0, screen_w, screen_h};
            glm::vec4 scrim = pal.scrim();
            scrim.a *= open_t;

            if (bg_buf.get_buffer())
            {
                auto bg_tex = wf::gles_texture_t::from_aux(bg_buf);
                shaders.draw_blurred_backdrop(
                    data.target, data.damage, bg_tex, full_out, 14.0f * open_t, scrim);
            }
            else
            {
                shaders.draw_rounded_panel(
                    data.target, data.damage, full_out, 0.0f,
                    glm::vec4(pal.surface_lowest.r, pal.surface_lowest.g, pal.surface_lowest.b, 1.0f),
                    glm::vec4(0.0f), 0.0f, 0.0f, 0.0f);
            }

            // Draw all non-dragged window cards in bottom-to-top stacking order.
            // Keep the bouncing active entry card on top while opening, and the selected focus card
            // strictly last while closing.
            view_card_t *top_priority_card = nullptr;
            for (auto it = cards.rbegin(); it != cards.rend(); ++it)
            {
                auto& c = *it;
                if (dragging && c->id == dragged_card_id) continue;
                if (state == state_t::CLOSING && closing_focus_card_id != 0 && c->id == closing_focus_card_id)
                {
                    top_priority_card = c.get();
                    continue;
                }
                if (state == state_t::OPENING_OR_ACTIVE && active_entry_card_id != 0 &&
                    c->id == active_entry_card_id && !c->rect_spring.is_settled())
                {
                    top_priority_card = c.get();
                    continue;
                }
                frect_t r = card_screen_rect(*c);
                // Frustum-cull workspaces completely off-screen
                if (r.x + r.w < -60.0 || r.x > screen_w + 60.0) continue;

                bool is_hi = (!dragging && state != state_t::CLOSING &&
                    (c->id == hovered_card_id || c->id == selected_card_id));
                float a = static_cast<float>(c->alpha.value);
                if (state == state_t::OPENING_OR_ACTIVE && c->id != active_entry_card_id)
                {
                    a *= open_t;
                }
                else if (state == state_t::CLOSING && c->ws_x != closing_target_ws_x && !c->sticky)
                {
                    a *= open_t;
                }
                render_card_body(data, *c, r, card_radius, a, is_hi, false);
            }

            if (top_priority_card)
            {
                frect_t r = card_screen_rect(*top_priority_card);
                bool is_hi = (!dragging && state != state_t::CLOSING &&
                    (top_priority_card->id == hovered_card_id || top_priority_card->id == selected_card_id));
                render_card_body(data, *top_priority_card, r, card_radius,
                    static_cast<float>(top_priority_card->alpha.value), is_hi, false);
            }
        });

        // ---------------------------------------------------------------------
        // PASS 2 (wlroots textures): Window title pills, close buttons, empty hint
        // ---------------------------------------------------------------------
        bool viewed_has_windows = false;
        for (auto& c : cards)
        {
            if (dragging && c->id == dragged_card_id) continue;
            if (!c->closing && !c->unmapped && (c->sticky || c->ws_x == viewed_ws_x))
            {
                viewed_has_windows = true;
            }
            frect_t r = card_screen_rect(*c);
            if (r.x + r.w < -60.0 || r.x > screen_w + 60.0) continue;
            render_card_chrome(data, *c, r, chrome_alpha);
        }

        if (!viewed_has_windows && chrome_alpha > 0.02f)
        {
            std::string hint = "Desktop " + std::to_string(viewed_ws_x + 1) + " — No Open Windows";
            ensure_pill_label(empty_hint_label, hint, 14, 340, false);
            if (empty_hint_label.tex.get_texture().texture != nullptr)
            {
                draw_texture_centered(
                    data,
                    empty_hint_label.tex.get_texture(),
                    strip_layout.stage_rect.cx(),
                    strip_layout.stage_rect.cy(),
                    empty_hint_label.logical_w,
                    empty_hint_label.logical_h,
                    chrome_alpha * 0.85f);
            }
        }

        // ---------------------------------------------------------------------
        // PASS 3 (GLES): Top Workspace Strip + live rounded miniature previews
        // ---------------------------------------------------------------------
        if (strip_t > 0.01f)
        {
            glass_config.reload_if_changed();
            data.pass->custom_gles_subpass([&] {
                // Live Liquid Glass pill bar behind workspace thumbnails (refracts live overview backdrop)
                frect_t bar_r = animated_strip_rect(strip_layout.strip_bar_rect, 1.0);
                mg_glass::card_params_t bar_card = glass_config.make_card(
                    static_cast<float>(bar_r.x),
                    static_cast<float>(bar_r.y),
                    static_cast<float>(bar_r.w),
                    static_cast<float>(bar_r.h),
                    static_cast<float>(screen_w),
                    static_cast<float>(screen_h),
                    output_scale,
                    20.0f,
                    strip_t);
                shaders.draw_liquid_glass_panel(data.target, data.damage, bar_card);

                // Miniature workspace preview cards
                for (int i = 0; i < static_cast<int>(strip_layout.ws_rects.size()); ++i)
                {
                    double sc = (i < static_cast<int>(ws_anims.size())) ? ws_anims[i].hover_scale.value : 1.0;
                    float hi = (i < static_cast<int>(ws_anims.size())) ? static_cast<float>(ws_anims[i].highlight.value) : 0.0f;
                    bool is_viewed = (i == viewed_ws_x);
                    bool is_drop   = (dragging && drop_target_ws == i);

                    frect_t wr = animated_strip_rect(strip_layout.ws_rects[i], sc);

                    glm::vec4 bdr = (is_drop || is_viewed || hi > 0.35f)
                        ? glm::vec4(pal.primary.r, pal.primary.g, pal.primary.b,
                              (is_drop ? 1.0f : (is_viewed ? 0.95f : 0.65f)) * strip_t)
                        : pal.glass_border(0.25f * strip_t);
                    float bdr_w = is_drop ? 3.0f : (is_viewed ? 2.4f : 1.1f);

                    // Draw miniature wallpaper inside workspace card
                    if (bg_buf.get_buffer())
                    {
                        auto bg_tex = wf::gles_texture_t::from_aux(bg_buf);
                        shaders.draw_rounded_texture(
                            data.target, data.damage, bg_tex, wr,
                            static_cast<float>(THUMB_CORNER_RADIUS_PX),
                            strip_t * (is_viewed || is_drop ? 1.0f : 0.80f),
                            bdr, bdr_w, is_drop ? 0.95f : 0.55f, is_drop ? 16.0f : 10.0f);
                    }
                    else
                    {
                        shaders.draw_rounded_panel(
                            data.target, data.damage, wr, static_cast<float>(THUMB_CORNER_RADIUS_PX),
                            glm::vec4(pal.surface_container.r, pal.surface_container.g, pal.surface_container.b, 0.9f * strip_t),
                            bdr, bdr_w, 0.5f, 10.0f);
                    }

                    // Drop-zone accent tint wash when dragging a window over this workspace
                    if (is_drop)
                    {
                        shaders.draw_rounded_panel(
                            data.target, data.damage, wr, static_cast<float>(THUMB_CORNER_RADIUS_PX),
                            glm::vec4(pal.primary.r, pal.primary.g, pal.primary.b, 0.22f * strip_t),
                            glm::vec4(0.0f), 0.0f, 0.0f, 0.0f);
                    }

                    // Draw live rounded miniature windows inside this workspace thumbnail (bottom-to-top)!
                    double sx = wr.w / std::max(1.0, screen_w);
                    double sy = wr.h / std::max(1.0, screen_h);
                    for (auto it = cards.rbegin(); it != cards.rend(); ++it)
                    {
                        auto& c = *it;
                        if (c->closing || c->unmapped || c->minimized) continue;
                        if (dragging && c->id == dragged_card_id) continue;
                        if (!c->sticky && c->ws_x != i) continue;
                        if (!c->aux_buf.get_buffer()) continue;

                        // Clamp miniature window rect inside thumbnail card bounds
                        double mx = wr.x + c->ws_local_geom.x * sx;
                        double my = wr.y + c->ws_local_geom.y * sy;
                        double mw = c->ws_local_geom.w * sx;
                        double mh = c->ws_local_geom.h * sy;

                        double x1 = std::max(wr.x + 2.0, mx);
                        double y1 = std::max(wr.y + 2.0, my);
                        double x2 = std::min(wr.x + wr.w - 2.0, mx + mw);
                        double y2 = std::min(wr.y + wr.h - 2.0, my + mh);
                        if (x2 - x1 < 4.0 || y2 - y1 < 4.0) continue;

                        frect_t mini_r{x1, y1, x2 - x1, y2 - y1};
                        auto gles_tex = wf::gles_texture_t::from_aux(c->aux_buf);
                        shaders.draw_rounded_texture(
                            data.target, data.damage, gles_tex, mini_r,
                            static_cast<float>(MINI_WIN_CORNER_RADIUS_PX),
                            strip_t * (is_viewed || is_drop ? 0.98f : 0.82f),
                            pal.glass_border(0.20f * strip_t), 0.7f, 0.35f, 3.0f);
                    }
                }

                // '+' New Workspace rounded Liquid Glass card
                if (strip_layout.has_add_btn)
                {
                    frect_t ar = animated_strip_rect(strip_layout.add_btn_rect, add_btn_scale.value);
                    bool hi = (hovered_add_btn || drop_target_add);
                    mg_glass::card_params_t add_card = glass_config.make_card(
                        static_cast<float>(ar.x),
                        static_cast<float>(ar.y),
                        static_cast<float>(ar.w),
                        static_cast<float>(ar.h),
                        static_cast<float>(screen_w),
                        static_cast<float>(screen_h),
                        output_scale,
                        static_cast<float>(THUMB_CORNER_RADIUS_PX),
                        strip_t);
                    if (hi)
                    {
                        add_card.accent_rim.a = std::max(add_card.accent_rim.a, 0.38f);
                    }
                    shaders.draw_liquid_glass_panel(data.target, data.damage, add_card);
                    if (drop_target_add)
                    {
                        shaders.draw_rounded_panel(
                            data.target, data.damage, ar, static_cast<float>(THUMB_CORNER_RADIUS_PX),
                            glm::vec4(pal.primary.r, pal.primary.g, pal.primary.b, 0.24f * strip_t),
                            glm::vec4(pal.primary.r, pal.primary.g, pal.primary.b, 0.92f * strip_t),
                            2.2f, 0.0f, 0.0f);
                    }
                }
            });

            // Workspace strip labels ("Desktop 1", "Desktop 2", ...) + '+' icon
            for (int i = 0; i < static_cast<int>(strip_layout.ws_rects.size()); ++i)
            {
                if (i >= static_cast<int>(ws_anims.size())) break;
                frect_t wr = animated_strip_rect(strip_layout.ws_rects[i], ws_anims[i].hover_scale.value);
                int count = 0;
                for (auto& c : cards)
                {
                    if (!c->closing && !c->unmapped && (c->sticky || c->ws_x == i)) count++;
                }
                std::string lbl = "Desktop " + std::to_string(i + 1);
                if (count > 0) lbl += " (" + std::to_string(count) + ")";

                bool emph = (i == viewed_ws_x || (dragging && drop_target_ws == i));
                ensure_pill_label(ws_anims[i].label, lbl, 11, static_cast<int>(wr.w + 10.0), emph);
                if (ws_anims[i].label.tex.get_texture().texture != nullptr)
                {
                    draw_texture_centered(
                        data,
                        ws_anims[i].label.tex.get_texture(),
                        wr.cx(),
                        wr.y + wr.h + 18.0,
                        ws_anims[i].label.logical_w,
                        ws_anims[i].label.logical_h,
                        strip_t);
                }
            }

            if (strip_layout.has_add_btn)
            {
                frect_t ar = animated_strip_rect(strip_layout.add_btn_rect, add_btn_scale.value);
                const auto& ptex = (hovered_add_btn || drop_target_add) ? plus_tex_hover : plus_tex_normal;
                draw_texture_centered(data, ptex.get_texture(), ar.cx(), ar.cy(), 30.0, 30.0, strip_t);
            }
        }

        // ---------------------------------------------------------------------
        // PASS 4 (GLES): Dragged window card floats cleanly ABOVE everything!
        // ---------------------------------------------------------------------
        if (dragging)
        {
            if (auto *dc = find_card(dragged_card_id))
            {
                frect_t dr = card_screen_rect(*dc);
                data.pass->custom_gles_subpass([&] {
                    render_card_body(data, *dc, dr, card_radius, 0.94f, true, true);
                });
            }
        }
    }

    // -------------------------------------------------------------------------
    // Pointer Interaction
    // -------------------------------------------------------------------------
    void handle_pointer_motion(wf::pointf_t pos, uint32_t) override
    {
        cursor_pos = pos;
        if (state != state_t::OPENING_OR_ACTIVE) return;

        if (pressed_card_id != 0 && !dragging)
        {
            double dx = pos.x - press_pos.x;
            double dy = pos.y - press_pos.y;
            if (std::hypot(dx, dy) >= DRAG_THRESHOLD_PX)
            {
                if (auto *c = find_card(pressed_card_id))
                {
                    dragging = true;
                    dragged_card_id = pressed_card_id;
                    drag_cursor_pos = pos;
                    frect_t r = card_screen_rect(*c);
                    drag_grab_offset_frac = {
                        std::clamp((press_pos.x - r.x) / std::max(1.0, r.w), 0.15, 0.85),
                        std::clamp((press_pos.y - r.y) / std::max(1.0, r.h), 0.15, 0.85)
                    };
                    c->drag_scale.set_target(0.62);
                    wf::get_core().set_cursor("grabbing");
                }
            }
        }

        if (dragging)
        {
            drag_cursor_pos = pos;
            update_hover_state();

            // Smoothly shrink dragged card as cursor approaches the top workspace strip
            if (auto *dc = find_card(dragged_card_id))
            {
                double strip_bottom = strip_layout.strip_bar_rect.y + strip_layout.strip_bar_rect.h + 40.0;
                double t = std::clamp((pos.y - strip_bottom) / 180.0, 0.0, 1.0);
                double target_sc = 0.34 + t * (0.64 - 0.34);
                dc->drag_scale.set_target(target_sc);
            }
            output->render->damage_whole();
        }
        else
        {
            update_hover_state();
            output->render->damage_whole();
        }
    }

    void handle_pointer_button(const wlr_pointer_button_event& ev) override
    {
        if (state != state_t::OPENING_OR_ACTIVE) return;
        cursor_pos = output->get_cursor_position();

        // Middle-click anywhere on a window card closes it immediately
        if (ev.button == BTN_MIDDLE && ev.state == WL_POINTER_BUTTON_STATE_PRESSED)
        {
            update_hover_state();
            if (hovered_card_id != 0)
            {
                close_card(hovered_card_id);
            }
            return;
        }

        if (ev.button != BTN_LEFT) return;

        if (ev.state == WL_POINTER_BUTTON_STATE_PRESSED)
        {
            update_hover_state();
            press_pos = cursor_pos;
            pressed_close_id = hovered_close_id;
            pressed_ws_idx   = hovered_ws_idx;
            pressed_add_btn  = hovered_add_btn;
            pressed_card_id  = (hovered_close_id == 0) ? hovered_card_id : 0;
            return;
        }

        // WL_POINTER_BUTTON_STATE_RELEASED
        if (dragging)
        {
            auto *dc = find_card(dragged_card_id);
            int target_ws = -1;
            if (drop_target_add)
            {
                target_ws = create_new_workspace();
            }
            else if (drop_target_ws >= 0)
            {
                target_ws = drop_target_ws;
            }
            else if (dc && dc->ws_x != viewed_ws_x)
            {
                // User edge-dragged to another workspace and dropped onto the stage
                target_ws = viewed_ws_x;
            }

            frect_t drop_rect{0, 0, 1, 1};
            if (dc)
            {
                drop_rect = card_screen_rect(*dc);
            }

            dragging = false;
            dragged_card_id = 0;
            drop_target_ws = -1;
            drop_target_add = false;
            wf::get_core().set_cursor("default");

            if (dc)
            {
                dc->drag_scale.set_target(1.0);
                if (target_ws >= 0 && target_ws != dc->ws_x)
                {
                    move_card_to_workspace(*dc, target_ws);
                    // Snap into its new workspace coordinate space so if viewed_ws_x == target_ws it springs from drop point
                    if (target_ws == viewed_ws_x)
                    {
                        dc->rect_spring.snap(drop_rect);
                    }
                }
                else
                {
                    // Spring smoothly back from drop position into spread slot
                    double offset_x = (dc->sticky ? viewed_ws_x : dc->ws_x) * screen_w - stage_scroll_x.value;
                    frect_t local_drop{drop_rect.x - offset_x, drop_rect.y, drop_rect.w, drop_rect.h};
                    dc->rect_spring.snap(local_drop);
                }
                recompute_all_layouts(false);
            }

            pressed_card_id = 0;
            pressed_close_id = 0;
            pressed_ws_idx = -1;
            pressed_add_btn = false;
            update_hover_state();
            output->render->damage_whole();
            return;
        }

        // Regular click (not dragged)
        update_hover_state();

        if (pressed_close_id != 0 && hovered_close_id == pressed_close_id)
        {
            close_card(pressed_close_id);
        }
        else if (pressed_add_btn && hovered_add_btn)
        {
            int new_ws = create_new_workspace();
            switch_viewed_workspace(new_ws);
        }
        else if (pressed_ws_idx >= 0 && hovered_ws_idx == pressed_ws_idx)
        {
            if (pressed_ws_idx == viewed_ws_x)
            {
                begin_close(viewed_ws_x, nullptr);
            }
            else
            {
                switch_viewed_workspace(pressed_ws_idx);
            }
        }
        else if (pressed_card_id != 0 && hovered_card_id == pressed_card_id)
        {
            if (auto *c = find_card(pressed_card_id))
            {
                auto v = c->view.lock();
                begin_close(c->sticky ? viewed_ws_x : c->ws_x, v);
            }
        }
        else if (pressed_card_id == 0 && pressed_close_id == 0 && pressed_ws_idx < 0 && !pressed_add_btn)
        {
            // Clicked empty background -> exit cleanly to viewed workspace
            begin_close(viewed_ws_x, nullptr);
        }

        pressed_card_id = 0;
        pressed_close_id = 0;
        pressed_ws_idx = -1;
        pressed_add_btn = false;
    }

    void handle_pointer_axis(const wlr_pointer_axis_event& ev) override
    {
        if (state != state_t::OPENING_OR_ACTIVE) return;
        scroll_acc += ev.delta;
        if (std::abs(scroll_acc) >= 18.0)
        {
            int step = (scroll_acc > 0.0) ? 1 : -1;
            scroll_acc = 0.0;
            switch_viewed_workspace(viewed_ws_x + step);
        }
    }

    // -------------------------------------------------------------------------
    // Touch Interaction (tap & drag)
    // -------------------------------------------------------------------------
    void handle_touch_down(uint32_t time_ms, int finger_id, wf::pointf_t pos) override
    {
        if (finger_id != 0) return;
        handle_pointer_motion(pos, time_ms);
        wlr_pointer_button_event fake{};
        fake.button = BTN_LEFT;
        fake.state = WL_POINTER_BUTTON_STATE_PRESSED;
        handle_pointer_button(fake);
    }

    void handle_touch_motion(uint32_t time_ms, int finger_id, wf::pointf_t pos) override
    {
        if (finger_id != 0) return;
        handle_pointer_motion(pos, time_ms);
    }

    void handle_touch_up(uint32_t time_ms, int finger_id, wf::pointf_t pos) override
    {
        if (finger_id != 0) return;
        handle_pointer_motion(pos, time_ms);
        wlr_pointer_button_event fake{};
        fake.button = BTN_LEFT;
        fake.state = WL_POINTER_BUTTON_STATE_RELEASED;
        handle_pointer_button(fake);
    }

    // -------------------------------------------------------------------------
    // Keyboard Interaction
    // -------------------------------------------------------------------------
    void cycle_selection(int delta)
    {
        std::vector<uint64_t> ids;
        for (auto& c : cards)
        {
            if (c->closing || c->unmapped) continue;
            if (c->sticky || c->ws_x == viewed_ws_x)
            {
                ids.push_back(c->id);
            }
        }
        if (ids.empty())
        {
            selected_card_id = 0;
            return;
        }

        auto it = std::find(ids.begin(), ids.end(), selected_card_id);
        if (it == ids.end())
        {
            selected_card_id = (delta >= 0) ? ids.front() : ids.back();
        }
        else
        {
            int idx = static_cast<int>(it - ids.begin());
            int next = (idx + delta + static_cast<int>(ids.size())) % static_cast<int>(ids.size());
            selected_card_id = ids[next];
        }
        update_hover_state();
        output->render->damage_whole();
    }

    void handle_keyboard_key(wf::seat_t *seat, wlr_keyboard_key_event ev) override
    {
        if (ev.state != WL_KEYBOARD_KEY_STATE_PRESSED) return;
        if (state != state_t::OPENING_OR_ACTIVE) return;

        uint32_t mods = seat ? seat->get_keyboard_modifiers() : 0;

        switch (ev.keycode)
        {
          case KEY_ESC:
          case KEY_GRAVE:
            begin_close(viewed_ws_x, nullptr);
            return;

          case KEY_LEFT:
            switch_viewed_workspace(viewed_ws_x - 1);
            return;

          case KEY_RIGHT:
            switch_viewed_workspace(viewed_ws_x + 1);
            return;

          case KEY_TAB:
          case KEY_DOWN:
            cycle_selection((mods & WLR_MODIFIER_SHIFT) ? -1 : 1);
            return;

          case KEY_UP:
            cycle_selection(-1);
            return;

          case KEY_ENTER:
          case KEY_KPENTER:
          case KEY_SPACE:
          {
              uint64_t cid = selected_card_id ? selected_card_id : hovered_card_id;
              if (auto *c = find_card(cid))
              {
                  begin_close(c->sticky ? viewed_ws_x : c->ws_x, c->view.lock());
              }
              else
              {
                  begin_close(viewed_ws_x, nullptr);
              }
              return;
          }

          case KEY_DELETE:
          case KEY_BACKSPACE:
          case KEY_W:
          case KEY_Q:
          {
              uint64_t cid = hovered_card_id ? hovered_card_id : selected_card_id;
              if (cid != 0)
              {
                  close_card(cid);
              }
              return;
          }

          default:
            break;
        }

        // Number keys 1..9 jump directly to workspace 0..8
        if (ev.keycode >= KEY_1 && ev.keycode <= KEY_9)
        {
            int idx = static_cast<int>(ev.keycode - KEY_1);
            if (idx < ws_count)
            {
                switch_viewed_workspace(idx);
            }
        }
    }
};

// -----------------------------------------------------------------------------
// overview_render_node_t implementation
// -----------------------------------------------------------------------------
wf::geometry_t overview_render_node_t::get_bounding_box()
{
    if (!owner || !owner->output) return {0, 0, 0, 0};
    return owner->output->get_relative_geometry();
}

namespace
{
class overview_render_instance_t : public wf::scene::simple_render_instance_t<overview_render_node_t>
{
  public:
    using simple_render_instance_t::simple_render_instance_t;

    void schedule_instructions(
        std::vector<wf::scene::render_instruction_t>& instructions,
        const wf::render_target_t& target,
        wf::region_t& damage) override
    {
        if (self->owner)
        {
            // Execute all offscreen sub-passes BEFORE the main wlroots render pass begins!
            self->owner->prepare_offscreen_buffers();
        }
        simple_render_instance_t::schedule_instructions(instructions, target, damage);
    }

    void render(const wf::scene::render_instruction_t& data) override
    {
        if (self->owner)
        {
            self->owner->render_overview(data);
        }
    }
};
} // namespace

void overview_render_node_t::gen_render_instances(
    std::vector<wf::scene::render_instance_uptr>& instances,
    wf::scene::damage_callback push_damage,
    wf::output_t *output)
{
    instances.push_back(std::make_unique<overview_render_instance_t>(this, push_damage, output));
}

// -----------------------------------------------------------------------------
// Global Plugin Wrapper (per-output tracker + IPC method registration)
// -----------------------------------------------------------------------------
class material_glass_overview_plugin : public wf::per_output_plugin_t<overview_output_t>
{
    wf::shared_data::ref_ptr_t<wf::ipc::method_repository_t> ipc_repo;

    overview_output_t *resolve_output(const wf::json_t& data)
    {
        wf::output_t *wo = wf::get_core().seat->get_active_output();
        auto oid = wf::ipc::json_get_optional_int64(data, "output_id");
        if (!oid.has_value()) oid = wf::ipc::json_get_optional_int64(data, "output-id");
        if (oid.has_value())
        {
            wo = wf::ipc::find_output_by_id(oid.value());
        }
        if (!wo || !output_instance.count(wo)) return nullptr;
        return output_instance[wo].get();
    }

  public:
    void init() override
    {
        wf::per_output_plugin_t<overview_output_t>::init();

        ipc_repo->register_method("mg-overview/toggle", [this] (const wf::json_t& data) {
            if (auto *inst = resolve_output(data))
            {
                inst->toggle();
                return wf::ipc::json_ok();
            }
            return wf::ipc::json_error("no active output");
        });

        ipc_repo->register_method("mg-overview/open", [this] (const wf::json_t& data) {
            if (auto *inst = resolve_output(data))
            {
                inst->open();
                return wf::ipc::json_ok();
            }
            return wf::ipc::json_error("no active output");
        });

        ipc_repo->register_method("mg-overview/close", [this] (const wf::json_t& data) {
            if (auto *inst = resolve_output(data))
            {
                inst->close();
                return wf::ipc::json_ok();
            }
            return wf::ipc::json_error("no active output");
        });

        ipc_repo->register_method("mg-overview/status", [this] (const wf::json_t& data) {
            wf::json_t resp = wf::ipc::json_ok();
            if (auto *inst = resolve_output(data))
            {
                resp["active"] = (inst->state != overview_output_t::state_t::INACTIVE);
                resp["workspace"] = inst->viewed_ws_x;
            }
            else
            {
                resp["active"] = false;
            }
            return resp;
        });
    }

    void fini() override
    {
        ipc_repo->unregister_method("mg-overview/toggle");
        ipc_repo->unregister_method("mg-overview/open");
        ipc_repo->unregister_method("mg-overview/close");
        ipc_repo->unregister_method("mg-overview/status");
        wf::per_output_plugin_t<overview_output_t>::fini();
    }
};

} // namespace mg_overview

extern "C"
{
    __attribute__((visibility("default"))) wf::plugin_interface_t *newInstance()
    {
        return new mg_overview::material_glass_overview_plugin;
    }
    __attribute__((visibility("default"))) uint32_t getWayfireVersion()
    {
        return WAYFIRE_API_ABI_VERSION;
    }
}
