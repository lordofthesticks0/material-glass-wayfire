pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Live-reloading Liquid Glass Studio parameter store.
// Watches ~/.config/material-glass/liquid-glass.json and updates all GlassCard
// surfaces immediately on save. Supports both grouped config and presets exported
// directly from https://github.com/iyinchao/liquid-glass-studio.
Singleton {
    id: root

    readonly property string homeDir: Quickshell.env("HOME") || "/home/lordofthesticks"
    readonly property string configPath: homeDir + "/.config/material-glass/liquid-glass.json"

    // Monotonic revision counter so dependent QML bindings re-evaluate cleanly on reload
    property int revision: 0

    // Shape settings (0..100)
    property real shapeSmoothing: 100

    // Material settings
    property real refThickness: 24          // 1..80 (px)
    property real refDistance: 0.055        // 0..0.2
    property real refFactor: 1.45           // 1..4 (IOR)
    property real refDispersion: 8          // 0..50
    property var tint: ({ r: 16, g: 20, b: 32, a: 0.14 })
    property real adaptiveScrim: 0.18       // 0..1 (extra darkening on bright areas; 0 = exact studio)
    property real blurRadius: 18            // 0..200 (px)
    property bool blurEdge: true

    // Lighting / Glare settings (exact liquid-glass-studio units)
    property real glareAngle: -45           // -180..180 (deg, fallback when timeOfDayEnabled is false)
    property real glareFactor: 90           // 0..120 (%)
    property real glareRange: 32            // 0..100
    property real glareHardness: 20         // 0..100 (%)
    property real glareConvergence: 50      // 0..100 (%)
    property real glareOppositeFactor: 80   // 0..100 (%)

    // Time-of-day screen-space positional lighting
    property bool timeOfDayEnabled: true
    property real timeOfDayOverrideHour: -1      // -1 = live clock; 0..24 = preview/locked hour
    property real timeOfDayLightElevation: 0.55  // 0.15..2.0 (virtual Z height in screen-heights)
    property real timeOfDayColorStrength: 0.55   // 0..1 (sun/moon color temperature tint strength)
    property real timeOfDayNightIntensity: 0.82  // 0.2..1.2 (moonlight intensity relative to daylight)
    property real timeOfDayAmbientFill: 0.22     // 0..0.8 (opposing sky hemisphere fill intensity)
    property bool timeOfDayDynamicShadow: true   // shift shadows subtly away from celestial light

    // Environment / backdrop-driven IBL rim lighting
    property bool envRimEnabled: true
    property real envRimStrength: 0.45           // 0..1.5 (backdrop rim bounce intensity)
    property real envRimSampleRadius: 28         // 4..80 (px outward sample radius)
    property real envRimSaturation: 1.35         // 0..2.5 (chroma boost for bounced backdrop color)

    // Hemisphere sky-to-ground gradient + Material 3 accent secondary rim fill
    property bool hemiEnabled: true
    property real hemiSkyStrength: 0.28          // 0..1 (upward top-bevel sky sheen)
    property real hemiGroundDarken: 0.16         // 0..0.6 (downward bottom-bevel grounded shading)
    property real hemiAccentRimStrength: 0.24    // 0..1 (opposing Material 3 accent rim bounce)

    // Interactive pointer-reactive specular sheen (passive HoverHandler per card)
    property bool pointerEnabled: true
    property real pointerStrength: 0.45          // 0..1.5 (bevel catchlight intensity)
    property real pointerRadius: 180             // 40..500 (px Gaussian falloff radius)
    property real pointerSurfaceBloom: 0.14      // 0..0.5 (subtle flat-surface glossy bloom)

    // Computed live celestial light state (shared across all GlassCard instances)
    property real celestialHour: 12.0
    property string celestialPhase: "noon"
    property vector4d lightPos1: Qt.vector4d(0.5, -0.24, 1.0, 0.55)
    property vector4d lightPos2: Qt.vector4d(0.5, -0.35, 0.22, 0.80)
    property vector4d lightColor1: Qt.vector4d(0.96, 0.99, 1.0, 0.55)
    property vector4d lightColor2: Qt.vector4d(0.76, 0.88, 1.0, 1.0)

    // Reflection / Fresnel settings
    property real refFresnelFactor: 24      // 0..100 (%)
    property real refFresnelRange: 32       // 0..100
    property real refFresnelHardness: 20    // 0..100 (%)

    // Directional Dark Edge settings
    property real darkEdgeFactor: 60        // 0..100 (%)
    property real darkEdgeWidth: 1.5        // 0..10 (px)
    property real darkEdgeRange: 75         // 0..100 (%)
    property real darkEdgeFade: 67          // 0..100 (%)
    property real darkEdgeSoftness: 0.3     // 0..5 (px)
    property real darkEdgeLighting: 25      // 0..100 (%)

    // Shadow settings
    property real shadowFactor: 35          // 0..100 (%)
    property real shadowExpand: 26          // 2..100 (px)
    property var shadowPosition: ({ x: 0, y: -10 })

    // Debug STEP (0..9, 9 = final Liquid Glass)
    property int step: 9

    // Independent global Light Mode overrides so Light Glass has bright frosted tint,
    // adaptive scrim, blur, and softer shadows/edges without dark-mode tint contamination.
    property var lightOverrides: _defaultLightOverrides()

    function _defaultLightOverrides() {
        return {
            tint: { r: 255, g: 255, b: 255, a: 0.62 },
            adaptiveScrim: 0.28,
            blurRadius: 20,
            glareFactor: 50,
            hemiSkyStrength: 0.42,
            hemiGroundDarken: 0.04,
            hemiAccentRimStrength: 0.22,
            refFresnelFactor: 24,
            darkEdgeFactor: 6,
            shadowFactor: 18
        };
    }

    function _extractFlatMap(obj) {
        const out = {};
        if (!obj || typeof obj !== "object") return out;
        const sh = (obj.shape && typeof obj.shape === "object") ? obj.shape : obj;
        const mat = (obj.material && typeof obj.material === "object") ? obj.material : obj;
        const lit = (obj.lighting && typeof obj.lighting === "object") ? obj.lighting : obj;
        const ref = (obj.reflection && typeof obj.reflection === "object") ? obj.reflection : obj;
        const de = (obj.darkEdge && typeof obj.darkEdge === "object") ? obj.darkEdge : obj;
        const shd = (obj.shadow && typeof obj.shadow === "object") ? obj.shadow : obj;

        function takeNum(src, srcKey, dstKey, lo, hi) {
            if (src && typeof src[srcKey] === "number" && isFinite(src[srcKey])) {
                let v = src[srcKey];
                if (lo !== undefined) v = Math.max(lo, v);
                if (hi !== undefined) v = Math.min(hi, v);
                out[dstKey || srcKey] = v;
            }
        }
        function takeBool(src, srcKey, dstKey) {
            if (src && typeof src[srcKey] === "boolean") {
                out[dstKey || srcKey] = src[srcKey];
            }
        }

        takeNum(sh, "shapeSmoothing");
        takeNum(mat, "refThickness");
        takeNum(mat, "refDistance");
        takeNum(mat, "refFactor");
        takeNum(mat, "refDispersion");
        if (mat && mat.tint && typeof mat.tint === "object") {
            out.tint = _tint(mat.tint, { r: 250, g: 250, b: 252, a: 0.68 });
        }
        takeNum(mat, "adaptiveScrim");
        takeNum(mat, "blurRadius");
        takeBool(mat, "blurEdge");

        takeNum(lit, "glareAngle");
        takeNum(lit, "glareFactor");
        takeNum(lit, "glareRange");
        takeNum(lit, "glareHardness");
        takeNum(lit, "glareConvergence");
        takeNum(lit, "glareOppositeFactor");

        const tod = (lit.timeOfDay && typeof lit.timeOfDay === "object") ? lit.timeOfDay : null;
        if (tod) {
            takeBool(tod, "enabled", "timeOfDayEnabled");
            takeNum(tod, "colorStrength", "timeOfDayColorStrength", 0.0, 1.0);
            takeBool(tod, "dynamicShadow", "timeOfDayDynamicShadow");
        }
        takeBool(lit, "timeOfDayEnabled");
        takeNum(lit, "timeOfDayColorStrength", "timeOfDayColorStrength", 0.0, 1.0);
        takeBool(lit, "timeOfDayDynamicShadow");

        const env = (lit.environment && typeof lit.environment === "object") ? lit.environment : null;
        if (env) {
            takeBool(env, "enabled", "envRimEnabled");
            takeNum(env, "strength", "envRimStrength", 0.0, 1.5);
            takeNum(env, "sampleRadius", "envRimSampleRadius", 4.0, 80.0);
            takeNum(env, "saturation", "envRimSaturation", 0.0, 2.5);
        }
        takeBool(lit, "envRimEnabled");
        takeNum(lit, "envRimStrength", "envRimStrength", 0.0, 1.5);
        takeNum(lit, "envRimSampleRadius", "envRimSampleRadius", 4.0, 80.0);
        takeNum(lit, "envRimSaturation", "envRimSaturation", 0.0, 2.5);

        const hemi = (lit.hemisphere && typeof lit.hemisphere === "object") ? lit.hemisphere : null;
        if (hemi) {
            takeBool(hemi, "enabled", "hemiEnabled");
            takeNum(hemi, "skyStrength", "hemiSkyStrength", 0.0, 1.0);
            takeNum(hemi, "groundDarken", "hemiGroundDarken", 0.0, 0.6);
            takeNum(hemi, "accentRimStrength", "hemiAccentRimStrength", 0.0, 1.0);
        }
        takeBool(lit, "hemiEnabled");
        takeNum(lit, "hemiSkyStrength", "hemiSkyStrength", 0.0, 1.0);
        takeNum(lit, "hemiGroundDarken", "hemiGroundDarken", 0.0, 0.6);
        takeNum(lit, "hemiAccentRimStrength", "hemiAccentRimStrength", 0.0, 1.0);

        const ptr = (lit.pointer && typeof lit.pointer === "object") ? lit.pointer : null;
        if (ptr) {
            takeBool(ptr, "enabled", "pointerEnabled");
            takeNum(ptr, "strength", "pointerStrength", 0.0, 1.5);
            takeNum(ptr, "radius", "pointerRadius", 40.0, 500.0);
            takeNum(ptr, "surfaceBloom", "pointerSurfaceBloom", 0.0, 0.5);
        }
        takeBool(lit, "pointerEnabled");
        takeNum(lit, "pointerStrength", "pointerStrength", 0.0, 1.5);
        takeNum(lit, "pointerRadius", "pointerRadius", 40.0, 500.0);
        takeNum(lit, "pointerSurfaceBloom", "pointerSurfaceBloom", 0.0, 0.5);

        takeNum(ref, "refFresnelFactor");
        takeNum(ref, "refFresnelRange");
        takeNum(ref, "refFresnelHardness");

        takeNum(de, "darkEdgeFactor");
        takeNum(de, "darkEdgeWidth");
        takeNum(de, "darkEdgeRange");
        takeNum(de, "darkEdgeFade");
        takeNum(de, "darkEdgeSoftness");
        takeNum(de, "darkEdgeLighting");

        takeNum(shd, "shadowFactor");
        takeNum(shd, "shadowExpand");
        if (shd && shd.shadowPosition && typeof shd.shadowPosition === "object") {
            out.shadowPosition = _pos(shd.shadowPosition, { x: 0, y: -10 });
        }
        return out;
    }

    function _serializeLightBlock() {
        const lo = lightOverrides || {};
        const block = {};
        function put(group, field, key) {
            if (lo[key] === undefined) return;
            if (!block[group]) block[group] = {};
            block[group][field] = lo[key];
        }
        function putSub(group, sub, field, key) {
            if (lo[key] === undefined) return;
            if (!block[group]) block[group] = {};
            if (!block[group][sub]) block[group][sub] = {};
            block[group][sub][field] = lo[key];
        }

        put("shape", "shapeSmoothing", "shapeSmoothing");

        put("material", "refThickness", "refThickness");
        put("material", "refDistance", "refDistance");
        put("material", "refFactor", "refFactor");
        put("material", "refDispersion", "refDispersion");
        put("material", "tint", "tint");
        put("material", "adaptiveScrim", "adaptiveScrim");
        put("material", "blurRadius", "blurRadius");
        put("material", "blurEdge", "blurEdge");

        put("lighting", "glareAngle", "glareAngle");
        put("lighting", "glareFactor", "glareFactor");
        put("lighting", "glareRange", "glareRange");
        put("lighting", "glareHardness", "glareHardness");
        put("lighting", "glareConvergence", "glareConvergence");
        put("lighting", "glareOppositeFactor", "glareOppositeFactor");
        putSub("lighting", "timeOfDay", "enabled", "timeOfDayEnabled");
        putSub("lighting", "timeOfDay", "colorStrength", "timeOfDayColorStrength");
        putSub("lighting", "timeOfDay", "dynamicShadow", "timeOfDayDynamicShadow");
        putSub("lighting", "environment", "enabled", "envRimEnabled");
        putSub("lighting", "environment", "strength", "envRimStrength");
        putSub("lighting", "environment", "sampleRadius", "envRimSampleRadius");
        putSub("lighting", "environment", "saturation", "envRimSaturation");
        putSub("lighting", "hemisphere", "enabled", "hemiEnabled");
        putSub("lighting", "hemisphere", "skyStrength", "hemiSkyStrength");
        putSub("lighting", "hemisphere", "groundDarken", "hemiGroundDarken");
        putSub("lighting", "hemisphere", "accentRimStrength", "hemiAccentRimStrength");
        putSub("lighting", "pointer", "enabled", "pointerEnabled");
        putSub("lighting", "pointer", "strength", "pointerStrength");
        putSub("lighting", "pointer", "radius", "pointerRadius");
        putSub("lighting", "pointer", "surfaceBloom", "pointerSurfaceBloom");

        put("reflection", "refFresnelFactor", "refFresnelFactor");
        put("reflection", "refFresnelRange", "refFresnelRange");
        put("reflection", "refFresnelHardness", "refFresnelHardness");

        put("darkEdge", "darkEdgeFactor", "darkEdgeFactor");
        put("darkEdge", "darkEdgeWidth", "darkEdgeWidth");
        put("darkEdge", "darkEdgeRange", "darkEdgeRange");
        put("darkEdge", "darkEdgeFade", "darkEdgeFade");
        put("darkEdge", "darkEdgeSoftness", "darkEdgeSoftness");
        put("darkEdge", "darkEdgeLighting", "darkEdgeLighting");

        put("shadow", "shadowFactor", "shadowFactor");
        put("shadow", "shadowExpand", "shadowExpand");
        put("shadow", "shadowPosition", "shadowPosition");

        return block;
    }

    function _num(v, fallback) {
        return (typeof v === "number" && isFinite(v)) ? v : fallback;
    }

    function _bool(v, fallback) {
        return (typeof v === "boolean") ? v : fallback;
    }

    function _tint(v, fallback) {
        if (v && typeof v === "object") {
            return {
                r: _num(v.r, fallback.r),
                g: _num(v.g, fallback.g),
                b: _num(v.b, fallback.b),
                a: _num(v.a, fallback.a)
            };
        }
        return fallback;
    }

    function _pos(v, fallback) {
        if (v && typeof v === "object") {
            return {
                x: _num(v.x, fallback.x),
                y: _num(v.y, fallback.y)
            };
        }
        return fallback;
    }

    // Resolve a global parameter for a mode ("dark" | "light").
    // Precedence for "light": lightOverrides -> root -> fallback.
    // Precedence for "dark":  root -> fallback.
    function valForMode(mode, key, fallback) {
        if (mode === "light" && lightOverrides && lightOverrides[key] !== undefined && lightOverrides[key] !== null) {
            return lightOverrides[key];
        }
        if (root[key] !== undefined) {
            return root[key];
        }
        return fallback;
    }

    function val(key, fallback) {
        return valForMode("dark", key, fallback);
    }

    function rawTintForMode(mode) {
        if (mode === "light") {
            return (lightOverrides && lightOverrides.tint)
                ? _tint(lightOverrides.tint, { r: 250, g: 250, b: 252, a: 0.68 })
                : { r: 250, g: 250, b: 252, a: 0.68 };
        }
        return root.tint;
    }

    function tintForMode(mode) {
        const t = rawTintForMode(mode);
        return Qt.rgba(
            Math.max(0, Math.min(255, t.r)) / 255.0,
            Math.max(0, Math.min(255, t.g)) / 255.0,
            Math.max(0, Math.min(255, t.b)) / 255.0,
            Math.max(0, Math.min(1, t.a))
        );
    }

    function tintFor() {
        return tintForMode("dark");
    }

    function rawShadowPosForMode(mode) {
        if (mode === "light" && lightOverrides && lightOverrides.shadowPosition) {
            return _pos(lightOverrides.shadowPosition, root.shadowPosition);
        }
        return root.shadowPosition;
    }

    function shadowPosForMode(mode) {
        const p = rawShadowPosForMode(mode);
        return Qt.vector2d(p.x, p.y);
    }

    function shadowPosFor() {
        return shadowPosForMode("dark");
    }

    function _smoothstep(edge0, edge1, x) {
        const t = Math.max(0, Math.min(1, (x - edge0) / (edge1 - edge0)));
        return t * t * (3 - 2 * t);
    }

    function _mix(a, b, t) {
        return a + (b - a) * t;
    }

    function _mixRgb(c1, c2, t) {
        return [
            _mix(c1[0], c2[0], t),
            _mix(c1[1], c2[1], t),
            _mix(c1[2], c2[2], t)
        ];
    }

    // Compute screen-space sun & moon positions, weights, and color temperatures for the current time of day.
    // Both arcs hug just outside the monitor's left -> top -> right perimeter so there are no interior singularities.
    function updateCelestialLight() {
        let hour;
        if (timeOfDayOverrideHour >= 0) {
            hour = ((timeOfDayOverrideHour % 24) + 24) % 24;
        } else {
            const now = new Date();
            hour = now.getHours() + now.getMinutes() / 60.0 + now.getSeconds() / 3600.0;
        }
        celestialHour = hour;

        const elev = Math.max(0.15, Math.min(2.0, timeOfDayLightElevation));
        const fillStrength = Math.max(0.0, Math.min(0.8, timeOfDayAmbientFill));
        const nightScale = Math.max(0.2, Math.min(1.2, timeOfDayNightIntensity));
        const colStr = Math.max(0.0, Math.min(1.0, timeOfDayColorStrength));

        // Sun arc: rises left (06:00) -> zenith overhead (12:00) -> sets right (18:00)
        const sunPhase = (hour - 6.0) / 12.0;
        const sunAng = Math.max(-0.12, Math.min(1.12, sunPhase)) * Math.PI;
        const sunX = 0.5 - Math.cos(sunAng) * 0.68;
        const sunY = 0.40 - Math.sin(sunAng) * 0.64;
        const sunElev = Math.max(0, Math.sin(Math.max(0, Math.min(1, sunPhase)) * Math.PI));
        const sunWeight = _smoothstep(4.8, 6.8, hour) * (1.0 - _smoothstep(17.2, 19.2, hour));

        // Sun color temperature: golden-amber horizon -> warm ivory mid-sky -> crisp daylight zenith
        const sunLowCol = [1.00, 0.72, 0.46];
        const sunMidCol = [1.00, 0.94, 0.85];
        const sunHighCol = [0.96, 0.99, 1.00];
        const sunCol = (sunElev < 0.45)
            ? _mixRgb(sunLowCol, sunMidCol, _smoothstep(0.0, 0.45, sunElev))
            : _mixRgb(sunMidCol, sunHighCol, _smoothstep(0.45, 1.0, sunElev));

        // Moon arc: rises left (18:00) -> zenith overhead (00:00) -> sets right (06:00)
        const nightHour = (hour >= 12.0) ? (hour - 18.0) : (hour + 6.0);
        const moonPhase = nightHour / 12.0;
        const moonAng = Math.max(-0.12, Math.min(1.12, moonPhase)) * Math.PI;
        const moonX = 0.5 - Math.cos(moonAng) * 0.64;
        const moonY = 0.36 - Math.sin(moonAng) * 0.58;
        const moonElev = Math.max(0, Math.sin(Math.max(0, Math.min(1, moonPhase)) * Math.PI));
        const moonRise = (hour >= 12.0) ? _smoothstep(17.0, 19.4, hour) : 1.0;
        const moonSet = (hour < 12.0) ? (1.0 - _smoothstep(4.6, 7.0, hour)) : 1.0;
        const moonWeight = moonRise * moonSet * nightScale;

        // Moon color temperature: cool twilight indigo-blue -> crisp moonlit silver-blue
        const moonCol = _mixRgb([0.70, 0.80, 1.00], [0.80, 0.90, 1.00], _smoothstep(0.0, 1.0, moonElev));

        // Human-readable phase tag for debugging/UI
        if (hour >= 5.0 && hour < 7.2) celestialPhase = "dawn";
        else if (hour >= 7.2 && hour < 11.0) celestialPhase = "morning";
        else if (hour >= 11.0 && hour < 14.0) celestialPhase = "noon";
        else if (hour >= 14.0 && hour < 17.0) celestialPhase = "afternoon";
        else if (hour >= 17.0 && hour < 18.8) celestialPhase = "sunset";
        else if (hour >= 18.8 && hour < 20.0) celestialPhase = "dusk";
        else celestialPhase = "night";

        let p1x, p1y, p1w, p1z, c1;
        let p2x, p2y, p2w, p2z, c2;

        if (sunWeight >= moonWeight) {
            p1x = sunX; p1y = sunY; p1w = sunWeight; p1z = elev; c1 = sunCol;

            // Smoothly blend between opposing sky hemisphere fill (full day) and rising/setting Moon (twilight)
            const twi = _smoothstep(0.02, 0.25, moonWeight);
            const fillX = 1.0 - sunX;
            const fillY = -0.35;
            const fillW = sunWeight * fillStrength;
            const fillZ = elev * 1.45;
            const fillCol = [0.76, 0.88, 1.00];

            p2x = _mix(fillX, moonX, twi);
            p2y = _mix(fillY, moonY, twi);
            p2w = _mix(fillW, moonWeight, twi);
            p2z = _mix(fillZ, elev, twi);
            c2 = _mixRgb(fillCol, moonCol, twi);
        } else {
            p1x = moonX; p1y = moonY; p1w = moonWeight; p1z = elev; c1 = moonCol;

            // Smoothly blend between opposing nocturnal bounce fill (deep night) and fading/rising Sun (twilight)
            const twi = _smoothstep(0.02, 0.25, sunWeight);
            const fillX = 1.0 - moonX;
            const fillY = 0.15;
            const fillW = moonWeight * fillStrength;
            const fillZ = elev * 1.50;
            const fillCol = [0.62, 0.72, 0.92];

            p2x = _mix(fillX, sunX, twi);
            p2y = _mix(fillY, sunY, twi);
            p2w = _mix(fillW, sunWeight, twi);
            p2z = _mix(fillZ, elev, twi);
            c2 = _mixRgb(fillCol, sunCol, twi);
        }

        lightPos1 = Qt.vector4d(p1x, p1y, p1w, p1z);
        lightPos2 = Qt.vector4d(p2x, p2y, p2w, p2z);
        lightColor1 = Qt.vector4d(c1[0], c1[1], c1[2], colStr);
        lightColor2 = Qt.vector4d(c2[0], c2[1], c2[2], timeOfDayEnabled ? 1.0 : 0.0);
    }

    // Shift a card's shadow vector subtly away from the active screen-space light position (WebGL Y-up)
    function computeDynamicShadow(basePos, cardCenterUvX, cardCenterUvY, aspect, lp1, lp2) {
        const mag = Math.hypot(basePos.x, basePos.y);
        if (mag < 0.01) return basePos;

        const w1 = Math.max(0, lp1.z);
        const w2 = Math.max(0, lp2.z);
        const wSum = w1 + w2;
        if (wSum < 0.001) return basePos;

        const lx = (lp1.x * w1 + lp2.x * w2) / wSum;
        const ly = (lp1.y * w1 + lp2.y * w2) / wSum;
        const lz = Math.max(0.25, (lp1.w * w1 + lp2.w * w2) / wSum);

        // Vector from light -> card center in aspect-corrected WebGL Y-up coordinates
        const dx = (cardCenterUvX - lx) * Math.max(0.5, aspect);
        const dy = ly - cardCenterUvY;

        const maxShift = mag * 1.35;
        const projX = Math.max(-maxShift, Math.min(maxShift, (dx / lz) * mag * 0.72));
        const rawY = (dy / lz) * mag * 0.85;
        // Keep a gentle downward grounding bias so shadows shift naturally without floating upward
        const projY = Math.max(-maxShift, Math.min(-mag * 0.25, rawY * 0.75 + basePos.y * 0.25));

        return Qt.vector2d(projX, projY);
    }

    // Apple G2 continuous corner cubic parameters (ported from smoothShapeUtils.ts)
    function _cornerTransition(angle) {
        if (angle < 0.0001) return Qt.vector4d(0, 0, 0, 0);
        const sine = Math.sin(angle);
        const halfSin = Math.sin(angle / 2);
        const d = 2 * halfSin * halfSin;
        const c = d / Math.tan(angle);
        const b = (3 * d * d) / (2 * sine * sine * sine);
        return Qt.vector4d(b, c, d, 3 * b + c - sine);
    }

    function _fitTransition(smoothing, available) {
        let low = 0;
        let high = Math.max(0, Math.min(1, smoothing)) * Math.PI / 4;
        const hiT = _cornerTransition(high);
        if (hiT.w <= available) return hiT;
        for (let i = 0; i < 32; i++) {
            const mid = (low + high) * 0.5;
            if (_cornerTransition(mid).w > available) high = mid;
            else low = mid;
        }
        return _cornerTransition(low);
    }

    function buildSmoothCorners(width, height, radius, smoothingPct) {
        const r = Math.max(0, Math.min(radius, width * 0.5, height * 0.5));
        const s = Math.max(0, Math.min(100, smoothingPct)) / 100.0;
        if (r <= 0.001 || s <= 0.0001) {
            return {
                horizontal: Qt.vector4d(0, 0, 0, 0),
                vertical: Qt.vector4d(0, 0, 0, 0)
            };
        }
        return {
            horizontal: _fitTransition(s, Math.max(0, (width * 0.5) / r - 1)),
            vertical: _fitTransition(s, Math.max(0, (height * 0.5) / r - 1))
        };
    }

    function _stripJsonComments(raw) {
        return raw
            .replace(/\/\*[\s\S]*?\*\//g, "")
            .replace(/(^|[^:\\])\/\/.*$/gm, "$1");
    }

    function applyConfigText(raw) {
        if (!raw || raw.trim().length === 0) return;
        try {
            const parsed = JSON.parse(_stripJsonComments(raw));
            if (!parsed || typeof parsed !== "object") return;

            // Accept either our grouped config, flat JSON, or a liquid-glass-studio exported preset ({ controls: {...} })
            const flat = (parsed.controls && typeof parsed.controls === "object") ? parsed.controls : parsed;
            const sh = (flat.shape && typeof flat.shape === "object") ? flat.shape : flat;
            const mat = (flat.material && typeof flat.material === "object") ? flat.material : flat;
            const lit = (flat.lighting && typeof flat.lighting === "object") ? flat.lighting : flat;
            const ref = (flat.reflection && typeof flat.reflection === "object") ? flat.reflection : flat;
            const de = (flat.darkEdge && typeof flat.darkEdge === "object") ? flat.darkEdge : flat;
            const shd = (flat.shadow && typeof flat.shadow === "object") ? flat.shadow : flat;
            const dbg = (flat.debug && typeof flat.debug === "object") ? flat.debug : flat;

            shapeSmoothing = _num(sh.shapeSmoothing, shapeSmoothing);

            refThickness = _num(mat.refThickness, refThickness);
            refDistance = _num(mat.refDistance, refDistance);
            refFactor = _num(mat.refFactor, refFactor);
            refDispersion = _num(mat.refDispersion, refDispersion);
            tint = _tint(mat.tint, tint);
            adaptiveScrim = _num(mat.adaptiveScrim, adaptiveScrim);
            blurRadius = _num(mat.blurRadius, blurRadius);
            blurEdge = _bool(mat.blurEdge, blurEdge);

            glareAngle = _num(lit.glareAngle, glareAngle);
            glareFactor = _num(lit.glareFactor, glareFactor);
            glareRange = _num(lit.glareRange, glareRange);
            glareHardness = _num(lit.glareHardness, glareHardness);
            glareConvergence = _num(lit.glareConvergence, glareConvergence);
            glareOppositeFactor = _num(lit.glareOppositeFactor, glareOppositeFactor);

            const tod = (lit.timeOfDay && typeof lit.timeOfDay === "object") ? lit.timeOfDay : null;
            if (tod) {
                timeOfDayEnabled = _bool(tod.enabled, timeOfDayEnabled);
                timeOfDayOverrideHour = _num(tod.overrideHour, timeOfDayOverrideHour);
                timeOfDayLightElevation = Math.max(0.15, Math.min(2.0, _num(tod.lightElevation, timeOfDayLightElevation)));
                timeOfDayColorStrength = Math.max(0.0, Math.min(1.0, _num(tod.colorStrength, timeOfDayColorStrength)));
                timeOfDayNightIntensity = Math.max(0.2, Math.min(1.2, _num(tod.nightIntensity, timeOfDayNightIntensity)));
                timeOfDayAmbientFill = Math.max(0.0, Math.min(0.8, _num(tod.ambientFill, timeOfDayAmbientFill)));
                timeOfDayDynamicShadow = _bool(tod.dynamicShadow, timeOfDayDynamicShadow);
            }
            timeOfDayEnabled = _bool(lit.timeOfDayEnabled, timeOfDayEnabled);
            timeOfDayOverrideHour = _num(lit.timeOfDayOverrideHour, timeOfDayOverrideHour);
            timeOfDayLightElevation = Math.max(0.15, Math.min(2.0, _num(lit.timeOfDayLightElevation, timeOfDayLightElevation)));
            timeOfDayColorStrength = Math.max(0.0, Math.min(1.0, _num(lit.timeOfDayColorStrength, timeOfDayColorStrength)));
            timeOfDayNightIntensity = Math.max(0.2, Math.min(1.2, _num(lit.timeOfDayNightIntensity, timeOfDayNightIntensity)));
            timeOfDayAmbientFill = Math.max(0.0, Math.min(0.8, _num(lit.timeOfDayAmbientFill, timeOfDayAmbientFill)));
            timeOfDayDynamicShadow = _bool(lit.timeOfDayDynamicShadow, timeOfDayDynamicShadow);

            const env = (lit.environment && typeof lit.environment === "object") ? lit.environment : null;
            if (env) {
                envRimEnabled = _bool(env.enabled, envRimEnabled);
                envRimStrength = Math.max(0.0, Math.min(1.5, _num(env.strength, envRimStrength)));
                envRimSampleRadius = Math.max(4.0, Math.min(80.0, _num(env.sampleRadius, envRimSampleRadius)));
                envRimSaturation = Math.max(0.0, Math.min(2.5, _num(env.saturation, envRimSaturation)));
            }
            envRimEnabled = _bool(lit.envRimEnabled, envRimEnabled);
            envRimStrength = Math.max(0.0, Math.min(1.5, _num(lit.envRimStrength, envRimStrength)));
            envRimSampleRadius = Math.max(4.0, Math.min(80.0, _num(lit.envRimSampleRadius, envRimSampleRadius)));
            envRimSaturation = Math.max(0.0, Math.min(2.5, _num(lit.envRimSaturation, envRimSaturation)));

            const hemi = (lit.hemisphere && typeof lit.hemisphere === "object") ? lit.hemisphere : null;
            if (hemi) {
                hemiEnabled = _bool(hemi.enabled, hemiEnabled);
                hemiSkyStrength = Math.max(0.0, Math.min(1.0, _num(hemi.skyStrength, hemiSkyStrength)));
                hemiGroundDarken = Math.max(0.0, Math.min(0.6, _num(hemi.groundDarken, hemiGroundDarken)));
                hemiAccentRimStrength = Math.max(0.0, Math.min(1.0, _num(hemi.accentRimStrength, hemiAccentRimStrength)));
            }
            hemiEnabled = _bool(lit.hemiEnabled, hemiEnabled);
            hemiSkyStrength = Math.max(0.0, Math.min(1.0, _num(lit.hemiSkyStrength, hemiSkyStrength)));
            hemiGroundDarken = Math.max(0.0, Math.min(0.6, _num(lit.hemiGroundDarken, hemiGroundDarken)));
            hemiAccentRimStrength = Math.max(0.0, Math.min(1.0, _num(lit.hemiAccentRimStrength, hemiAccentRimStrength)));

            const ptr = (lit.pointer && typeof lit.pointer === "object") ? lit.pointer : null;
            if (ptr) {
                pointerEnabled = _bool(ptr.enabled, pointerEnabled);
                pointerStrength = Math.max(0.0, Math.min(1.5, _num(ptr.strength, pointerStrength)));
                pointerRadius = Math.max(40.0, Math.min(500.0, _num(ptr.radius, pointerRadius)));
                pointerSurfaceBloom = Math.max(0.0, Math.min(0.5, _num(ptr.surfaceBloom, pointerSurfaceBloom)));
            }
            pointerEnabled = _bool(lit.pointerEnabled, pointerEnabled);
            pointerStrength = Math.max(0.0, Math.min(1.5, _num(lit.pointerStrength, pointerStrength)));
            pointerRadius = Math.max(40.0, Math.min(500.0, _num(lit.pointerRadius, pointerRadius)));
            pointerSurfaceBloom = Math.max(0.0, Math.min(0.5, _num(lit.pointerSurfaceBloom, pointerSurfaceBloom)));

            refFresnelFactor = _num(ref.refFresnelFactor, refFresnelFactor);
            refFresnelRange = _num(ref.refFresnelRange, refFresnelRange);
            refFresnelHardness = _num(ref.refFresnelHardness, refFresnelHardness);

            darkEdgeFactor = _num(de.darkEdgeFactor, darkEdgeFactor);
            darkEdgeWidth = _num(de.darkEdgeWidth, darkEdgeWidth);
            darkEdgeRange = _num(de.darkEdgeRange, darkEdgeRange);
            darkEdgeFade = _num(de.darkEdgeFade, darkEdgeFade);
            darkEdgeSoftness = _num(de.darkEdgeSoftness, darkEdgeSoftness);
            darkEdgeLighting = _num(de.darkEdgeLighting, darkEdgeLighting);

            shadowFactor = _num(shd.shadowFactor, shadowFactor);
            shadowExpand = _num(shd.shadowExpand, shadowExpand);
            shadowPosition = _pos(shd.shadowPosition, shadowPosition);

            step = Math.max(0, Math.min(9, Math.round(_num(dbg.step, step))));

            if (parsed.light && typeof parsed.light === "object") {
                lightOverrides = _extractFlatMap(parsed.light);
            } else {
                lightOverrides = _defaultLightOverrides();
            }

            updateCelestialLight();
            revision += 1;
        } catch (e) {
            console.warn("GlassConfig: failed to parse", configPath, e);
        }
    }

    property bool _suppressReload: false

    function _roundVal(v, digits) {
        const f = Math.pow(10, digits);
        return Math.round(v * f) / f;
    }

    function _cloneLightOverrides() {
        const copy = Object.assign({}, lightOverrides || {});
        if (copy.tint) copy.tint = Object.assign({}, copy.tint);
        if (copy.shadowPosition) copy.shadowPosition = Object.assign({}, copy.shadowPosition);
        return copy;
    }

    function hasOverride(mode, key) {
        return mode === "light" ? !!(lightOverrides && lightOverrides[key] !== undefined) : false;
    }

    function overrideCount(mode) {
        return (mode === "light" && lightOverrides) ? Object.keys(lightOverrides).length : 0;
    }

    function setParam(key, value, mode) {
        const isLight = mode === "light";
        if (typeof value === "number") {
            if (key === "step") value = Math.max(0, Math.min(9, Math.round(value)));
            else value = _roundVal(value, 4);
        }
        if (isLight) {
            const next = _cloneLightOverrides();
            next[key] = value;
            lightOverrides = next;
        } else {
            if (root[key] === undefined) return;
            root[key] = value;
        }
        updateCelestialLight();
        revision += 1;
        saveTimer.restart();
    }

    function setTintParam(channel, value, mode) {
        const isLight = mode === "light";
        const clamped = channel === "a"
            ? _roundVal(Math.max(0, Math.min(1, value)), 3)
            : Math.round(Math.max(0, Math.min(255, value)));
        if (isLight) {
            const next = _cloneLightOverrides();
            const base = Object.assign({}, rawTintForMode("light"));
            base[channel] = clamped;
            next.tint = base;
            lightOverrides = next;
        } else {
            const base = Object.assign({}, root.tint);
            base[channel] = clamped;
            root.tint = base;
        }
        revision += 1;
        saveTimer.restart();
    }

    function setShadowPosParam(axis, value, mode) {
        const isLight = mode === "light";
        const rounded = _roundVal(value, 1);
        if (isLight) {
            const next = _cloneLightOverrides();
            const base = Object.assign({}, rawShadowPosForMode("light"));
            base[axis] = rounded;
            next.shadowPosition = base;
            lightOverrides = next;
        } else {
            const base = Object.assign({}, root.shadowPosition);
            base[axis] = rounded;
            root.shadowPosition = base;
        }
        revision += 1;
        saveTimer.restart();
    }

    function clearOverride(mode, key) {
        if (mode === "light" && lightOverrides && lightOverrides[key] !== undefined) {
            const next = _cloneLightOverrides();
            delete next[key];
            lightOverrides = next;
            revision += 1;
            saveTimer.restart();
        }
    }

    function clearAllOverrides(mode) {
        if (mode === "light") {
            lightOverrides = _defaultLightOverrides();
            revision += 1;
            saveTimer.restart();
        }
    }

    function saveConfig() {
        saveTimer.stop();
        const payload = JSON.stringify({
            _info: "Liquid Glass Studio parameters (hot-reloads live on save). Matches https://github.com/iyinchao/liquid-glass-studio — you can also paste a 'controls' object exported directly from the site.",
            shape: {
                shapeSmoothing: shapeSmoothing
            },
            material: {
                refThickness: refThickness,
                refDistance: refDistance,
                refFactor: refFactor,
                refDispersion: refDispersion,
                tint: tint,
                adaptiveScrim: adaptiveScrim,
                blurRadius: blurRadius,
                blurEdge: blurEdge
            },
            lighting: {
                glareAngle: glareAngle,
                glareFactor: glareFactor,
                glareRange: glareRange,
                glareHardness: glareHardness,
                glareConvergence: glareConvergence,
                glareOppositeFactor: glareOppositeFactor,
                timeOfDay: {
                    enabled: timeOfDayEnabled,
                    overrideHour: timeOfDayOverrideHour,
                    lightElevation: timeOfDayLightElevation,
                    colorStrength: timeOfDayColorStrength,
                    nightIntensity: timeOfDayNightIntensity,
                    ambientFill: timeOfDayAmbientFill,
                    dynamicShadow: timeOfDayDynamicShadow
                },
                environment: {
                    enabled: envRimEnabled,
                    strength: envRimStrength,
                    sampleRadius: envRimSampleRadius,
                    saturation: envRimSaturation
                },
                hemisphere: {
                    enabled: hemiEnabled,
                    skyStrength: hemiSkyStrength,
                    groundDarken: hemiGroundDarken,
                    accentRimStrength: hemiAccentRimStrength
                },
                pointer: {
                    enabled: pointerEnabled,
                    strength: pointerStrength,
                    radius: pointerRadius,
                    surfaceBloom: pointerSurfaceBloom
                }
            },
            reflection: {
                refFresnelFactor: refFresnelFactor,
                refFresnelRange: refFresnelRange,
                refFresnelHardness: refFresnelHardness
            },
            darkEdge: {
                darkEdgeFactor: darkEdgeFactor,
                darkEdgeWidth: darkEdgeWidth,
                darkEdgeRange: darkEdgeRange,
                darkEdgeFade: darkEdgeFade,
                darkEdgeSoftness: darkEdgeSoftness,
                darkEdgeLighting: darkEdgeLighting
            },
            shadow: {
                shadowFactor: shadowFactor,
                shadowExpand: shadowExpand,
                shadowPosition: shadowPosition
            },
            debug: {
                step: step
            },
            light: _serializeLightBlock()
        }, null, 2) + "\n";

        _suppressReload = true;
        suppressResetTimer.restart();
        configSaver.command = ["python3", "-c",
            "import os, sys\n" +
            "p = os.path.realpath(sys.argv[1])\n" +
            "os.makedirs(os.path.dirname(p), exist_ok=True)\n" +
            "tmp = p + '.tmp'\n" +
            "with open(tmp, 'w', encoding='utf-8') as f: f.write(sys.argv[2])\n" +
            "os.replace(tmp, p)",
            configPath, payload];
        configSaver.running = true;
    }

    Component.onCompleted: updateCelestialLight()

    Timer {
        id: saveTimer
        interval: 220
        onTriggered: root.saveConfig()
    }

    Timer {
        id: suppressResetTimer
        interval: 400
        onTriggered: root._suppressReload = false
    }

    Process {
        id: configSaver
    }

    // Smoothly advance sun/moon position every 30s (~0.125 deg/step, negligible overhead)
    Timer {
        id: celestialTimer
        interval: 30000
        running: true
        repeat: true
        onTriggered: root.updateCelestialLight()
    }

    FileView {
        id: configFile
        path: root.configPath
        watchChanges: true
        preload: true
        onLoaded: root.applyConfigText(text())
        onFileChanged: {
            if (!root._suppressReload) reloadTimer.restart();
        }
    }

    // Small debounce so atomic editor saves (vim/vscode/zed rename-replace) settle before reloading
    Timer {
        id: reloadTimer
        interval: 60
        onTriggered: configFile.reload()
    }
}
