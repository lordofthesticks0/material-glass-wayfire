#version 440

// Qt 6 Liquid Glass Fragment Shader
// Reworked from https://github.com/bilalgursen/liquid-glass (MIT)
// (incorporating unzoid/liquid-glass Apple frosted/clear faces + Glisse/kit liquid optics)
// Includes:
// - Analytic closed-form Apple Squircle SDF (0.8125 smoothing, zero Newton iterations)
// - 4 unified surface modes: hybrid (0), frosted (1), clear (2), liquid (3)
// - Quarter-lens bezel refraction (tabProfile) + smooth corner field() seam elimination
// - Gamma-weighted golden-angle optical frost (faceFrost) with MultiEffect handoff
// - 7-tap spectral chromatic dispersion along curved rims
// - Quadratic luminance tone curve + chroma-damped saturation + 1px edge double-sided blend
// - Crisp Simpson-weighted 1.02px rim specular (faceFinish) + 0.85px exterior hairline (faceHairline)
// - Kit liquid lighting: topDim, 3-band sculptural inner shading, Fresnel, 3-sample curved MIRROR, caustic, Glisse bezelShine
// - Universal luminance-preserving press GLOW (L^(1/(1+glow))) + held white press LIGHT
// - Subtle Material 3 accent rim + debug steps 0..5 & 9

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float cornerRadius;
    float squircleSmooth;    // 0..1 (1.0 -> Apple 0.8125 squircle)
    float padPx;             // Outward quad margin in logical px (0 in barMode, 4.0 for cards)

    vec2 itemSize;           // Logical card size (W, H) without padPx
    vec2 screenSize;         // Logical screen size

    vec4 uvRect;             // (x0/W, y0/H, x1/W, y1/H) of the EXPANDED shader quad
    vec4 tintColor;          // Straight RGBA (r, g, b, tintAlpha)

    vec4 modeParams;         // x=surfaceMode (0=hybrid,1=frosted,2=clear,3=liquid), y=darkProgress, z=hasBackdrop, w=barMode (0, 1, or cropH > 1.5)
    vec4 faceTone;           // x=lift, y=gain, z=curve, w=saturation
    vec4 faceBend;           // x=bezelPx, y=pullStrength, z=dimAmount, w=frostGamma
    vec4 faceLight;          // x=shine, y=sheen, z=hairline, w=hairlineCap
    vec4 frostParams;        // x=blurSigmaPx, y=dispersion, z=adaptiveScrim, w=dpr
    vec4 liquidLight;        // x=kitLightMix (0..1), y=rimIntensity, z=innerShading, w=topReflection
    vec4 liquidExtra;        // x=fresnel, y=caustic, z=rimWidth, w=bezelShine
    vec4 mirrorParams;       // x=mirrorLine, y=mirrorBand, z=mirrorReachPx, w=mirrorGain
    vec4 aimParams;          // x=lightDirX, y=lightDirY (Qt Y-down unit vec), z=lightFollow (0..1), w=stepMode (0..5, 9=final)
    vec4 pressGlow;          // x=localX, y=localY (centered px, Y-down), z=radiusPx, w=amount
    vec4 pressLight;         // x=localX, y=localY (centered px, Y-down), z=radiusPx, w=strength
    vec4 lightTint;          // rgb=ambient celestial light tint, a=colorStrength (0..1)
    vec4 accentRim;          // rgb=Theme.accent, a=accentRimStrength (0..0.5)
};

layout(binding = 1) uniform sampler2D bgTex;
layout(binding = 2) uniform sampler2D blurredBgTex;

const float PI = 3.14159265359;
const float HALF_PI = 1.57079632679;
const float QUARTER_PI = 0.78539816339;

const vec3 K_FROST_8[8] = vec3[8](
    vec3( 0.212895,  0.547569, 0.311587),
    vec3(-0.912548, -0.450250, 0.220637),
    vec3( 1.261332, -0.367181, 0.156236),
    vec3(-0.807000,  1.328474, 0.110632),
    vec3(-0.342793, -1.728843, 0.078340),
    vec3( 1.570512,  1.153348, 0.055473),
    vec3(-2.105873,  0.228754, 0.039281),
    vec3( 1.501999, -1.709194, 0.027815)
);

const vec3 K_FROST_12[12] = vec3[12](
    vec3( 0.173828,  0.447088, 0.219419),
    vec3(-0.745092, -0.367627, 0.174318),
    vec3( 1.029874, -0.299802, 0.138487),
    vec3(-0.658913,  1.084695, 0.110021),
    vec3(-0.279889, -1.411595, 0.087406),
    vec3( 1.282318,  0.941705, 0.069440),
    vec3(-1.719438,  0.186777, 0.055167),
    vec3( 1.226377, -1.395551, 0.043827),
    vec3( 0.040868,  1.977397, 0.034819),
    vec3(-1.443958, -1.512271, 0.027662),
    vec3( 2.193310,  0.146892, 0.021976),
    vec3(-1.796382,  1.437152, 0.017459)
);

