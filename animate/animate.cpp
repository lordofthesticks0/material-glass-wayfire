#include "spring.hpp"

#include <algorithm>
#include <chrono>
#include <cmath>
#include <cstdint>
#include <linux/input-event-codes.h>
#include <map>
#include <memory>
#include <optional>
#include <string>
#include <utility>
#include <vector>

#include <wayfire/bindings-repository.hpp>
#include <wayfire/bindings.hpp>
#include <wayfire/config/option.hpp>
#include <wayfire/config/types.hpp>
#include <wayfire/core.hpp>
#include <wayfire/geometry.hpp>
#include <wayfire/nonstd/json.hpp>
#include <wayfire/option-wrapper.hpp>
#include <wayfire/output-layout.hpp>
#include <wayfire/output.hpp>
#include <wayfire/per-output-plugin.hpp>
#include <wayfire/plugin.hpp>
#include <wayfire/plugins/animate/animate.hpp>
#include <wayfire/plugins/common/shared-core-data.hpp>
#include <wayfire/plugins/common/util.hpp>
#include <wayfire/plugins/ipc/ipc-helpers.hpp>
#include <wayfire/plugins/ipc/ipc-method-repository.hpp>
#include <wayfire/render-manager.hpp>
#include <wayfire/render.hpp>
#include <wayfire/scene-operations.hpp>
#include <wayfire/scene-render.hpp>
#include <wayfire/scene.hpp>
#include <wayfire/seat.hpp>
#include <wayfire/signal-definitions.hpp>
#include <wayfire/toplevel-view.hpp>
#include <wayfire/toplevel.hpp>
#include <wayfire/txn/transaction-manager.hpp>
#include <wayfire/util/duration.hpp>
#include <wayfire/view-helpers.hpp>
#include <wayfire/view-transform.hpp>
#include <wayfire/view.hpp>
#include <wayfire/window-manager.hpp>
#include <wayfire/workarea.hpp>
#include <wayfire/workspace-set.hpp>

namespace mg_animate
{

using clock_type = std::chrono::steady_clock;

static constexpr const char *OPEN_TRANSFORMER_NAME = "mg-animate-open";
static constexpr const char *MIN_TRANSFORMER_NAME  = "mg-animate-minimize";
static constexpr const char *MORPH_TRANSFORMER_NAME = "mg-animate-morph";

static double duration_to_speed_scale(const wf::animation_description_t& desc)
{
    double ms = std::clamp(static_cast<double>(desc.length_ms), 90.0, 600.0);
    return 260.0 / ms;
}

// =============================================================================
// Per-view metadata tags used to coordinate Show Desktop (Super+D) stagger
// and rapid mid-flight toggle reversal.
// =============================================================================
struct showdesktop_tag_t : public wf::custom_data_t
{
    int index = 0;
    int total = 1;
    bool restoring = false;
    clock_type::time_point created_at = clock_type::now();
};

struct minimize_active_state_t : public wf::custom_data_t
{
    bool hiding = true;
    bool is_showdesktop = false;
};

// Lightweight batch detector fallback: if 2+ minimize requests hit within 25ms
// (e.g. external IPC or wm-actions showdesktop), treat them as a coordinated sweep.
struct batch_tracker_t
{
    clock_type::time_point last_time{};
    bool last_hiding = true;
    int count = 0;

    int record(bool hiding)
    {
        auto now = clock_type::now();
        double dt = std::chrono::duration<double>(now - last_time).count();
        if (dt <= 0.025 && hiding == last_hiding)
        {
            ++count;
        }
        else
        {
            count = 1;
            last_hiding = hiding;
        }
        last_time = now;
        return count;
    }
};

static batch_tracker_t g_minimize_batch;

// =============================================================================
// 1. Open & Close Window Animation (`mg_open` / `mg_close`)
//    - Open:  scale 0.88 -> 1.0 (damped spring), lift +22px -> 0px, fast fade-in
//    - Close: decisive non-bouncy exit (scale 1.0 -> 0.90, drop +14px, fade-out)
// =============================================================================
class mg_open_close_animation_t : public wf::animate::animation_base_t
{
    std::weak_ptr<wf::view_interface_t> view_weak;
    std::shared_ptr<wf::scene::view_2d_transformer_t> tr;

    bool hiding = false;
    double speed_scale = 1.0;
    double elapsed = 0.0;
    clock_type::time_point last_tick;

    spring_t scale_s{1.0};
    spring_t lift_s{0.0};
    double alpha_val = 1.0;

    static constexpr double OPEN_START_SCALE = 0.88;
    static constexpr double OPEN_START_LIFT  = 22.0;
    static constexpr double OPEN_FADE_SEC    = 0.13;

    static constexpr double CLOSE_END_SCALE  = 0.90;
    static constexpr double CLOSE_END_DROP   = 14.0;
    static constexpr double CLOSE_DUR_SEC    = 0.165;

    void apply_transform()
    {
        auto view = view_weak.lock();
        if (!view || !tr)
        {
            return;
        }

        auto tnode = view->get_transformed_node();
        if (!tnode)
        {
            return;
        }

        tnode->begin_transform_update();
        float sc = static_cast<float>(std::clamp(scale_s.value, 0.05, 1.35));
        tr->scale_x       = sc;
        tr->scale_y       = sc;
        tr->translation_x = 0.0f;
        tr->translation_y = static_cast<float>(lift_s.value);
        tr->alpha         = static_cast<float>(std::clamp(alpha_val, 0.0, 1.0));
        tnode->end_transform_update();
    }

