#pragma once

#include <algorithm>
#include <cmath>

namespace mg_switcher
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
    double omega = 32.0; // natural angular frequency (rad/s)
    double zeta  = 0.82; // damping ratio (< 1.0 = subtle snappy overshoot)
};

// Analytical closed-form damped harmonic oscillator (matches mg-overview & GlassPhysics.qml).
// Unconditionally stable for any dt and velocity-preserving across rapid target changes.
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
    spring_t x, y, w, h;

    void snap(const frect_t& r)
    {
        x.snap(r.x);
        y.snap(r.y);
        w.snap(r.w);
        h.snap(r.h);
    }

    void set_target(const frect_t& r)
    {
        x.set_target(r.x);
        y.set_target(r.y);
        w.set_target(r.w);
        h.set_target(r.h);
    }

    frect_t current() const
    {
        return frect_t{x.value, y.value, std::max(1.0, w.value), std::max(1.0, h.value)};
    }

    bool step(double dt, const spring_params_t& pos_p, const spring_params_t& size_p)
    {
        bool moving = false;
        moving |= x.step(dt, pos_p, 4e-4);
        moving |= y.step(dt, pos_p, 4e-4);
        moving |= w.step(dt, size_p, 4e-4);
        moving |= h.step(dt, size_p, 4e-4);
        return moving;
    }
};

// Snappy Material Glass switcher spring presets
namespace springs
{
    // Crisp, fast overlay pop-in (~95-115ms perceived settle) & ultra-snappy dismissal (~60ms)
    inline constexpr spring_params_t overlay_open_scale {40.0, 0.84};
    inline constexpr spring_params_t overlay_open_alpha {46.0, 0.98};
    inline constexpr spring_params_t overlay_close      {68.0, 0.99};

    // Sliding selection highlight plate: fluid & tactile on normal taps, razor-tight on rapid Tab taps
    inline constexpr spring_params_t select_normal      {34.0, 0.80};
    inline constexpr spring_params_t select_rapid       {52.0, 0.88};

    // Per-card elevation / focus swell
    inline constexpr spring_params_t card_focus_normal  {34.0, 0.78};
    inline constexpr spring_params_t card_focus_rapid   {50.0, 0.88};

    // Horizontal strip scroll when many windows are open
    inline constexpr spring_params_t strip_scroll       {30.0, 0.88};
    inline constexpr spring_params_t strip_scroll_rapid {46.0, 0.92};
}

} // namespace mg_switcher
