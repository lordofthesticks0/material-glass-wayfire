#include "protocol.hpp"
#include "shader.hpp"

#include <algorithm>
#include <cerrno>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstring>
#include <fcntl.h>
#include <map>
#include <memory>
#include <set>
#include <string>
#include <sys/socket.h>
#include <sys/stat.h>
#include <sys/un.h>
#include <unistd.h>
#include <vector>

#include <wayland-server.h>
#include <wayfire/core.hpp>
#include <wayfire/debug.hpp>
#include <wayfire/geometry.hpp>
#include <wayfire/nonstd/json.hpp>
#include <wayfire/opengl.hpp>
#include <wayfire/output-layout.hpp>
#include <wayfire/output.hpp>
#include <wayfire/plugin.hpp>
#include <wayfire/plugins/common/shared-core-data.hpp>
#include <wayfire/plugins/ipc/ipc-helpers.hpp>
#include <wayfire/plugins/ipc/ipc-method-repository.hpp>
#include <wayfire/render-manager.hpp>
#include <wayfire/render.hpp>
#include <wayfire/scene-operations.hpp>
#include <wayfire/scene-render.hpp>
#include <wayfire/scene.hpp>
#include <wayfire/signal-definitions.hpp>
#include <wayfire/view-transform.hpp>
#include <wayfire/view.hpp>

// Layer-shell views in Wayfire have VIEW_ROLE_DESKTOP_ENVIRONMENT and expose their
// zwlr_layer_surface_v1 namespace via view->get_app_id().

namespace mg_glass
{

static constexpr const char *TRANSFORMER_NAME = "mg-glass-backdrop";

static bool is_managed_namespace(const std::string& ns)
{
    return ns == "material-glass-bar" ||
           ns == "material-glass-dock" ||
           ns == "material-glass-popover" ||
           ns == "material-glass-widget";
}

static std::string extract_view_namespace(wayfire_view view)
{
    if (!view) return "";
    if (view->role == wf::VIEW_ROLE_DESKTOP_ENVIRONMENT)
    {
        return view->get_app_id();
    }
    return "";
}

static wf::geometry_t expand_box(const wf::geometry_t& b, int margin)
{
    if (b.width <= 0 || b.height <= 0) return {0, 0, 0, 0};
    return {
        b.x - margin,
        b.y - margin,
        b.width + margin * 2,
        b.height + margin * 2,
    };
}

static wf::region_t expand_region(const wf::region_t& r, int margin)
{
    wf::region_t out;
    if (margin <= 0)
    {
        return r;
    }
    for (const auto& box : r)
    {
        wlr_box b = wlr_box_from_pixman_box(box);
        out |= expand_box(b, margin);
    }
    return out;
}

struct surface_key_t
{
    std::string output;
    std::string ns;

    bool operator<(const surface_key_t& o) const
    {
        if (output != o.output) return output < o.output;
        return ns < o.ns;
    }
};

struct surface_cards_t
{
    int owner_fd = -1;
    std::vector<card_params_t> cards;
    wf::region_t draw_region;
};

class mg_glass_plugin_t;

// =============================================================================
// Custom Wayfire View Transformer Node: draws live Liquid Glass strictly BEFORE
// the Quickshell view's transparent foreground surface is composited on top.
// =============================================================================
class glass_transformer_node_t : public wf::scene::transformer_base_node_t
{
  public:
    mg_glass_plugin_t *plugin = nullptr;
    std::weak_ptr<wf::view_interface_t> view;
    std::string output_name;
    std::string ns;

    glass_transformer_node_t(
        mg_glass_plugin_t *p,
        wayfire_view v,
        std::string out_name,
        std::string layer_ns)
        : transformer_base_node_t(false)
        , plugin(p)
        , view(v->weak_from_this())
        , output_name(std::move(out_name))
        , ns(std::move(layer_ns))
    {}

    std::string stringify() const override
    {
        return "mg-glass(" + output_name + ":" + ns + ")";
    }

    wf::geometry_t get_bounding_box() override;