  public:
    void init(wayfire_view view, wf::animation_description_t duration,
        wf::animate::animation_type type) override
    {
        if (!view)
        {
            return;
        }

        view_weak   = view->weak_from_this();
        hiding      = (type & WF_ANIMATE_HIDING_ANIMATION) != 0;
        speed_scale = duration_to_speed_scale(duration);
        elapsed     = 0.0;
        last_tick   = clock_type::now();

        auto tnode = view->get_transformed_node();
        tr = tnode->get_transformer<wf::scene::view_2d_transformer_t>(OPEN_TRANSFORMER_NAME);
        if (!tr)
        {
            tr = std::make_shared<wf::scene::view_2d_transformer_t>(view);
            tnode->add_transformer(tr, wf::TRANSFORMER_2D, OPEN_TRANSFORMER_NAME);
        }

        if (hiding)
        {
            scale_s.snap(1.0);
            lift_s.snap(0.0);
            alpha_val = 1.0;
        }
        else
        {
            scale_s.snap(OPEN_START_SCALE);
            scale_s.set_target(1.0);
            lift_s.snap(OPEN_START_LIFT);
            lift_s.set_target(0.0);
            alpha_val = 0.0;
        }

        apply_transform();
    }

    bool step() override
    {
        auto view = view_weak.lock();
        if (!view || !tr)
        {
            return false;
        }

        auto now = clock_type::now();
        double dt = std::chrono::duration<double>(now - last_tick).count();
        last_tick = now;
        dt = std::clamp(dt, 0.001, 0.045);
        elapsed += dt;

        if (hiding)
        {
            double dur = std::max(0.07, CLOSE_DUR_SEC / speed_scale);
            double raw = std::clamp(elapsed / dur, 0.0, 1.0);
            double e   = ease_out_quart(raw);

            scale_s.value = 1.0 + (CLOSE_END_SCALE - 1.0) * e;
            lift_s.value  = CLOSE_END_DROP * e;
            alpha_val     = 1.0 - ease_out_cubic(raw);

            apply_transform();
            return raw < 1.0;
        }
        else
        {
            bool moving = false;
            moving |= scale_s.step(dt, springs::open_scale, speed_scale, 5e-4);
            moving |= lift_s.step(dt, springs::open_lift, speed_scale, 5e-4);

            double fade_dur = std::max(0.05, OPEN_FADE_SEC / speed_scale);
            alpha_val = ease_out_cubic(elapsed / fade_dur);

            apply_transform();

            if ((!moving && alpha_val >= 0.999) || elapsed > 0.70)
            {
                scale_s.snap(1.0);
                lift_s.snap(0.0);
                alpha_val = 1.0;
                apply_transform();
                return false;
            }
            return true;
        }
    }

    void reverse() override
    {
        hiding = !hiding;
        elapsed = 0.0;
        if (!hiding)
        {
            scale_s.set_target(1.0);
            lift_s.set_target(0.0);
        }
    }

    ~mg_open_close_animation_t() override
    {
        if (auto view = view_weak.lock())
        {
            if (auto tnode = view->get_transformed_node())
            {
                tnode->rem_transformer(OPEN_TRANSFORMER_NAME);
            }
        }
    }
};

// =============================================================================
// 2. Minimize / Restore & Show Desktop Animation (`mg_minimize`)
//    - Single window: smooth glide down into bottom-center Dock (or minimize_hint)
//      with subtle horizontal funneling, soft alpha fade tail, and spring rise on restore.
//    - Show Desktop (Super+D): coordinated downward + subtle outward parting sweep
//      with crisp z-order stagger, revealing centered desktop widgets cleanly,
//      and damped spring rise in reverse stagger on restore!
// =============================================================================
class mg_minimize_animation_t : public wf::animate::animation_base_t
{
    std::weak_ptr<wf::view_interface_t> view_weak;
    std::shared_ptr<wf::scene::view_2d_transformer_t> tr;

    bool hiding = true;
    bool is_showdesktop = false;
    double speed_scale = 1.0;
    double stagger_delay = 0.0;
    double elapsed = 0.0;
    double active_elapsed = 0.0;
    clock_type::time_point last_tick;

    // Endpoints in "minimized" state (restored state is always tx=0, ty=0, sx=1, sy=1, a=1)
    double hidden_tx = 0.0;
    double hidden_ty = 260.0;
    double hidden_sx = 0.24;
    double hidden_sy = 0.18;

    spring_t tx_s{0.0};
    spring_t ty_s{0.0};
    spring_t sx_s{1.0};
    spring_t sy_s{1.0};
    double alpha_val = 1.0;

    void compute_endpoints(wayfire_view view)
    {
        auto output = view->get_output();
        wf::geometry_t og = output ? output->get_relative_geometry() : wf::geometry_t{0, 0, 1920, 1080};
        wf::geometry_t vb = view->get_bounding_box();
        if (auto tl = wf::toplevel_cast(view))
        {
            auto g = tl->get_geometry();
            if (g.width > 0 && g.height > 0)
            {
                vb = g;
            }
        }

        double vcx = vb.x + vb.width * 0.5;
        double vcy = vb.y + vb.height * 0.5;
        double ocx = og.x + og.width * 0.5;

        if (is_showdesktop)
        {
            // Coordinated downward + subtle outward parting sweep away from screen center
            double nx = std::clamp((vcx - ocx) / std::max(1.0, og.width * 0.5), -1.0, 1.0);
            hidden_tx = nx * 125.0;
            // Always sweeps smoothly DOWNWARD toward bottom edge (never upward!)
            double dist_to_bottom = std::max(0.0, (og.y + og.height) - vcy);
            hidden_ty = std::clamp(dist_to_bottom * 0.48 + 90.0, 180.0, 340.0);
            hidden_sx = 0.78;
            hidden_sy = 0.78;
            return;
        }

        // Single-window minimize: aim for foreign-toplevel minimize_hint if provided,
        // otherwise aim cleanly for our bottom-center floating Liquid Glass Dock.
        wlr_box hint{0, 0, 0, 0};
        if (auto tl = wf::toplevel_cast(view))
        {
            hint = tl->get_minimize_hint();
        }

        double target_x = ocx;
        double target_y = og.y + og.height - 26.0;
        if (hint.width > 0 || hint.height > 0)
        {
            target_x = hint.x + hint.width * 0.5;
            target_y = hint.y + hint.height * 0.5;
        }
        else
        {
            // Gentle diagonal arc into dock center (68% dock center, 32% window X)
            target_x = ocx * 0.68 + vcx * 0.32;
        }

        hidden_tx = target_x - vcx;
        hidden_ty = target_y - vcy;
        hidden_sx = 0.24;
        hidden_sy = 0.18;
    }

