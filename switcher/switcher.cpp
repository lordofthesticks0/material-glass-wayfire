#include "shader.hpp"
#include "spring.hpp"
#include "theme.hpp"

#include <algorithm>
#include <cctype>
#include <chrono>
#include <cmath>
#include <cstdint>
#include <cstdlib>
#include <fstream>
#include <linux/input-event-codes.h>
#include <memory>
#include <optional>
#include <string>
#include <sys/stat.h>
#include <vector>

#include <wayfire/bindings-repository.hpp>
#include <wayfire/bindings.hpp>
#include <wayfire/config/option.hpp>
#include <wayfire/config/types.hpp>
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
#include <wayfire/util.hpp>
#include <wayfire/view-transform.hpp>
#include <wayfire/view.hpp>
#include <wayfire/window-manager.hpp>
#include <wayfire/workspace-set.hpp>

namespace mg_switcher
{

using clock_type = std::chrono::steady_clock;

static constexpr double PANEL_CORNER_RADIUS_PX = 22.0;
static constexpr double SELECT_CORNER_RADIUS_PX = 16.0;
static constexpr double CARD_CORNER_RADIUS_PX = 12.0;
static constexpr double PANEL_PAD_X = 22.0;
static constexpr double PANEL_PAD_TOP = 20.0;
static constexpr double PANEL_PAD_BOTTOM = 16.0;
static constexpr double CARD_GAP = 16.0;
static constexpr double SLOT_PAD_X = 8.0;
static constexpr double SLOT_PAD_TOP = 8.0;
static constexpr double SLOT_CAPTION_H = 22.0;
static constexpr double SLOT_PAD_BOTTOM = 6.0;
static constexpr double FOOTER_GAP = 12.0;
static constexpr double FOOTER_PILL_H = 28.0;

// =============================================================================
// Hot-reloading INI config reader for [mg-switcher] in wayfire.ini
// =============================================================================
struct switcher_config_t
{
    int overlay_delay_ms = 150;
    bool include_minimized = true;
    bool all_workspaces = false;

    std::string config_path;
    time_t last_mtime = 0;

    switcher_config_t()
    {
        const char *wf_cfg = std::getenv("WAYFIRE_CONFIG_FILE");
        if (wf_cfg && wf_cfg[0] != '\0')
        {
            config_path = wf_cfg;
        }
        else
        {
            const char *home = std::getenv("HOME");
            std::string home_str = home ? home : "/home/lordofthesticks";
            config_path = home_str + "/.config/wayfire.ini";
        }
        reload_if_changed();
    }

    static std::string trim(const std::string& s)
    {
        size_t a = 0;
        while (a < s.size() && std::isspace(static_cast<unsigned char>(s[a]))) ++a;
        size_t b = s.size();
        while (b > a && std::isspace(static_cast<unsigned char>(s[b - 1]))) --b;
        return s.substr(a, b - a);
    }

    static bool parse_bool(const std::string& raw, bool fallback)
    {
        std::string v;
        v.reserve(raw.size());
        for (char ch : raw) v.push_back(static_cast<char>(std::tolower(static_cast<unsigned char>(ch))));
        if (v == "true" || v == "1" || v == "yes" || v == "on") return true;
        if (v == "false" || v == "0" || v == "no" || v == "off") return false;
        return fallback;
    }

    void reload_if_changed()
    {
        struct stat st{};
        if (stat(config_path.c_str(), &st) != 0)
        {
            return;
        }
        if (st.st_mtime == last_mtime)
        {
            return;
        }
        last_mtime = st.st_mtime;

        std::ifstream in(config_path);
        if (!in.is_open())
        {
            return;
        }

        int next_delay = 150;
        bool next_min = true;
        bool next_all_ws = false;

        bool in_section = false;
        std::string line;
        while (std::getline(in, line))
        {
            // Strip comments
            auto hash = line.find('#');
            if (hash != std::string::npos)
            {
                line = line.substr(0, hash);
            }
            std::string t = trim(line);
            if (t.empty()) continue;

            if (t.front() == '[' && t.back() == ']')
            {
                std::string sec = trim(t.substr(1, t.size() - 2));
                in_section = (sec == "mg-switcher");
                continue;
            }
            if (!in_section) continue;

            auto eq = t.find('=');
            if (eq == std::string::npos) continue;
            std::string k = trim(t.substr(0, eq));
            std::string v = trim(t.substr(eq + 1));

            if (k == "overlay_delay_ms")
            {
                try
                {
                    next_delay = std::clamp(std::stoi(v), 0, 1000);
                }
                catch (...) {}
            }
            else if (k == "include_minimized")
            {
                next_min = parse_bool(v, next_min);
            }
            else if (k == "all_workspaces")
            {
                next_all_ws = parse_bool(v, next_all_ws);
            }
        }

        overlay_delay_ms = next_delay;
        include_minimized = next_min;
        all_workspaces = next_all_ws;
    }
};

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

struct switcher_card_t
{
    uint64_t id = 0;
    std::weak_ptr<wf::toplevel_view_interface_t> view;
    std::string title;
    std::string app_id;
    bool minimized = false;
    double aspect = 16.0 / 10.0;

    // Layout geometry in un-scrolled strip coordinates (relative to viewport left edge)
    frect_t slot_rect{};   // Highlight plate footprint (includes thumbnail + caption padding)
    frect_t thumb_rect{};  // Window thumbnail rect inside slot_rect

    // Per-card spring for focus elevation, scale, opacity & accent border blend
    spring_t focus_t{0.0};

    // Live offscreen capture of the window surface (allocated lazily only if overlay becomes visible)
    wf::auxilliary_buffer_t aux_buf;
    std::unique_ptr<wf::scene::render_instance_manager_t> instance_mgr;
    bool dirty = true;

    // Cached compact caption under card
    cached_label_t caption;
};

class switcher_output_t;

class switcher_render_node_t : public wf::scene::node_t
{
  public:
    switcher_output_t *owner = nullptr;

    explicit switcher_render_node_t(switcher_output_t *o) : node_t(false), owner(o) {}

    std::string stringify() const override
    {
        return "material-glass-switcher-node";
    }

