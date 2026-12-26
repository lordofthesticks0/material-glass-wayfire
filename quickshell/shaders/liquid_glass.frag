#version 440

// Qt6 Liquid Glass Fragment Shader
// Faithfully ported from https://github.com/iyinchao/liquid-glass-studio
// Includes:
// - Apple G2 continuous-curvature rounded rectangle SDF (cubic transitions + arc)
// - Snell's-law curved bevel refraction + RGB chromatic dispersion
// - Variable-radius blur (blurRadius 0..200) & blurEdge toggle
// - Self-refracted drop shadow, LCH Fresnel, dual-sided LCH Glare
// - Directional double-angle perimeter/gradient darkEdge rim
// - Full STEP 0..9 debug visualization modes

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float cornerRadius;
    float refThickness;
    float refDistance;

    vec2 itemSize;
    vec2 screenSize;

    vec4 uvRect;
    vec4 tintColor;
    vec4 cornerHorizontal;
    vec4 cornerVertical;

    float refFactor;
    float refDispersion;
    float blurRadius;
    float blurEdge;

    float fresnelRange;
    float fresnelHardness;
    float fresnelFactor;
    float glareRange;

    float glareHardness;
    float glareFactor;
    float glareConvergence;
    float glareOppositeFactor;

    float glareAngleRad;
    float darkEdgeWidth;
    float darkEdgeFactor;
    float darkEdgeSoftness;

    float darkEdgeFade;
    float darkEdgeRange;
    float darkEdgeLighting;
    float adaptiveScrim;

    vec2 shadowPosition;
    float shadowFactor;
    float shadowExpand;

    float hasBackdrop;
    float barMode;
    float stepMode;
    float dpr;

    vec4 lightPos1;      // (screenUvX, screenUvY, weight, zElevation)
    vec4 lightPos2;      // (screenUvX, screenUvY, weight, zElevation)
    vec4 lightColor1;    // (r, g, b, colorStrength)
    vec4 lightColor2;    // (r, g, b, lightMode: 0=static angle, 1=positional)

    vec4 envRimParams;   // (enabled, strength, sampleRadiusPx, saturation)
    vec4 hemiParams;     // (enabled, skyStrength, groundDarken, accentRimStrength)
    vec4 accentColor;    // (r, g, b, pointerSurfaceBloom)
    vec4 pointerState;   // (localX_px, localY_px, activeAlpha * strength, radiusPx)
};

layout(binding = 1) uniform sampler2D bgTex;
layout(binding = 2) uniform sampler2D blurredBgTex;

const float PI = 3.14159265359;
const float N_R = 1.0 - 0.02;
const float N_G = 1.0;
const float N_B = 1.0 + 0.02;
const float NORM_SCALE = 1.414213562; // Matches liquid-glass-studio's sqrt(2) normal scale

float safeAsin(float x) {
    return asin(clamp(x, -1.0, 1.0));
}

float vec2ToAngle(vec2 v) {
    if (dot(v, v) < 1e-12) return 0.0;
    float angle = atan(v.y, v.x);
    if (angle < 0.0) angle += 2.0 * PI;
    return angle;
}

vec3 hsv2rgb(vec3 c) {
    vec4 K = vec4(1.0, 2.0 / 3.0, 1.0 / 3.0, 3.0);
    vec3 p = abs(fract(c.xxx + K.xyz) * 6.0 - K.www);
    return c.z * mix(K.xxx, clamp(p - K.xxx, 0.0, 1.0), c.y);
}

vec3 vec2ToRgb(vec2 v) {
    float hue = vec2ToAngle(v) / (2.0 * PI);
    return hsv2rgb(vec3(hue, 1.0, 1.0));
}

// -----------------------------------------------------------------------------
// Apple G2 Continuous Rounded Rectangle SDF (from liquid-glass-studio lib/sdf.glsl)
// -----------------------------------------------------------------------------
vec2 transitionPosition(float t, vec4 k) {
    return vec2(k.x * (6.0 * t - 3.0 * t * t) + k.y * t * t * t, k.z * t * t * t);
}

vec2 transitionTangent(float t, vec4 k) {
    return vec2(6.0 * k.x * (1.0 - t) + 3.0 * k.y * t * t, 3.0 * k.z * t * t);
}

vec2 transitionDistance(vec2 p, vec4 k) {
    vec2 end = vec2(3.0 * k.x + k.y, k.z);
    float low = 0.0;
    float high = 1.0;
    float t = 0.0;
    float best = 1e30;
    vec2 previous = vec2(0.0);

    for (int i = 0; i < 8; i++) {
        float from = float(i) / 8.0;
        vec2 nextPoint = transitionPosition(from + 0.125, k);
        vec2 edge = nextPoint - previous;
        float along = clamp(dot(p - previous, edge) / max(dot(edge, edge), 1e-12), 0.0, 1.0);
        vec2 delta = p - mix(previous, nextPoint, along);
        float distSq = dot(delta, delta);
        if (distSq < best) {
            best = distSq;
            t = from + along / 8.0;
            low = max(0.0, from - 0.125);
            high = min(1.0, from + 0.25);
        }
        previous = nextPoint;
    }

    for (int i = 0; i < 10; i++) {
        vec2 offset = transitionPosition(t, k) - p;
        vec2 tangent = transitionTangent(t, k);
        float f = dot(offset, tangent);
        if (f > 0.0) high = t;
        else low = t;
        vec2 second = vec2(-6.0 * k.x + 6.0 * k.y * t, 6.0 * k.z * t);
        float derivative = dot(tangent, tangent) + dot(offset, second);
        float next = t - f / max(derivative, 1e-8);
        if (abs(next - t) < 5e-7) break;
        if (next <= low || next >= high || derivative <= 0.0) next = 0.5 * (low + high);
        t = next;
    }

    vec2 offset = p - transitionPosition(t, k);
    vec2 tangent = transitionTangent(t, k);
    vec2 result = vec2(dot(offset, offset), dot(offset, vec2(tangent.y, -tangent.x)));
    if (dot(p, p) < result.x) result = vec2(dot(p, p), -p.y);
    vec2 endOffset = p - end;
    if (dot(endOffset, endOffset) < result.x) {
        result = vec2(dot(endOffset, endOffset), dot(endOffset, vec2(k.z, -k.y)));
    }
    return result;
}