    void set_targets_for_direction()
    {
        if (hiding)
        {
            tx_s.set_target(hidden_tx);
            ty_s.set_target(hidden_ty);
            sx_s.set_target(hidden_sx);
            sy_s.set_target(hidden_sy);
        }
        else
        {
            tx_s.set_target(0.0);
            ty_s.set_target(0.0);
            sx_s.set_target(1.0);
            sy_s.set_target(1.0);
        }
    }

    void update_active_state_tag()
    {
        if (auto view = view_weak.lock())
        {
            auto st = view->get_data_safe<minimize_active_state_t>();
            st->hiding = hiding;
            st->is_showdesktop = is_showdesktop;
        }
    }

    void apply_transform()
    {
        auto view = view_weak.lock();
        if (!view || !tr)
        {
            return;
        }

        auto tnode = view->get_transformed_node();
        if (!tnode)
        {
            return;
        }

        tnode->begin_transform_update();
        tr->scale_x       = static_cast<float>(std::clamp(sx_s.value, 0.04, 1.30));
        tr->scale_y       = static_cast<float>(std::clamp(sy_s.value, 0.04, 1.30));
        tr->translation_x = static_cast<float>(tx_s.value);
        tr->translation_y = static_cast<float>(ty_s.value);
        tr->alpha         = static_cast<float>(std::clamp(alpha_val, 0.0, 1.0));
        tnode->end_transform_update();
    }

  public:
    void init(wayfire_view view, wf::animation_description_t duration,
        wf::animate::animation_type type) override
    {
        if (!view)
        {
            return;
        }

        view_weak      = view->weak_from_this();
        hiding         = (type & WF_ANIMATE_HIDING_ANIMATION) != 0;
        speed_scale    = duration_to_speed_scale(duration);
        elapsed        = 0.0;
        active_elapsed = 0.0;
        last_tick      = clock_type::now();

        // Check for explicit Show Desktop (Super+D) tag first
        stagger_delay  = 0.0;
        is_showdesktop = false;
        if (auto tag = view->get_data<showdesktop_tag_t>())
        {
            double age = std::chrono::duration<double>(clock_type::now() - tag->created_at).count();
            if (age < 0.25)
            {
                is_showdesktop = true;
                int clamped_idx = std::min(tag->index, 5);
                stagger_delay = clamped_idx * (hiding ? 0.018 : 0.015);
            }
            view->erase_data<showdesktop_tag_t>();
        }
        else
        {
            int batch_n = g_minimize_batch.record(hiding);
            if (batch_n >= 2)
            {
                is_showdesktop = true;
                stagger_delay = std::min(batch_n - 1, 5) * 0.016;
            }
        }

        compute_endpoints(view);
        update_active_state_tag();

        auto tnode = view->get_transformed_node();
        tr = tnode->get_transformer<wf::scene::view_2d_transformer_t>(MIN_TRANSFORMER_NAME);
        if (!tr)
        {
            tr = std::make_shared<wf::scene::view_2d_transformer_t>(view);
            tnode->add_transformer(tr, wf::TRANSFORMER_2D, MIN_TRANSFORMER_NAME);
        }

        if (hiding)
        {
            tx_s.snap(0.0);
            ty_s.snap(0.0);
            sx_s.snap(1.0);
            sy_s.snap(1.0);
            alpha_val = 1.0;
        }
        else
        {
            tx_s.snap(hidden_tx);
            ty_s.snap(hidden_ty);
            sx_s.snap(hidden_sx);
            sy_s.snap(hidden_sy);
            alpha_val = 0.0;
        }

        set_targets_for_direction();
        apply_transform();
    }

