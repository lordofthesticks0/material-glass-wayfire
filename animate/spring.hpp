#pragma once

#include <algorithm>
#include <cmath>

namespace mg_animate
{

struct frect_t
{
    double x = 0.0;
    double y = 0.0;
    double w = 0.0;
    double h = 0.0;

    double cx() const { return x + w * 0.5; }
    double cy() const { return y + h * 0.5; }
};

struct spring_params_t
{
    double omega = 22.0; // natural angular frequency (rad/s)
    double zeta  = 0.80; // damping ratio (< 1.0 = underdamped subtle bounce)
};

// Analytical closed-form damped harmonic oscillator (matches GlassPhysics.qml & overview/spring.hpp).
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
        return std::abs(value - target) < eps * sc && std::abs(vel) < (eps * 12.0) * sc;
    }

    // Returns true while still moving, false once settled.
    bool step(double dt, const spring_params_t& p, double speed_scale = 1.0, double eps = 6e-4)
    {
        double h     = std::clamp(dt * speed_scale, 0.0005, 0.045);
        double d     = value - target;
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
        if (std::abs(value - target) < eps * sc && std::abs(vel) < (eps * 14.0) * sc)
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
        return frect_t{x.value, y.value, std::max(2.0, w.value), std::max(2.0, h.value)};
    }

    bool step(double dt, const spring_params_t& pos_p, const spring_params_t& size_p, double speed_scale = 1.0)
    {
        bool moving = false;
        moving |= x.step(dt, pos_p, speed_scale, 4e-4);
        moving |= y.step(dt, pos_p, speed_scale, 4e-4);
        moving |= w.step(dt, size_p, speed_scale, 4e-4);
        moving |= h.step(dt, size_p, speed_scale, 4e-4);
        return moving;
    }

    bool is_settled() const
    {
        return x.is_settled(5e-4) && y.is_settled(5e-4) &&
               w.is_settled(5e-4) && h.is_settled(5e-4);
    }
};

inline double smoothstep(double edge0, double edge1, double x)
{
    double t = std::clamp((x - edge0) / std::max(1e-6, edge1 - edge0), 0.0, 1.0);
    return t * t * (3.0 - 2.0 * t);
}

inline double ease_out_cubic(double t)
{
    double u = 1.0 - std::clamp(t, 0.0, 1.0);
    return 1.0 - u * u * u;
}

inline double ease_out_quart(double t)
{
    double u = 1.0 - std::clamp(t, 0.0, 1.0);
    double u2 = u * u;
    return 1.0 - u2 * u2;
}

// Curated Material Glass window animation spring presets
namespace springs
{
    // Opening a window: crisp tactile arrival (~2% overshoot, settles cleanly in ~260ms)
    inline constexpr spring_params_t open_scale {23.0, 0.78};
    inline constexpr spring_params_t open_lift  {21.5, 0.84};

    // Single-window minimize into dock & restore from dock
    inline constexpr spring_params_t min_glide_pos   {22.0, 0.94};
    inline constexpr spring_params_t min_glide_scale {23.0, 0.96};
    inline constexpr spring_params_t restore_pos     {22.0, 0.79};
    inline constexpr spring_params_t restore_scale   {21.5, 0.77};

    // Show Desktop (Super+D) coordinated sweep & spring return
    inline constexpr spring_params_t desktop_hide_pos   {21.5, 0.95};
    inline constexpr spring_params_t desktop_hide_scale {22.5, 0.96};
    inline constexpr spring_params_t desktop_show_pos   {22.0, 0.79};
    inline constexpr spring_params_t desktop_show_scale {21.0, 0.77};

    // Maximize / Unmaximize / Snap Left & Right geometry morph
    inline constexpr spring_params_t morph_max_pos   {23.0, 0.82};
    inline constexpr spring_params_t morph_max_size  {22.5, 0.81};
    inline constexpr spring_params_t morph_snap_pos  {24.5, 0.81};
    inline constexpr spring_params_t morph_snap_size {24.0, 0.80};
}

} // namespace mg_animate
