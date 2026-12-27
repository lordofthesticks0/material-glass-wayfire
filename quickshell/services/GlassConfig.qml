pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Live-reloading Liquid Glass parameter store modeled on https://github.com/bilalgursen/liquid-glass.
// Watches ~/.config/material-glass/liquid-glass.json and updates all GlassCard surfaces immediately.
Singleton {
    id: root

    readonly property string homeDir: Quickshell.env("HOME") || "/home/lordofthesticks"
    readonly property string configPath: homeDir + "/.config/material-glass/liquid-glass.json"
    readonly property string exampleConfigPath: homeDir + "/.config/material-glass/liquid-glass.json.example"
    readonly property string repoExampleConfigPath: Qt.resolvedUrl("../../config/liquid-glass.json.example").toString().replace(/^file:\/\//, "")

    // Monotonic revision counter so dependent QML bindings re-evaluate cleanly on reload
    property int revision: 0

    // Surface style & shape
    property string surfaceStyle: "hybrid"   // "hybrid" | "frosted" | "clear" | "liquid"
    property real squircleSmoothing: 100     // 0..100 (%)
    property real tintAmount: 0.5            // 0..1 (for "frosted" style material amount)

    // Material & frost optics
    property real bezelWidth: 20             // 4..48 (px)
    property real refraction: 1.0            // 0..2.0 (pull multiplier)
    property real dispersion: 0.16           // 0..1.0 (spectral color split)
    property real blurRadius: 10             // 0..32 (px Gaussian deviation)
    property real frostGamma: 0.8            // 0.4..2.2 (gamma-weighted frost averaging)
    property bool highQualityFrost: false    // false = adaptive 8/12-tap faceFrost; true = 16-tap override
    property real saturation: 1.3            // 0.5..2.2
    property var tint: ({ r: 24, g: 28, b: 38, a: 0.14 })
    property real adaptiveScrim: 0.12        // 0..0.8

    // Face luminance tone curve (lift + luma * (gain - curve * luma))
    property real toneLift: 0.118            // 0..0.85
    property real toneGain: 0.62             // 0.1..1.4
    property real toneCurve: 0.34            // 0..0.8

    // Rim lighting, kit liquid lighting & reflections
    property real shine: 0.41                // 0..1.0 (faceFinish 1.02px rim specular)
    property real sheen: 0.085               // 0..0.5 (faceFinish 6px inner rim sheen)
    property real hairline: 0.44             // 0..1.0 (exterior 0.85px dark hairline)
    property real hairlineCap: 0.0           // 0..1.0 (top/bottom hairline retention)
    property real rimIntensity: 0.55         // 0..1.5 (liquid kit rim highlight)
    property real innerShading: 0.10         // 0..0.5 (liquid kit 3-band inner shading)
    property real topReflection: 0.28        // 0..1.0 (liquid kit top dimming)
    property real fresnel: 0.04              // 0..0.4 (liquid kit Fresnel)
    property real caustic: 0.08              // 0..0.4 (warm bottom caustic)
    property real bezelShine: 0.18           // 0..1.0 (Glisse 1.22px diagonal rim shine)
    property real accentRim: 0.16            // 0..0.5 (subtle Material 3 accent rim)
    property real pointerFollow: 1.0         // 0..1.0 (rim light lean toward pointer)

    // Time-of-day screen-space celestial lighting
    property bool timeOfDayEnabled: true
    property real timeOfDayOverrideHour: -1
    property real timeOfDayLightElevation: 0.55
    property real timeOfDayColorStrength: 0.35
    property real timeOfDayNightIntensity: 0.82
    property bool timeOfDayDynamicShadow: true

    // Curved bevel environment mirror (bilalgursen MIRROR)
    property bool mirrorEnabled: true
    property real mirrorLine: 1.0            // 0..1.5
    property real mirrorBand: 0.70           // 0..1.5
    property real mirrorReach: 56            // 12..96 (px)
    property real mirrorGain: 1.8            // 0..3.0

    // Bouncy spring motion & press internal glow
    property bool bouncy: true
    property real bounceIntensity: 1.0       // 0..1.5
    property bool pressGlow: true
    property real pressGlowStrength: 1.0     // 0..2.0
    property real pressLightStrength: 0.18   // 0..0.5
    property bool pullEnabled: true

    // Exterior drop shadow
    property real shadowOpacity: 0.22        // 0..0.6
    property real shadowBlur: 24             // 2..64 (px)
    property real shadowOffsetY: 8           // 0..32 (px)

    // Debug STEP (0..5, 9 = final Liquid Glass)
    property int step: 9

    // Computed live celestial light state (shared across all GlassCard instances)
    property real celestialHour: 12.0
    property string celestialPhase: "noon"
    property vector4d lightPos1: Qt.vector4d(0.5, -0.24, 1.0, 0.55)
    property vector4d lightPos2: Qt.vector4d(0.5, -0.35, 0.22, 0.80)
    property vector4d lightColor1: Qt.vector4d(0.96, 0.99, 1.0, 0.35)
    property vector4d lightColor2: Qt.vector4d(0.76, 0.88, 1.0, 1.0)

    // Independent global Light Mode overrides
    property var lightOverrides: _defaultLightOverrides()

    function _defaultLightOverrides() {
        return {
            frostGamma: 1.4,
            saturation: 1.2,
            blurRadius: 10,
            dispersion: 0.12,
            tint: { r: 255, g: 255, b: 255, a: 0.08 },
            adaptiveScrim: 0.14,
            toneLift: 0.502,
            toneGain: 0.55,
            toneCurve: 0.06,
            shine: 0.297,
            sheen: 0.099,
            hairline: 0.38,
            hairlineCap: 0.30,
            bezelShine: 0.14,
            accentRim: 0.12,
            pressLightStrength: 0.30,
            shadowOpacity: 0.12,
            shadowBlur: 24,
            shadowOffsetY: 8
        };
    }

    function _num(v, fallback) {
        return (typeof v === "number" && isFinite(v)) ? v : fallback;
    }

    function _bool(v, fallback) {
        return (typeof v === "boolean") ? v : fallback;
    }

    function _style(v, fallback) {
        if (v === "hybrid" || v === "frosted" || v === "clear" || v === "liquid") return v;
        return fallback;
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

    function _extractFlatMap(obj) {
        const out = {};
        if (!obj || typeof obj !== "object") return out;
        const surf = (obj.surface && typeof obj.surface === "object") ? obj.surface : obj;
        const mat  = (obj.material && typeof obj.material === "object") ? obj.material : obj;
        const tone = (obj.tone && typeof obj.tone === "object") ? obj.tone : obj;
        const lit  = (obj.lighting && typeof obj.lighting === "object") ? obj.lighting : obj;
        const mir  = (obj.mirror && typeof obj.mirror === "object") ? obj.mirror : obj;
        const mot  = (obj.motion && typeof obj.motion === "object") ? obj.motion : obj;
        const shd  = (obj.shadow && typeof obj.shadow === "object") ? obj.shadow : obj;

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

        if (surf && typeof surf.style === "string") out.surfaceStyle = _style(surf.style, "hybrid");
        if (surf && typeof surf.surfaceStyle === "string") out.surfaceStyle = _style(surf.surfaceStyle, "hybrid");
        takeNum(surf, "squircleSmoothing", "squircleSmoothing", 0, 100);
        takeNum(surf, "tintAmount", "tintAmount", 0, 1);

        takeNum(mat, "bezelWidth", "bezelWidth", 4, 48);
        takeNum(mat, "refraction", "refraction", 0, 2);
        takeNum(mat, "dispersion", "dispersion", 0, 1);
        takeNum(mat, "blurRadius", "blurRadius", 0, 32);
        takeNum(mat, "frostGamma", "frostGamma", 0.4, 2.2);
        takeBool(mat, "highQualityFrost", "highQualityFrost");
        takeNum(mat, "saturation", "saturation", 0.5, 2.2);
        if (mat && mat.tint && typeof mat.tint === "object") {
            out.tint = _tint(mat.tint, { r: 255, g: 255, b: 255, a: 0.08 });
        }
        takeNum(mat, "adaptiveScrim", "adaptiveScrim", 0, 0.8);

        takeNum(tone, "lift", "toneLift", 0, 0.85);
        takeNum(tone, "gain", "toneGain", 0.1, 1.4);
        takeNum(tone, "curve", "toneCurve", 0, 0.8);
        takeNum(tone, "toneLift", "toneLift", 0, 0.85);
        takeNum(tone, "toneGain", "toneGain", 0.1, 1.4);
        takeNum(tone, "toneCurve", "toneCurve", 0, 0.8);

        takeNum(lit, "shine", "shine", 0, 1);
        takeNum(lit, "sheen", "sheen", 0, 0.5);
        takeNum(lit, "hairline", "hairline", 0, 1);
        takeNum(lit, "hairlineCap", "hairlineCap", 0, 1);
        takeNum(lit, "rimIntensity", "rimIntensity", 0, 1.5);
        takeNum(lit, "innerShading", "innerShading", 0, 0.5);
        takeNum(lit, "topReflection", "topReflection", 0, 1);
        takeNum(lit, "fresnel", "fresnel", 0, 0.4);
        takeNum(lit, "caustic", "caustic", 0, 0.4);
        takeNum(lit, "bezelShine", "bezelShine", 0, 1);
        takeNum(lit, "accentRim", "accentRim", 0, 0.5);
        takeNum(lit, "pointerFollow", "pointerFollow", 0, 1);

        const tod = (lit.timeOfDay && typeof lit.timeOfDay === "object") ? lit.timeOfDay : null;
        if (tod) {
            takeBool(tod, "enabled", "timeOfDayEnabled");
            takeNum(tod, "colorStrength", "timeOfDayColorStrength", 0, 1);
            takeBool(tod, "dynamicShadow", "timeOfDayDynamicShadow");
        }

        takeBool(mir, "enabled", "mirrorEnabled");
        takeNum(mir, "line", "mirrorLine", 0, 1.5);
        takeNum(mir, "band", "mirrorBand", 0, 1.5);
        takeNum(mir, "reach", "mirrorReach", 12, 96);
        takeNum(mir, "gain", "mirrorGain", 0, 3);

        takeBool(mot, "bouncy", "bouncy");
        takeNum(mot, "bounceIntensity", "bounceIntensity", 0, 1.5);
        takeBool(mot, "pressGlow", "pressGlow");
        takeNum(mot, "pressGlowStrength", "pressGlowStrength", 0, 2);
        takeNum(mot, "pressLightStrength", "pressLightStrength", 0, 0.5);
        takeBool(mot, "pullEnabled", "pullEnabled");

        takeNum(shd, "opacity", "shadowOpacity", 0, 0.6);
        takeNum(shd, "blur", "shadowBlur", 2, 64);
        takeNum(shd, "offsetY", "shadowOffsetY", 0, 32);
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

        put("surface", "style", "surfaceStyle");
        put("surface", "squircleSmoothing", "squircleSmoothing");
        put("surface", "tintAmount", "tintAmount");

        put("material", "bezelWidth", "bezelWidth");
        put("material", "refraction", "refraction");
        put("material", "dispersion", "dispersion");
        put("material", "blurRadius", "blurRadius");
        put("material", "frostGamma", "frostGamma");
        put("material", "highQualityFrost", "highQualityFrost");
        put("material", "saturation", "saturation");
        put("material", "tint", "tint");
        put("material", "adaptiveScrim", "adaptiveScrim");

        put("tone", "lift", "toneLift");
        put("tone", "gain", "toneGain");
        put("tone", "curve", "toneCurve");

        put("lighting", "shine", "shine");
        put("lighting", "sheen", "sheen");
        put("lighting", "hairline", "hairline");
        put("lighting", "hairlineCap", "hairlineCap");
        put("lighting", "rimIntensity", "rimIntensity");
        put("lighting", "innerShading", "innerShading");
        put("lighting", "topReflection", "topReflection");
        put("lighting", "fresnel", "fresnel");
        put("lighting", "caustic", "caustic");
        put("lighting", "bezelShine", "bezelShine");
        put("lighting", "accentRim", "accentRim");
        put("lighting", "pointerFollow", "pointerFollow");
        putSub("lighting", "timeOfDay", "enabled", "timeOfDayEnabled");
        putSub("lighting", "timeOfDay", "colorStrength", "timeOfDayColorStrength");
        putSub("lighting", "timeOfDay", "dynamicShadow", "timeOfDayDynamicShadow");

        put("mirror", "enabled", "mirrorEnabled");
        put("mirror", "line", "mirrorLine");
        put("mirror", "band", "mirrorBand");
        put("mirror", "reach", "mirrorReach");
        put("mirror", "gain", "mirrorGain");

        put("motion", "bouncy", "bouncy");
        put("motion", "bounceIntensity", "bounceIntensity");
        put("motion", "pressGlow", "pressGlow");
        put("motion", "pressGlowStrength", "pressGlowStrength");
        put("motion", "pressLightStrength", "pressLightStrength");
        put("motion", "pullEnabled", "pullEnabled");

        put("shadow", "opacity", "shadowOpacity");
        put("shadow", "blur", "shadowBlur");
        put("shadow", "offsetY", "shadowOffsetY");
        return block;
    }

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
                ? _tint(lightOverrides.tint, { r: 255, g: 255, b: 255, a: 0.08 })
                : { r: 255, g: 255, b: 255, a: 0.08 };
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
        const nightScale = Math.max(0.2, Math.min(1.2, timeOfDayNightIntensity));
        const colStr = Math.max(0.0, Math.min(1.0, timeOfDayColorStrength));

        const sunPhase = (hour - 6.0) / 12.0;
        const sunAng = Math.max(-0.12, Math.min(1.12, sunPhase)) * Math.PI;
        const sunX = 0.5 - Math.cos(sunAng) * 0.68;
        const sunY = 0.40 - Math.sin(sunAng) * 0.64;
        const sunElev = Math.max(0, Math.sin(Math.max(0, Math.min(1, sunPhase)) * Math.PI));
        const sunWeight = _smoothstep(4.8, 6.8, hour) * (1.0 - _smoothstep(17.2, 19.2, hour));

        const sunLowCol = [1.00, 0.72, 0.46];
        const sunMidCol = [1.00, 0.94, 0.85];
        const sunHighCol = [0.96, 0.99, 1.00];
        const sunCol = (sunElev < 0.45)
            ? _mixRgb(sunLowCol, sunMidCol, _smoothstep(0.0, 0.45, sunElev))
            : _mixRgb(sunMidCol, sunHighCol, _smoothstep(0.45, 1.0, sunElev));

        const nightHour = (hour >= 12.0) ? (hour - 18.0) : (hour + 6.0);
        const moonPhase = nightHour / 12.0;
        const moonAng = Math.max(-0.12, Math.min(1.12, moonPhase)) * Math.PI;
        const moonX = 0.5 - Math.cos(moonAng) * 0.64;
        const moonY = 0.36 - Math.sin(moonAng) * 0.58;
        const moonElev = Math.max(0, Math.sin(Math.max(0, Math.min(1, moonPhase)) * Math.PI));
        const moonRise = (hour >= 12.0) ? _smoothstep(17.0, 19.4, hour) : 1.0;
        const moonSet = (hour < 12.0) ? (1.0 - _smoothstep(4.6, 7.0, hour)) : 1.0;
        const moonWeight = moonRise * moonSet * nightScale;

        const moonCol = _mixRgb([0.70, 0.80, 1.00], [0.80, 0.90, 1.00], _smoothstep(0.0, 1.0, moonElev));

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
            const twi = _smoothstep(0.02, 0.25, moonWeight);
            p2x = _mix(1.0 - sunX, moonX, twi);
            p2y = _mix(-0.35, moonY, twi);
            p2w = _mix(sunWeight * 0.22, moonWeight, twi);
            p2z = _mix(elev * 1.45, elev, twi);
            c2 = _mixRgb([0.76, 0.88, 1.00], moonCol, twi);
        } else {
            p1x = moonX; p1y = moonY; p1w = moonWeight; p1z = elev; c1 = moonCol;
            const twi = _smoothstep(0.02, 0.25, sunWeight);
            p2x = _mix(1.0 - moonX, sunX, twi);
            p2y = _mix(0.15, sunY, twi);
            p2w = _mix(moonWeight * 0.22, sunWeight, twi);
            p2z = _mix(elev * 1.50, elev, twi);
            c2 = _mixRgb([0.62, 0.72, 0.92], sunCol, twi);
        }

        lightPos1 = Qt.vector4d(p1x, p1y, p1w, p1z);
        lightPos2 = Qt.vector4d(p2x, p2y, p2w, p2z);
        lightColor1 = Qt.vector4d(c1[0], c1[1], c1[2], colStr);
        lightColor2 = Qt.vector4d(c2[0], c2[1], c2[2], timeOfDayEnabled ? 1.0 : 0.0);
    }

    // Shift exterior shadow subtly away from celestial light (returns Qt Y-down offset)
    function computeDynamicShadow(baseOffsetY, cardCenterUvX, cardCenterUvY, aspect, lp1, lp2) {
        const mag = Math.max(0, baseOffsetY);
        if (mag < 0.01) return Qt.vector2d(0, 0);
        const w1 = Math.max(0, lp1.z);
        const w2 = Math.max(0, lp2.z);
        const wSum = w1 + w2;
        if (wSum < 0.001) return Qt.vector2d(0, mag);

        const lx = (lp1.x * w1 + lp2.x * w2) / wSum;
        const ly = (lp1.y * w1 + lp2.y * w2) / wSum;
        const lz = Math.max(0.25, (lp1.w * w1 + lp2.w * w2) / wSum);

        const dx = (cardCenterUvX - lx) * Math.max(0.5, aspect);
        const dy = cardCenterUvY - ly;

        const maxShift = mag * 1.35;
        const projX = Math.max(-maxShift, Math.min(maxShift, (dx / lz) * mag * 0.65));
        const rawY = (dy / lz) * mag * 0.75;
        const projY = Math.max(mag * 0.35, Math.min(maxShift, rawY * 0.65 + mag * 0.35));
        return Qt.vector2d(projX, projY);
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

            const surf = (parsed.surface && typeof parsed.surface === "object") ? parsed.surface : parsed;
            const mat  = (parsed.material && typeof parsed.material === "object") ? parsed.material : parsed;
            const tone = (parsed.tone && typeof parsed.tone === "object") ? parsed.tone : parsed;
            const lit  = (parsed.lighting && typeof parsed.lighting === "object") ? parsed.lighting : parsed;
            const mir  = (parsed.mirror && typeof parsed.mirror === "object") ? parsed.mirror : parsed;
            const mot  = (parsed.motion && typeof parsed.motion === "object") ? parsed.motion : parsed;
            const shd  = (parsed.shadow && typeof parsed.shadow === "object") ? parsed.shadow : parsed;
            const dbg  = (parsed.debug && typeof parsed.debug === "object") ? parsed.debug : parsed;

            surfaceStyle = _style(surf.style !== undefined ? surf.style : surf.surfaceStyle, surfaceStyle);
            squircleSmoothing = Math.max(0, Math.min(100, _num(surf.squircleSmoothing, squircleSmoothing)));
            tintAmount = Math.max(0, Math.min(1, _num(surf.tintAmount, tintAmount)));

            bezelWidth = Math.max(4, Math.min(48, _num(mat.bezelWidth, bezelWidth)));
            refraction = Math.max(0, Math.min(2, _num(mat.refraction, refraction)));
            dispersion = Math.max(0, Math.min(1, _num(mat.dispersion, dispersion)));
            blurRadius = Math.max(0, Math.min(32, _num(mat.blurRadius, blurRadius)));
            frostGamma = Math.max(0.4, Math.min(2.2, _num(mat.frostGamma, frostGamma)));
            highQualityFrost = _bool(mat.highQualityFrost, highQualityFrost);
            saturation = Math.max(0.5, Math.min(2.2, _num(mat.saturation, saturation)));
            tint = _tint(mat.tint, tint);
            adaptiveScrim = Math.max(0, Math.min(0.8, _num(mat.adaptiveScrim, adaptiveScrim)));

            toneLift = Math.max(0, Math.min(0.85, _num(tone.lift !== undefined ? tone.lift : tone.toneLift, toneLift)));
            toneGain = Math.max(0.1, Math.min(1.4, _num(tone.gain !== undefined ? tone.gain : tone.toneGain, toneGain)));
            toneCurve = Math.max(0, Math.min(0.8, _num(tone.curve !== undefined ? tone.curve : tone.toneCurve, toneCurve)));

            shine = Math.max(0, Math.min(1, _num(lit.shine, shine)));
            sheen = Math.max(0, Math.min(0.5, _num(lit.sheen, sheen)));
            hairline = Math.max(0, Math.min(1, _num(lit.hairline, hairline)));
            hairlineCap = Math.max(0, Math.min(1, _num(lit.hairlineCap, hairlineCap)));
            rimIntensity = Math.max(0, Math.min(1.5, _num(lit.rimIntensity, rimIntensity)));
            innerShading = Math.max(0, Math.min(0.5, _num(lit.innerShading, innerShading)));
            topReflection = Math.max(0, Math.min(1, _num(lit.topReflection, topReflection)));
            fresnel = Math.max(0, Math.min(0.4, _num(lit.fresnel, fresnel)));
            caustic = Math.max(0, Math.min(0.4, _num(lit.caustic, caustic)));
            bezelShine = Math.max(0, Math.min(1, _num(lit.bezelShine, bezelShine)));
            accentRim = Math.max(0, Math.min(0.5, _num(lit.accentRim, accentRim)));
            pointerFollow = Math.max(0, Math.min(1, _num(lit.pointerFollow, pointerFollow)));

            const tod = (lit.timeOfDay && typeof lit.timeOfDay === "object") ? lit.timeOfDay : null;
            if (tod) {
                timeOfDayEnabled = _bool(tod.enabled, timeOfDayEnabled);
                timeOfDayOverrideHour = _num(tod.overrideHour, timeOfDayOverrideHour);
                timeOfDayLightElevation = Math.max(0.15, Math.min(2.0, _num(tod.lightElevation, timeOfDayLightElevation)));
                timeOfDayColorStrength = Math.max(0, Math.min(1, _num(tod.colorStrength, timeOfDayColorStrength)));
                timeOfDayNightIntensity = Math.max(0.2, Math.min(1.2, _num(tod.nightIntensity, timeOfDayNightIntensity)));
                timeOfDayDynamicShadow = _bool(tod.dynamicShadow, timeOfDayDynamicShadow);
            }

            mirrorEnabled = _bool(mir.enabled, mirrorEnabled);
            mirrorLine = Math.max(0, Math.min(1.5, _num(mir.line, mirrorLine)));
            mirrorBand = Math.max(0, Math.min(1.5, _num(mir.band, mirrorBand)));
            mirrorReach = Math.max(12, Math.min(96, _num(mir.reach, mirrorReach)));
            mirrorGain = Math.max(0, Math.min(3, _num(mir.gain, mirrorGain)));

            bouncy = _bool(mot.bouncy, bouncy);
            bounceIntensity = Math.max(0, Math.min(1.5, _num(mot.bounceIntensity, bounceIntensity)));
            pressGlow = _bool(mot.pressGlow, pressGlow);
            pressGlowStrength = Math.max(0, Math.min(2, _num(mot.pressGlowStrength, pressGlowStrength)));
            pressLightStrength = Math.max(0, Math.min(0.5, _num(mot.pressLightStrength, pressLightStrength)));
            pullEnabled = _bool(mot.pullEnabled, pullEnabled);

            shadowOpacity = Math.max(0, Math.min(0.6, _num(shd.opacity, shadowOpacity)));
            shadowBlur = Math.max(2, Math.min(64, _num(shd.blur, shadowBlur)));
            shadowOffsetY = Math.max(0, Math.min(32, _num(shd.offsetY, shadowOffsetY)));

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
        } else if (key === "surfaceStyle") {
            value = _style(value, "hybrid");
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
            _info: "Liquid Glass parameters modeled on https://github.com/bilalgursen/liquid-glass (hot-reloads live on save). Independent Dark (top-level) and Light ('light' block) global profiles.",
            surface: {
                style: surfaceStyle,
                squircleSmoothing: squircleSmoothing,
                tintAmount: tintAmount
            },
            material: {
                bezelWidth: bezelWidth,
                refraction: refraction,
                dispersion: dispersion,
                blurRadius: blurRadius,
                frostGamma: frostGamma,
                highQualityFrost: highQualityFrost,
                saturation: saturation,
                tint: tint,
                adaptiveScrim: adaptiveScrim
            },
            tone: {
                lift: toneLift,
                gain: toneGain,
                curve: toneCurve
            },
            lighting: {
                shine: shine,
                sheen: sheen,
                hairline: hairline,
                hairlineCap: hairlineCap,
                rimIntensity: rimIntensity,
                innerShading: innerShading,
                topReflection: topReflection,
                fresnel: fresnel,
                caustic: caustic,
                bezelShine: bezelShine,
                accentRim: accentRim,
                pointerFollow: pointerFollow,
                timeOfDay: {
                    enabled: timeOfDayEnabled,
                    overrideHour: timeOfDayOverrideHour,
                    lightElevation: timeOfDayLightElevation,
                    colorStrength: timeOfDayColorStrength,
                    nightIntensity: timeOfDayNightIntensity,
                    dynamicShadow: timeOfDayDynamicShadow
                }
            },
            mirror: {
                enabled: mirrorEnabled,
                line: mirrorLine,
                band: mirrorBand,
                reach: mirrorReach,
                gain: mirrorGain
            },
            motion: {
                bouncy: bouncy,
                bounceIntensity: bounceIntensity,
                pressGlow: pressGlow,
                pressGlowStrength: pressGlowStrength,
                pressLightStrength: pressLightStrength,
                pullEnabled: pullEnabled
            },
            shadow: {
                opacity: shadowOpacity,
                blur: shadowBlur,
                offsetY: shadowOffsetY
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
        onLoaded: {
            const raw = text();
            if (raw && raw.trim().length > 0) root.applyConfigText(raw);
            else exampleConfigFile.reload();
        }
        onLoadFailed: exampleConfigFile.reload()
        onFileChanged: {
            if (!root._suppressReload) reloadTimer.restart();
        }
    }

    FileView {
        id: exampleConfigFile
        path: root.exampleConfigPath
        preload: false
        onLoaded: {
            const raw = text();
            if (raw && raw.trim().length > 0) root.applyConfigText(raw);
            else repoExampleConfigFile.reload();
        }
        onLoadFailed: repoExampleConfigFile.reload()
    }

    FileView {
        id: repoExampleConfigFile
        path: root.repoExampleConfigPath
        preload: false
        onLoaded: root.applyConfigText(text())
    }

    Timer {
        id: reloadTimer
        interval: 60
        onTriggered: configFile.reload()
    }
}