    bool step() override
    {
        auto view = view_weak.lock();
        if (!view || !tr)
        {
            return false;
        }

        auto now = clock_type::now();
        double dt = std::chrono::duration<double>(now - last_tick).count();
        last_tick = now;
        dt = std::clamp(dt, 0.001, 0.045);
        elapsed += dt;

        if (elapsed < stagger_delay)
        {
            apply_transform();
            return true;
        }

        active_elapsed += dt;

        const spring_params_t& pos_p = hiding
            ? (is_showdesktop ? springs::desktop_hide_pos   : springs::min_glide_pos)
            : (is_showdesktop ? springs::desktop_show_pos   : springs::restore_pos);
        const spring_params_t& sc_p  = hiding
            ? (is_showdesktop ? springs::desktop_hide_scale : springs::min_glide_scale)
            : (is_showdesktop ? springs::desktop_show_scale : springs::restore_scale);

        bool moving = false;
        moving |= tx_s.step(dt, pos_p, speed_scale, 8e-4);
        moving |= ty_s.step(dt, pos_p, speed_scale, 8e-4);
        moving |= sx_s.step(dt, sc_p, speed_scale, 8e-4);
        moving |= sy_s.step(dt, sc_p, speed_scale, 8e-4);

        // Compute normalized progress along the dominant travel axis for crisp opacity curve
        double travel_progress = 1.0;
        if (std::abs(hidden_ty) > 10.0)
        {
            travel_progress = std::clamp(ty_s.value / hidden_ty, 0.0, 1.0);
        }
        else
        {
            double denom = std::max(0.05, 1.0 - hidden_sy);
            travel_progress = std::clamp((1.0 - sy_s.value) / denom, 0.0, 1.0);
        }

        if (hiding)
        {
            if (is_showdesktop)
            {
                // Show desktop: smooth opacity fade across travel so desktop widgets emerge quickly
                alpha_val = 1.0 - smoothstep(0.08, 0.92, travel_progress);
            }
            else
            {
                // Single minimize: stay clearly visible while gliding down, fade cleanly into dock
                alpha_val = 1.0 - smoothstep(0.40, 0.96, travel_progress);
            }
        }
        else
        {
            // Restore: become solid quickly so window feels alive as it rises
            double fade_in_dur = (is_showdesktop ? 0.13 : 0.11) / speed_scale;
            double time_alpha  = ease_out_cubic(active_elapsed / std::max(0.04, fade_in_dur));
            double pos_alpha   = smoothstep(0.95, 0.30, travel_progress);
            alpha_val = std::max(time_alpha, pos_alpha);
        }

        apply_transform();

        // Finish promptly once visually settled (or once fully faded out when hiding)
        if (hiding)
        {
            bool done = (!moving) || (alpha_val <= 0.01 && travel_progress >= 0.94) || (active_elapsed > 0.42 / speed_scale);
            if (done)
            {
                alpha_val = 0.0;
                apply_transform();
                return false;
            }
            return true;
        }
        else
        {
            bool done = (!moving && alpha_val >= 0.999) || (active_elapsed > 0.72 / speed_scale);
            if (done)
            {
                tx_s.snap(0.0);
                ty_s.snap(0.0);
                sx_s.snap(1.0);
                sy_s.snap(1.0);
                alpha_val = 1.0;
                apply_transform();
                return false;
            }
            return true;
        }
    }

    void reverse() override
    {
        hiding = !hiding;
        stagger_delay = 0.0;
        active_elapsed = 0.0;
        set_targets_for_direction();
        update_active_state_tag();
    }

    ~mg_minimize_animation_t() override
    {
        if (auto view = view_weak.lock())
        {
            view->erase_data<minimize_active_state_t>();
            if (auto tnode = view->get_transformed_node())
            {
                tnode->rem_transformer(MIN_TRANSFORMER_NAME);
            }
        }
    }
};

// =============================================================================
// 3. Spring Geometry Morph for Maximize / Unmaximize / Snap Left & Right / Fullscreen
//    - Subpixel-smooth `wlr_fbox` snapshot rendering
//    - Asymmetric CSD shadow offset compensation (zero GTK4 vertical pop!)
//    - Post-commit smart crossfade (zero premature flash or double-opacity on kitty!)
//    - Momentum-preserving mid-flight retargeting (Super+Left -> Super+Right -> Super+Up)
// =============================================================================
class spring_morph_node_t : public wf::scene::view_2d_transformer_t
{
  public:
    wayfire_toplevel_view view;
    wf::auxilliary_buffer_t old_buffer;
    bool has_old_buffer = false;

    frect_t displayed{0, 0, 100, 100};
    double live_alpha = 0.0;
    double old_alpha  = 1.0;

    explicit spring_morph_node_t(wayfire_toplevel_view v)
        : view_2d_transformer_t(v), view(v)
    {
        auto g = v->get_geometry();
        displayed = {
            static_cast<double>(g.x),
            static_cast<double>(g.y),
            static_cast<double>(std::max(1, g.width)),
            static_cast<double>(std::max(1, g.height)),
        };
        capture_snapshot();
    }

    void capture_snapshot()
    {
        has_old_buffer = false;
        if (!view || !view->get_output())
        {
            return;
        }

        auto root_node = view->get_surface_root_node();
        const wf::geometry_t g = view->get_geometry();
        if (!root_node || g.width <= 0 || g.height <= 0)
        {
            return;
        }

        const float scale = view->get_output()->handle->scale;
        if (old_buffer.allocate(wf::dimensions(g), scale) == wf::buffer_reallocation_result_t::FAILED)
        {
            return;
        }

        wf::render_target_t target{old_buffer};
        target.geometry = g;
        target.scale    = scale;

        std::vector<wf::scene::render_instance_uptr> instances;
        root_node->gen_render_instances(instances, [] (auto) {}, view->get_output());

        wf::render_pass_params_t params;
        params.background_color = {0, 0, 0, 0};
        params.damage    = root_node->get_bounding_box();
        params.target    = target;
        params.instances = &instances;
        params.flags     = wf::RPASS_CLEAR_BACKGROUND;
        wf::render_pass_t::run(params);
        has_old_buffer = (old_buffer.get_texture() != nullptr);
    }

    std::string stringify() const override
    {
        return "mg-spring-morph";
    }

    float get_scale_x() const override
    {
        auto g = view->get_geometry();
        return static_cast<float>(displayed.w / std::max(1, g.width));
    }

    float get_scale_y() const override
    {
        auto g = view->get_geometry();
        return static_cast<float>(displayed.h / std::max(1, g.height));
    }

    // Compensate for asymmetric CSD drop shadows (bbox center != WM geometry center)
    // so window borders align pixel-perfectly when shadows vanish on maximize/snap.
    float get_translation_x() const override
    {
        auto g    = view->get_geometry();
        auto bbox = const_cast<spring_morph_node_t*>(this)->get_children_bounding_box();
        double sx = displayed.w / std::max(1, g.width);

        double bcx = (bbox.width > 0) ? (bbox.x + bbox.width * 0.5) : (g.x + g.width * 0.5);
        double gcx = g.x + g.width * 0.5;
        double ox  = gcx - bcx;
        double dcx = displayed.x + displayed.w * 0.5;
        return static_cast<float>(dcx - (bcx + ox * sx));
    }