const vec3 K_FROST_16[16] = vec3[16](
    vec3( 0.150540,  0.387190, 0.169203),
    vec3(-0.645269, -0.318375, 0.142383),
    vec3( 0.891897, -0.259636, 0.119814),
    vec3(-0.570635,  0.939373, 0.100823),
    vec3(-0.242391, -1.222477, 0.084842),
    vec3( 1.110520,  0.815540, 0.071394),
    vec3(-1.489077,  0.161753, 0.060077),
    vec3( 1.062073, -1.208583, 0.050555),
    vec3( 0.035393,  1.712476, 0.042541),
    vec3(-1.250505, -1.309665, 0.035798),
    vec3( 1.899462,  0.127212, 0.030124),
    vec3(-1.555713,  1.244610, 0.025349),
    vec3( 0.319456, -2.052413, 0.021331),
    vec3( 1.195976,  1.797012, 0.017950),
    vec3(-2.171973, -0.536004, 0.015105),
    vec3( 2.030192, -1.108260, 0.012711)
);

const vec3 K_WIDE_8[8] = vec3[8](
    vec3( 0.090594,  0.233008, 0.212318),
    vec3(-0.388318, -0.191596, 0.178480),
    vec3( 0.536737, -0.156247, 0.150034),
    vec3(-0.343404,  0.565308, 0.126122),
    vec3(-0.145869, -0.735678, 0.106022),
    vec3( 0.668303,  0.490786, 0.089124),
    vec3(-0.896116,  0.097342, 0.074920),
    vec3( 0.639148, -0.727317, 0.062979)
);

float faceLuma(vec3 c) {
    return dot(c, vec3(0.2126, 0.7152, 0.0722));
}

float dimCurve(float k) {
    return pow(clamp(k, 0.0, 1.0), 1.0 / 2.2);
}

vec3 dimCurve3(vec3 k) {
    return pow(clamp(k, 0.0, 1.0), vec3(1.0 / 2.2));
}

vec3 hsv2rgb(vec3 c) {
    vec4 K = vec4(1.0, 2.0 / 3.0, 1.0 / 3.0, 3.0);
    vec3 p = abs(fract(c.xxx + K.xyz) * 6.0 - K.www);
    return c.z * mix(K.xxx, clamp(p - K.xxx, 0.0, 1.0), c.y);
}

// -----------------------------------------------------------------------------
// Backdrop Sampling Helpers
// -----------------------------------------------------------------------------
vec2 toTexUV(vec2 screenUv, float texScaleY) {
    return clamp(vec2(screenUv.x, screenUv.y * texScaleY), vec2(0.0005), vec2(0.9995));
}

vec3 sampleBg(vec2 screenUv, float lod, float texScaleY) {
    return textureLod(bgTex, toTexUV(screenUv, texScaleY), lod).rgb;
}

vec3 sampleBlurred(vec2 screenUv, float texScaleY) {
    vec2 uv = toTexUV(screenUv, texScaleY);
    vec4 c = texture(blurredBgTex, uv);
    return (c.a > 0.05) ? c.rgb : texture(bgTex, uv).rgb;
}