float continuousRoundedRectSDF(vec2 p, vec2 halfSize, float radius, vec4 topK, vec4 sideK) {
    p = abs(p);
    if (radius < 1e-5) {
        vec2 d = p - halfSize;
        return min(max(d.x, d.y), 0.0) + length(max(d, 0.0));
    }
    p /= radius;
    halfSize /= radius;

    vec2 start = max(halfSize - vec2(1.0) - vec2(topK.w, sideK.w), vec2(0.0));
    vec2 topOffset = p - vec2(clamp(p.x, 0.0, start.x), halfSize.y);
    vec2 nearest = vec2(dot(topOffset, topOffset), topOffset.y);
    vec2 sideOffset = p - vec2(halfSize.x, clamp(p.y, 0.0, start.y));
    if (dot(sideOffset, sideOffset) < nearest.x) {
        nearest = vec2(dot(sideOffset, sideOffset), sideOffset.x);
    }

    vec2 radial = p - (halfSize - vec2(1.0));
    vec2 sideNormal = vec2(1.0, 0.0);
    vec2 topNormal = vec2(0.0, 1.0);
    if (sideK.z > 0.0) sideNormal = normalize(vec2(sideK.y, sideK.z));
    if (topK.z > 0.0) topNormal = normalize(vec2(topK.z, topK.y));

    bool inArcCone = radial.x >= 0.0 && radial.y >= 0.0 &&
        sideNormal.x * radial.y - sideNormal.y * radial.x > 0.0 &&
        radial.x * topNormal.y - radial.y * topNormal.x > 0.0;
    vec2 circlePoint = inArcCone && dot(radial, radial) >= 1e-12
        ? radial / max(length(radial), 1e-7)
        : (dot(radial, sideNormal) >= dot(radial, topNormal) ? sideNormal : topNormal);
    vec2 circleOffset = radial - circlePoint;
    vec2 circleCandidate = vec2(dot(circleOffset, circleOffset), dot(circleOffset, circlePoint));
    if (circleCandidate.x < nearest.x) nearest = circleCandidate;

    if (topK.z > 0.0) {
        vec2 query = vec2(p.x - start.x, halfSize.y - p.y);
        vec2 extent = vec2(3.0 * topK.x + topK.y, topK.z);
        vec2 boxOffset = max(max(-query, query - extent), vec2(0.0));
        if (dot(boxOffset, boxOffset) < nearest.x) {
            vec2 candidate = transitionDistance(query, topK);
            if (candidate.x < nearest.x) nearest = candidate;
        }
    }
    if (sideK.z > 0.0) {
        vec2 query = vec2(p.y - start.y, halfSize.x - p.x);
        vec2 extent = vec2(3.0 * sideK.x + sideK.y, sideK.z);
        vec2 boxOffset = max(max(-query, query - extent), vec2(0.0));
        if (dot(boxOffset, boxOffset) < nearest.x) {
            vec2 candidate = transitionDistance(query, sideK);
            if (candidate.x < nearest.x) nearest = candidate;
        }
    }

    float dist = sqrt(max(nearest.x, 0.0)) * radius;
    return nearest.y >= 0.0 ? dist : -dist;
}

vec2 getSurfaceNormal(vec2 p, vec2 halfSize, float cr, vec4 topK, vec4 sideK) {
    float eps = 0.5;
    float dx = continuousRoundedRectSDF(p + vec2(eps, 0.0), halfSize, cr, topK, sideK)
             - continuousRoundedRectSDF(p - vec2(eps, 0.0), halfSize, cr, topK, sideK);
    float dy = continuousRoundedRectSDF(p + vec2(0.0, eps), halfSize, cr, topK, sideK)
             - continuousRoundedRectSDF(p - vec2(0.0, eps), halfSize, cr, topK, sideK);
    vec2 g = vec2(dx, dy);
    float len = length(g);
    return len > 1e-6 ? (g / len) : vec2(0.0, 1.0);
}

// -----------------------------------------------------------------------------
// Seam-free Double-Angle Perimeter Phase for darkEdge (matches contourUtils.ts)
// -----------------------------------------------------------------------------
vec2 doublePhase(vec2 v, float denominator) {
    return vec2(v.x * v.x - v.y * v.y, 2.0 * v.x * v.y) / max(denominator, 1e-12);
}

vec2 rectPerimeterPhase(vec2 p, vec2 halfSize, float r, vec4 topK, vec4 sideK, out float arcRate) {
    vec2 q = abs(p);
    float sx = max(0.0, halfSize.x - r * (1.0 + topK.w));
    float sy = max(0.0, halfSize.y - r * (1.0 + sideK.w));

    float cornerLen = 0.0;
    if (r > 0.001) {
        float aS = sideK.z > 0.0 ? atan(sideK.z, sideK.y) : 0.0;
        float aT = topK.z > 0.0 ? atan(topK.z, topK.y) : 0.0;
        float arcL = r * max(0.0, 0.5 * PI - aS - aT);
        float transS = sideK.z > 0.0 ? r * length(vec2(3.0 * sideK.x + sideK.y, sideK.z)) * 1.015 : 0.0;
        float transT = topK.z > 0.0 ? r * length(vec2(3.0 * topK.x + topK.y, topK.z)) * 1.015 : 0.0;
        cornerLen = transS + arcL + transT;
    }

    float Q = max(sy + cornerLen + sx, 1e-4);
    float sQ;
    if (q.y <= sy && (q.x - sx) >= (q.y - sy)) {
        sQ = q.y;
    } else if (q.x <= sx && (q.y - sy) >= (q.x - sx)) {
        sQ = Q - q.x;
    } else {
        float phi = atan(max(q.y - sy, 0.0), max(q.x - sx, 0.0));
        sQ = sy + (phi / (0.5 * PI)) * cornerLen;
    }

    float s;
    if (p.x >= 0.0 && p.y >= 0.0) s = sQ;
    else if (p.x < 0.0 && p.y >= 0.0) s = 2.0 * Q - sQ;
    else if (p.x < 0.0 && p.y < 0.0) s = 2.0 * Q + sQ;
    else s = 4.0 * Q - sQ;

    float fraction = s / (4.0 * Q);
    arcRate = 1.0 / Q;
    float phase = 4.0 * PI * fraction;
    return vec2(cos(phase), sin(phase));
}