    void gen_render_instances(
        std::vector<wf::scene::render_instance_uptr>& instances,
        wf::scene::damage_callback push_damage,
        wf::output_t *shown_on) override;
};

class glass_render_instance_t : public wf::scene::transformer_render_instance_t<glass_transformer_node_t>
{
  public:
    using transformer_render_instance_t::transformer_render_instance_t;

    void schedule_instructions(
        std::vector<wf::scene::render_instruction_t>& instructions,
        const wf::render_target_t& target,
        wf::region_t& damage) override;

    void render(const wf::scene::render_instruction_t& data) override;

    wf::scene::direct_scanout try_scanout(wf::output_t *output) override;
};

// =============================================================================
// Global mg-glass Wayfire Plugin
// =============================================================================
class mg_glass_plugin_t : public wf::plugin_interface_t
{
  public:
    liquid_glass_renderer_t renderer;

    // Surface cards registry keyed by (output_name, layer_namespace)
    std::map<surface_key_t, surface_cards_t> surface_cards;

    // Attached view transformers
    struct attached_view_t
    {
        std::weak_ptr<wf::view_interface_t> view;
        std::shared_ptr<glass_transformer_node_t> node;
        std::string output_name;
        std::string ns;
    };
    std::map<wf::view_interface_t*, attached_view_t> attached_views;

    // UNIX domain socket server state
    std::string sock_path;
    int listen_fd = -1;
    wl_event_source *listen_src = nullptr;

    struct client_conn_t
    {
        int fd = -1;
        wl_event_source *src = nullptr;
        std::string rx_buf;
    };
    std::map<int, std::unique_ptr<client_conn_t>> clients;

    // Telemetry counters for diagnostics & idle-GPU verification
    uint64_t total_glass_draws = 0;
    uint64_t total_passes_with_glass = 0;

    wf::shared_data::ref_ptr_t<wf::ipc::method_repository_t> ipc_repo;

    wf::signal::connection_t<wf::view_mapped_signal> on_view_mapped;
    wf::signal::connection_t<wf::view_unmapped_signal> on_view_unmapped;
    wf::signal::connection_t<wf::output_pre_remove_signal> on_output_removed;
    wf::signal::connection_t<wf::render_pass_begin_signal> on_render_pass_begin;

    void init() override
    {
        setup_socket();

        on_view_mapped = [this](wf::view_mapped_signal *ev) {
            if (ev && ev->view)
            {
                try_attach_view(ev->view);
            }
        };
        on_view_unmapped = [this](wf::view_unmapped_signal *ev) {
            if (ev && ev->view)
            {
                detach_view(ev->view.get());
            }
        };
        on_output_removed = [this](wf::output_pre_remove_signal *ev) {
            if (!ev || !ev->output) return;
            std::string oname = ev->output->to_string();
            for (auto it = attached_views.begin(); it != attached_views.end(); )
            {
                if (it->second.output_name == oname)
                {
                    if (auto v = it->second.view.lock())
                    {
                        v->get_transformed_node()->rem_transformer(TRANSFORMER_NAME);
                    }
                    it = attached_views.erase(it);
                }
                else
                {
                    ++it;
                }
            }
        };
        on_render_pass_begin = [this](wf::render_pass_begin_signal *ev) {
            if (ev)
            {
                handle_render_pass_begin(ev->pass, ev->damage);
            }
        };

        wf::get_core().connect(&on_view_mapped);
        wf::get_core().connect(&on_view_unmapped);
        wf::get_core().output_layout->connect(&on_output_removed);
        wf::get_core().connect(&on_render_pass_begin);

        // Attach to any already-mapped Quickshell layer surfaces
        for (auto v : wf::get_core().get_all_views())
        {
            if (v && v->is_mapped())
            {
                try_attach_view(v);
            }
        }

        // Register diagnostic IPC method: wf-ipc / mg-glass/status
        ipc_repo->register_method("mg-glass/status", [this](const wf::json_t&) {
            wf::json_t res = wf::ipc::json_ok();
            res["socket"] = sock_path;
            res["clients"] = static_cast<int>(clients.size());
            res["attached_views"] = static_cast<int>(attached_views.size());
            res["glass_draws"] = total_glass_draws;
            res["passes_with_glass"] = total_passes_with_glass;

            wf::json_t surfs = wf::json_t::array();
            for (const auto& [key, sc] : surface_cards)
            {
                wf::json_t item;
                item["output"] = key.output;
                item["namespace"] = key.ns;
                item["cards"] = static_cast<int>(sc.cards.size());
                surfs.append(item);
            }
            res["surfaces"] = surfs;

            wf::json_t views = wf::json_t::array();
            for (const auto& [ptr, av] : attached_views)
            {
                wf::json_t item;
                item["output"] = av.output_name;
                item["namespace"] = av.ns;
                views.append(item);
            }
            res["views"] = views;
            return res;
        });

        LOGI("mg-glass: initialized on ", sock_path, " (attached ", attached_views.size(), " surfaces)");
    }