    wf::geometry_t get_bounding_box() override;
    void gen_render_instances(
        std::vector<wf::scene::render_instance_uptr>& instances,
        wf::scene::damage_callback push_damage,
        wf::output_t *output) override;
};

class switcher_output_t
    : public wf::per_output_plugin_instance_t
    , public wf::pointer_interaction_t
    , public wf::keyboard_interaction_t
    , public wf::touch_interaction_t
{
  public:
    enum class state_t
    {
        INACTIVE,
        PENDING_DELAY,
        VISIBLE,
        CLOSING,
    };

    state_t state = state_t::INACTIVE;
    wf::plugin_activation_data_t grab_interface;
    std::unique_ptr<wf::input_grab_t> input_grab;
    std::shared_ptr<switcher_render_node_t> render_node;

    switcher_config_t cfg;
    switcher_theme_t theme;
    switcher_shaders_t shaders;

    // Output metrics
    double screen_w = 1920.0;
    double screen_h = 1080.0;
    float output_scale = 1.0f;

    // Overlay layout metrics
    frect_t panel_rect{};
    frect_t viewport_rect{};
    double total_strip_w = 0.0;
    double thumb_band_h = 152.0;

    // Candidate cards & active selection
    std::vector<std::unique_ptr<switcher_card_t>> cards;
    uint64_t next_card_id = 1;
    int selected_idx = 0;
    int hovered_idx = -1;
    bool ipc_mode = false; // If opened via IPC without Alt held, stay open until Enter/Esc/Click

    // Global overlay springs (pop-in & ultra-fast dismissal)
    spring_t overlay_alpha{0.0};
    spring_t overlay_scale{0.94};
    spring_t overlay_y{10.0};
    double close_elapsed = 0.0;

    // Sliding selection highlight plate & horizontal viewport scroll
    spring_rect_t sel_rect;
    spring_t scroll_x{0.0};

    // Rapid Tab tracking (boosts spring stiffness seamlessly during rapid taps)
    clock_type::time_point last_step_tp{};
    clock_type::time_point rapid_until_tp{};
    clock_type::time_point last_binding_step_tp{};

    // Hold-to-repeat support for Tab / Left / Right
    wf::wl_timer<false> delay_timer;
    wf::wl_timer<false> repeat_delay_timer;
    wf::wl_timer<true> repeat_tick_timer;
    int repeat_delta = 0;
    uint32_t repeat_keycode = 0;

    // Single-snapshot live desktop backdrop behind the frosted panel
    wf::auxilliary_buffer_t backdrop_buf;
    std::unique_ptr<wf::scene::render_instance_manager_t> backdrop_mgr;
    bool backdrop_dirty = false;

    // Bottom full-title pill cache
    cached_label_t footer_pill;
    float ui_scale_cache = 0.0f;

    // Scroll wheel accumulator
    double wheel_acc = 0.0;

    // Frame timing & hooks
    clock_type::time_point last_frame_time = clock_type::now();
    bool pre_hook_active = false;
    wf::effect_hook_t pre_hook;

    wf::signal::connection_t<wf::view_unmapped_signal> on_view_unmapped;
    wf::signal::connection_t<wf::input_event_signal<wlr_keyboard_key_event>> on_raw_key;

    void init() override
    {
        grab_interface.name = "material-glass-switcher";
        grab_interface.capabilities = wf::CAPABILITY_MANAGE_COMPOSITOR;
        grab_interface.cancel = [this] () {
            cancel_and_cleanup_immediate();
        };

        input_grab = std::make_unique<wf::input_grab_t>(
            "material-glass-switcher", output, this, this, this);

        pre_hook = [this] () {
            step_frame();
        };

        on_view_unmapped = [this] (wf::view_unmapped_signal *ev) {
            handle_view_unmapped(ev->view);
        };

        // Raw key listener catches physical key releases even when Wayfire's keybinding
        // layer consumed the press (e.g. <alt> KEY_TAB) and suppressed the release from grab_node.
        on_raw_key = [this] (wf::input_event_signal<wlr_keyboard_key_event> *ev) {
            if (!ev || !ev->event) return;
            if (state != state_t::PENDING_DELAY && state != state_t::VISIBLE) return;
            if (ev->event->state == WL_KEYBOARD_KEY_STATE_RELEASED &&
                ev->event->keycode == repeat_keycode)
            {
                stop_key_repeat();
            }
        };
    }

    void fini() override
    {
        cancel_and_cleanup_immediate();
        shaders.free_resources();
        input_grab.reset();
    }

    // -------------------------------------------------------------------------
    // Public trigger entry point (from Alt+Tab / Alt+Shift+Tab or IPC)
    // -------------------------------------------------------------------------
    bool trigger(int delta, bool from_ipc = false)
    {
        if (state == state_t::PENDING_DELAY || state == state_t::VISIBLE)
        {
            step_selection(delta);
            if (!from_ipc)
            {
                last_binding_step_tp = clock_type::now();
                arm_key_repeat(KEY_TAB, delta);
            }
            return true;
        }

        // If a previous close fade-out is still finishing, tear it down cleanly first
        if (state == state_t::CLOSING)
        {
            cleanup_render_state();
            state = state_t::INACTIVE;
        }

        cfg.reload_if_changed();

        if (!collect_candidates())
        {
            return false;
        }

        // If there is only 1 window and it is already focused & unminimized and we're triggered
        // via quick Alt+Tab, still allow activation so holding Alt shows the overlay cleanly.
        if (!output->activate_plugin(&grab_interface))
        {
            cards.clear();
            return false;
        }

        ipc_mode = from_ipc;
        hovered_idx = -1;
        wheel_acc = 0.0;
        last_step_tp = clock_type::now();
        rapid_until_tp = clock_type::time_point{};
        if (!from_ipc)
        {
            last_binding_step_tp = last_step_tp;
        }

        // Initial selection: move 1 step away from index 0 (currently active window)
        int n = static_cast<int>(cards.size());
        if (n >= 2)
        {
            selected_idx = (0 + delta + n) % n;
        }
        else
        {
            selected_idx = 0;
        }

        // Grab input immediately so rapid Tab taps & Alt releases are captured even before 150ms
        input_grab->grab_input(wf::scene::layer::OVERLAY);
        wf::get_core().connect(&on_view_unmapped);
        wf::get_core().connect(&on_raw_key);

        if (!from_ipc)
        {
            // Edge case: if Alt is already somehow released before binding fired, commit right away!
            uint32_t mods = wf::get_core().seat->get_keyboard_modifiers();
            if ((mods & WLR_MODIFIER_ALT) == 0)
            {
                state = state_t::PENDING_DELAY;
                commit_selection();
                return true;
            }
            arm_key_repeat(KEY_TAB, delta);
        }

        if (cfg.overlay_delay_ms <= 0)
        {
            state = state_t::PENDING_DELAY;
            show_overlay();
        }
        else
        {
            state = state_t::PENDING_DELAY;
            delay_timer.set_timeout(static_cast<uint32_t>(cfg.overlay_delay_ms), [this] () {
                if (state != state_t::PENDING_DELAY) return;
                // Double-check Alt is still held (unless opened via IPC)
                if (!ipc_mode)
                {
                    uint32_t mods = wf::get_core().seat->get_keyboard_modifiers();
                    if ((mods & WLR_MODIFIER_ALT) == 0)
                    {
                        commit_selection();
                        return;
                    }
                }
                show_overlay();
            });
        }

        return true;
    }

    void commit_from_ipc() { commit_selection(); }
    void cancel_from_ipc() { cancel_selection(); }

  private:
    // -------------------------------------------------------------------------
    // Candidate Collection & Layout
    // -------------------------------------------------------------------------
    static std::string clean_app_label(const std::string& app_id, const std::string& title)
    {
        if (!title.empty()) return title;
        if (!app_id.empty()) return app_id;
        return "Window";
    }

    bool collect_candidates()
    {
        cards.clear();
        auto wset = output->wset();
        if (!wset) return false;

        uint32_t flags = wf::WSET_MAPPED_ONLY | wf::WSET_SORT_STACKING;
        if (!cfg.all_workspaces)
        {
            flags |= wf::WSET_CURRENT_WORKSPACE;
        }
        if (!cfg.include_minimized)
        {
            flags |= wf::WSET_EXCLUDE_MINIMIZED;
        }

        auto views = wset->get_views(flags);
        std::vector<wayfire_toplevel_view> visible_views;
        std::vector<wayfire_toplevel_view> minimized_views;
        visible_views.reserve(views.size());

        for (auto& v : views)
        {
            if (!v || !v->is_mapped()) continue;
            if (v->parent != nullptr) continue; // skip transient dialogs
            if (v->minimized)
            {
                minimized_views.push_back(v);
            }
            else
            {
                visible_views.push_back(v);
            }
        }

        // Ensure the currently active focused toplevel is strictly at index 0
        // so the first Alt+Tab always switches away to the previous MRU window.
        if (auto active = wf::toplevel_cast(wf::get_core().seat->get_active_view()))
        {
            auto it = std::find(visible_views.begin(), visible_views.end(), active);
            if (it != visible_views.end() && it != visible_views.begin())
            {
                std::rotate(visible_views.begin(), it, it + 1);
            }
        }

        std::vector<wayfire_toplevel_view> ordered;
        ordered.reserve(visible_views.size() + minimized_views.size());
        ordered.insert(ordered.end(), visible_views.begin(), visible_views.end());
        ordered.insert(ordered.end(), minimized_views.begin(), minimized_views.end());

        if (ordered.empty())
        {
            return false;
        }

        for (auto& v : ordered)
        {
            auto card = std::make_unique<switcher_card_t>();
            card->id = next_card_id++;
            card->view = v->weak_from_this();
            card->title = v->get_title();
            card->app_id = v->get_app_id();
            card->minimized = v->minimized;

            wf::geometry_t g = v->get_geometry();
            if (g.width <= 0 || g.height <= 0)
            {
                g = v->get_transformed_node()->get_bounding_box();
            }
            if (g.width > 0 && g.height > 0)
            {
                card->aspect = std::clamp(
                    static_cast<double>(g.width) / static_cast<double>(g.height),
                    0.70, 2.05);
            }
            else
            {
                card->aspect = 16.0 / 10.0;
            }
            card->focus_t.snap(0.0);
            cards.push_back(std::move(card));
        }

        return !cards.empty();
    }

    void recompute_layout()
    {
        auto sz = output->get_screen_size();
        screen_w = std::max(1, sz.width);
        screen_h = std::max(1, sz.height);
        output_scale = std::max(1.0f, output->handle ? output->handle->scale : 1.0f);

        thumb_band_h = std::clamp(screen_h * 0.165, 124.0, 174.0);
        const double max_card_w = std::clamp(screen_w * 0.19, 180.0, 290.0);
        const double min_card_w = 132.0;
        const double slot_h = SLOT_PAD_TOP + thumb_band_h + 6.0 + SLOT_CAPTION_H + SLOT_PAD_BOTTOM;

        // Lay out cards sequentially along X in strip-local coordinates
        double cursor_x = 0.0;
        for (size_t i = 0; i < cards.size(); ++i)
        {
            auto& c = cards[i];
            double ideal_w = thumb_band_h * c->aspect;
            double thumb_w = std::clamp(ideal_w, min_card_w, max_card_w);
            double thumb_h = std::min(thumb_band_h, thumb_w / c->aspect);
            if (thumb_h < thumb_band_h * 0.62)
            {
                thumb_h = thumb_band_h * 0.62;
                thumb_w = std::clamp(thumb_h * c->aspect, min_card_w, max_card_w);
            }

            double slot_w = thumb_w + SLOT_PAD_X * 2.0;
            c->slot_rect = frect_t{cursor_x, 0.0, slot_w, slot_h};

            // Center thumbnail vertically within the thumbnail band
            double ty = SLOT_PAD_TOP + (thumb_band_h - thumb_h) * 0.5;
            c->thumb_rect = frect_t{cursor_x + SLOT_PAD_X, ty, thumb_w, thumb_h};

            cursor_x += slot_w;
            if (i + 1 < cards.size())
            {
                cursor_x += CARD_GAP;
            }
        }
        total_strip_w = cursor_x;

        const double max_panel_w = std::max(360.0, screen_w * 0.88);
        const double desired_panel_w = total_strip_w + PANEL_PAD_X * 2.0;
        const double panel_w = std::clamp(desired_panel_w, 280.0, max_panel_w);
        const double panel_h = PANEL_PAD_TOP + slot_h + FOOTER_GAP + FOOTER_PILL_H + PANEL_PAD_BOTTOM;

        panel_rect = frect_t{
            std::round((screen_w - panel_w) * 0.5),
            std::round((screen_h - panel_h) * 0.5),
            std::round(panel_w),
            std::round(panel_h)
        };

        double vp_w = panel_rect.w - PANEL_PAD_X * 2.0;
        // If all cards fit inside the panel, center them neatly inside the viewport
        double content_offset_x = (total_strip_w < vp_w) ? (vp_w - total_strip_w) * 0.5 : 0.0;
        viewport_rect = frect_t{
            panel_rect.x + PANEL_PAD_X + content_offset_x,
            panel_rect.y + PANEL_PAD_TOP,
            vp_w,
            slot_h
        };
    }

    double max_scroll_x() const
    {
        double vp_w = panel_rect.w - PANEL_PAD_X * 2.0;
        return std::max(0.0, total_strip_w - vp_w);
    }

    double compute_target_scroll_x() const
    {
        double ms = max_scroll_x();
        if (ms <= 0.5 || cards.empty()) return 0.0;

        int idx = std::clamp(selected_idx, 0, static_cast<int>(cards.size()) - 1);
        double vp_w = panel_rect.w - PANEL_PAD_X * 2.0;
        double card_cx = cards[idx]->slot_rect.cx();
        return std::clamp(card_cx - vp_w * 0.5, 0.0, ms);
    }

    // Screen rect of a strip-local rect after scroll & overlay pop-in transform
    frect_t apply_overlay_transform(const frect_t& r) const
    {
        double sc = overlay_scale.value;
        double oy = overlay_y.value;
        double pcx = panel_rect.cx();
        double pcy = panel_rect.cy();
        double cx = pcx + (r.cx() - pcx) * sc;
        double cy = pcy + (r.cy() - pcy) * sc + oy;
        double w = r.w * sc;
        double h = r.h * sc;
        return frect_t{cx - w * 0.5, cy - h * 0.5, w, h};
    }

    frect_t strip_to_screen(const frect_t& local_r) const
    {
        frect_t unsc{
            viewport_rect.x + local_r.x - scroll_x.value,
            viewport_rect.y + local_r.y,
            local_r.w,
            local_r.h
        };
        return apply_overlay_transform(unsc);
    }

    // -------------------------------------------------------------------------
    // Transition to VISIBLE (after overlay_delay_ms expires)
    // -------------------------------------------------------------------------
    void show_overlay()
    {
        if (state != state_t::PENDING_DELAY) return;
        if (cards.empty())
        {
            cancel_and_cleanup_immediate();
            return;
        }

        selected_idx = std::clamp(selected_idx, 0, static_cast<int>(cards.size()) - 1);

        ensure_theme_fresh();
        recompute_layout();
        setup_captures();

        // Snap selection highlight & scroll cleanly to the already-selected card on reveal
        // (so if user tapped Tab 2x during the 150ms delay, overlay opens directly on card 2!)
        double target_sc = compute_target_scroll_x();
        scroll_x.snap(target_sc);
        sel_rect.snap(cards[selected_idx]->slot_rect);

        for (int i = 0; i < static_cast<int>(cards.size()); ++i)
        {
            cards[i]->focus_t.snap(i == selected_idx ? 1.0 : 0.0);
        }

        // Snappy pop-in springs
        overlay_alpha.snap(0.0);
        overlay_alpha.set_target(1.0);
        overlay_scale.snap(0.94);
        overlay_scale.set_target(1.0);
        overlay_y.snap(10.0);
        overlay_y.set_target(0.0);

        render_node = std::make_shared<switcher_render_node_t>(this);
        wf::scene::add_front(output->node_for_layer(wf::scene::layer::OVERLAY), render_node);

        state = state_t::VISIBLE;
        last_frame_time = clock_type::now();
        if (!pre_hook_active)
        {
            output->render->add_effect(&pre_hook, wf::OUTPUT_EFFECT_PRE);
            pre_hook_active = true;
        }

        output->render->damage_whole();
    }

    void ensure_theme_fresh()
    {
        bool palette_changed = theme.reload_if_changed();
        float sc = std::max(1.0f, output->handle ? output->handle->scale : 1.0f);
        if (palette_changed || std::abs(sc - ui_scale_cache) > 1e-3f)
        {
            ui_scale_cache = sc;
            footer_pill = cached_label_t{};
            for (auto& c : cards) c->caption = cached_label_t{};
        }
    }

    void setup_captures()
    {
        // 1. Capture live desktop layers below OVERLAY (front-to-back!) once for frosted glass blur
        std::vector<wf::scene::node_ptr> bg_layers;
        for (auto layer : {
            wf::scene::layer::TOP,
            wf::scene::layer::WORKSPACE,
            wf::scene::layer::BOTTOM,
            wf::scene::layer::BACKGROUND})
        {
            if (auto node = output->node_for_layer(layer))
            {
                bg_layers.push_back(node);
            }
        }
        if (!bg_layers.empty())
        {
            backdrop_dirty = true;
            backdrop_mgr = std::make_unique<wf::scene::render_instance_manager_t>(
                bg_layers,
                [](const wf::region_t&) {
                    // Intentionally one-shot backdrop snapshot on show for zero steady-state fillrate cost
                },
                output);
        }

        // 2. Capture live candidate window surfaces
        for (auto& c : cards)
        {
            auto v = c->view.lock();
            if (!v || !v->is_mapped()) continue;
            auto node = v->get_transformed_node();
            if (!node) continue;

            uint64_t cid = c->id;
            c->dirty = true;
            c->instance_mgr = std::make_unique<wf::scene::render_instance_manager_t>(
                std::vector<wf::scene::node_ptr>{node},
                [this, cid] (const wf::region_t&) {
                    if (state != state_t::VISIBLE) return;
                    for (auto& card : cards)
                    {
                        if (card->id == cid)
                        {
                            card->dirty = true;
                            break;
                        }
                    }
                    output->render->damage_whole_idle();
                },
                output);
        }
    }

    // -------------------------------------------------------------------------
    // Selection Stepping (Rapid-Tab Proof!)
    // -------------------------------------------------------------------------
    void step_selection(int delta)
    {
        int n = static_cast<int>(cards.size());
        if (n <= 0) return;

        auto now = clock_type::now();
        double dt_tap_ms = std::chrono::duration<double, std::milli>(now - last_step_tp).count();
        last_step_tp = now;

        // If user is pressing Tab rapidly (< 165ms between presses), boost spring stiffness
        // so the highlight & scroll stay razor-tight without lagging behind.
        if (dt_tap_ms < 165.0)
        {
            rapid_until_tp = now + std::chrono::milliseconds(220);
        }

        int old_idx = selected_idx;
        selected_idx = (selected_idx + delta + n) % n;

        if (state == state_t::VISIBLE && selected_idx != old_idx)
        {
            const frect_t& dst = cards[selected_idx]->slot_rect;

            // Wrap-around across 3+ cards: avoid dragging highlight backwards across the whole strip.
            // Instead give it a crisp directional lead-in right next to the wrapped destination.
            bool wrapped = (n >= 3 && std::abs(selected_idx - old_idx) > 1);
            if (wrapped)
            {
                frect_t lead = dst;
                lead.x += (delta > 0) ? -26.0 : 26.0;
                sel_rect.snap(lead);
                sel_rect.x.vel = (delta > 0) ? 240.0 : -240.0;
                sel_rect.set_target(dst);
            }
            else
            {
                // Preserves velocity seamlessly across rapid consecutive Tab presses!
                sel_rect.set_target(dst);
            }

            for (int i = 0; i < n; ++i)
            {
                cards[i]->focus_t.set_target(i == selected_idx ? 1.0 : 0.0);
            }

            scroll_x.set_target(compute_target_scroll_x());
            output->render->damage_whole();
        }
    }

    void select_index_direct(int idx)
    {
        int n = static_cast<int>(cards.size());
        if (idx < 0 || idx >= n || idx == selected_idx) return;
        selected_idx = idx;
        if (state == state_t::VISIBLE)
        {
            sel_rect.set_target(cards[selected_idx]->slot_rect);
            for (int i = 0; i < n; ++i)
            {
                cards[i]->focus_t.set_target(i == selected_idx ? 1.0 : 0.0);
            }
            scroll_x.set_target(compute_target_scroll_x());
            output->render->damage_whole();
        }
    }

    // -------------------------------------------------------------------------
    // Hold-to-repeat timers for Tab / Left / Right
    // -------------------------------------------------------------------------
    static bool is_key_physically_held(uint32_t keycode)
    {
        if (keycode == 0) return false;
        auto pressed = wf::get_core().seat->get_pressed_keys();
        return std::find(pressed.begin(), pressed.end(), keycode) != pressed.end();
    }

    void stop_key_repeat()
    {
        repeat_delay_timer.disconnect();
        repeat_tick_timer.disconnect();
        repeat_delta = 0;
        repeat_keycode = 0;
    }

    void arm_key_repeat(uint32_t keycode, int delta)
    {
        stop_key_repeat();
        repeat_keycode = keycode;
        repeat_delta = delta;

        repeat_delay_timer.set_timeout(260, [this] () {
            if ((state != state_t::PENDING_DELAY && state != state_t::VISIBLE) ||
                !is_key_physically_held(repeat_keycode))
            {
                stop_key_repeat();
                return;
            }
            int d = (repeat_keycode == KEY_TAB)
                ? ((wf::get_core().seat->get_keyboard_modifiers() & WLR_MODIFIER_SHIFT) ? -1 : 1)
                : repeat_delta;
            step_selection(d);
            repeat_tick_timer.set_timeout(85, [this] () -> bool {
                if ((state != state_t::PENDING_DELAY && state != state_t::VISIBLE) ||
                    !is_key_physically_held(repeat_keycode))
                {
                    repeat_keycode = 0;
                    repeat_delta = 0;
                    return false;
                }
                int td = (repeat_keycode == KEY_TAB)
                    ? ((wf::get_core().seat->get_keyboard_modifiers() & WLR_MODIFIER_SHIFT) ? -1 : 1)
                    : repeat_delta;
                step_selection(td);
                return true;
            });
        });
    }

    // -------------------------------------------------------------------------
    // Commit / Cancel / Cleanup (ZERO window animation, ZERO input latency!)
    // -------------------------------------------------------------------------
    void release_input_and_plugin()
    {
        delay_timer.disconnect();
        stop_key_repeat();
        on_view_unmapped.disconnect();
        on_raw_key.disconnect();

        if (input_grab && input_grab->is_grabbed())
        {
            input_grab->ungrab_input();
        }
        wf::get_core().set_cursor("default");
        output->deactivate_plugin(&grab_interface);
    }

    void cleanup_render_state()
    {
        if (pre_hook_active)
        {
            output->render->rem_effect(&pre_hook);
            pre_hook_active = false;
        }
        if (render_node)
        {
            wf::scene::remove_child(render_node);
            render_node.reset();
        }
        cards.clear();
        backdrop_mgr.reset();
        backdrop_buf.free();
        backdrop_dirty = false;
        footer_pill = cached_label_t{};
        output->render->damage_whole();
    }

    void begin_overlay_dismiss()
    {
        state = state_t::CLOSING;
        close_elapsed = 0.0;
        overlay_alpha.set_target(0.0);
        overlay_scale.set_target(0.965);
        overlay_y.set_target(6.0);
        last_frame_time = clock_type::now();
        output->render->damage_whole();
    }

    void commit_selection()
    {
        if (state != state_t::PENDING_DELAY && state != state_t::VISIBLE) return;

        bool was_visible = (state == state_t::VISIBLE);
        wayfire_toplevel_view target_view;
        if (!cards.empty())
        {
            int idx = std::clamp(selected_idx, 0, static_cast<int>(cards.size()) - 1);
            target_view = cards[idx]->view.lock();
        }

        // 1. Release input grab & plugin lock IMMEDIATELY so newly focused window gets focus now
        release_input_and_plugin();

        // 2. Focus & raise immediately with ZERO window animation
        if (target_view && target_view->is_mapped())
        {
            if (cfg.all_workspaces)
            {
                if (auto wset = output->wset())
                {
                    auto cur = wset->get_current_workspace();
                    auto vws = wset->get_view_main_workspace(target_view);
                    if (vws != cur)
                    {
                        wset->set_workspace(vws);
                    }
                }
            }
            if (target_view->minimized)
            {
                // Unminimize directly (skipping minimize_request/animate) so there is zero window animation
                target_view->set_minimized(false);
            }
            wf::get_core().default_wm->focus_raise_view(target_view, true);
        }

        // 3. If overlay never appeared (<150ms quick tap), clean up instantly;
        //    otherwise run an ultra-snappy ~60ms fade-out while input is already unlocked!
        if (!was_visible)
        {
            cards.clear();
            state = state_t::INACTIVE;
        }
        else
        {
            begin_overlay_dismiss();
        }
    }

    void cancel_selection()
    {
        if (state != state_t::PENDING_DELAY && state != state_t::VISIBLE) return;
        bool was_visible = (state == state_t::VISIBLE);
        release_input_and_plugin();

        if (!was_visible)
        {
            cards.clear();
            state = state_t::INACTIVE;
        }
        else
        {
            begin_overlay_dismiss();
        }
    }

    void cancel_and_cleanup_immediate()
    {
        if (state == state_t::INACTIVE) return;
        bool grabbed = (state == state_t::PENDING_DELAY || state == state_t::VISIBLE);
        state = state_t::INACTIVE;
        if (grabbed)
        {
            release_input_and_plugin();
        }
        else
        {
            delay_timer.disconnect();
            stop_key_repeat();
            on_view_unmapped.disconnect();
            on_raw_key.disconnect();
        }
        cleanup_render_state();
    }

    void handle_view_unmapped(wayfire_view v)
    {
        if ((state != state_t::PENDING_DELAY && state != state_t::VISIBLE) || !v) return;

        bool removed = false;
        for (size_t i = 0; i < cards.size(); )
        {
            auto lv = cards[i]->view.lock();
            if (!lv || lv.get() == v.get())
            {
                cards.erase(cards.begin() + static_cast<ptrdiff_t>(i));
                if (static_cast<int>(i) < selected_idx)
                {
                    --selected_idx;
                }
                removed = true;
            }
            else
            {
                ++i;
            }
        }

        if (!removed) return;

        if (cards.empty())
        {
            cancel_selection();
            return;
        }

        selected_idx = std::clamp(selected_idx, 0, static_cast<int>(cards.size()) - 1);
        if (state == state_t::VISIBLE)
        {
            recompute_layout();
            sel_rect.set_target(cards[selected_idx]->slot_rect);
            scroll_x.set_target(compute_target_scroll_x());
            for (int i = 0; i < static_cast<int>(cards.size()); ++i)
            {
                cards[i]->focus_t.set_target(i == selected_idx ? 1.0 : 0.0);
            }
            output->render->damage_whole();
        }
    }

    // -------------------------------------------------------------------------
    // Per-Frame Spring Stepping
    // -------------------------------------------------------------------------
    void step_frame()
    {
        if (state != state_t::VISIBLE && state != state_t::CLOSING) return;

        auto now = clock_type::now();
        double dt = std::chrono::duration<double>(now - last_frame_time).count();
        last_frame_time = now;
        dt = std::clamp(dt, 0.001, 0.045);

        bool moving = false;

        if (state == state_t::CLOSING)
        {
            close_elapsed += dt;
            moving |= overlay_alpha.step(dt, springs::overlay_close, 2e-3);
            moving |= overlay_scale.step(dt, springs::overlay_close, 2e-3);
            moving |= overlay_y.step(dt, springs::overlay_close, 2e-3);

            if (overlay_alpha.value <= 0.02 || close_elapsed >= 0.075)
            {
                cleanup_render_state();
                state = state_t::INACTIVE;
                return;
            }
            output->render->damage_whole();
            return;
        }

        // state == VISIBLE
        bool rapid = (now < rapid_until_tp);
        const auto& sel_p   = rapid ? springs::select_rapid       : springs::select_normal;
        const auto& card_p  = rapid ? springs::card_focus_rapid   : springs::card_focus_normal;
        const auto& scroll_p = rapid ? springs::strip_scroll_rapid : springs::strip_scroll;

        moving |= overlay_alpha.step(dt, springs::overlay_open_alpha, 1e-3);
        moving |= overlay_scale.step(dt, springs::overlay_open_scale, 5e-4);
        moving |= overlay_y.step(dt, springs::overlay_open_scale, 5e-4);
        moving |= sel_rect.step(dt, sel_p, sel_p);
        moving |= scroll_x.step(dt, scroll_p, 5e-4);

        for (auto& c : cards)
        {
            moving |= c->focus_t.step(dt, card_p, 1e-3);
        }

        if (moving)
        {
            output->render->damage_whole();
        }
    }

  public:
    // -------------------------------------------------------------------------
    // Offscreen Buffer Preparation & Rendering
    // -------------------------------------------------------------------------
    void prepare_offscreen_buffers()
    {
        if (state != state_t::VISIBLE && state != state_t::CLOSING) return;
        ensure_theme_fresh();

        // 1. Capture live desktop snapshot once for frosted glass blur inside the floating panel
        if (backdrop_dirty && backdrop_mgr)
        {
            int bw = std::max(1, static_cast<int>(std::round(screen_w)));
            int bh = std::max(1, static_cast<int>(std::round(screen_h)));
            float cap_scale = 0.5f;
            backdrop_buf.allocate({bw, bh}, cap_scale);

            wf::render_target_t bg_target{backdrop_buf};
            bg_target.geometry = {0, 0, bw, bh};
            bg_target.scale = cap_scale;

            const auto& pal = theme.palette();
            wf::render_pass_params_t params;
            params.instances = &backdrop_mgr->get_instances();
            params.target = bg_target;
            params.damage = wf::region_t{bg_target.geometry};
            params.background_color = {pal.surface_lowest.r, pal.surface_lowest.g, pal.surface_lowest.b, 1.0};
            params.reference_output = output;
            params.flags = wf::RPASS_CLEAR_BACKGROUND;
            wf::render_pass_t::run(params);
            backdrop_dirty = false;
        }

        // 2. Capture any dirty live window preview
        for (auto& c : cards)
        {
            if (!c->dirty || !c->instance_mgr) continue;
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

            float cap_scale = std::min(output_scale, 1.25f);
            c->aux_buf.allocate({geom.width, geom.height}, cap_scale);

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

    void ensure_caption_label(
        cached_label_t& slot,
        const std::string& text,
        int font_px,
        int max_w,
        bool selected)
    {
        if (slot.tex.get_texture().texture != nullptr &&
            slot.text == text &&
            slot.max_w == max_w &&
            slot.emphasized == selected &&
            std::abs(slot.scale - output_scale) < 1e-3f)
        {
            return;
        }

        slot.text = text;
        slot.max_w = max_w;
        slot.emphasized = selected;
        slot.scale = output_scale;
        slot.tex = theme.render_caption_label(
            text, font_px, max_w, output_scale, selected, slot.logical_w, slot.logical_h);
    }

    void draw_texture_centered(
        const wf::scene::render_instruction_t& data,
        const wf::texture_t& tex,
        double cx, double cy, double w, double h,
        float alpha,
        const wf::region_t *custom_damage = nullptr)
    {
        if (!tex.texture || w < 1.0 || h < 1.0 || alpha <= 0.005f) return;
        wlr_fbox box{cx - w * 0.5, cy - h * 0.5, w, h};
        const wf::region_t& dmg = custom_damage ? *custom_damage : data.damage;
        if (dmg.empty()) return;
        data.pass->add_texture(tex, data.target, box, dmg, alpha);
    }

    void render_overlay(const wf::scene::render_instruction_t& data)
    {
        if (state != state_t::VISIBLE && state != state_t::CLOSING) return;
        if (cards.empty()) return;

        const float oa = std::clamp(static_cast<float>(overlay_alpha.value), 0.0f, 1.0f);
        if (oa <= 0.004f) return;

        const auto& pal = theme.palette();
        const frect_t anim_panel = apply_overlay_transform(panel_rect);

        // Clip bounds inside the frosted panel for smooth scrolling when many windows exist
        const bool scrollable = (max_scroll_x() > 0.5);
        const float clip_min_x = scrollable
            ? static_cast<float>(anim_panel.x + 10.0 * overlay_scale.value)
            : -1e6f;
        const float clip_max_x = scrollable
            ? static_cast<float>(anim_panel.x + anim_panel.w - 10.0 * overlay_scale.value)
            : 1e6f;
        const float clip_fade = scrollable ? static_cast<float>(18.0 * overlay_scale.value) : 0.0f;

        // ---------------------------------------------------------------------
        // PASS 1 (GLES): Floating Frosted Glass Panel + Sliding Selection Plate + Window Cards
        // ---------------------------------------------------------------------
        data.pass->custom_gles_subpass([&] {
            // 1. Frosted floating Material Glass overlay panel (true blur of live desktop behind it)
            glm::vec4 panel_fill = pal.panel_bg();
            glm::vec4 panel_bdr = pal.glass_border(0.28f);
            if (backdrop_buf.get_buffer())
            {
                auto bg_tex = wf::gles_texture_t::from_aux(backdrop_buf);
                shaders.draw_frosted_panel(
                    data.target, data.damage, bg_tex, anim_panel,
                    static_cast<float>(screen_w), static_cast<float>(screen_h),
                    static_cast<float>(PANEL_CORNER_RADIUS_PX * overlay_scale.value),
                    20.0f, oa, panel_fill, panel_bdr, 1.2f, 0.95f, 28.0f);
            }
            else
            {
                shaders.draw_rounded_panel(
                    data.target, data.damage, anim_panel,
                    static_cast<float>(PANEL_CORNER_RADIUS_PX * overlay_scale.value),
                    oa, panel_fill, panel_bdr, 1.2f, 0.95f, 28.0f);
            }

            // 2. Sliding Material Glass selection highlight plate behind the selected card
            frect_t sel_screen = strip_to_screen(sel_rect.current());
            glm::vec4 sel_fill = pal.selection_fill();
            glm::vec4 sel_bdr = glm::vec4(pal.primary.r, pal.primary.g, pal.primary.b, 0.72f);
            shaders.draw_rounded_panel(
                data.target, data.damage, sel_screen,
                static_cast<float>(SELECT_CORNER_RADIUS_PX * overlay_scale.value),
                oa, sel_fill, sel_bdr, 1.5f, 0.38f, 10.0f,
                clip_min_x, clip_max_x, clip_fade);

            // 3. Window preview cards (draw unselected first, selected last so selected pops cleanly on top)
            auto draw_card = [&](int idx) {
                const auto& c = cards[idx];
                float ft = std::clamp(static_cast<float>(c->focus_t.value), 0.0f, 1.0f);
                bool is_hov = (idx == hovered_idx);

                frect_t base_r = strip_to_screen(c->thumb_rect);
                if (base_r.x + base_r.w < anim_panel.x - 40.0 || base_r.x > anim_panel.x + anim_panel.w + 40.0)
                {
                    return;
                }

                // Subtle snappy scale & lift driven by focus_t spring
                double card_sc = 0.965 + (1.035 - 0.965) * ft + (is_hov && ft < 0.5f ? 0.018 : 0.0);
                double lift_y = -3.5 * ft * overlay_scale.value;
                double w = base_r.w * card_sc;
                double h = base_r.h * card_sc;
                frect_t r{base_r.cx() - w * 0.5, base_r.cy() - h * 0.5 + lift_y, w, h};

                // Blend border & opacity smoothly from unselected glass to Material 3 primary accent
                glm::vec4 idle_bdr = pal.glass_border(0.22f);
                glm::vec4 hi_bdr   = glm::vec4(pal.primary.r, pal.primary.g, pal.primary.b, 0.96f);
                glm::vec4 bdr      = idle_bdr * (1.0f - ft) + hi_bdr * ft;
                float bdr_w        = 1.1f + (2.3f - 1.1f) * ft;
                float sh_str       = 0.52f + (0.92f - 0.52f) * ft;
                float sh_pad       = 11.0f + (18.0f - 11.0f) * ft;
                float card_alpha   = oa * (c->minimized ? (0.64f + 0.30f * ft) : (0.80f + 0.20f * ft));
                float corner_r     = static_cast<float>(CARD_CORNER_RADIUS_PX * overlay_scale.value);

                if (c->aux_buf.get_buffer())
                {
                    auto gles_tex = wf::gles_texture_t::from_aux(c->aux_buf);
                    shaders.draw_rounded_texture(
                        data.target, data.damage, gles_tex, r,
                        corner_r, card_alpha, bdr, bdr_w, sh_str, sh_pad,
                        clip_min_x, clip_max_x, clip_fade);
                }
                else
                {
                    // Clean frosted placeholder if a minimized surface has no buffer yet
                    glm::vec4 ph = glm::vec4(pal.surface_container.r, pal.surface_container.g, pal.surface_container.b, 0.85f);
                    shaders.draw_rounded_panel(
                        data.target, data.damage, r,
                        corner_r, card_alpha, ph, bdr, bdr_w, sh_str, sh_pad,
                        clip_min_x, clip_max_x, clip_fade);
                }
            };

            for (int i = 0; i < static_cast<int>(cards.size()); ++i)
            {
                if (i == selected_idx) continue;
                draw_card(i);
            }
            if (selected_idx >= 0 && selected_idx < static_cast<int>(cards.size()))
            {
                draw_card(selected_idx);
            }
        });

        // ---------------------------------------------------------------------
        // PASS 2 (wlroots textures): Compact per-card captions + Bottom emphasized title pill
        // ---------------------------------------------------------------------
        wf::region_t caption_clip_damage = data.damage;
        if (scrollable)
        {
            int cx1 = static_cast<int>(std::ceil(clip_min_x));
            int cx2 = static_cast<int>(std::floor(clip_max_x));
            wf::geometry_t clip_box{cx1, 0, std::max(0, cx2 - cx1), static_cast<int>(std::ceil(screen_h))};
            caption_clip_damage &= wf::region_t{clip_box};
        }

        for (int i = 0; i < static_cast<int>(cards.size()); ++i)
        {
            auto& c = cards[i];
            frect_t slot_s = strip_to_screen(c->slot_rect);
            if (scrollable && (slot_s.x + slot_s.w < clip_min_x || slot_s.x > clip_max_x))
            {
                continue;
            }

            bool is_sel = (i == selected_idx);
            std::string short_lbl = clean_app_label(c->app_id, c->title);
            int max_cap_w = std::max(64, static_cast<int>(c->thumb_rect.w));
            ensure_caption_label(c->caption, short_lbl, 11, max_cap_w, is_sel);

            if (c->caption.tex.get_texture().texture != nullptr)
            {
                double cap_cy = slot_s.y + slot_s.h - (SLOT_PAD_BOTTOM + SLOT_CAPTION_H * 0.5) * overlay_scale.value;
                float edge_a = 1.0f;
                if (scrollable)
                {
                    float dl = std::clamp((static_cast<float>(slot_s.cx()) - clip_min_x) / 36.0f, 0.0f, 1.0f);
                    float dr = std::clamp((clip_max_x - static_cast<float>(slot_s.cx())) / 36.0f, 0.0f, 1.0f);
                    edge_a = std::min(dl, dr);
                }
                draw_texture_centered(
                    data,
                    c->caption.tex.get_texture(),
                    slot_s.cx(),
                    cap_cy,
                    c->caption.logical_w * overlay_scale.value,
                    c->caption.logical_h * overlay_scale.value,
                    oa * edge_a,
                    scrollable ? &caption_clip_damage : nullptr);
            }
        }

        // Bottom emphasized Material Glass pill showing full active window title (+ counter)
        if (selected_idx >= 0 && selected_idx < static_cast<int>(cards.size()))
        {
            const auto& sel = cards[selected_idx];
            std::string full_title = clean_app_label(sel->app_id, sel->title);
            if (sel->minimized)
            {
                full_title += "  ·  Minimized";
            }
            if (cards.size() > 1)
            {
                full_title += "   (" + std::to_string(selected_idx + 1) + "/" + std::to_string(cards.size()) + ")";
            }

            int max_pill_w = std::clamp(static_cast<int>(panel_rect.w - 36.0), 160, 620);
            ensure_pill_label(footer_pill, full_title, 12, max_pill_w, true);

            if (footer_pill.tex.get_texture().texture != nullptr)
            {
                double pill_cy = anim_panel.y + anim_panel.h -
                    (PANEL_PAD_BOTTOM + FOOTER_PILL_H * 0.5) * overlay_scale.value;
                draw_texture_centered(
                    data,
                    footer_pill.tex.get_texture(),
                    anim_panel.cx(),
                    pill_cy,
                    footer_pill.logical_w * overlay_scale.value,
                    footer_pill.logical_h * overlay_scale.value,
                    oa);
            }
        }
    }

    // -------------------------------------------------------------------------
    // Keyboard Interaction
    // -------------------------------------------------------------------------
    void handle_keyboard_key(wf::seat_t *seat, wlr_keyboard_key_event ev) override
    {
        if (state != state_t::PENDING_DELAY && state != state_t::VISIBLE) return;

        // 1. Key RELEASE handling (Alt release commits immediately! Tab/Arrow release stops repeat)
        if (ev.state == WL_KEYBOARD_KEY_STATE_RELEASED)
        {
            if (ev.keycode == repeat_keycode)
            {
                stop_key_repeat();
            }

            bool is_alt_key = (ev.keycode == KEY_LEFTALT || ev.keycode == KEY_RIGHTALT) ||
                (seat && (seat->modifier_from_keycode(ev.keycode) & WLR_MODIFIER_ALT) != 0);

            if (is_alt_key && !ipc_mode)
            {
                commit_selection();
            }
            return;
        }

        if (ev.state != WL_KEYBOARD_KEY_STATE_PRESSED) return;

        uint32_t mods = seat ? seat->get_keyboard_modifiers() : 0;

        switch (ev.keycode)
        {
          case KEY_ESC:
            cancel_selection();
            return;

          case KEY_ENTER:
          case KEY_KPENTER:
          case KEY_SPACE:
            commit_selection();
            return;

          case KEY_TAB:
          {
              // Deduplicate if our global Alt+Tab binding already processed this exact press (< 5ms ago)
              auto now = clock_type::now();
              if (std::chrono::duration<double, std::milli>(now - last_binding_step_tp).count() > 5.0)
              {
                  int delta = (mods & WLR_MODIFIER_SHIFT) ? -1 : 1;
                  step_selection(delta);
                  arm_key_repeat(KEY_TAB, delta);
              }
              return;
          }

          case KEY_RIGHT:
          case KEY_DOWN:
          case KEY_L:
            step_selection(1);
            arm_key_repeat(ev.keycode, 1);
            return;

          case KEY_LEFT:
          case KEY_UP:
          case KEY_H:
            step_selection(-1);
            arm_key_repeat(ev.keycode, -1);
            return;

          default:
            break;
        }

        // Number keys 1..9 jump directly to card 0..8
        if (ev.keycode >= KEY_1 && ev.keycode <= KEY_9)
        {
            int idx = static_cast<int>(ev.keycode - KEY_1);
            if (idx < static_cast<int>(cards.size()))
            {
                select_index_direct(idx);
            }
        }
    }

    // -------------------------------------------------------------------------
    // Pointer & Touch Interaction (only active once overlay is VISIBLE)
    // -------------------------------------------------------------------------
    int hit_test_card(wf::pointf_t pos) const
    {
        if (state != state_t::VISIBLE) return -1;
        frect_t anim_panel = apply_overlay_transform(panel_rect);
        if (!anim_panel.contains(pos.x, pos.y)) return -1;

        for (int i = 0; i < static_cast<int>(cards.size()); ++i)
        {
            frect_t sr = strip_to_screen(cards[i]->slot_rect);
            if (sr.contains(pos.x, pos.y))
            {
                return i;
            }
        }
        return -1;
    }

    void handle_pointer_motion(wf::pointf_t pos, uint32_t) override
    {
        if (state != state_t::VISIBLE) return;

        int hit = hit_test_card(pos);
        if (hit != hovered_idx)
        {
            hovered_idx = hit;
            wf::get_core().set_cursor(hovered_idx >= 0 ? "pointer" : "default");
            output->render->damage_whole();
        }
    }

    void handle_pointer_button(const wlr_pointer_button_event& ev) override
    {
        if (state != state_t::VISIBLE) return;
        if (ev.button != BTN_LEFT || ev.state != WL_POINTER_BUTTON_STATE_PRESSED) return;

        wf::pointf_t pos = output->get_cursor_position();
        int hit = hit_test_card(pos);
        if (hit >= 0)
        {
            selected_idx = hit;
            commit_selection();
            return;
        }

        frect_t anim_panel = apply_overlay_transform(panel_rect);
        if (!anim_panel.contains(pos.x, pos.y))
        {
            cancel_selection();
        }
    }

    void handle_pointer_axis(const wlr_pointer_axis_event& ev) override
    {
        if (state != state_t::VISIBLE) return;
        wheel_acc += ev.delta;
        if (std::abs(wheel_acc) >= 14.0)
        {
            int delta = (wheel_acc > 0.0) ? 1 : -1;
            wheel_acc = 0.0;
            step_selection(delta);
        }
    }

    void handle_touch_down(uint32_t, int finger_id, wf::pointf_t pos) override
    {
        if (finger_id != 0 || state != state_t::VISIBLE) return;
        int hit = hit_test_card(pos);
        if (hit >= 0)
        {
            selected_idx = hit;
            commit_selection();
            return;
        }
        frect_t anim_panel = apply_overlay_transform(panel_rect);
        if (!anim_panel.contains(pos.x, pos.y))
        {
            cancel_selection();
        }
    }
};

// =============================================================================
// switcher_render_node_t implementation
// =============================================================================
wf::geometry_t switcher_render_node_t::get_bounding_box()
{
    if (!owner || !owner->output) return {0, 0, 0, 0};
    return owner->output->get_relative_geometry();
}

namespace
{
class switcher_render_instance_t : public wf::scene::simple_render_instance_t<switcher_render_node_t>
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
            self->owner->prepare_offscreen_buffers();
        }
        simple_render_instance_t::schedule_instructions(instructions, target, damage);
    }

    void render(const wf::scene::render_instruction_t& data) override
    {
        if (self->owner)
        {
            self->owner->render_overlay(data);
        }
    }
};
} // namespace