    float get_translation_y() const override
    {
        auto g    = view->get_geometry();
        auto bbox = const_cast<spring_morph_node_t*>(this)->get_children_bounding_box();
        double sy = displayed.h / std::max(1, g.height);

        double bcy = (bbox.height > 0) ? (bbox.y + bbox.height * 0.5) : (g.y + g.height * 0.5);
        double gcy = g.y + g.height * 0.5;
        double oy  = gcy - bcy;
        double dcy = displayed.y + displayed.h * 0.5;
        return static_cast<float>(dcy - (bcy + oy * sy));
    }

    float get_alpha() const override
    {
        return static_cast<float>(std::clamp(live_alpha, 0.0, 1.0));
    }

    wf::geometry_t get_displayed_bbox() const
    {
        int x0 = static_cast<int>(std::floor(displayed.x)) - 2;
        int y0 = static_cast<int>(std::floor(displayed.y)) - 2;
        int x1 = static_cast<int>(std::ceil(displayed.x + displayed.w)) + 2;
        int y1 = static_cast<int>(std::ceil(displayed.y + displayed.h)) + 2;
        return {x0, y0, std::max(1, x1 - x0), std::max(1, y1 - y0)};
    }

    wf::geometry_t get_bounding_box() override
    {
        wf::geometry_t base = view_2d_transformer_t::get_bounding_box();
        wf::geometry_t disp = get_displayed_bbox();
        if (base.width <= 0 || base.height <= 0)
        {
            return disp;
        }
        int x0 = std::min(base.x, disp.x);
        int y0 = std::min(base.y, disp.y);
        int x1 = std::max(base.x + base.width, disp.x + disp.width);
        int y1 = std::max(base.y + base.height, disp.y + disp.height);
        return {x0, y0, x1 - x0, y1 - y0};
    }

    void gen_render_instances(std::vector<wf::scene::render_instance_uptr>& instances,
        wf::scene::damage_callback push_damage, wf::output_t *shown_on) override;
};

class spring_morph_overlay_instance_t : public wf::scene::render_instance_t
{
    std::shared_ptr<spring_morph_node_t> self;
    wf::signal::connection_t<wf::scene::node_damage_signal> on_damage;

  public:
    spring_morph_overlay_instance_t(spring_morph_node_t *node, wf::scene::damage_callback push_damage)
    {
        self = std::dynamic_pointer_cast<spring_morph_node_t>(node->shared_from_this());
        on_damage = [this, push_damage] (auto)
        {
            push_damage(self->get_bounding_box());
        };
        self->connect(&on_damage);
    }

    void schedule_instructions(
        std::vector<wf::scene::render_instruction_t>& instructions,
        const wf::render_target_t& target, wf::region_t& damage) override
    {
        if (!self->has_old_buffer || self->old_alpha <= 0.002)
        {
            return;
        }

        auto our_damage = damage & self->get_displayed_bbox();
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
        if (!self->has_old_buffer || self->old_alpha <= 0.002)
        {
            return;
        }

        wlr_texture *wtex = self->old_buffer.get_texture();
        if (!wtex)
        {
            return;
        }

        wf::texture_t tex{wtex};
        wlr_fbox fbox{
            self->displayed.x,
            self->displayed.y,
            self->displayed.w,
            self->displayed.h,
        };
        data.pass->add_texture(tex, data.target, fbox, data.damage,
            static_cast<float>(std::clamp(self->old_alpha, 0.0, 1.0)));
    }
};

inline void spring_morph_node_t::gen_render_instances(
    std::vector<wf::scene::render_instance_uptr>& instances,
    wf::scene::damage_callback push_damage, wf::output_t *shown_on)
{
    // Instances are front-to-back: always register both so live_alpha / old_alpha
    // can transition dynamically across frames without needing scenegraph regen.
    instances.push_back(std::make_unique<spring_morph_overlay_instance_t>(this, push_damage));
    wf::scene::view_2d_transformer_t::gen_render_instances(instances, push_damage, shown_on);
}

class spring_morph_controller_t : public wf::custom_data_t
{
    wayfire_toplevel_view view;
    wf::output_t *output = nullptr;
    std::shared_ptr<spring_morph_node_t> node;

    spring_rect_t rect_spring;
    spring_params_t pos_params  = springs::morph_max_pos;
    spring_params_t size_params = springs::morph_max_size;
    double speed_scale = 1.0;

    wf::geometry_t initial_view_geom{0, 0, 0, 0};
    wf::geometry_t last_seen_geom{0, 0, 0, 0};
    bool client_committed = false;

    double total_elapsed     = 0.0;
    double crossfade_elapsed = 0.0;
    clock_type::time_point last_tick;

    static constexpr double CROSSFADE_DUR_SEC = 0.11;