    void fini() override
    {
        ipc_repo->unregister_method("mg-glass/status");

        on_view_mapped.disconnect();
        on_view_unmapped.disconnect();
        on_output_removed.disconnect();
        on_render_pass_begin.disconnect();

        // Detach all transformers cleanly and damage outputs so fallback renders cleanly
        for (auto& [ptr, av] : attached_views)
        {
            if (auto v = av.view.lock())
            {
                v->get_transformed_node()->rem_transformer(TRANSFORMER_NAME);
                v->damage();
            }
        }
        attached_views.clear();

        // Close all client sockets (causes Quickshell GlassBridge.connected -> false immediately)
        for (auto& [fd, c] : clients)
        {
            if (c->src) wl_event_source_remove(c->src);
            if (c->fd >= 0) ::close(c->fd);
        }
        clients.clear();
        surface_cards.clear();

        if (listen_src)
        {
            wl_event_source_remove(listen_src);
            listen_src = nullptr;
        }
        if (listen_fd >= 0)
        {
            ::close(listen_fd);
            listen_fd = -1;
        }
        if (!sock_path.empty())
        {
            ::unlink(sock_path.c_str());
        }

        renderer.free_resources();

        // Damage all outputs once on unload
        for (auto *o : wf::get_core().output_layout->get_outputs())
        {
            if (o && o->render)
            {
                o->render->damage_whole_idle();
            }
        }
        LOGI("mg-glass: unloaded cleanly");
    }

    // -------------------------------------------------------------------------
    // Surface Card Queries & Damage Helpers
    // -------------------------------------------------------------------------
    const surface_cards_t *get_surface_cards(const std::string& output_name, const std::string& ns) const
    {
        auto it = surface_cards.find({output_name, ns});
        if (it == surface_cards.end() || it->second.cards.empty())
        {
            return nullptr;
        }
        return &it->second;
    }

    void damage_output_region(const std::string& output_name, const wf::region_t& reg)
    {
        if (reg.empty()) return;
        for (auto *o : wf::get_core().output_layout->get_outputs())
        {
            if (o && o->render && (output_name.empty() || o->to_string() == output_name))
            {
                o->render->damage(reg);
            }
        }
    }