// -----------------------------------------------------------------------------
// sRGB <-> LCH Color Space Conversions (from liquid-glass-studio lib/color.glsl)
// -----------------------------------------------------------------------------
const vec3 D65_WHITE = vec3(0.95045592705, 1.0, 1.08905775076);
const mat3 RGB_TO_XYZ_M = mat3(
    0.4124, 0.3576, 0.1805,
    0.2126, 0.7152, 0.0722,
    0.0193, 0.1192, 0.9505
);
const mat3 XYZ_TO_RGB_M = mat3(
     3.2406255, -1.537208,  -0.4986286,
    -0.9689307,  1.8757561,  0.0415175,
     0.0557101, -0.2040211,  1.0569959
);

float uncompandSRGB(float a) {
    a = max(a, 0.0);
    return a > 0.04045 ? pow((a + 0.055) / 1.055, 2.4) : a / 12.92;
}

float compandRGB(float a) {
    a = max(a, 0.0);
    return a <= 0.0031308 ? 12.92 * a : 1.055 * pow(a, 0.41666666666) - 0.055;
}

vec3 srgbToRGB(vec3 s) {
    return vec3(uncompandSRGB(s.x), uncompandSRGB(s.y), uncompandSRGB(s.z));
}

vec3 rgbToSRGB(vec3 c) {
    return vec3(compandRGB(c.x), compandRGB(c.y), compandRGB(c.z));
}

float xyzToLabF(float x) {
    return x > 0.00885645167 ? pow(max(x, 0.0), 0.333333333) : (7.78703703704 * x + 0.13793103448);
}

float labToXyzF(float x) {
    return x > 0.206897 ? x * x * x : 0.12841854934 * (x - 0.137931034);
}

vec3 srgbToLCH(vec3 srgb) {
    vec3 xyz = srgbToRGB(srgb) * RGB_TO_XYZ_M;
    vec3 s = xyz / D65_WHITE;
    vec3 f = vec3(xyzToLabF(s.x), xyzToLabF(s.y), xyzToLabF(s.z));
    vec3 lab = vec3(116.0 * f.y - 16.0, 500.0 * (f.x - f.y), 200.0 * (f.y - f.z));
    return vec3(lab.x, sqrt(dot(lab.yz, lab.yz)), atan(lab.z, lab.y) * 57.2957795131);
}

vec3 lchToSRGB(vec3 lch) {
    vec3 lab = vec3(lch.x, lch.y * cos(lch.z * 0.01745329251), lch.y * sin(lch.z * 0.01745329251));
    float w = (lab.x + 16.0) / 116.0;
    vec3 xyz = D65_WHITE * vec3(labToXyzF(w + lab.y / 500.0), labToXyzF(w), labToXyzF(w - lab.z / 200.0));
    return clamp(rgbToSRGB(xyz * XYZ_TO_RGB_M), 0.0, 1.0);
}

// -----------------------------------------------------------------------------
// Variable-Radius Frosted Blur + Chromatic RGB Dispersion
// -----------------------------------------------------------------------------
vec3 sampleFrosted(vec2 baseUV, float radiusPx, float texScaleY, vec2 texPx) {
    vec2 cUV = clamp(vec2(baseUV.x, baseUV.y * texScaleY), vec2(0.001), vec2(0.999));
    if (radiusPx <= 0.05) {
        return texture(bgTex, cUV).rgb;
    }

    vec4 centerBlur = texture(blurredBgTex, cUV);
    bool useBlurTex = (centerBlur.a > 0.05);
    // Keep small blur radii sampling native-res bgTex directly (17 taps on bgTex only, never
    // double-fetching both textures per tap), smoothly handing off to MultiEffect's pre-blurred
    // pyramid once wider frost radii need pre-filtering.
    float blurTexMix = useBlurTex ? smoothstep(4.0, 12.0, radiusPx) : 0.0;

    if (blurTexMix >= 0.999) {
        if (radiusPx <= 18.0) {
            return centerBlur.rgb;
        }
        float extraR = clamp((radiusPx - 18.0) * 0.55, 0.0, 36.0);
        vec3 acc = centerBlur.rgb * 0.24;
        for (int i = 0; i < 8; i++) {
            float ang = float(i) * (PI * 0.25) + (PI * 0.125);
            vec2 uv = clamp(cUV + vec2(cos(ang), sin(ang)) * extraR * texPx, vec2(0.001), vec2(0.999));
            acc += texture(blurredBgTex, uv).rgb * 0.095;
        }
        return acc;
    }

    float diskRadius = clamp(radiusPx * 0.55, 0.0, 6.5);
    vec3 sharpDisk = texture(bgTex, cUV).rgb * 0.16;

    float r1 = diskRadius * 0.48;
    for (int i = 0; i < 8; i++) {
        float ang = float(i) * (PI * 0.25);
        vec2 uv = clamp(cUV + vec2(cos(ang), sin(ang)) * r1 * texPx, vec2(0.001), vec2(0.999));
        sharpDisk += texture(bgTex, uv).rgb * 0.065;
    }

    float r2 = diskRadius;
    for (int i = 0; i < 8; i++) {
        float ang = float(i) * (PI * 0.25) + (PI * 0.125);
        vec2 uv = clamp(cUV + vec2(cos(ang), sin(ang)) * r2 * texPx, vec2(0.001), vec2(0.999));
        sharpDisk += texture(bgTex, uv).rgb * 0.04;
    }

    return (blurTexMix > 0.001) ? mix(sharpDisk, centerBlur.rgb, blurTexMix) : sharpDisk;
}