    wf::effect_hook_t pre_hook = [this] ()
    {
        if (!view || !output || !node)
        {
            destroy();
            return;
        }

        auto now = clock_type::now();
        double dt = std::chrono::duration<double>(now - last_tick).count();
        last_tick = now;
        dt = std::clamp(dt, 0.001, 0.045);
        total_elapsed += dt;

        // Detect when the client actually commits its resized buffer
        wf::geometry_t cur_g = view->get_geometry();
        if (!client_committed)
        {
            if (cur_g != initial_view_geom)
            {
                client_committed  = true;
                crossfade_elapsed = 0.0;
                last_seen_geom    = cur_g;
                if (cur_g.width > 0 && cur_g.height > 0)
                {
                    rect_spring.set_target({
                        static_cast<double>(cur_g.x),
                        static_cast<double>(cur_g.y),
                        static_cast<double>(cur_g.width),
                        static_cast<double>(cur_g.height),
                    });
                }
            }
            else if (total_elapsed > 0.12)
            {
                // Safety fallback (e.g. client refused resize or already at target size)
                client_committed  = true;
                crossfade_elapsed = 0.0;
                last_seen_geom    = cur_g;
                if (cur_g.width > 0 && cur_g.height > 0)
                {
                    rect_spring.set_target({
                        static_cast<double>(cur_g.x),
                        static_cast<double>(cur_g.y),
                        static_cast<double>(cur_g.width),
                        static_cast<double>(cur_g.height),
                    });
                }
            }
        }
        else if (cur_g != last_seen_geom && cur_g.width > 0 && cur_g.height > 0)
        {
            // E.g. terminal (kitty) adjusts geometry to exact character grid after commit
            last_seen_geom = cur_g;
            rect_spring.set_target({
                static_cast<double>(cur_g.x),
                static_cast<double>(cur_g.y),
                static_cast<double>(cur_g.width),
                static_cast<double>(cur_g.height),
            });
        }

        bool moving = rect_spring.step(dt, pos_params, size_params, speed_scale);

        double live_a = 0.0;
        double old_a  = 1.0;
        if (!node->has_old_buffer)
        {
            live_a = 1.0;
            old_a  = 0.0;
        }
        else if (client_committed)
        {
            crossfade_elapsed += dt;
            double cf_dur = std::max(0.05, CROSSFADE_DUR_SEC / speed_scale);
            double t = std::clamp(crossfade_elapsed / cf_dur, 0.0, 1.0);
            // Smooth luminous dissolve: live surface comes in slightly ahead of snapshot fade-out
            // so opaque windows never dip in opacity while translucent terminals stay clean.
            live_a = smoothstep(0.0, 0.72, t);
            old_a  = 1.0 - smoothstep(0.18, 1.0, t);
        }

        auto tnode = view->get_transformed_node();
        tnode->begin_transform_update();
        node->displayed  = rect_spring.current();
        node->live_alpha = live_a;
        node->old_alpha  = old_a;
        tnode->end_transform_update();

        bool cf_done = (!node->has_old_buffer) || (client_committed && old_a <= 0.002 && live_a >= 0.998);
        if ((!moving && cf_done) || total_elapsed > 0.78)
        {
            destroy();
        }
    };

    wf::signal::connection_t<wf::view_disappeared_signal> on_disappear =
        [this] (wf::view_disappeared_signal *ev)
    {
        if (ev->view == view)
        {
            destroy();
        }
    };

    void destroy()
    {
        if (view)
        {
            view->erase_data<spring_morph_controller_t>();
        }
    }

  public:
    spring_morph_controller_t(wayfire_toplevel_view v, wf::geometry_t target_geom,
        bool is_snap, double spd)
        : view(v), output(v->get_output()), speed_scale(spd)
    {
        pos_params  = is_snap ? springs::morph_snap_pos  : springs::morph_max_pos;
        size_params = is_snap ? springs::morph_snap_size : springs::morph_max_size;

        wf::geometry_t cur = view->get_geometry();
        initial_view_geom  = cur;
        last_seen_geom     = cur;
        last_tick          = clock_type::now();

        rect_spring.snap({
            static_cast<double>(cur.x),
            static_cast<double>(cur.y),
            static_cast<double>(std::max(1, cur.width)),
            static_cast<double>(std::max(1, cur.height)),
        });
        rect_spring.set_target({
            static_cast<double>(target_geom.x),
            static_cast<double>(target_geom.y),
            static_cast<double>(std::max(1, target_geom.width)),
            static_cast<double>(std::max(1, target_geom.height)),
        });

        node = std::make_shared<spring_morph_node_t>(view);
        node->displayed  = rect_spring.current();
        node->live_alpha = node->has_old_buffer ? 0.0 : 1.0;
        node->old_alpha  = node->has_old_buffer ? 1.0 : 0.0;

        auto tnode = view->get_transformed_node();
        tnode->rem_transformer(MORPH_TRANSFORMER_NAME);
        tnode->add_transformer(node, wf::TRANSFORMER_2D, MORPH_TRANSFORMER_NAME);

        output->render->add_effect(&pre_hook, wf::OUTPUT_EFFECT_PRE);
        output->connect(&on_disappear);
    }

    // Momentum-preserving mid-flight retarget (e.g. rapid Super+Left -> Super+Right -> Super+Up)
    void retarget(wf::geometry_t target_geom, bool is_snap, double spd)
    {
        pos_params  = is_snap ? springs::morph_snap_pos  : springs::morph_max_pos;
        size_params = is_snap ? springs::morph_snap_size : springs::morph_max_size;
        speed_scale = spd;

        // If client already committed previous frame, capture fresh snapshot for the new leg
        if (client_committed && node)
        {
            node->capture_snapshot();
            node->live_alpha = node->has_old_buffer ? 0.0 : 1.0;
            node->old_alpha  = node->has_old_buffer ? 1.0 : 0.0;
        }

        initial_view_geom = view->get_geometry();
        last_seen_geom    = initial_view_geom;
        client_committed  = false;
        total_elapsed     = 0.0;
        crossfade_elapsed = 0.0;
        last_tick         = clock_type::now();

        rect_spring.set_target({
            static_cast<double>(target_geom.x),
            static_cast<double>(target_geom.y),
            static_cast<double>(std::max(1, target_geom.width)),
            static_cast<double>(std::max(1, target_geom.height)),
        });
    }

