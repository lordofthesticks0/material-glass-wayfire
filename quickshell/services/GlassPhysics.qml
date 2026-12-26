pragma Singleton
import QtQuick
import Quickshell

// Analytical damped harmonic oscillator & spring presets ported from
// https://github.com/bilalgursen/liquid-glass (MIT).
Singleton {
    id: root

    function clamp(v, a, b) {
        return Math.max(a, Math.min(b, v));
    }

    function lerp(a, b, t) {
        return a + (b - a) * t;
    }

    // Closed-form damped spring toward `target` (omega = rad/s, zeta = damping ratio; < 1 bounces).
    // Returns true while still moving, false once settled (snaps to target, v = 0).
    function stepSpring(s, target, omega, zeta, dt) {
        const h = Math.min(Math.max(dt, 0.001), 0.05);
        const d = s.x - target;
        if (zeta > 0.9995) {
            const b = s.v + omega * d;
            const e = Math.exp(-omega * h);
            s.x = target + (d + b * h) * e;
            s.v = (s.v - omega * b * h) * e;
        } else {
            const wd = omega * Math.sqrt(1.0 - zeta * zeta);
            const b = (s.v + zeta * omega * d) / wd;
            const e = Math.exp(-zeta * omega * h);
            const c = Math.cos(wd * h);
            const sn = Math.sin(wd * h);
            const x = (d * c + b * sn) * e;
            s.x = target + x;
            s.v = e * wd * (b * c - d * sn) - zeta * omega * x;
        }
        const sc = Math.max(1.0, Math.abs(target));
        const settled = Math.abs(s.x - target) < 5e-4 * sc && Math.abs(s.v) < 0.005 * sc;
        if (settled) {
            s.x = target;
            s.v = 0.0;
        }
        return !settled;
    }

    // Rubber-band resistance curve for elastic gel pull (resistance = 0.55 matches iOS scroll views).
    function rubberBand(offset, limit, resistance) {
        const res = (resistance !== undefined) ? resistance : 0.55;
        if (!(limit > 0)) return 0.0;
        return Math.sign(offset) * limit * (1.0 - 1.0 / ((Math.abs(offset) * res) / limit + 1.0));
    }

    function _z(baseZeta, bounce) {
        const b = (bounce !== undefined) ? bounce : 1.0;
        return clamp(1.0 - (1.0 - baseZeta) * b, 0.20, 1.0);
    }

    // Out-of-phase hover wobble springs (liquid droplet feel)
    function hoverX(b) { return { omega: 17.0, zeta: _z(0.42, b) }; }
    function hoverY(b) { return { omega: 12.0, zeta: _z(0.34, b) }; }
    function press(b)  { return { omega: 16.0, zeta: _z(0.60, b) }; }

    // Elastic pull follow & gel snap-back
    function pullFollow(size) { return { omega: (2.0 * Math.PI) / (0.18 + 0.0005 * size), zeta: 1.0 }; }
    function pullRelease(b)   { return { omega: (2.0 * Math.PI) / 0.50, zeta: _z(0.58, b) }; }

    // Asymmetric dual-axis popover / modal reveal & calm close
    function popoverOpenMain(b)  { return { omega: 24.0, zeta: _z(0.62, b) }; }
    function popoverOpenCross(b) { return { omega: 17.0, zeta: _z(0.52, b) }; }
    function popoverOpenSlide(b) { return { omega: 20.0, zeta: _z(0.56, b) }; }
    function popoverClose()      { return { omega: 28.0, zeta: 0.94 }; }

    // Dock & icon springs
    function dockOpen(b)  { return { omega: 19.0, zeta: _z(0.58, b) }; }
    function dockClose()  { return { omega: 24.0, zeta: 0.96 }; }
    function dockIcon(b)  { return { omega: 22.0, zeta: _z(0.46, b) }; }

    // Slider thumb lens swell
    function sliderThumb(b) { return { omega: 18.0, zeta: _z(0.48, b) }; }

    // Press GLOW & LIGHT springs
    function glowRise()   { return { omega: 60.0, zeta: 1.0 }; }
    function glowFade()   { return { omega: 5.5,  zeta: 1.0 }; }
    function glowSpread() { return { omega: 5.0,  zeta: 1.0 }; }
    function lightRise()  { return { omega: (2.0 * Math.PI) / 0.24, zeta: 0.80 }; }
    function lightFade()  { return { omega: (2.0 * Math.PI) / 0.42, zeta: 1.0 }; }
}