vec3 sampleDispersion(vec2 baseUV, float blurMixRate, vec2 offset, float dispFactor, float radiusPx, float texScaleY, vec2 texPx) {
    vec2 gScreenUV = baseUV + offset;
    vec2 uvG = clamp(vec2(gScreenUV.x, gScreenUV.y * texScaleY), vec2(0.001), vec2(0.999));

    if (dispFactor <= 0.001) {
        if (radiusPx <= 0.05 || blurMixRate <= 0.001) {
            return texture(bgTex, uvG).rgb;
        }
        vec3 frost = sampleFrosted(gScreenUV, radiusPx, texScaleY, texPx);
        if (blurMixRate >= 0.999) return frost;
        return mix(texture(bgTex, uvG).rgb, frost, blurMixRate);
    }

    vec2 rScreenUV = baseUV + offset * (1.0 - (N_R - 1.0) * dispFactor);
    vec2 bScreenUV = baseUV + offset * (1.0 - (N_B - 1.0) * dispFactor);
    vec2 uvR = clamp(vec2(rScreenUV.x, rScreenUV.y * texScaleY), vec2(0.001), vec2(0.999));
    vec2 uvB = clamp(vec2(bScreenUV.x, bScreenUV.y * texScaleY), vec2(0.001), vec2(0.999));

    if (radiusPx <= 0.05 || blurMixRate <= 0.001) {
        return vec3(
            texture(bgTex, uvR).r,
            texture(bgTex, uvG).g,
            texture(bgTex, uvB).b
        );
    }

    vec3 frostG = sampleFrosted(gScreenUV, radiusPx, texScaleY, texPx);
    vec4 bR = texture(blurredBgTex, uvR);
    vec4 bG = texture(blurredBgTex, uvG);
    vec4 bB = texture(blurredBgTex, uvB);
    float blurTexMix = (bR.a > 0.05 && bG.a > 0.05 && bB.a > 0.05) ? smoothstep(4.0, 12.0, radiusPx) : 0.0;

    if (blurMixRate >= 0.999 && blurTexMix >= 0.999) {
        return clamp(vec3(frostG.r + (bR.r - bG.r), frostG.g, frostG.b + (bB.b - bG.b)), 0.0, 1.0);
    }

    vec3 sharpCol = vec3(
        texture(bgTex, uvR).r,
        texture(bgTex, uvG).g,
        texture(bgTex, uvB).b
    );
    float rShift = mix(sharpCol.r - sharpCol.g, bR.r - bG.r, blurTexMix);
    float bShift = mix(sharpCol.b - sharpCol.g, bB.b - bG.b, blurTexMix);
    vec3 blurCol = clamp(vec3(frostG.r + rShift, frostG.g, frostG.b + bShift), 0.0, 1.0);

    return (blurMixRate >= 0.999) ? blurCol : mix(sharpCol, blurCol, clamp(blurMixRate, 0.0, 1.0));
}