    ~spring_morph_controller_t() override
    {
        if (output)
        {
            output->render->rem_effect(&pre_hook);
        }
        on_disappear.disconnect();
        if (view)
        {
            if (auto tnode = view->get_transformed_node())
            {
                tnode->rem_transformer(MORPH_TRANSFORMER_NAME);
            }
        }
    }
};

// =============================================================================
// 4. Main Plugin: registers animate effects, handles Super+D Show Desktop,
//    and drives Spring Morph on Maximize / Unmaximize / Snap / Fullscreen.
// =============================================================================
class mg_animate_plugin_t : public wf::plugin_interface_t
{
    wf::shared_data::ref_ptr_t<wf::animate::animate_effects_registry_t> effects_registry;
    wf::shared_data::ref_ptr_t<wf::ipc::method_repository_t> ipc_repo;

    wf::option_wrapper_t<wf::animation_description_t> animate_duration{"animate/duration"};

    // Native Super+D binding (zero subprocess latency, no XML file needed)
    std::shared_ptr<wf::config::option_t<wf::keybinding_t>> show_desktop_opt;
    wf::key_callback on_show_desktop_key;

    // Saved show-desktop windows per (output, workspace_x, workspace_y)
    struct ws_key_t
    {
        wf::output_t *output = nullptr;
        int ws_x = 0;
        int ws_y = 0;

        bool operator <(const ws_key_t& o) const
        {
            if (output != o.output) return output < o.output;
            if (ws_x != o.ws_x) return ws_x < o.ws_x;
            return ws_y < o.ws_y;
        }
    };

    std::map<ws_key_t, std::vector<std::weak_ptr<wf::toplevel_view_interface_t>>> saved_desktop_views;

    wf::signal::connection_t<wf::output_pre_remove_signal> on_output_removed =
        [this] (wf::output_pre_remove_signal *ev)
    {
        for (auto it = saved_desktop_views.begin(); it != saved_desktop_views.end(); )
        {
            if (it->first.output == ev->output)
            {
                it = saved_desktop_views.erase(it);
            }
            else
            {
                ++it;
            }
        }
    };

    // Intercept toplevel maximize / unmaximize / snap / fullscreen transactions BEFORE client resize
    wf::signal::connection_t<wf::txn::new_transaction_signal> on_new_tx =
        [this] (wf::txn::new_transaction_signal *ev)
    {
        if (!ev || !ev->tx)
        {
            return;
        }

        double speed = duration_to_speed_scale(animate_duration);

        for (const auto& obj : ev->tx->get_objects())
        {
            auto toplevel = std::dynamic_pointer_cast<wf::toplevel_t>(obj);
            if (!toplevel)
            {
                continue;
            }

            const auto& cur  = toplevel->current();
            const auto& pend = toplevel->pending();

            // Only animate already-mapped windows transitioning in tiled/maximized/fullscreen state
            if (!cur.mapped || !pend.mapped)
            {
                continue;
            }

            bool state_changed = (cur.tiled_edges != pend.tiled_edges) ||
                                 (cur.fullscreen != pend.fullscreen);
            if (!state_changed)
            {
                continue;
            }

            if (cur.geometry == pend.geometry ||
                cur.geometry.width <= 0 || cur.geometry.height <= 0 ||
                pend.geometry.width <= 0 || pend.geometry.height <= 0)
            {
                continue;
            }

            auto view = wf::find_view_for_toplevel(toplevel);
            if (!view || !view->get_output() || view->minimized)
            {
                continue;
            }

            auto output = view->get_output();

            // Skip drag-snap-off while interactively dragging a window with the mouse
            if (pend.tiled_edges == 0 && !pend.fullscreen && output->is_plugin_active("move"))
            {
                continue;
            }

            // Skip if overview or scale/expo is driving the view
            if (output->is_plugin_active("mg-overview") ||
                output->is_plugin_active("expo") ||
                output->is_plugin_active("scale"))
            {
                continue;
            }

            // Partial tile (left/right/quarters) uses slightly snappier directional spring
            bool is_snap = (pend.tiled_edges != 0 && pend.tiled_edges != wf::TILED_EDGES_ALL) ||
                           (cur.tiled_edges != 0 && cur.tiled_edges != wf::TILED_EDGES_ALL && pend.tiled_edges == 0);

            if (auto existing = view->get_data<spring_morph_controller_t>())
            {
                existing->retarget(pend.geometry, is_snap, speed);
            }
            else
            {
                view->store_data(std::make_unique<spring_morph_controller_t>(
                    view, pend.geometry, is_snap, speed));
            }
        }
    };