void switcher_render_node_t::gen_render_instances(
    std::vector<wf::scene::render_instance_uptr>& instances,
    wf::scene::damage_callback push_damage,
    wf::output_t *output)
{
    instances.push_back(std::make_unique<switcher_render_instance_t>(this, push_damage, output));
}

// =============================================================================
// Global Plugin Wrapper (Alt+Tab bindings + IPC endpoints)
// =============================================================================
class material_glass_switcher_plugin : public wf::per_output_plugin_t<switcher_output_t>
{
    wf::shared_data::ref_ptr_t<wf::ipc::method_repository_t> ipc_repo;

    std::shared_ptr<wf::config::option_t<wf::keybinding_t>> next_opt;
    std::shared_ptr<wf::config::option_t<wf::keybinding_t>> prev_opt;
    wf::key_callback on_next_key;
    wf::key_callback on_prev_key;

    switcher_output_t *resolve_output(const wf::json_t& data)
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

    switcher_output_t *active_instance()
    {
        wf::output_t *wo = wf::get_core().seat->get_active_output();
        if (!wo || !output_instance.count(wo)) return nullptr;
        return output_instance[wo].get();
    }

  public:
    void init() override
    {
        wf::per_output_plugin_t<switcher_output_t>::init();

        next_opt = std::make_shared<wf::config::option_t<wf::keybinding_t>>(
            "mg_switcher_next_view",
            wf::keybinding_t{wf::KEYBOARD_MODIFIER_ALT, KEY_TAB});
        prev_opt = std::make_shared<wf::config::option_t<wf::keybinding_t>>(
            "mg_switcher_prev_view",
            wf::keybinding_t{wf::KEYBOARD_MODIFIER_ALT | wf::KEYBOARD_MODIFIER_SHIFT, KEY_TAB});

        on_next_key = [this] (const wf::keybinding_t&) -> bool {
            if (auto *inst = active_instance())
            {
                return inst->trigger(1, false);
            }
            return false;
        };

        on_prev_key = [this] (const wf::keybinding_t&) -> bool {
            if (auto *inst = active_instance())
            {
                return inst->trigger(-1, false);
            }
            return false;
        };

        wf::get_core().bindings->add_key(next_opt, &on_next_key);
        wf::get_core().bindings->add_key(prev_opt, &on_prev_key);

        ipc_repo->register_method("mg-switcher/next", [this] (const wf::json_t& data) {
            if (auto *inst = resolve_output(data))
            {
                inst->trigger(1, true);
                return wf::ipc::json_ok();
            }
            return wf::ipc::json_error("no active output");
        });

        ipc_repo->register_method("mg-switcher/prev", [this] (const wf::json_t& data) {
            if (auto *inst = resolve_output(data))
            {
                inst->trigger(-1, true);
                return wf::ipc::json_ok();
            }
            return wf::ipc::json_error("no active output");
        });

        ipc_repo->register_method("mg-switcher/commit", [this] (const wf::json_t& data) {
            if (auto *inst = resolve_output(data))
            {
                inst->commit_from_ipc();
                return wf::ipc::json_ok();
            }
            return wf::ipc::json_error("no active output");
        });

        ipc_repo->register_method("mg-switcher/cancel", [this] (const wf::json_t& data) {
            if (auto *inst = resolve_output(data))
            {
                inst->cancel_from_ipc();
                return wf::ipc::json_ok();
            }
            return wf::ipc::json_error("no active output");
        });

        ipc_repo->register_method("mg-switcher/status", [this] (const wf::json_t& data) {
            wf::json_t resp = wf::ipc::json_ok();
            if (auto *inst = resolve_output(data))
            {
                inst->cfg.reload_if_changed();
                resp["active"] = (inst->state == switcher_output_t::state_t::PENDING_DELAY ||
                    inst->state == switcher_output_t::state_t::VISIBLE);
                resp["visible"] = (inst->state == switcher_output_t::state_t::VISIBLE);
                resp["overlay_delay_ms"] = inst->cfg.overlay_delay_ms;
                resp["include_minimized"] = inst->cfg.include_minimized;
                resp["all_workspaces"] = inst->cfg.all_workspaces;
            }
            else
            {
                resp["active"] = false;
                resp["visible"] = false;
            }
            return resp;
        });
    }

    void fini() override
    {
        wf::get_core().bindings->rem_binding(&on_next_key);
        wf::get_core().bindings->rem_binding(&on_prev_key);

        ipc_repo->unregister_method("mg-switcher/next");
        ipc_repo->unregister_method("mg-switcher/prev");
        ipc_repo->unregister_method("mg-switcher/commit");
        ipc_repo->unregister_method("mg-switcher/cancel");
        ipc_repo->unregister_method("mg-switcher/status");

        wf::per_output_plugin_t<switcher_output_t>::fini();
    }
};

} // namespace mg_switcher

extern "C"
{
    __attribute__((visibility("default"))) wf::plugin_interface_t *newInstance()
    {
        return new mg_switcher::material_glass_switcher_plugin;
    }
    __attribute__((visibility("default"))) uint32_t getWayfireVersion()
    {
        return WAYFIRE_API_ABI_VERSION;
    }
}