    // Two-way exterior-to-card & card-to-exterior damage propagation BEFORE schedule_instructions.
    // Guarantees:
    // 1. 0 extra work when output damage does not touch any active card's optical margin.
    // 2. When content strictly OUTSIDE a card changes (e.g. TopBar clock ticks above Calendar popover),
    //    the affected reflection band inside the card AND the sampling footprint below it are damaged.
    // 3. Cascaded layers (Top -> Overlay) propagate in 2 passes so both layers stay consistent.
    void handle_render_pass_begin(wf::render_pass_t& pass, wf::region_t& damage)
    {
        if (damage.empty() || surface_cards.empty())
        {
            return;
        }

        const auto target = pass.get_target();
        wf::output_t *matched_out = nullptr;
        for (auto *o : wf::get_core().output_layout->get_outputs())
        {
            if (!o || !o->render) continue;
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

        const std::string out_name = matched_out->to_string();
        const wf::geometry_t out_box = target.geometry;

        // Collect active cards on this output (only for surfaces that actually have a mapped view attached)
        std::vector<const card_params_t*> active_cards;
        for (const auto& [ptr, av] : attached_views)
        {
            if (av.output_name != out_name) continue;
            auto v = av.view.lock();
            if (!v || !v->is_mapped()) continue;
            const auto *sc = get_surface_cards(av.output_name, av.ns);
            if (!sc) continue;
            for (const auto& c : sc->cards)
            {
                if (c.w >= 1.0f && c.h >= 1.0f && c.opacity > 0.001f)
                {
                    active_cards.push_back(&c);
                }
            }
        }

        if (active_cards.empty())
        {
            return;
        }

        // 2 passes handle Top -> Overlay cascade (e.g. moving window -> TopBar -> Overlay popover)
        for (int iter = 0; iter < 2; ++iter)
        {
            wf::region_t extra;
            for (const card_params_t *c : active_cards)
            {
                const int margin = c->optical_margin();
                const wf::geometry_t gbox = c->glass_bbox();
                const wf::geometry_t dbox = c->draw_bbox();
                const wf::geometry_t reach_box = expand_box(gbox, margin);

                wf::region_t hit = damage & reach_box;
                if (hit.empty())
                {
                    continue;
                }

                // Exterior-to-card propagation: pixels inside the card within `margin` of `hit`
                // can change their bezel refraction, frost blur, or 56px curved mirror.
                wf::region_t card_dirty = (expand_region(hit, margin) & gbox) | (damage & dbox);
                if (card_dirty.empty())
                {
                    continue;
                }

                // Card-to-exterior framebuffer validity: ensure underlying framebuffer has fresh
                // pixels across the entire sampling neighborhood of `card_dirty`.
                wf::region_t sample_needed = expand_region(card_dirty, margin) & out_box;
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

    // -------------------------------------------------------------------------
    // View Matching & Transformer Attachment
    // -------------------------------------------------------------------------
    void try_attach_view(wayfire_view view)
    {
        if (!view || !view->get_output()) return;
        std::string ns = extract_view_namespace(view);
        if (!is_managed_namespace(ns)) return;

        auto *raw = view.get();
        if (attached_views.count(raw))
        {
            return;
        }

        std::string out_name = view->get_output()->to_string();
        auto node = std::make_shared<glass_transformer_node_t>(this, view, out_name, ns);
        view->get_transformed_node()->add_transformer(node, wf::TRANSFORMER_BLUR, TRANSFORMER_NAME);

        attached_views[raw] = attached_view_t{
            .view = view->weak_from_this(),
            .node = node,
            .output_name = out_name,
            .ns = ns,
        };

        // If cards were already sent before view mapped, damage now
        if (const auto *sc = get_surface_cards(out_name, ns))
        {
            damage_output_region(out_name, sc->draw_region);
        }
    }

    void detach_view(wf::view_interface_t *raw)
    {
        auto it = attached_views.find(raw);
        if (it == attached_views.end()) return;
        if (auto v = it->second.view.lock())
        {
            v->get_transformed_node()->rem_transformer(TRANSFORMER_NAME);
        }
        attached_views.erase(it);
    }

    // -------------------------------------------------------------------------
    // UNIX Domain Socket Server (integrated on Wayfire's wl_event_loop)
    // -------------------------------------------------------------------------
    void setup_socket()
    {
        sock_path = default_socket_path();
        ::unlink(sock_path.c_str());

        listen_fd = ::socket(AF_UNIX, SOCK_STREAM | SOCK_NONBLOCK | SOCK_CLOEXEC, 0);
        if (listen_fd < 0)
        {
            LOGE("mg-glass: socket() failed: ", std::strerror(errno));
            return;
        }

        struct sockaddr_un addr{};
        addr.sun_family = AF_UNIX;
        if (sock_path.size() >= sizeof(addr.sun_path))
        {
            LOGE("mg-glass: socket path too long: ", sock_path);
            ::close(listen_fd);
            listen_fd = -1;
            return;
        }
        std::strncpy(addr.sun_path, sock_path.c_str(), sizeof(addr.sun_path) - 1);

        if (::bind(listen_fd, reinterpret_cast<struct sockaddr*>(&addr), sizeof(addr)) < 0)
        {
            LOGE("mg-glass: bind(", sock_path, ") failed: ", std::strerror(errno));
            ::close(listen_fd);
            listen_fd = -1;
            return;
        }
        ::chmod(sock_path.c_str(), 0600);

        if (::listen(listen_fd, 8) < 0)
        {
            LOGE("mg-glass: listen() failed: ", std::strerror(errno));
            ::close(listen_fd);
            listen_fd = -1;
            return;
        }

        listen_src = wl_event_loop_add_fd(
            wf::get_core().ev_loop,
            listen_fd,
            WL_EVENT_READABLE,
            &mg_glass_plugin_t::on_listen_readable,
            this);
    }

    static int on_listen_readable(int fd, uint32_t mask, void *data)
    {
        auto *self = static_cast<mg_glass_plugin_t*>(data);
        if (!(mask & WL_EVENT_READABLE)) return 0;

        while (true)
        {
            int cfd = ::accept4(fd, nullptr, nullptr, SOCK_NONBLOCK | SOCK_CLOEXEC);
            if (cfd < 0)
            {
                if (errno == EAGAIN || errno == EWOULDBLOCK) break;
                break;
            }
            auto conn = std::make_unique<client_conn_t>();
            conn->fd = cfd;
            conn->src = wl_event_loop_add_fd(
                wf::get_core().ev_loop,
                cfd,
                WL_EVENT_READABLE | WL_EVENT_HANGUP | WL_EVENT_ERROR,
                &mg_glass_plugin_t::on_client_event,
                self);
            self->clients[cfd] = std::move(conn);

            // Send immediate hello greeting so GlassBridge confirms protocol version
            const char *hello = "{\"type\":\"hello\",\"version\":1}\n";
            (void)::send(cfd, hello, std::strlen(hello), MSG_NOSIGNAL);

            // Re-scan views in case Quickshell mapped surfaces right before connecting
            for (auto v : wf::get_core().get_all_views())
            {
                if (v && v->is_mapped())
                {
                    self->try_attach_view(v);
                }
            }
        }
        return 0;
    }

    static int on_client_event(int fd, uint32_t mask, void *data)
    {
        auto *self = static_cast<mg_glass_plugin_t*>(data);
        auto it = self->clients.find(fd);
        if (it == self->clients.end()) return 0;

        bool disconnect = (mask & (WL_EVENT_HANGUP | WL_EVENT_ERROR)) != 0;

        if (mask & WL_EVENT_READABLE)
        {
            char buf[16384];
            while (true)
            {
                ssize_t n = ::recv(fd, buf, sizeof(buf), 0);
                if (n > 0)
                {
                    it->second->rx_buf.append(buf, static_cast<size_t>(n));
                    // Guard against runaway memory from malformed clients
                    if (it->second->rx_buf.size() > 4 * 1024 * 1024)
                    {
                        disconnect = true;
                        break;
                    }
                }
                else if (n == 0)
                {
                    disconnect = true;
                    break;
                }
                else
                {
                    if (errno == EAGAIN || errno == EWOULDBLOCK) break;
                    disconnect = true;
                    break;
                }
            }

            // Process complete newline-delimited JSON messages
            auto& rx = it->second->rx_buf;
            size_t pos = 0;
            while (true)
            {
                size_t nl = rx.find('\n', pos);
                if (nl == std::string::npos) break;
                std::string_view line(rx.data() + pos, nl - pos);
                if (!line.empty() && line.back() == '\r')
                {
                    line.remove_suffix(1);
                }
                if (!line.empty())
                {
                    self->handle_client_message(fd, line);
                }
                pos = nl + 1;
            }
            if (pos > 0)
            {
                rx.erase(0, pos);
            }
        }

        if (disconnect)
        {
            self->disconnect_client(fd);
        }
        return 0;
    }

    void disconnect_client(int fd)
    {
        auto it = clients.find(fd);
        if (it != clients.end())
        {
            if (it->second->src) wl_event_source_remove(it->second->src);
            if (it->second->fd >= 0) ::close(it->second->fd);
            clients.erase(it);
        }

        // Immediately clear all cards owned by this client and damage old regions (zero ghost glass!)
        for (auto sit = surface_cards.begin(); sit != surface_cards.end(); )
        {
            if (sit->second.owner_fd == fd)
            {
                wf::region_t old_reg = sit->second.draw_region;
                std::string out_name = sit->first.output;
                sit = surface_cards.erase(sit);
                damage_output_region(out_name, old_reg);
            }
            else
            {
                ++sit;
            }
        }
    }

    // -------------------------------------------------------------------------
    // JSON Protocol Decoder
    // -------------------------------------------------------------------------
    static float jnum(const wf::json_reference_t& obj, const char *key, float fallback)
    {
        if (!obj.is_object() || !obj.has_member(key)) return fallback;
        auto v = obj[key];
        if (v.is_double()) return static_cast<float>(v.as_double());
        if (v.is_int64()) return static_cast<float>(v.as_int64());
        if (v.is_int()) return static_cast<float>(v.as_int());
        return fallback;
    }

    static bool jbool(const wf::json_reference_t& obj, const char *key, bool fallback)
    {
        if (!obj.is_object() || !obj.has_member(key)) return fallback;
        auto v = obj[key];
        if (v.is_bool()) return v.as_bool();
        if (v.is_int()) return v.as_int() != 0;
        return fallback;
    }

    static glm::vec4 jvec4(const wf::json_reference_t& obj, const char *key, const glm::vec4& fallback)
    {
        if (!obj.is_object() || !obj.has_member(key)) return fallback;
        auto a = obj[key];
        if (!a.is_array() || a.size() < 4) return fallback;
        auto elem = [&](size_t i, float fb) -> float {
            auto v = a[i];
            if (v.is_double()) return static_cast<float>(v.as_double());
            if (v.is_int64()) return static_cast<float>(v.as_int64());
            if (v.is_int()) return static_cast<float>(v.as_int());
            return fb;
        };
        return glm::vec4(elem(0, fallback.x), elem(1, fallback.y), elem(2, fallback.z), elem(3, fallback.w));
    }

    static card_params_t decode_card(const wf::json_reference_t& j)
    {
        card_params_t c;
        c.id = static_cast<uint32_t>(std::max(0.0f, jnum(j, "id", 0.0f)));
        c.x = jnum(j, "x", 0.0f);
        c.y = jnum(j, "y", 0.0f);
        c.w = jnum(j, "w", 0.0f);
        c.h = jnum(j, "h", 0.0f);
        c.opacity = std::clamp(jnum(j, "opacity", 1.0f), 0.0f, 1.0f);
        c.corner_radius = std::max(0.0f, jnum(j, "radius", 16.0f));
        c.squircle_smooth = std::clamp(jnum(j, "squircleSmooth", 1.0f), 0.0f, 1.0f);
        c.pad_px = std::max(0.0f, jnum(j, "padPx", 4.0f));
        c.bar_mode = jbool(j, "barMode", false);
        c.high_quality_frost = jbool(j, "highQualityFrost", false);

        c.tint_color = jvec4(j, "tintColor", c.tint_color);
        c.mode_params = jvec4(j, "modeParams", c.mode_params);
        c.face_tone = jvec4(j, "faceTone", c.face_tone);
        c.face_bend = jvec4(j, "faceBend", c.face_bend);
        c.face_light = jvec4(j, "faceLight", c.face_light);
        c.frost_params = jvec4(j, "frostParams", c.frost_params);
        c.liquid_light = jvec4(j, "liquidLight", c.liquid_light);
        c.liquid_extra = jvec4(j, "liquidExtra", c.liquid_extra);
        c.mirror_params = jvec4(j, "mirrorParams", c.mirror_params);
        c.aim_params = jvec4(j, "aimParams", c.aim_params);
        c.press_glow = jvec4(j, "pressGlow", c.press_glow);
        c.press_light = jvec4(j, "pressLight", c.press_light);
        c.light_tint = jvec4(j, "lightTint", c.light_tint);
        c.accent_rim = jvec4(j, "accentRim", c.accent_rim);
        c.shadow_params = jvec4(j, "shadowParams", c.shadow_params);
        return c;
    }

    void handle_client_message(int fd, std::string_view line)
    {
        wf::json_t msg;
        if (wf::json_t::parse_string(line, msg).has_value() || !msg.is_object())
        {
            return;
        }
        if (!msg.has_member("type") || !msg["type"].is_string())
        {
            return;
        }

        const std::string type = msg["type"].as_string();
        if (type == "ping")
        {
            const char *pong = "{\"type\":\"pong\"}\n";
            (void)::send(fd, pong, std::strlen(pong), MSG_NOSIGNAL);
            return;
        }

        if (type == "clear_all")
        {
            for (auto sit = surface_cards.begin(); sit != surface_cards.end(); )
            {
                if (sit->second.owner_fd == fd)
                {
                    wf::region_t old_reg = sit->second.draw_region;
                    std::string out_name = sit->first.output;
                    sit = surface_cards.erase(sit);
                    damage_output_region(out_name, old_reg);
                }
                else
                {
                    ++sit;
                }
            }
            return;
        }

        if (type == "clear_surface")
        {
            std::string out_name = msg.has_member("output") && msg["output"].is_string()
                ? msg["output"].as_string() : "";
            std::string ns = msg.has_member("namespace") && msg["namespace"].is_string()
                ? msg["namespace"].as_string() : "";
            auto it = surface_cards.find({out_name, ns});
            if (it != surface_cards.end())
            {
                wf::region_t old_reg = it->second.draw_region;
                surface_cards.erase(it);
                damage_output_region(out_name, old_reg);
            }
            return;
        }

        if (type == "set_surface_cards")
        {
            std::string out_name = msg.has_member("output") && msg["output"].is_string()
                ? msg["output"].as_string() : "";
            std::string ns = msg.has_member("namespace") && msg["namespace"].is_string()
                ? msg["namespace"].as_string() : "";
            if (ns.empty()) return;

            // If client didn't know output name, resolve first output
            if (out_name.empty())
            {
                auto outs = wf::get_core().output_layout->get_outputs();
                if (!outs.empty() && outs[0])
                {
                    out_name = outs[0]->to_string();
                }
            }

            surface_key_t key{out_name, ns};
            wf::region_t dirty;
            auto old_it = surface_cards.find(key);
            if (old_it != surface_cards.end())
            {
                dirty |= old_it->second.draw_region;
            }

            surface_cards_t next;
            next.owner_fd = fd;
            if (msg.has_member("cards") && msg["cards"].is_array())
            {
                auto arr = msg["cards"];
                size_t n = arr.size();
                next.cards.reserve(n);
                for (size_t i = 0; i < n; ++i)
                {
                    if (!arr[i].is_object()) continue;
                    card_params_t c = decode_card(arr[i]);
                    wf::geometry_t db = c.draw_bbox();
                    if (db.width > 0 && db.height > 0)
                    {
                        next.draw_region |= db;
                        next.cards.push_back(std::move(c));
                    }
                }
            }

            dirty |= next.draw_region;
            if (next.cards.empty())
            {
                surface_cards.erase(key);
            }
            else
            {
                surface_cards[key] = std::move(next);
            }

            // Ensure any matching mapped views are attached (in case namespace arrived late)
            for (auto v : wf::get_core().get_all_views())
            {
                if (v && v->is_mapped())
                {
                    try_attach_view(v);
                }
            }

            damage_output_region(out_name, dirty);
        }
    }
};

// =============================================================================
// Transformer Node & Render Instance Methods
// =============================================================================
wf::geometry_t glass_transformer_node_t::get_bounding_box()
{
    wf::geometry_t bbox = get_children_bounding_box();
    if (!plugin) return bbox;
    if (const auto *sc = plugin->get_surface_cards(output_name, ns))
    {
        if (!sc->draw_region.empty())
        {
            wf::region_t u = sc->draw_region;
            if (bbox.width > 0 && bbox.height > 0)
            {
                u |= bbox;
            }
            auto ext = u.get_extents();
            return {ext.x1, ext.y1, ext.x2 - ext.x1, ext.y2 - ext.y1};
        }
    }
    return bbox;
}

void glass_transformer_node_t::gen_render_instances(
    std::vector<wf::scene::render_instance_uptr>& instances,
    wf::scene::damage_callback push_damage,
    wf::output_t *shown_on)
{
    instances.push_back(std::make_unique<glass_render_instance_t>(this, push_damage, shown_on));
}

void glass_render_instance_t::schedule_instructions(
    std::vector<wf::scene::render_instruction_t>& instructions,
    const wf::render_target_t& target,
    wf::region_t& damage)
{
    // 1. Push foreground view children FIRST.
    // Wayfire executes render_instruction_t in REVERSE order (rbegin() -> rend()),
    // so pushing children first ensures the Quickshell foreground (text, icons, buttons)
    // renders STRICTLY AFTER our Liquid Glass backdrop pass!
    // Pass a copy of damage so transparent Quickshell layers never suppress underlying redraws.
    wf::region_t child_damage = damage;
    for (auto& ch : this->children)
    {
        ch->schedule_instructions(instructions, target, child_damage);
    }

    // 2. Push our live Liquid Glass backdrop pass SECOND (executes BEFORE children,
    //    strictly AFTER all layers underneath have painted into `target`).
    if (!self->plugin || damage.empty())
    {
        return;
    }

    const auto *sc = self->plugin->get_surface_cards(self->output_name, self->ns);
    if (!sc || sc->draw_region.empty())
    {
        return;
    }

    wf::region_t glass_dmg = damage & sc->draw_region;
    if (!glass_dmg.empty())
    {
        instructions.push_back(wf::scene::render_instruction_t{
            .instance = this,
            .target = target,
            .damage = std::move(glass_dmg),
        });
    }
}

void glass_render_instance_t::render(const wf::scene::render_instruction_t& data)
{
    if (!self->plugin || data.damage.empty())
    {
        return;
    }

    const auto *sc = self->plugin->get_surface_cards(self->output_name, self->ns);
    if (!sc || sc->cards.empty())
    {
        return;
    }

    bool drew_any = false;
    data.pass->custom_gles_subpass([&] {
        for (const auto& card : sc->cards)
        {
            wf::geometry_t db = card.draw_bbox();
            if ((data.damage & db).empty())
            {
                continue;
            }
            self->plugin->renderer.draw_card_from_target(data.target, data.damage, card);
            ++self->plugin->total_glass_draws;
            drew_any = true;
        }
    });

    if (drew_any)
    {
        ++self->plugin->total_passes_with_glass;
    }
}

wf::scene::direct_scanout glass_render_instance_t::try_scanout(wf::output_t *output)
{
    // If this surface currently has active glass cards, prevent direct scanout bypass;
    // otherwise (e.g. idle OverlayHost with no open popovers), allow direct scanout!
    if (self->plugin && self->plugin->get_surface_cards(self->output_name, self->ns) != nullptr)
    {
        return wf::scene::direct_scanout::OCCLUSION;
    }
    return wf::scene::try_scanout_from_list(this->children, output);
}

} // namespace mg_glass

extern "C"
{
    __attribute__((visibility("default"))) wf::plugin_interface_t *newInstance()
    {
        return new mg_glass::mg_glass_plugin_t;
    }
    __attribute__((visibility("default"))) uint32_t getWayfireVersion()
    {
        return WAYFIRE_API_ABI_VERSION;
    }
}