    void toggle_show_desktop(wf::output_t *output)
    {
        if (!output || !output->wset())
        {
            return;
        }

        // Don't hijack Super+D if overview/expo/scale/lockscreen is active
        if (output->is_plugin_active("mg-overview") ||
            output->is_plugin_active("expo") ||
            output->is_plugin_active("scale") ||
            output->is_plugin_active("session-lock"))
        {
            return;
        }

        auto ws = output->wset()->get_current_workspace();
        ws_key_t key{output, ws.x, ws.y};

        // Check if we already have saved views that are STILL mid-minimize animation (rapid double-tap!)
        auto& saved = saved_desktop_views[key];
        std::vector<wayfire_toplevel_view> mid_hiding;
        std::vector<wayfire_toplevel_view> minimized_saved;
        for (const auto& wp : saved)
        {
            if (auto sp = wp.lock())
            {
                wayfire_toplevel_view v{sp.get()};
                if (!v->is_mapped() || v->get_output() != output)
                {
                    continue;
                }
                auto st = v->get_data<minimize_active_state_t>();
                if (st && st->hiding)
                {
                    mid_hiding.push_back(v);
                }
                else if (v->minimized)
                {
                    minimized_saved.push_back(v);
                }
            }
        }

        // Case 1: Rapid double-tap while hiding -> reverse immediately in mid-air!
        if (!mid_hiding.empty())
        {
            int total = static_cast<int>(mid_hiding.size());
            // Restore back-to-front so frontmost window ends on top
            for (int i = total - 1; i >= 0; --i)
            {
                auto v = mid_hiding[i];
                auto tag = std::make_unique<showdesktop_tag_t>();
                tag->index = (total - 1) - i;
                tag->total = total;
                tag->restoring = true;
                v->store_data(std::move(tag));
                wf::get_core().default_wm->minimize_request(v, false);
            }
            if (!mid_hiding.empty())
            {
                wf::get_core().default_wm->focus_raise_view(mid_hiding.front(), false);
            }
            saved.clear();
            return;
        }

        // Collect all mapped, non-minimized toplevel views on the current workspace (front-to-back)
        auto visible = output->wset()->get_views(
            wf::WSET_MAPPED_ONLY | wf::WSET_EXCLUDE_MINIMIZED |
            wf::WSET_CURRENT_WORKSPACE | wf::WSET_SORT_STACKING);

        // Filter out views that are currently mid-restore or unmanaged/dialogs with parents
        std::vector<wayfire_toplevel_view> targets;
        targets.reserve(visible.size());
        for (auto v : visible)
        {
            if (!v || v->parent != nullptr)
            {
                continue;
            }
            targets.push_back(v);
        }

        // Case 2: Visible windows exist -> sweep them all away to show the desktop!
        if (!targets.empty())
        {
            saved.clear();
            int total = static_cast<int>(targets.size());
            for (int i = 0; i < total; ++i)
            {
                auto v = targets[i];
                saved.push_back(v->weak_from_this());

                auto tag = std::make_unique<showdesktop_tag_t>();
                tag->index = i;
                tag->total = total;
                tag->restoring = false;
                v->store_data(std::move(tag));

                wf::get_core().default_wm->minimize_request(v, true);
            }
            return;
        }

        // Case 3: Desktop is shown -> spring saved windows back into place!
        if (!minimized_saved.empty())
        {
            int total = static_cast<int>(minimized_saved.size());
            for (int i = total - 1; i >= 0; --i)
            {
                auto v = minimized_saved[i];
                auto tag = std::make_unique<showdesktop_tag_t>();
                tag->index = (total - 1) - i;
                tag->total = total;
                tag->restoring = true;
                v->store_data(std::move(tag));

                wf::get_core().default_wm->minimize_request(v, false);
            }
            wf::get_core().default_wm->focus_raise_view(minimized_saved.front(), false);
            saved.clear();
        }
    }

    wf::ipc::method_callback ipc_show_desktop = [this] (wf::json_t) -> wf::json_t
    {
        auto output = wf::get_core().seat->get_active_output();
        toggle_show_desktop(output);
        return wf::ipc::json_ok();
    };

  public:
    // Load early so effects are registered before any early animations trigger
    int get_order_hint() const override
    {
        return -5;
    }

    void init() override
    {
        // Register Material Glass spring effects with Wayfire's animate registry
        wf::animate::effect_description_t open_close_desc{
            .generator = [] () { return std::make_unique<mg_open_close_animation_t>(); },
            .default_duration = [] () -> std::optional<wf::animation_description_t> { return std::nullopt; },
        };
        wf::animate::effect_description_t minimize_desc{
            .generator = [] () { return std::make_unique<mg_minimize_animation_t>(); },
            .default_duration = [] () -> std::optional<wf::animation_description_t> { return std::nullopt; },
        };

        effects_registry->register_effect("mg_open", open_close_desc);
        effects_registry->register_effect("mg_close", open_close_desc);
        effects_registry->register_effect("mg_minimize", minimize_desc);

        // Bind Super+D natively for Show Desktop
        show_desktop_opt = std::make_shared<wf::config::option_t<wf::keybinding_t>>(
            "mg_animate_show_desktop",
            wf::keybinding_t{wf::KEYBOARD_MODIFIER_LOGO, KEY_D});

        on_show_desktop_key = [this] (const wf::keybinding_t&) -> bool
        {
            auto output = wf::get_core().seat->get_active_output();
            toggle_show_desktop(output);
            return true;
        };
        wf::get_core().bindings->add_key(show_desktop_opt, &on_show_desktop_key);

        // Register IPC endpoint for scripting / external triggers
        ipc_repo->register_method("mg-animate/show-desktop", ipc_show_desktop);

        // Watch transactions for Maximize / Unmaximize / Snap Left & Right / Fullscreen
        wf::get_core().tx_manager->connect(&on_new_tx);
        wf::get_core().output_layout->connect(&on_output_removed);
    }

    void fini() override
    {
        on_new_tx.disconnect();
        on_output_removed.disconnect();

        wf::get_core().bindings->rem_binding(&on_show_desktop_key);
        ipc_repo->unregister_method("mg-animate/show-desktop");

        effects_registry->unregister_effect("mg_open");
        effects_registry->unregister_effect("mg_close");
        effects_registry->unregister_effect("mg_minimize");

        // Clean up any active morph controllers before unloading
        for (auto& view : wf::get_core().get_all_views())
        {
            if (auto tl = wf::toplevel_cast(view))
            {
                tl->erase_data<spring_morph_controller_t>();
                tl->erase_data<showdesktop_tag_t>();
                tl->erase_data<minimize_active_state_t>();
            }
        }
        saved_desktop_views.clear();
    }
};

} // namespace mg_animate

DECLARE_WAYFIRE_PLUGIN(mg_animate::mg_animate_plugin_t);