void main() {
    vec2 safeSize = max(itemSize, vec2(2.0));
    vec2 halfSize = safeSize * 0.5;
    // WebGL Y-up local pixel coordinates so glareAngle, darkEdge, and shadowPosition match liquid-glass-studio 1:1
    vec2 p = vec2((qt_TexCoord0.x - 0.5) * safeSize.x, (0.5 - qt_TexCoord0.y) * safeSize.y);
    float cr = min(cornerRadius, min(halfSize.x, halfSize.y));
    int stepInt = int(stepMode + 0.5);
    bool isBar = (barMode > 0.5);

    vec2 safeScreen = max(screenSize, vec2(1.0));
    float cropH = (barMode > 1.5) ? min(barMode, safeScreen.y) : safeScreen.y;
    float texScaleY = safeScreen.y / max(cropH, 1.0);
    vec2 texPx = vec2(1.0 / safeScreen.x, 1.0 / max(cropH, 1.0));

    float effThickness = max(refThickness, 0.5);
    float safeDpr = max(dpr, 1.0);
    float edgeSoft = max(darkEdgeSoftness, 0.5 / safeDpr);

    // Exact maximum inward reach of every edge/bevel effect so deep interior pixels skip normal & rim math
    float maxRimReach = effThickness;
    if (stepInt >= 7 && fresnelRange > 0.001 && fresnelFactor > 0.001) {
        float fr = max(fresnelRange, 1.0);
        maxRimReach = max(maxRimReach, 0.006 * (1.0 + fresnelHardness) * fr * fr);
    }
    if (stepInt >= 8) {
        if (glareRange > 0.001 && glareFactor > 0.001) {
            float gr = max(glareRange, 1.0);
            maxRimReach = max(maxRimReach, 0.006 * (1.0 + glareHardness) * gr * gr);
        }
        if (hasBackdrop > 0.5 && envRimParams.x > 0.5 && envRimParams.y > 0.001) {
            float er = max(glareRange * 1.15, 12.0);
            maxRimReach = max(maxRimReach, 0.006 * (1.0 + glareHardness * 0.65) * er * er);
        }
        if (hemiParams.x > 0.5) {
            float hr = max(fresnelRange * 1.15, 12.0);
            maxRimReach = max(maxRimReach, 0.006 * (1.0 + fresnelHardness * 0.6) * hr * hr);
        }
        if (pointerState.z > 0.001) {
            float pr = max(glareRange, 16.0);
            maxRimReach = max(maxRimReach, 0.006 * (1.0 + glareHardness * 0.8) * pr * pr);
        }
    }
    if (stepInt >= 9 && !isBar && darkEdgeWidth > 0.0001 && darkEdgeFactor > 0.0001) {
        maxRimReach = max(maxRimReach, darkEdgeWidth + edgeSoft + 2.0 / safeDpr);
    }

    float sdf;
    vec2 normal = vec2(0.0, 1.0);
    float sx = max(halfSize.x - cr * (1.0 + cornerHorizontal.w), 0.0);
    float sy = max(halfSize.y - cr * (1.0 + cornerVertical.w), 0.0);
    bool fastStraight = false;

    if (isBar) {
        sdf = -(p.y + halfSize.y);
        normal = vec2(0.0, -1.0);
    } else {
        vec2 ap = abs(p);
        float dxEdge = halfSize.x - ap.x;
        float dyEdge = halfSize.y - ap.y;
        float dStraight = min(dxEdge, dyEdge);
        float dCornerBox = length(max(vec2(sx, sy) - ap, vec2(0.0)));
        fastStraight = (dxEdge >= 0.0 && dyEdge >= 0.0 && (dStraight + 1.0) < dCornerBox && abs(dxEdge - dyEdge) > 1.0);
        if (fastStraight) {
            sdf = -dStraight;
            normal = (dxEdge < dyEdge)
                ? vec2(p.x >= 0.0 ? 1.0 : -1.0, 0.0)
                : vec2(0.0, p.y >= 0.0 ? 1.0 : -1.0);
        } else {
            sdf = continuousRoundedRectSDF(p, halfSize, cr, cornerHorizontal, cornerVertical);
        }
    }

    // Early-out transparent exterior corner pixels BEFORE evaluating finite-difference surface normals
    float shapeAlpha = isBar ? 1.0 : (1.0 - smoothstep(-0.75, 0.75, sdf));
    if (shapeAlpha <= 0.001) {
        fragColor = vec4(0.0);
        return;
    }

    float nmerged = max(-sdf, 0.0);
    bool inRimBand = (nmerged < maxRimReach);

    if (!isBar && !fastStraight && (stepInt <= 4 || inRimBand)) {
        normal = getSurfaceNormal(p, halfSize, cr, cornerHorizontal, cornerVertical);
    }

    vec2 bgUV = mix(uvRect.xy, uvRect.zw, qt_TexCoord0);

    // Exact liquid-glass-studio Snell's Law curved bezel refraction (skipped when deep inside interior)
    float edgeFactor = 0.0;
    if (nmerged < effThickness) {
        float x_R_ratio = 1.0 - nmerged / effThickness;
        float thetaI = safeAsin(x_R_ratio * x_R_ratio);
        float thetaT = safeAsin((1.0 / max(refFactor, 1.001)) * sin(thetaI));
        edgeFactor = -tan(thetaT - thetaI);
    }

    // Debug STEP modes 0..4 (matching liquid-glass-studio)
    if (stepInt <= 0) {
        vec3 col = vec3(nmerged / max(min(halfSize.x, halfSize.y), 1.0)) * 2.0;
        col = mix(col, vec3(1.0), 1.0 - smoothstep(0.0, 1.5, abs(sdf)));
        fragColor = vec4(col * shapeAlpha, shapeAlpha) * qt_Opacity;
        return;
    } else if (stepInt == 1) {
        vec3 col = vec3(0.65, 0.85, 1.0);
        col *= 1.0 - exp(-0.03 * nmerged);
        col *= 0.6 + 0.4 * smoothstep(-0.5, 0.5, cos(0.5 * nmerged));
        col = mix(col, vec3(1.0), 1.0 - smoothstep(0.0, 2.0, abs(sdf)));
        fragColor = vec4(col * shapeAlpha, shapeAlpha) * qt_Opacity;
        return;
    } else if (stepInt == 2) {
        vec3 col = vec2ToRgb(normal);
        fragColor = vec4(col * shapeAlpha, shapeAlpha) * qt_Opacity;
        return;
    } else if (stepInt == 3) {
        fragColor = vec4(vec3(edgeFactor) * shapeAlpha, shapeAlpha) * qt_Opacity;
        return;
    } else if (stepInt == 4) {
        vec3 col = vec2ToRgb(normal) * edgeFactor * NORM_SCALE;
        fragColor = vec4(col * shapeAlpha, shapeAlpha) * qt_Opacity;
        return;
    }

    vec3 tintRGB = tintColor.rgb;
    float tintA = clamp(tintColor.a, 0.0, 1.0);

    vec2 aspectFix = vec2(safeScreen.y / safeScreen.x, 1.0);
    // Convert Y-up normal to Qt Y-down UV direction; apply liquid-glass-studio NORM_SCALE
    vec2 normalUV = vec2(normal.x, -normal.y);
    vec2 uvOffset = (edgeFactor > 0.0001)
        ? (-normalUV * NORM_SCALE * edgeFactor * refDistance * aspectFix)
        : vec2(0.0);

    vec3 baseSample;
    vec3 outCol;
    float outAlpha;

    if (hasBackdrop > 0.5) {
        if (stepInt == 5 || edgeFactor <= 0.0001) {
            baseSample = sampleFrosted(bgUV, blurRadius, texScaleY, texPx);
        } else {
            float edgeH = clamp(nmerged / effThickness, 0.0, 1.0);
            float mixRate = (blurEdge > 0.5) ? 1.0 : edgeH;
            baseSample = sampleDispersion(bgUV, mixRate, uvOffset, refDispersion, blurRadius, texScaleY, texPx);
        }

        // Self-refracted drop shadow (emulates liquid-glass-studio's shadow refracted along the curved bezel;
        // multiplicative and bevel-gated so thin pills never black-crush dark backgrounds into opaque slabs)
        if (!isBar && shadowFactor > 0.001 && edgeFactor > 0.001 && stepInt >= 6) {
            vec2 pShifted = p + vec2(uvOffset.x * safeScreen.x, -uvOffset.y * safeScreen.y) - shadowPosition;
            vec2 aps = abs(pShifted);
            float sDx = halfSize.x - aps.x;
            float sDy = halfSize.y - aps.y;
            float sMin = min(sDx, sDy);
            float sExp = max(min(shadowExpand, min(halfSize.x, halfSize.y) * 0.55), 2.0);
            if (!(sDx >= 0.0 && sDy >= 0.0 && sMin > (sExp * 6.5 + cr))) {
                float dShadowCorner = length(max(vec2(sx, sy) - aps, vec2(0.0)));
                float sdfShifted = (sDx >= 0.0 && sDy >= 0.0 && sMin <= dShadowCorner)
                    ? -sMin
                    : continuousRoundedRectSDF(pShifted, halfSize, cr, cornerHorizontal, cornerVertical);
                float bevelMask = clamp(edgeFactor * 1.4, 0.0, 1.0);
                float selfShadow = exp(-abs(sdfShifted) / sExp) * 0.6 * shadowFactor * bevelMask;
                baseSample *= (1.0 - clamp(selfShadow * 0.40, 0.0, 0.40));
            }
        }

        if (stepInt <= 6) {
            outCol = baseSample;
        } else {
            // Exact liquid-glass-studio tint (u_tint.a * 0.8) + mode-aware adaptiveScrim for readability
            float bgLuma = dot(baseSample, vec3(0.2126, 0.7152, 0.0722));
            float tintLuma = dot(tintRGB, vec3(0.2126, 0.7152, 0.0722));
            float lightTintMix = smoothstep(0.45, 0.65, tintLuma);
            float brightBgScrim = smoothstep(0.42, 0.96, bgLuma) * clamp(adaptiveScrim, 0.0, 1.0);
            float darkBgScrim = smoothstep(0.32, 0.04, bgLuma) * clamp(adaptiveScrim, 0.0, 1.0) * 0.28;
            float scrim = mix(brightBgScrim, darkBgScrim, lightTintMix);
            float effTintA = clamp(tintA * 0.8 + scrim, 0.0, 0.92);
            outCol = mix(baseSample, tintRGB, effTintA);
        }
        outAlpha = 1.0;
    } else {
        baseSample = tintRGB;
        outCol = tintRGB;
        outAlpha = clamp(tintA + 0.15, 0.0, 1.0);
    }

    // Positional time-of-day screen-space light state
    bool positionalLight = (lightColor2.a > 0.5);
    float lightColorStrength = clamp(lightColor1.a, 0.0, 1.0);
    float lightWeight1 = max(lightPos1.z, 0.0);
    float lightWeight2 = max(lightPos2.z, 0.0);
    vec3 dominantLightCol = vec3(1.0);
    if (positionalLight && (lightWeight1 + lightWeight2) > 0.001) {
        dominantLightCol = (lightColor1.rgb * lightWeight1 + lightColor2.rgb * lightWeight2) / (lightWeight1 + lightWeight2);
    }

    // Fast path: deep interior pixels skip all rim lighting, LCH conversions, IBL, and darkEdge
    if (inRimBand && stepInt >= 7) {
        vec2 pixelPosPx = vec2(bgUV.x * safeScreen.x, (1.0 - bgUV.y) * safeScreen.y);

        vec2 lightDir1 = vec2(0.0, 1.0);
        vec2 lightDir2 = vec2(0.0, 1.0);
        float lightAtten1 = 1.0;
        float lightAtten2 = 1.0;

        if (positionalLight) {
            if (lightWeight1 > 0.001) {
                vec2 lp1 = vec2(lightPos1.x * safeScreen.x, (1.0 - lightPos1.y) * safeScreen.y);
                vec2 toL1 = lp1 - pixelPosPx;
                float d1 = length(toL1);
                lightDir1 = (d1 > 1e-3) ? (toL1 / d1) : vec2(0.0, 1.0);
                float z1 = max(lightPos1.w * safeScreen.y, 60.0);
                float r1Sq = (dot(toL1, toL1) + z1 * z1) / (z1 * z1);
                lightAtten1 = clamp(1.22 / (0.62 + 0.38 * r1Sq), 0.52, 1.28);
            }
            if (lightWeight2 > 0.001) {
                vec2 lp2 = vec2(lightPos2.x * safeScreen.x, (1.0 - lightPos2.y) * safeScreen.y);
                vec2 toL2 = lp2 - pixelPosPx;
                float d2 = length(toL2);
                lightDir2 = (d2 > 1e-3) ? (toL2 / d2) : vec2(0.0, 1.0);
                float z2 = max(lightPos2.w * safeScreen.y, 60.0);
                float r2Sq = (dot(toL2, toL2) + z2 * z2) / (z2 * z2);
                lightAtten2 = clamp(1.18 / (0.65 + 0.35 * r2Sq), 0.50, 1.22);
            }
        }

        // STEP 7+: Exact liquid-glass-studio Fresnel edge brightening in LCH space
        if (fresnelRange > 0.001 && fresnelFactor > 0.001) {
            float fScale = 500.0 / max(fresnelRange, 1.0);
            float fTerm = clamp(1.0 + (sdf / 1500.0) * (fScale * fScale) + fresnelHardness, 0.0, 2.0);
            float f2 = fTerm * fTerm;
            float fresnelVal = clamp(f2 * f2 * fTerm, 0.0, 1.0);
            if (fresnelVal * fresnelFactor > 0.001) {
                vec3 fresnelWhite = positionalLight
                    ? mix(vec3(1.0), dominantLightCol, lightColorStrength * 0.50)
                    : vec3(1.0);
                if (stepInt <= 8) {
                    outCol = mix(outCol, fresnelWhite, clamp(fresnelVal * fresnelFactor * 0.7, 0.0, 1.0));
                } else {
                    vec3 fresnelLCH = srgbToLCH(mix(fresnelWhite, tintRGB, tintA * 0.5));
                    fresnelLCH.x = clamp(fresnelLCH.x + 20.0 * fresnelVal * fresnelFactor, 0.0, 100.0);
                    float fWeight = clamp(fresnelVal * fresnelFactor * 0.7 * NORM_SCALE, 0.0, 1.0);
                    outCol = mix(outCol, lchToSRGB(fresnelLCH), fWeight);
                }
            }
        }

        // STEP 8+: Dual-sided glare in LCH space (positional time-of-day lights or static studio angle)
        if (stepInt >= 8 && glareRange > 0.001 && glareFactor > 0.001) {
            float gScale = 500.0 / max(glareRange, 1.0);
            float gTerm = clamp(1.0 + (sdf / 1500.0) * (gScale * gScale) + glareHardness, 0.0, 2.0);
            float g2 = gTerm * gTerm;
            float glareGeo = clamp(g2 * g2 * gTerm, 0.0, 1.0);
            if (glareGeo > 0.001) {
                float gAngFactor = 0.0;
                vec3 blendedLightCol = vec3(1.0);
                float convPow = 0.1 + glareConvergence * 2.0;

                if (positionalLight) {
                    float angF1 = 0.0;
                    if (lightWeight1 > 0.001) {
                        float d1 = dot(normal, lightDir1);
                        float far1 = (d1 < 0.0) ? 1.0 : 0.0;
                        float raw1 = (d1 * d1) * mix(1.2, 1.2 * glareOppositeFactor, far1) * glareFactor * lightWeight1 * lightAtten1;
                        angF1 = clamp(pow(max(raw1, 0.0), convPow), 0.0, 1.0);
                    }

                    float angF2 = 0.0;
                    if (lightWeight2 > 0.001) {
                        float d2 = dot(normal, lightDir2);
                        float far2 = (d2 < 0.0) ? 1.0 : 0.0;
                        float raw2 = (d2 * d2) * mix(1.2, 1.2 * glareOppositeFactor, far2) * glareFactor * lightWeight2 * lightAtten2;
                        angF2 = clamp(pow(max(raw2, 0.0), convPow), 0.0, 1.0);
                    }

                    // Symmetric soft-screen blend so overlapping twilight lights stay smooth and never clip harshly
                    gAngFactor = clamp(angF1 + angF2 - 0.45 * angF1 * angF2, 0.0, 1.0);
                    if (angF1 + angF2 > 1e-4) {
                        blendedLightCol = (lightColor1.rgb * angF1 + lightColor2.rgb * angF2) / (angF1 + angF2);
                    }
                } else {
                    float gAng = (vec2ToAngle(normal) - PI * 0.25 + glareAngleRad) * 2.0;
                    float farSide = ((gAng > PI * 1.5 && gAng < PI * 3.5) || gAng < -PI * 0.5) ? 1.0 : 0.0;
                    gAngFactor = (0.5 + sin(gAng) * 0.5) * mix(1.2, 1.2 * glareOppositeFactor, farSide) * glareFactor;
                    gAngFactor = clamp(pow(max(gAngFactor, 0.0), convPow), 0.0, 1.0);
                }

                if (gAngFactor * glareGeo > 0.001) {
                    if (stepInt == 8) {
                        vec3 step8Col = positionalLight ? mix(vec3(1.0), blendedLightCol, lightColorStrength * 0.7) : vec3(1.0);
                        outCol = mix(outCol, step8Col, clamp(gAngFactor * glareGeo, 0.0, 1.0));
                    } else {
                        vec3 glareBase = mix(baseSample, tintRGB, tintA * 0.5);
                        if (positionalLight && lightColorStrength > 0.001) {
                            glareBase = mix(glareBase, glareBase * 0.35 + blendedLightCol * 0.65, lightColorStrength * 0.65);
                        }
                        vec3 glareLCH = srgbToLCH(glareBase);
                        glareLCH.x = clamp(glareLCH.x + 150.0 * gAngFactor * glareGeo, 0.0, 120.0);
                        glareLCH.y += 30.0 * gAngFactor * glareGeo;
                        float gWeight = clamp(gAngFactor * glareGeo * NORM_SCALE, 0.0, 1.0);
                        vec3 finalGlare = lchToSRGB(glareLCH);
                        if (positionalLight && lightColorStrength > 0.001) {
                            finalGlare = mix(finalGlare, finalGlare * mix(vec3(1.0), blendedLightCol, 0.75), lightColorStrength * 0.55);
                        }
                        outCol = mix(outCol, finalGlare, gWeight);
                    }
                }
            }
        }

        // STEP 8B: Environment / Backdrop-driven IBL rim bounce (samples surrounding blurred backdrop along bevel normal)
        if (stepInt >= 8 && hasBackdrop > 0.5 && envRimParams.x > 0.5 && envRimParams.y > 0.001) {
            float eScale = 500.0 / max(glareRange * 1.15, 12.0);
            float eTerm = clamp(1.0 + (sdf / 1500.0) * (eScale * eScale) + glareHardness * 0.65, 0.0, 2.0);
            float e2 = eTerm * eTerm;
            float envGeo = clamp(e2 * e2, 0.0, 1.0);
            if (envGeo > 0.002) {
                vec2 tanUV = vec2(-normalUV.y, normalUV.x);
                vec2 baseTexUV = vec2(bgUV.x, bgUV.y * texScaleY);
                float rPx = clamp(envRimParams.z, 4.0, 80.0);

                vec2 eUv0 = clamp(baseTexUV + normalUV * (rPx * 0.45) * texPx, vec2(0.001), vec2(0.999));
                vec2 eUv1 = clamp(baseTexUV + normalUV * rPx * texPx, vec2(0.001), vec2(0.999));
                vec2 eUv2 = clamp(baseTexUV + (normalUV * 0.866 + tanUV * 0.5) * (rPx * 0.85) * texPx, vec2(0.001), vec2(0.999));
                vec2 eUv3 = clamp(baseTexUV + (normalUV * 0.866 - tanUV * 0.5) * (rPx * 0.85) * texPx, vec2(0.001), vec2(0.999));

                vec4 s0 = texture(blurredBgTex, eUv0);
                vec4 s1 = texture(blurredBgTex, eUv1);
                vec4 s2 = texture(blurredBgTex, eUv2);
                vec4 s3 = texture(blurredBgTex, eUv3);

                vec3 c0 = (s0.a > 0.05) ? s0.rgb : texture(bgTex, eUv0).rgb;
                vec3 c1 = (s1.a > 0.05) ? s1.rgb : texture(bgTex, eUv1).rgb;
                vec3 c2 = (s2.a > 0.05) ? s2.rgb : texture(bgTex, eUv2).rgb;
                vec3 c3 = (s3.a > 0.05) ? s3.rgb : texture(bgTex, eUv3).rgb;

                vec3 envCol = c0 * 0.34 + c1 * 0.26 + c2 * 0.20 + c3 * 0.20;
                float envLuma = dot(envCol, vec3(0.2126, 0.7152, 0.0722));
                vec3 envSat = clamp(mix(vec3(envLuma), envCol, clamp(envRimParams.w, 0.0, 2.5)), 0.0, 1.0);
                float envEnergy = smoothstep(0.08, 0.82, envLuma) * envRimParams.y * envGeo;
                vec3 envLift = 1.0 - (1.0 - outCol) * (1.0 - envSat * clamp(envEnergy * 0.85, 0.0, 0.95));
                outCol = mix(outCol, envLift, clamp(envEnergy, 0.0, 0.85));
            }
        }

        // STEP 8C: Hemisphere sky-to-ground gradient + Material 3 accent secondary rim fill
        if (stepInt >= 8 && hemiParams.x > 0.5) {
            float hScale = 500.0 / max(fresnelRange * 1.15, 12.0);
            float hTerm = clamp(1.0 + (sdf / 1500.0) * (hScale * hScale) + fresnelHardness * 0.6, 0.0, 2.0);
            float h2 = hTerm * hTerm;
            float hemiGeo = clamp(h2 * h2, 0.0, 1.0);
            if (hemiGeo > 0.002) {
                if (hemiParams.y > 0.001) {
                    float skyMask = pow(max(normal.y, 0.0), 1.35);
                    vec3 skyCol = positionalLight
                        ? mix(vec3(0.86, 0.93, 1.0), dominantLightCol, lightColorStrength * 0.5)
                        : vec3(0.86, 0.93, 1.0);
                    float skyW = clamp(skyMask * hemiParams.y * hemiGeo, 0.0, 0.75);
                    outCol = mix(outCol, 1.0 - (1.0 - outCol) * (1.0 - skyCol * 0.72), skyW);
                }

                if (!isBar && hemiParams.z > 0.001) {
                    float groundMask = pow(max(-normal.y, 0.0), 1.4);
                    outCol *= (1.0 - clamp(groundMask * hemiParams.z * hemiGeo, 0.0, 0.55));
                }

                if (hemiParams.w > 0.001) {
                    vec2 toCenter = vec2(safeScreen.x * 0.5, safeScreen.y * 0.5) - pixelPosPx;
                    float cLen = length(toCenter);
                    vec2 centerDir = (cLen > 1e-3) ? (toCenter / cLen) : vec2(0.0, -1.0);
                    vec2 fillDir = positionalLight
                        ? normalize(-lightDir1 + vec2(0.0, -0.35))
                        : normalize(centerDir + vec2(0.0, -0.25));
                    float accMask = pow(max(dot(normal, fillDir), 0.0), 1.6);
                    vec3 accRim = mix(accentColor.rgb, vec3(1.0), 0.28);
                    float accW = clamp(accMask * hemiParams.w * hemiGeo, 0.0, 0.70);
                    outCol = mix(outCol, 1.0 - (1.0 - outCol) * (1.0 - accRim * 0.75), accW);
                }
            }
        }
    }

    // STEP 8D: Interactive pointer-reactive specular sheen (bevel catchlight + subtle surface bloom)
    if (stepInt >= 8 && pointerState.z > 0.001) {
        vec2 ptrP = vec2(pointerState.x - halfSize.x, halfSize.y - pointerState.y);
        vec2 toPtr = ptrP - p;
        float ptrDistSq = dot(toPtr, toPtr);
        float ptrRadius = max(pointerState.w, 24.0);
        float ptrRadSq = ptrRadius * ptrRadius;
        float ptrStrength = pointerState.z;
        vec3 ptrCol = mix(vec3(1.0), mix(dominantLightCol, accentColor.rgb, 0.35), 0.30);

        if (inRimBand) {
            float pScale = 500.0 / max(glareRange, 16.0);
            float pTerm = clamp(1.0 + (sdf / 1500.0) * (pScale * pScale) + glareHardness * 0.8, 0.0, 2.0);
            float p2 = pTerm * pTerm;
            float ptrRimGeo = clamp(p2 * p2, 0.0, 1.0);
            if (ptrRimGeo > 0.002) {
                float edgeFalloff = exp(-ptrDistSq / (ptrRadSq * 0.55));
                float ptrDist = sqrt(ptrDistSq);
                vec2 outDir = (ptrDist > 1e-3) ? (-toPtr / ptrDist) : normal;
                float ptrAlign = 0.55 + 0.45 * max(dot(normal, outDir), 0.0);
                float ptrRimW = clamp(edgeFalloff * ptrAlign * ptrRimGeo * ptrStrength, 0.0, 0.85);
                outCol = mix(outCol, 1.0 - (1.0 - outCol) * (1.0 - ptrCol * 0.92), ptrRimW);
            }
        }

        float surfaceBloom = clamp(accentColor.a, 0.0, 0.5);
        if (surfaceBloom > 0.001) {
            float surfFalloff = exp(-ptrDistSq / (ptrRadSq * 0.42));
            float ptrSurfW = clamp(surfFalloff * ptrStrength * surfaceBloom, 0.0, 0.35);
            outCol = mix(outCol, 1.0 - (1.0 - outCol) * (1.0 - ptrCol * 0.65), ptrSurfW);
        }
    }

    // STEP 9: Post-glare directional darkEdge rim (aligned perpendicular to positional light or static glareAngleRad)
    if (inRimBand && stepInt >= 9 && !isBar && darkEdgeWidth > 0.0001 && darkEdgeFactor > 0.0001) {
        if (nmerged < darkEdgeWidth + edgeSoft + 2.0 / safeDpr) {
            float arcRate;
            vec2 arcPhase = rectPerimeterPhase(p, halfSize, cr, cornerHorizontal, cornerVertical, arcRate);
            vec2 physicalPhase = doublePhase(normal, dot(normal, normal));
            vec2 phase = mix(arcPhase, physicalPhase, clamp(darkEdgeLighting, 0.0, 1.0));

            vec2 darkAxis;
            if (positionalLight && (lightWeight1 + lightWeight2) > 0.001) {
                vec2 pixelPosPx = vec2(bgUV.x * safeScreen.x, (1.0 - bgUV.y) * safeScreen.y);
                vec2 lp1 = vec2(lightPos1.x * safeScreen.x, (1.0 - lightPos1.y) * safeScreen.y);
                vec2 lp2 = vec2(lightPos2.x * safeScreen.x, (1.0 - lightPos2.y) * safeScreen.y);
                vec2 dL1 = lp1 - pixelPosPx;
                vec2 dL2 = lp2 - pixelPosPx;
                vec2 ld1 = (dot(dL1, dL1) > 1e-6) ? normalize(dL1) : vec2(0.0, 1.0);
                vec2 ld2 = (dot(dL2, dL2) > 1e-6) ? normalize(dL2) : vec2(0.0, 1.0);
                vec2 dp = doublePhase(ld1, 1.0) * lightWeight1 + doublePhase(ld2, 1.0) * lightWeight2;
                float dpLen = length(dp);
                darkAxis = (dpLen > 1e-4) ? (-dp / dpLen) : vec2(cos(2.0 * glareAngleRad), -sin(2.0 * glareAngleRad));
            } else {
                darkAxis = vec2(cos(2.0 * glareAngleRad), -sin(2.0 * glareAngleRad));
            }

            float signal = dot(phase, darkAxis);
            float progress = acos(clamp(signal, -1.0, 1.0)) / PI;
            float coverage = clamp(darkEdgeRange, 0.0, 1.0);
            float fade = coverage * clamp(darkEdgeFade, 0.0, 1.0);
            float aa = max(arcRate / safeDpr, 0.00001);
            float rimShade = (1.0 - smoothstep(
                max(coverage - max(fade, aa), 0.0),
                max(coverage, 0.00001),
                progress
            )) * step(0.00001, coverage);
            float darkEdgeOpacity = darkEdgeFactor * rimShade *
                (1.0 - smoothstep(max(darkEdgeWidth - edgeSoft, 0.0), darkEdgeWidth + edgeSoft, nmerged));
            outCol *= (1.0 - darkEdgeOpacity);
        }
    }

    float finalAlpha = shapeAlpha * outAlpha;
    fragColor = vec4(outCol * finalAlpha, finalAlpha) * qt_Opacity;
}
