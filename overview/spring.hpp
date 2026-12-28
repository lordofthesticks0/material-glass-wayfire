#pragma once

#include <algorithm>
#include <cmath>

namespace mg_overview
{

struct frect_t
{
    double x = 0.0;
    double y = 0.0;
    double w = 0.0;
    double h = 0.0;

    bool contains(double px, double py) const
    {
        return px >= x && px <= (x + w) && py >= y && py <= (y + h);
    }

    double cx() const { return x + w * 0.5; }
    double cy() const { return y + h * 0.5; }
};

struct spring_params_t
{
    double omega = 18.0; // natural angular frequency (rad/s)
    double zeta  = 0.62; // damping ratio (< 1.0 = underdamped bouncy overshoot)
};

// Analytical closed-form damped harmonic oscillator (matches GlassPhysics.qml).
// Unconditionally stable for any dt and settles cleanly to target with zero drift.
struct spring_t
{
    double value  = 0.0;
    double vel    = 0.0;
    double target = 0.0;

    spring_t() = default;
    explicit spring_t(double initial) : value(initial), vel(0.0), target(initial) {}

    void snap(double v)
    {
        value  = v;
        target = v;
        vel    = 0.0;
    }

    void set_target(double t)
    {
        target = t;
    }

    bool is_settled(double eps = 1e-3) const
    {
        double sc = std::max(1.0, std::abs(target));
        return std::abs(value - target) < eps * sc && std::abs(vel) < (eps * 10.0) * sc;
    }

    // Returns true while still moving, false once settled.
    bool step(double dt, const spring_params_t& p, double eps = 5e-4)
    {
        double h = std::clamp(dt, 0.0005, 0.045);
        double d = value - target;
        double omega = p.omega;
        double zeta  = p.zeta;

        if (zeta >= 0.9995)
        {
            double b = vel + omega * d;
            double e = std::exp(-omega * h);
            value = target + (d + b * h) * e;
            vel   = (vel - omega * b * h) * e;
        }
        else
        {
            double wd = omega * std::sqrt(1.0 - zeta * zeta);
            double b  = (vel + zeta * omega * d) / wd;
            double e  = std::exp(-zeta * omega * h);
            double c  = std::cos(wd * h);
            double sn = std::sin(wd * h);
            double x  = (d * c + b * sn) * e;
            value = target + x;
            vel   = e * wd * (b * c - d * sn) - zeta * omega * x;
        }

        double sc = std::max(1.0, std::abs(target));
        if (std::abs(value - target) < eps * sc && std::abs(vel) < (eps * 12.0) * sc)
        {
            value = target;
            vel   = 0.0;
            return false;
        }
        return true;
    }
};

struct spring_rect_t
{
    spring_t cx, cy, w, h;

    void snap(const frect_t& r)
    {
        cx.snap(r.x + r.w * 0.5);
        cy.snap(r.y + r.h * 0.5);
        w.snap(r.w);
        h.snap(r.h);
    }

    void set_target(const frect_t& r)
    {
        cx.set_target(r.x + r.w * 0.5);
        cy.set_target(r.y + r.h * 0.5);
        w.set_target(r.w);
        h.set_target(r.h);
    }

    frect_t current() const
    {
        double cw = std::max(1.0, w.value);
        double ch = std::max(1.0, h.value);
        return frect_t{cx.value - cw * 0.5, cy.value - ch * 0.5, cw, ch};
    }

    frect_t target_rect() const
    {
        return frect_t{cx.target - w.target * 0.5, cy.target - h.target * 0.5, w.target, h.target};
    }

    bool step(double dt, const spring_params_t& pos_p, const spring_params_t& size_p)
    {
        bool moving = false;
        moving |= cx.step(dt, pos_p, 3e-4);
        moving |= cy.step(dt, pos_p, 3e-4);
        moving |= w.step(dt, size_p, 3e-4);
        moving |= h.step(dt, size_p, 3e-4);
        return moving;
    }

    bool is_settled() const
    {
        return cx.is_settled(4e-4) && cy.is_settled(4e-4) &&
               w.is_settled(4e-4) && h.is_settled(4e-4);
    }
};

// Curated bouncy Material Glass spring presets
namespace springs
{
    // Opening & closing overview window motion (lively bounce on open, crisp smooth on close)
    inline constexpr spring_params_t open_pos   {18.5, 0.63};
    inline constexpr spring_params_t open_size  {17.0, 0.59};
    inline constexpr spring_params_t close_pos  {26.0, 0.90};
    inline constexpr spring_params_t close_size {26.0, 0.90};

    // Reflow when a window closes or moves workspaces
    inline constexpr spring_params_t reflow_pos  {17.5, 0.60};
    inline constexpr spring_params_t reflow_size {16.5, 0.58};

    // Horizontal workspace carousel slide
    inline constexpr spring_params_t ws_slide {15.5, 0.65};

    // Top workspace strip slide-in/out & card bounce
    inline constexpr spring_params_t strip_open  {19.0, 0.62};
    inline constexpr spring_params_t strip_close {25.0, 0.92};
    inline constexpr spring_params_t card_hover  {21.0, 0.50};

    // Close button & window hover bounce
    inline constexpr spring_params_t hover_bounce {22.0, 0.48};
    inline constexpr spring_params_t drag_scale   {22.0, 0.58};

    // Opacity & corner-radius smooth fade
    inline constexpr spring_params_t smooth_fade {20.0, 0.96};
}

} // namespace mg_overview
