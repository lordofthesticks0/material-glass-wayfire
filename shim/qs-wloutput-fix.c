/*
 * libqs-wloutput-fix.so — Workaround for Quickshell + Qt 6.11 Wayland reload SIGSEGV.
 *
 * Root cause:
 *   Quickshell's wlr-screencopy backend (WlrScreencopyContext::OutputTransformQuery)
 *   inherits from QtWayland::wl_output and binds a separate wl_output proxy with
 *   OutputTransformQuery* as user_data, sharing QtWayland::wl_output::m_wl_output_listener.
 *   When a new wl_surface maps after ScreencopyView has run (e.g. on any config reload
 *   or PanelWindow visibility toggle), Wayfire sends wl_surface.enter for every wl_output
 *   bound by the client. QtWaylandClient::QWaylandScreen::fromWlOutput() calls
 *   QtWayland::wl_output::fromObject(), matches m_wl_output_listener, and subtracts 0x10
 *   to cast the object to QWaylandScreen*, crashing in QWaylandSurface::oldestEnteredScreen()
 *   -> QPlatformScreen::screen().
 *
 * Fix:
 *   Chained behind Quickshell's own safederef wl_proxy_get_listener hook via RTLD_NEXT.
 *   Only active when /proc/self/exe is quickshell. Whenever wl_proxy_get_listener()
 *   returns QtWayland::wl_output::m_wl_output_listener, verifies that the C++ vtable
 *   pointer of the proxy's user_data lives inside libQt6WaylandClient.so (i.e. is an
 *   actual QWaylandScreen). Returns NULL for foreign subclasses like OutputTransformQuery
 *   so Qt ignores them on wl_surface.enter while libwayland-client continues dispatching
 *   wl_output events to OutputTransformQuery normally.
 */

#define _GNU_SOURCE
#include <dlfcn.h>
#include <pthread.h>
#include <stddef.h>
#include <string.h>
#include <unistd.h>

struct wl_proxy;

typedef const void *(*get_listener_fn)(const struct wl_proxy *);
typedef void *(*get_user_data_fn)(struct wl_proxy *);

static get_listener_fn real_get_listener = NULL;
static get_user_data_fn real_get_user_data = NULL;
static const void *qt_wl_output_listener = NULL;
static void *qt_wayland_fbase = NULL;
static int is_quickshell = 0;
static pthread_once_t init_once = PTHREAD_ONCE_INIT;

static void init_symbols(void) {
    real_get_listener = (get_listener_fn)dlsym(RTLD_NEXT, "wl_proxy_get_listener");
    real_get_user_data = (get_user_data_fn)dlsym(RTLD_NEXT, "wl_proxy_get_user_data");

    char exe[512];
    ssize_t n = readlink("/proc/self/exe", exe, sizeof(exe) - 1);
    if (n > 0) {
        exe[n] = '\0';
        const char *base = strrchr(exe, '/');
        base = base ? base + 1 : exe;
        if (strcmp(base, "quickshell") == 0) {
            is_quickshell = 1;
        }
    }
    if (!is_quickshell) {
        return;
    }

    const void *sym = dlsym(RTLD_DEFAULT, "_ZN9QtWayland9wl_output20m_wl_output_listenerE");
    if (sym) {
        Dl_info info;
        if (dladdr(sym, &info) && info.dli_fbase) {
            qt_wl_output_listener = sym;
            qt_wayland_fbase = info.dli_fbase;
        }
    }
}

const void *wl_proxy_get_listener(const struct wl_proxy *proxy) {
    pthread_once(&init_once, init_symbols);
    if (!proxy || !real_get_listener) {
        return NULL;
    }

    const void *listener = real_get_listener(proxy);
    if (is_quickshell && listener && qt_wl_output_listener &&
        listener == qt_wl_output_listener && real_get_user_data) {
        void *ud = real_get_user_data((struct wl_proxy *)proxy);
        if (ud) {
            void *vptr = *(void **)ud;
            Dl_info vinfo;
            if (!vptr || !dladdr(vptr, &vinfo) || vinfo.dli_fbase != qt_wayland_fbase) {
                return NULL;
            }
        }
    }

    return listener;
}