// -----------------------------------------------------------------------------
// Analytic Closed-Form Apple Squircle SDF (unzoid / bilalgursen/liquid-glass)
// -----------------------------------------------------------------------------
float roundRect(vec2 p, vec2 b, float r) {
    vec2 q = abs(p) - b + r;
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

vec2 squircleTurn(float s, float psi) {
    float from = HALF_PI - QUARTER_PI * s;
    if (s < 1e-3 || psi <= from) return vec2(1.0, 0.0);
    float span = HALF_PI + atan(s) - from;
    float root = sqrt(1.0 + s * s);
    float m1 = s * root * span;
    float k1 = s * s * (-0.76417 + s * (0.00658 + s * (1.63745 - 0.77474 * s)));
    float k2 = s * s * (0.29963 + s * (-0.15395 + s * (0.60184 + 0.57503 * s)));
    float u = clamp((psi - from) / span, 0.0, 1.0);
    float v = 1.0 - u;
    float bump = u * u * v * v;
    float bumps = 2.0 * u * v * v - 2.0 * u * u * v;
    float at = 1.0 + u * u * ((3.0 - 2.0 * u) * (root - 1.0) + (u - 1.0) * m1) + k1 * bump + k2 * bump * u;
    float slope = u * (6.0 * v * (root - 1.0) + (3.0 * u - 2.0) * m1) + k1 * bumps + k2 * (bumps * u + bump);
    return vec2(at, slope / span);
}

float squircle(vec2 p, vec2 b, float r, float much) {
    r = min(r, min(b.x, b.y));
    vec2 q = abs(p) - b + r;
    float edge = max(q.x, q.y) - r;
    if (r < 1e-3) return edge;
    vec2 s = clamp(b / r - 1.0, 0.0, 0.8125 * much);
    float span = length(q);
    if (span < 1e-4 || q.y < -s.y * q.x || q.x < -s.x * q.y) return edge;
    float phi = atan(q.y, q.x);
    bool top = phi > QUARTER_PI;
    vec2 turn = squircleTurn(top ? s.x : s.y, top ? phi : HALF_PI - phi);
    float slope = turn.y / turn.x;
    return max((span - r * turn.x) * inversesqrt(1.0 + slope * slope), edge);
}

float shapeSDF(vec2 p, vec2 halfSize, float cr, float smoothAmt, bool isBar) {
    if (isBar) return p.y - halfSize.y;
    if (smoothAmt > 0.001) return squircle(p, halfSize, cr, smoothAmt);
    return roundRect(p, halfSize, cr);
}

// Smooth-corner field for bezel refraction direction (avoids diagonal seams on tight corners)
float fieldSDF(vec2 p, vec2 halfSize, float minCornerR, float smoothAmt, bool isBar) {
    if (isBar) return p.y - halfSize.y;
    if (smoothAmt > 0.001) return squircle(p, halfSize, minCornerR, smoothAmt);
    return roundRect(p, halfSize, minCornerR);
}

// -----------------------------------------------------------------------------
// Optical Profiles & Anti-Aliased Rim Lines (unzoid / bilalgursen)
// -----------------------------------------------------------------------------
float tabProfile(float within, float band) {
    float t = clamp(within / max(band, 1e-4), 0.0, 1.0);
    return 1.0 - sqrt(t * (2.0 - t));
}

float faceCover(float d, float px) {
    return 1.0 - smoothstep(-0.8 * px, 0.8 * px, d);
}

// 3-tap Simpson-weighted anti-aliased line fading from d=0 towards positive d
float faceLine(float d, float width, float px) {
    float line = 7.0 * (faceCover(d - width * 0.173, px) + faceCover(d - width * 0.827, px))
               + 16.0 * faceCover(d - width * 0.5, px);
    return max(line / 30.0 - faceCover(d, px), 0.0);
}

float faceHairline(vec3 page, vec2 n, float d, float px, vec2 dark) {
    return faceLine(d, 0.85, px) * min(dark.x * mix(dark.y, 1.0, 1.0 - abs(n.y)) / max(faceLuma(page), 0.35), 0.9);
}

float bevelHeight(float d, float bezelPx) {
    float t = pow(clamp(-d / max(bezelPx, 1.0), 0.0, 1.0), 1.0 / 1.4);
    return sqrt(max(1.0 - (1.0 - t) * (1.0 - t), 0.0));
}

// -----------------------------------------------------------------------------
// Gamma-Weighted Optical Frost (faceFrost) + Hybrid MultiEffect Handoff
// -----------------------------------------------------------------------------
vec3 faceFrost(vec2 centerScreenUv, float sigmaPx, float gamma, vec2 safeScreen, float texScaleY, float safeDpr, bool highQuality) {
    if (sigmaPx <= 0.05) {
        return sampleBg(centerScreenUv, 0.0, texScaleY);
    }

    float g = max(gamma, 0.25);
    float invG = 1.0 / g;
    vec2 invScreen = 1.0 / safeScreen;

    vec4 blurProbe = texture(blurredBgTex, toTexUV(centerScreenUv, texScaleY));
    bool hasBlurTex = (blurProbe.a > 0.05);

    // Wide frost: 8-tap precomputed golden-angle gamma-weighted gather over pre-blurred MultiEffect pyramid
    if (hasBlurTex && sigmaPx > 12.0) {
        float rMax = clamp(sigmaPx * 0.55, 4.0, 26.0);
        vec2 scaleUv = rMax * invScreen;
        vec3 sum = vec3(0.0);
        for (int i = 0; i < 8; i++) {
            vec3 k = K_WIDE_8[i];
            vec3 c = sampleBlurred(centerScreenUv + k.xy * scaleUv, texScaleY);
            sum += pow(max(c, vec3(0.0)), vec3(g)) * k.z;
        }
        return pow(max(sum, vec3(0.0)), vec3(invG));
    }

    // Crisp-to-medium frost: adaptive 8/12-tap (or 16-tap HQ override) precomputed golden-angle spiral
    float lod = max(log2(max(sigmaPx * 0.8 * safeDpr, 1.0)) - 0.5, 0.0);
    vec2 scaleUv = sigmaPx * invScreen;
    vec3 sum = vec3(0.0);
    if (highQuality) {
        for (int i = 0; i < 16; i++) {
            vec3 k = K_FROST_16[i];
            vec3 c = sampleBg(centerScreenUv + k.xy * scaleUv, lod, texScaleY);
            sum += pow(max(c, vec3(0.0)), vec3(g)) * k.z;
        }
    } else if (sigmaPx <= 4.0) {
        for (int i = 0; i < 8; i++) {
            vec3 k = K_FROST_8[i];
            vec3 c = sampleBg(centerScreenUv + k.xy * scaleUv, lod, texScaleY);
            sum += pow(max(c, vec3(0.0)), vec3(g)) * k.z;
        }
    } else {
        for (int i = 0; i < 12; i++) {
            vec3 k = K_FROST_12[i];
            vec3 c = sampleBg(centerScreenUv + k.xy * scaleUv, lod, texScaleY);
            sum += pow(max(c, vec3(0.0)), vec3(g)) * k.z;
        }
    }
    vec3 spiralCol = pow(max(sum, vec3(0.0)), vec3(invG));

    if (hasBlurTex && sigmaPx > 8.0) {
        float handoff = smoothstep(8.0, 12.0, sigmaPx);
        vec3 blurCol = blurProbe.rgb;
        return mix(spiralCol, blurCol, handoff * 0.55);
    }
    return spiralCol;
}

// -----------------------------------------------------------------------------
// Face Finish Lighting (unzoid / bilalgursen faceFinish)
// -----------------------------------------------------------------------------
vec3 faceFinish(vec3 seen, vec2 n, float d, float px, float cover, vec2 light, vec2 aimDir, float follow, vec3 lightCol) {
    if (d <= -18.0) return seen;
    float depth = max(-d, 0.0);
    vec2 from = normalize(mix(vec2(0.0, -1.0), aimDir, follow) + vec2(1e-4, 0.0));
    float facing = (follow > 0.001) ? dot(n, from) : -n.y;
    float flank = 1.0 - abs(facing);
    float bump = (depth < 7.0) ? smoothstep(0.0, 7.0, depth) : (1.0 - smoothstep(7.0, 18.0, depth));
    seen *= 1.0 - 0.019 * (max(facing, 0.0) * bump + flank * (1.0 - smoothstep(5.0, 17.0, depth)));
    float shine = abs(facing * facing * facing);
    shine *= mix(1.0, (facing > 0.0) ? 2.4 : 0.6, follow);
    seen += (1.0 - seen) * lightCol * light.y * shine * max(1.0 - depth / 6.0, 0.0);
    return min(seen + lightCol * light.x * shine * faceLine(-d, 1.02, px) / max(cover, 1e-4), vec3(1.0));
}

void main() {
    vec2 safeSize = max(itemSize, vec2(2.0));
    vec2 halfSize = safeSize * 0.5;
    vec2 quadSize = safeSize + vec2(padPx * 2.0);
    // Centered logical CSS pixel coordinates (Qt Y-down: top = -halfSize.y, bottom = +halfSize.y)
    vec2 local = (qt_TexCoord0 - 0.5) * quadSize;

    float halfMin = min(halfSize.x, halfSize.y);
    float cr = min(cornerRadius, halfMin);
    bool isBar = (modeParams.w > 0.5);
    int stepInt = int(aimParams.w + 0.5);

    vec2 safeScreen = max(screenSize, vec2(1.0));
    float cropH = (modeParams.w > 1.5) ? min(modeParams.w, safeScreen.y) : safeScreen.y;
    float texScaleY = safeScreen.y / max(cropH, 1.0);
    float safeDpr = max(frostParams.w, 1.0);
    float px = 1.0 / safeDpr;

    vec2 bgUV = mix(uvRect.xy, uvRect.zw, qt_TexCoord0);
    float dist = shapeSDF(local, halfSize, cr, squircleSmooth, isBar);
    float cover = isBar ? 1.0 : faceCover(dist, px);

    // Exterior dark hairline (faceHairline) & subtle press glow halo outside the glass edge
    vec4 outsideCol = vec4(0.0);
    if (!isBar && cover < 1.0) {
        if (dist < 2.5 && faceLight.z > 0.001 && modeParams.z > 0.5) {
            float e = 0.5;
            vec2 nOut = normalize(vec2(
                shapeSDF(local + vec2(e, 0.0), halfSize, cr, squircleSmooth, false) - dist,
                shapeSDF(local + vec2(0.0, e), halfSize, cr, squircleSmooth, false) - dist
            ) + 1e-6);
            float hAlpha = faceHairline(sampleBg(bgUV, 0.0, texScaleY), nOut, dist, px, faceLight.zw);
            outsideCol = vec4(0.0, 0.0, 0.0, clamp(hAlpha, 0.0, 0.95));
        }
        if (pressGlow.w > 0.001 && padPx > 0.5 && dist > -1.0) {
            vec2 gd = (local - pressGlow.xy) / max(pressGlow.z, 1.0);
            float gAt = pressGlow.w * exp(-dot(gd, gd));
            float halo = clamp(gAt * 0.14 * exp(-max(dist, 0.0) / 3.0) * smoothstep(padPx, 0.5, dist), 0.0, 0.45);
            if (halo > 0.001) {
                outsideCol = vec4(vec3(1.0), halo) + outsideCol * (1.0 - halo);
            }
        }
    }

    if (cover <= 0.0005) {
        fragColor = vec4(outsideCol.rgb * outsideCol.a, outsideCol.a) * qt_Opacity;
        return;
    }

    float within = max(-dist, 0.0);
    float bezelPx = clamp(faceBend.x, 1.0, halfMin);
    float kitLightMix = clamp(liquidLight.x, 0.0, 1.0);
    float mirrorReach = mirrorParams.z;
    float maxRimReach = max(bezelPx, max(18.0, (kitLightMix > 0.001) ? min(halfMin * 0.58, max(mirrorReach, 24.0)) : 14.0));

    // Outward 2D surface normal (skipped for deep interior pixels)
    vec2 n = vec2(0.0, -1.0);
    if (isBar) {
        n = vec2(0.0, 1.0);
    } else if (within < maxRimReach || stepInt <= 2) {
        float e = 0.5;
        vec2 g = vec2(
            shapeSDF(local + vec2(e, 0.0), halfSize, cr, squircleSmooth, false) - shapeSDF(local - vec2(e, 0.0), halfSize, cr, squircleSmooth, false),
            shapeSDF(local + vec2(0.0, e), halfSize, cr, squircleSmooth, false) - shapeSDF(local - vec2(0.0, e), halfSize, cr, squircleSmooth, false)
        );
        float len = length(g);
        n = (len > 1e-6) ? (g / len) : vec2(0.0, -1.0);
    }

    // Smooth-corner bezel refraction direction (avoids diagonal seams on tight corners)
    vec2 bendDir = n;
    if (!isBar && within < bezelPx && cr < bezelPx * 0.98) {
        float fieldR = min(max(cr, bezelPx), max(halfMin - 0.5, 0.5));
        float e = 0.5;
        float fd = fieldSDF(local, halfSize, fieldR, squircleSmooth, false);
        vec2 fg = vec2(
            fieldSDF(local + vec2(e, 0.0), halfSize, fieldR, squircleSmooth, false) - fd,
            fieldSDF(local + vec2(0.0, e), halfSize, fieldR, squircleSmooth, false) - fd
        );
        float flen = length(fg);
        if (flen > 1e-6) bendDir = fg / flen;
    }

    // Quarter-lens bezel pull (tabProfile)
    float pullPx = (within < bezelPx) ? (halfMin * faceBend.y * tabProfile(within, bezelPx)) : 0.0;
    vec2 baseUV = bgUV - (bendDir * pullPx) / safeScreen;

    // Debug modes 0..2 (SDF, Normal HSV, Bezel Pull)
    if (stepInt == 0) {
        vec3 col = vec3(within / max(halfMin, 1.0)) * 2.0;
        col = mix(col, vec3(1.0), 1.0 - smoothstep(0.0, 1.5, abs(dist)));
        fragColor = vec4(col * cover, cover) * qt_Opacity;
        return;
    } else if (stepInt == 1) {
        float hue = fract(atan(n.y, n.x) / (2.0 * PI) + 1.0);
        vec3 col = hsv2rgb(vec3(hue, 1.0, 1.0));
        fragColor = vec4(col * cover, cover) * qt_Opacity;
        return;
    } else if (stepInt == 2) {
        vec3 col = vec3(clamp(pullPx / max(bezelPx, 1.0), 0.0, 1.0));
        fragColor = vec4(col * cover, cover) * qt_Opacity;
        return;
    }

    float blurSigma = max(frostParams.x, 0.0);
    float dispAmt = max(frostParams.y, 0.0);
    vec3 tintRGB = tintColor.rgb;
    float tintA = clamp(tintColor.a, 0.0, 1.0);

    vec3 glass;
    float outAlpha = 1.0;

    if (modeParams.z > 0.5) {
        vec2 spreadPx = bendDir * pullPx * dispAmt * 0.45;
        float spreadDevSq = dot(spreadPx, spreadPx) * safeDpr * safeDpr;
        bool doSplit = (dispAmt > 0.001 && spreadDevSq >= 0.04);

        vec3 frost;
        if (blurSigma <= 0.05) {
            if (doSplit) {
                // Exact 7-tap spectral chromatic dispersion (Glisse / bilalgursen engine.ts)
                vec2 spUV = spreadPx / safeScreen;
                float wideLod = max(log2(max(length(spreadPx) * safeDpr / 3.0, 1.0)), 0.0);
                vec3 a = sampleBg(baseUV + spUV, wideLod, texScaleY);
                vec3 b = sampleBg(baseUV + spUV * 0.6667, wideLod, texScaleY);
                vec3 c = sampleBg(baseUV + spUV * 0.3333, wideLod, texScaleY);
                vec3 d = sampleBg(baseUV, wideLod, texScaleY);
                vec3 f = sampleBg(baseUV - spUV * 0.3333, wideLod, texScaleY);
                vec3 g = sampleBg(baseUV - spUV * 0.6667, wideLod, texScaleY);
                vec3 k = sampleBg(baseUV - spUV, wideLod, texScaleY);
                frost = vec3(
                    (a.r + b.r * 0.6667 + c.r * 0.3333) * 0.5,
                    (b.g * 0.3333 + c.g * 0.6667 + d.g + f.g * 0.6667 + g.g * 0.3333) / 3.0,
                    (f.b * 0.3333 + g.b * 0.6667 + k.b) * 0.5
                );
            } else {
                frost = sampleBg(baseUV, 0.0, texScaleY);
            }
        } else {
            frost = faceFrost(baseUV, blurSigma, faceBend.w, safeScreen, texScaleY, safeDpr, modeParams.z > 1.5);
            if (doSplit && within < bezelPx) {
                vec2 spUV = (spreadPx * 0.78) / safeScreen;
                vec3 cR = (blurSigma < 3.5) ? sampleBg(baseUV + spUV, 0.5, texScaleY) : sampleBlurred(baseUV + spUV, texScaleY);
                vec3 cG = (blurSigma < 3.5) ? sampleBg(baseUV, 0.5, texScaleY) : sampleBlurred(baseUV, texScaleY);
                vec3 cB = (blurSigma < 3.5) ? sampleBg(baseUV - spUV, 0.5, texScaleY) : sampleBlurred(baseUV - spUV, texScaleY);
                frost = clamp(vec3(frost.r + (cR.r - cG.r), frost.g, frost.b + (cB.b - cG.b)), 0.0, 1.0);
            }
        }

        if (stepInt == 3) {
            fragColor = vec4(frost * cover, cover) * qt_Opacity;
            return;
        }

        // Apply optional clear-mode dim
        if (faceBend.z > 0.001) {
            frost *= (1.0 - clamp(faceBend.z, 0.0, 0.85));
        }

        // Tone curve (faceGlass) or vibrancy (clear / liquid)
        vec3 seen;
        if (faceTone.x > 0.0001) {
            float luma = faceLuma(frost);
            float most = max(max(frost.r, frost.g), frost.b);
            float chroma = most - min(min(frost.r, frost.g), frost.b);
            float sat = faceTone.w * (1.0 - 0.38 * smoothstep(0.12, 0.72, chroma));
            seen = clamp(vec3(faceTone.x + luma * (faceTone.y - faceTone.z * luma)) + (frost - luma) * sat, 0.0, 1.0);
            // Outermost 1px edge sees both sides of the edge
            if (!isBar && within < 1.0) {
                float outer = max(16.0, halfMin * 0.5) * tabProfile(within, max(16.0, halfMin * 0.4));
                vec3 outerCol = sampleBlurred(bgUV + (n * outer) / safeScreen, texScaleY);
                seen = mix(seen, outerCol, 0.6 * (1.0 - within));
            }
        } else {
            seen = max(mix(vec3(faceLuma(frost)), frost, faceTone.w), 0.0);
        }

        // Luminance-preserving colored tint (bilalgursen uFaceTint)
        if (tintA > 0.001) {
            seen = mix(seen, clamp(tintRGB * (0.75 + 0.5 * faceLuma(seen)), 0.0, 1.0), tintA);
        }

        // Mode-aware adaptive contrast scrim
        if (frostParams.z > 0.001) {
            float bgL = faceLuma(seen);
            float darkP = clamp(modeParams.y, 0.0, 1.0);
            float darkScrim = smoothstep(0.45, 0.95, bgL) * frostParams.z * 0.65;
            float lightScrim = smoothstep(0.32, 0.04, bgL) * frostParams.z * 0.32;
            seen = mix(seen, vec3(0.06, 0.07, 0.10), darkScrim * darkP);
            seen = mix(seen, vec3(0.96, 0.97, 0.99), lightScrim * (1.0 - darkP));
        }

        if (stepInt == 4) {
            fragColor = vec4(seen * cover, cover) * qt_Opacity;
            return;
        }

        vec3 lightCol = mix(vec3(1.0), lightTint.rgb, clamp(lightTint.a, 0.0, 1.0) * 0.55);
        vec2 aimDir = aimParams.xy;
        float aimFollow = clamp(aimParams.z, 0.0, 1.0);

        // ---------------------------------------------------------------------
        // Branch A: Apple / Unzoid faceFinish + Surrounding Color Spill
        // ---------------------------------------------------------------------
        vec3 faceLit = seen;
        if (kitLightMix < 0.999) {
            faceLit = faceFinish(seen, n, dist, px, cover, faceLight.xy, aimDir, aimFollow, lightCol);

            bool crisp = (blurSigma <= 0.05);
            float spillReach = min(crisp ? 5.0 : 12.0, 0.6 * halfMin);
            if (!isBar && within < spillReach && mirrorReach > 1.0 && mirrorParams.w > 0.01) {
                float wash = 1.0 - within / max(spillReach, 1e-4);
                vec2 edgeUV = bgUV - (n * dist) / safeScreen;
                vec2 rayUV = (n * mirrorReach) / safeScreen;
                vec3 farC = sampleBlurred(edgeUV + rayUV, texScaleY);
                vec3 nearby = max(
                    0.42 * sampleBlurred(edgeUV + rayUV * 0.33, texScaleY) +
                    0.34 * sampleBlurred(edgeUV + rayUV * 0.66, texScaleY) +
                    0.24 * farC,
                    0.62 * farC
                );
                float hue = max(max(nearby.r, nearby.g), nearby.b) - min(min(nearby.r, nearby.g), nearby.b);
                if (hue > 0.008) {
                    vec3 delta = max(nearby - sampleBlurred(edgeUV, texScaleY), vec3(0.0));
                    float peak = max(max(delta.r, delta.g), delta.b);
                    if (peak > 0.0) {
                        float bevelLine = faceLine(-dist, 1.2, px) / max(cover, 1e-4);
                        vec2 off = (local - n * dist) / max(halfSize, vec2(1.0));
                        float glint = 1.0 - smoothstep(0.0, 0.75, abs(dot(off, vec2(-n.y, n.x))));
                        faceLit += (1.0 - faceLit) * delta * (crisp ? 0.55 : inversesqrt(0.05 + peak))
                                 * smoothstep(0.008, 0.075, hue)
                                 * (0.3 * wash * wash + (0.66 + 0.2 * glint) * bevelLine)
                                 * clamp(mirrorParams.x, 0.0, 1.5);
                    }
                }
            }
        }

        // ---------------------------------------------------------------------
        // Branch B: Bilal's Kit Liquid Lighting (liquid mode & hybrid-dark kitLight)
        // ---------------------------------------------------------------------
        vec3 kitLit = seen;
        if (kitLightMix > 0.001) {
            float scale = clamp(min(safeSize.x, safeSize.y) / 120.0, 0.35, 1.4);
            float ny = local.y / max(halfSize.y, 1.0);
            float nx = local.x / max(halfSize.x, 1.0);

            // Top reflection dimming (sRGB-compensated)
            float topRefl = (1.0 - smoothstep(-0.05, 0.75, ny)) * (1.0 - nx * 0.12) * liquidLight.w * 0.6;
            kitLit *= dimCurve3(1.0 - vec3(1.0, 1.0, 0.72) * topRefl);

            if (within < maxRimReach) {
                float up = clamp(-n.y, 0.0, 1.0);
                float right = clamp(n.x, 0.0, 1.0);
                float left = clamp(-n.x, 0.0, 1.0);
                float down = clamp(n.y, 0.0, 1.0);

                // 3-band sculptural inner glass shading
                if (!isBar && liquidLight.z > 0.001) {
                    float inner = liquidLight.z;
                    float innerBand = smoothstep(-bezelPx * 0.19, -bezelPx * 0.024, dist);
                    kitLit *= dimCurve(1.0 - innerBand * (up + left * 0.6 + right * 0.3 + down * 0.15) * inner * 2.2);
                    float deepBand = smoothstep(-bezelPx * 0.73, -bezelPx * 0.13, dist);
                    kitLit *= dimCurve(1.0 - deepBand * left * inner * 2.0);
                    float hx = (dist + bezelPx * 0.45) / max(bezelPx * 0.26, 0.5);
                    float ring = exp(-hx * hx);
                    kitLit *= dimCurve(1.0 - ring * (right * 0.9 + up * 0.5 + left * 0.4 + down * 0.3) * inner * 1.5);
                }

                // Heightfield 3D normal for Fresnel & caustic
                float h0 = bevelHeight(dist, bezelPx);
                float depth = clamp(1.0 - h0, 0.0, 1.0);
                float fresnel = 0.0;
                if (liquidExtra.x > 0.001 && within < bezelPx) {
                    float eH = 1.25 * scale;
                    float dX = shapeSDF(local + vec2(eH, 0.0), halfSize, cr, squircleSmooth, isBar);
                    float dY = shapeSDF(local + vec2(0.0, eH), halfSize, cr, squircleSmooth, isBar);
                    vec2 gradH = vec2(bevelHeight(dX, bezelPx) - h0, bevelHeight(dY, bezelPx) - h0) / max(eH, 1e-4);
                    vec3 n3 = normalize(vec3(-gradH * 42.0 * scale, 1.0));
                    fresnel = pow(clamp(1.0 - n3.z, 0.0, 1.0), 6.0);
                }

                // Rim line + directional studio/aimed lighting
                float rimW = max(px * 1.1, 0.85) * max(liquidExtra.z, 0.2);
                float rimLine = 1.0 - smoothstep(0.0, rimW * 1.6, abs(dist + rimW * 1.8));
                float fall = exp(-(local.y / (30.0 * max(scale, 0.5))) * (local.y / (30.0 * max(scale, 0.5))));
                float studio = right * right * fall * 0.9 + down * down * 0.2 + left * left * 0.55;
                float lightCos = dot(n, aimDir);
                float facing = clamp(lightCos, 0.0, 1.0);
                float away = clamp(-lightCos, 0.0, 1.0);
                float aimed = facing * facing * 0.9 + away * away * 0.55;
                float lean = aimFollow * 0.45;
                float rimDir = mix(studio, aimed, lean);
                float front = mix(right, facing, lean);
                float back = mix(left, away, lean);

                // Curved 3-point bevel MIRROR (bilalgursen MIRROR)
                vec3 seenOut = vec3(0.0);
                vec3 underIn = vec3(0.0);
                float mirrorDepth = max(0.58 * min(halfMin, max(mirrorReach, 24.0)), 1.0);
                float into = clamp(within / mirrorDepth, 0.0, 1.0);
                bool doMirror = (!isBar && (mirrorParams.x + mirrorParams.y) > 0.001 && mirrorReach > 1.0 && into < 1.0);
                if (doMirror) {
                    float look = mirrorReach * (1.0 - into);
                    vec2 rimUV = bgUV - (n * dist) / safeScreen;
                    vec2 dirUV = n / safeScreen;
                    const float w3[3] = float[3](0.25, 0.35, 0.40);
                    for (int i = 0; i < 3; i++) {
                        float ahead = look * (0.4 + 0.3 * float(i));
                        seenOut += sampleBlurred(rimUV + dirUV * ahead, texScaleY) * w3[i];
                        underIn += sampleBlurred(rimUV - dirUV * min(ahead, halfMin), texScaleY) * w3[i];
                    }
                }

                float seenMax = max(max(seenOut.r, seenOut.g), seenOut.b);
                vec3 bounce = doMirror
                    ? mix(vec3(1.0), seenOut / max(seenMax, 1e-3), smoothstep(0.08, 0.5, seenMax))
                    : vec3(1.0);
                vec3 rimCol = mix(lightCol, bounce, down * 0.6);
                rimCol = mix(rimCol, bounce * 0.6, back * 0.85);
                kitLit += rimCol * (rimLine * rimDir * liquidLight.y + fresnel * front * liquidExtra.x);

                if (doMirror) {
                    vec3 differs = (seenOut - underIn) * mirrorParams.w;
                    float much = max(max(abs(differs.r), abs(differs.g)), abs(differs.b));
                    vec3 hue = differs / max(much, 1e-4);
                    much = min(much, 1.0);
                    float band = (1.0 - into) * mirrorParams.y * smoothstep(0.0, rimW * 1.8, within);
                    float mirror = min(max(rimLine * mirrorParams.x, band), 1.0) * much;
                    kitLit *= 1.0 - max(-hue, 0.0) * mirror * 0.65;
                    kitLit += max(clamp(underIn + hue, 0.0, 1.0) - kitLit, 0.0) * mirror;
                }

                // Warm bottom caustic
                if (!isBar && liquidExtra.y > 0.001) {
                    kitLit += vec3(1.0, 0.92, 0.86) * smoothstep(0.72, 0.98, depth) * down * liquidExtra.y;
                }

                // Glisse diagonal bezel shine (1.22px iOS-style rim highlight)
                if (!isBar && liquidExtra.w > 0.001) {
                    float toLight = abs(n.x + n.y);
                    float along = within / (1.22 * sqrt(max(1.0, toLight)));
                    if (along < 1.0) {
                        kitLit = mix(kitLit, lightCol, liquidExtra.w * pow(min(1.0, toLight), 1.5) * (1.0 - pow(along, 1.5)));
                    }
                }
            }
        }

        glass = mix(faceLit, kitLit, kitLightMix);

        // Subtle Material 3 accent rim opposite primary light direction
        if (accentRim.a > 0.001 && within < 14.0) {
            float accMask = max(dot(n, normalize(-aimDir + vec2(0.0, 0.25))), 0.0);
            float accBand = (1.0 - smoothstep(0.0, 12.0, within)) * accMask * accMask;
            vec3 accPastel = mix(accentRim.rgb, vec3(1.0), 0.35);
            glass += (1.0 - glass) * accPastel * accBand * accentRim.a * 0.55;
        }

        if (stepInt == 5) {
            fragColor = vec4(abs(glass - seen) * 3.0 * cover, cover) * qt_Opacity;
            return;
        }
    } else {
        glass = tintRGB;
        outAlpha = clamp(tintA + 0.15, 0.0, 1.0);
    }

    // -------------------------------------------------------------------------
    // Universal Press GLOW (luminance-preserving L^(1/(1+glow))) + Press LIGHT
    // -------------------------------------------------------------------------
    if (pressGlow.w > 0.001) {
        vec2 gd = (local - pressGlow.xy) / max(pressGlow.z, 1.0);
        float gAt = pressGlow.w * exp(-dot(gd, gd));
        float gL = max(faceLuma(glass), 1e-4);
        glass *= pow(gL, 1.0 / (1.0 + gAt)) / gL;
    }

    if (pressLight.w > 0.001) {
        float wAt = pressLight.w * max(1.0 - length(local - pressLight.xy) / max(pressLight.z, 1.0), 0.0);
        glass = mix(glass, vec3(1.0), clamp(wAt, 0.0, 1.0));
    }

    // Premultiplied Porter-Duff compositing of glass over exterior hairline/halo
    vec4 insidePremul = vec4(clamp(glass, 0.0, 1.0) * outAlpha, outAlpha);
    vec4 outsidePremul = vec4(outsideCol.rgb * outsideCol.a, outsideCol.a);
    fragColor = (insidePremul * cover + outsidePremul * (1.0 - cover)) * qt_Opacity;
}
