#version 440

// Qt6 Liquid Glass Fragment Shader
// Ported from https://github.com/lordofthesticks0/liquid-glass-canvas
// Curved bezel: Snell's-law refraction + RGB chromatic dispersion + LCH Fresnel + LCH glare.
// Flat center: airy micro-frosted transparent glass matching the bezel seamlessly.

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float cornerRadius;
    float shapeRoundness;
    float refThickness;

    vec2 itemSize;
    vec2 screenSize;

    vec4 uvRect;
    vec4 tintColor;

    float refFactor;
    float refDistance;
    float refDispersion;
    float fresnelRange;

    float fresnelHardness;
    float fresnelFactor;
    float glareRange;
    float glareHardness;

    float glareFactor;
    float glareConvergence;
    float glareOppositeFactor;
    float glareAngleRad;

    float edgeClarity;
    float borderAlpha;
    float hasBackdrop;
    float barMode;
};

layout(binding = 1) uniform sampler2D bgTex;
layout(binding = 2) uniform sampler2D blurredBgTex;

const float PI = 3.14159265359;
const float N_R = 1.0 - 0.02;
const float N_G = 1.0;
const float N_B = 1.0 + 0.02;

float safeAsin(float x) {
    return asin(clamp(x, -1.0, 1.0));
}

float vec2ToAngle(vec2 v) {
    float angle = atan(v.y, v.x);
    if (angle < 0.0) angle += 2.0 * PI;
    return angle;
}

float superellipseCornerSDF(vec2 p, float r, float n) {
    p = max(abs(p), vec2(1e-5));
    float v = pow(pow(p.x, n) + pow(p.y, n), 1.0 / n);
    return v - r;
}

float roundedRectSDF(vec2 p, vec2 size, float cr, float n) {
    vec2 halfSize = size * 0.5;
    vec2 d = abs(p) - halfSize;
    if (cr > 0.5 && d.x > -cr && d.y > -cr) {
        vec2 cornerCenter = sign(p) * (halfSize - vec2(cr));
        return superellipseCornerSDF(p - cornerCenter, cr, n);
    }
    return min(max(d.x, d.y), 0.0) + length(max(d, 0.0));
}

vec2 getSurfaceNormal(vec2 p, vec2 size, float cr, float n) {
    float eps = 0.75;
    float dx = roundedRectSDF(p + vec2(eps, 0.0), size, cr, n)
             - roundedRectSDF(p - vec2(eps, 0.0), size, cr, n);
    float dy = roundedRectSDF(p + vec2(0.0, eps), size, cr, n)
             - roundedRectSDF(p - vec2(0.0, eps), size, cr, n);
    vec2 g = vec2(dx, dy);
    float len = length(g);
    return len > 1e-5 ? (g / len) : vec2(0.0, -1.0);
}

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

// Fast 17-tap 2-ring Gaussian disk blur in shader space on top of blurredBgTex
// (with automatic fallback to bgTex if blurredBgTex is empty) for silky ~28px frost
vec3 sampleFrosted(vec2 baseUV, float radiusPx) {
    vec2 px = vec2(1.0) / max(screenSize, vec2(1.0));
    vec4 centerBlur = texture(blurredBgTex, clamp(baseUV, vec2(0.001), vec2(0.999)));
    bool useBlurTex = (centerBlur.a > 0.05);

    vec3 acc = (useBlurTex ? centerBlur.rgb : texture(bgTex, clamp(baseUV, vec2(0.001), vec2(0.999))).rgb) * 0.16;
    float wSum = 0.16;

    // Inner ring (8 taps at 0.48 * radiusPx)
    float r1 = radiusPx * 0.48;
    for (int i = 0; i < 8; i++) {
        float ang = float(i) * (PI * 0.25);
        vec2 uv = clamp(baseUV + vec2(cos(ang), sin(ang)) * r1 * px, vec2(0.001), vec2(0.999));
        vec3 s = useBlurTex ? texture(blurredBgTex, uv).rgb : texture(bgTex, uv).rgb;
        acc += s * 0.065;
        wSum += 0.065;
    }

    // Outer ring (8 taps offset by 22.5 deg at 1.0 * radiusPx)
    float r2 = radiusPx;
    for (int i = 0; i < 8; i++) {
        float ang = float(i) * (PI * 0.25) + (PI * 0.125);
        vec2 uv = clamp(baseUV + vec2(cos(ang), sin(ang)) * r2 * px, vec2(0.001), vec2(0.999));
        vec3 s = useBlurTex ? texture(blurredBgTex, uv).rgb : texture(bgTex, uv).rgb;
        acc += s * 0.04;
        wSum += 0.04;
    }

    return acc / wSum;
}

vec3 sampleDispersion(vec2 baseUV, float blurMixRate, vec2 offset, float dispFactor) {
    vec2 uvR = clamp(baseUV + offset * (1.0 - (N_R - 1.0) * dispFactor), vec2(0.001), vec2(0.999));
    vec2 uvG = clamp(baseUV + offset * (1.0 - (N_G - 1.0) * dispFactor), vec2(0.001), vec2(0.999));
    vec2 uvB = clamp(baseUV + offset * (1.0 - (N_B - 1.0) * dispFactor), vec2(0.001), vec2(0.999));

    float bgR = texture(bgTex, uvR).r;
    float bgG = texture(bgTex, uvG).g;
    float bgB = texture(bgTex, uvB).b;

    vec4 bR = texture(blurredBgTex, uvR);
    vec4 bG = texture(blurredBgTex, uvG);
    vec4 bB = texture(blurredBgTex, uvB);

    float blurR = bR.a > 0.05 ? bR.r : bgR;
    float blurG = bG.a > 0.05 ? bG.g : bgG;
    float blurB = bB.a > 0.05 ? bB.b : bgB;

    return vec3(
        mix(bgR, blurR, blurMixRate),
        mix(bgG, blurG, blurMixRate),
        mix(bgB, blurB, blurMixRate)
    );
}

void main() {
    vec2 safeSize = max(itemSize, vec2(2.0));
    vec2 p = (qt_TexCoord0 - 0.5) * safeSize;
    float cr = min(cornerRadius, min(safeSize.x, safeSize.y) * 0.5);

    float sdf;
    vec2 normal;
    if (barMode > 0.5) {
        sdf = p.y - safeSize.y * 0.5;
        normal = vec2(0.0, 1.0);
    } else {
        sdf = roundedRectSDF(p, safeSize, cr, max(shapeRoundness, 2.0));
        normal = getSurfaceNormal(p, safeSize, cr, max(shapeRoundness, 2.0));
    }

    float shapeAlpha = barMode > 0.5 ? 1.0 : (1.0 - smoothstep(-0.8, 0.8, sdf));
    if (shapeAlpha <= 0.001) {
        fragColor = vec4(0.0);
        return;
    }

    vec2 bgUV = mix(uvRect.xy, uvRect.zw, qt_TexCoord0);
    float nmerged = max(-sdf, 0.0);

    // Snell's Law curved bezel refraction (liquid-glass-canvas STEP 9)
    float effThickness = max(refThickness, 1.0);
    float edgeH = clamp(nmerged / effThickness, 0.0, 1.0);
    float x_R_ratio = 1.0 - edgeH;
    float thetaI = safeAsin(x_R_ratio * x_R_ratio);
    float thetaT = safeAsin((1.0 / max(refFactor, 1.01)) * sin(thetaI));
    float edgeFactor = (nmerged >= effThickness) ? 0.0 : (-tan(thetaT - thetaI));

    vec3 tintRGB = tintColor.rgb;
    float tintA = clamp(tintColor.a, 0.04, 0.85);

    vec3 baseSample;
    vec3 outCol;
    float outAlpha;

    if (hasBackdrop > 0.5) {
        float frostRadius = barMode > 0.5 ? 14.0 : 20.0;
        if (edgeFactor <= 0.0001) {
            baseSample = sampleFrosted(bgUV, frostRadius);
        } else {
            // Overlap the frosted glass seamlessly all the way through the curved refractive bezel (no inner square seam)
            vec2 safeScreen = max(screenSize, vec2(1.0));
            vec2 aspectFix = vec2(safeScreen.y / safeScreen.x, 1.0);
            vec2 uvOffset = -normal * edgeFactor * refDistance * aspectFix;

            vec2 uvR = clamp(bgUV + uvOffset * (1.0 - (N_R - 1.0) * refDispersion), vec2(0.001), vec2(0.999));
            vec2 uvG = clamp(bgUV + uvOffset * (1.0 - (N_G - 1.0) * refDispersion), vec2(0.001), vec2(0.999));
            vec2 uvB = clamp(bgUV + uvOffset * (1.0 - (N_B - 1.0) * refDispersion), vec2(0.001), vec2(0.999));

            float localRadius = mix(frostRadius * 0.55, frostRadius, smoothstep(0.0, 0.9, edgeH));
            vec3 frostG = sampleFrosted(uvG, localRadius);

            vec4 bR = texture(blurredBgTex, uvR);
            vec4 bG = texture(blurredBgTex, uvG);
            vec4 bB = texture(blurredBgTex, uvB);
            float rShift = (bR.a > 0.05 && bG.a > 0.05) ? (bR.r - bG.r) : (texture(bgTex, uvR).r - texture(bgTex, uvG).r);
            float bShift = (bB.a > 0.05 && bG.a > 0.05) ? (bB.b - bG.b) : (texture(bgTex, uvB).b - texture(bgTex, uvG).b);
            vec3 frostRefract = clamp(vec3(frostG.r + rShift, frostG.g, frostG.b + bShift), 0.0, 1.0);

            // Subtle optical clarity glint only along the outermost curved glass lip
            float lipGlint = (1.0 - smoothstep(0.0, 0.30, edgeH)) * clamp(edgeClarity * 0.35, 0.0, 0.28);
            vec3 crispEdge = sampleDispersion(bgUV, 0.45, uvOffset, refDispersion);
            baseSample = mix(frostRefract, crispEdge, lipGlint);
        }

        // Uniform edge-to-edge light dark smoked glass veil (no inner-square opacity step):
        // stays very transparent on dark backdrops and lightly tones bright/white areas for readability.
        float bgLuma = dot(baseSample, vec3(0.2126, 0.7152, 0.0722));
        float adaptiveScrim = smoothstep(0.42, 0.96, bgLuma) * 0.18;
        float effTintA = clamp(tintA + adaptiveScrim, 0.04, 0.34);

        outCol = mix(baseSample, tintRGB, effTintA);
        outAlpha = 1.0;
    } else {
        baseSample = tintRGB;
        outCol = tintRGB;
        outAlpha = clamp(tintA + 0.15, 0.0, 1.0);
    }

    // Fresnel edge brightening in LCH space (liquid-glass-canvas STEP 9)
    float fTerm = 1.0 + (sdf / 1500.0) * pow(500.0 / max(fresnelRange, 1.0), 2.0) + fresnelHardness;
    float fresnel = clamp(pow(clamp(fTerm, 0.0, 2.0), 5.0), 0.0, 1.0);
    if (fresnel > 0.001 && fresnelFactor > 0.001) {
        vec3 fresnelLCH = srgbToLCH(mix(vec3(1.0), tintRGB, tintA * 0.45));
        fresnelLCH.x = clamp(fresnelLCH.x + 22.0 * fresnel * fresnelFactor, 0.0, 100.0);
        outCol = mix(outCol, lchToSRGB(fresnelLCH), clamp(fresnel * fresnelFactor * 0.58, 0.0, 0.85));
    }

    // Dual-sided directional specular glare in LCH space (liquid-glass-canvas STEP 9)
    float gTerm = 1.0 + (sdf / 1500.0) * pow(500.0 / max(glareRange, 1.0), 2.0) + glareHardness;
    float glareGeo = clamp(pow(clamp(gTerm, 0.0, 2.0), 5.0), 0.0, 1.0);
    if (glareGeo > 0.001 && glareFactor > 0.001) {
        vec2 glNormal = vec2(normal.x, -normal.y);
        float gAng = (vec2ToAngle(glNormal) - PI * 0.25 + glareAngleRad) * 2.0;
        float farSide = ((gAng > PI * 1.5 && gAng < PI * 3.5) || gAng < -PI * 0.5) ? 1.0 : 0.0;
        float gAngFactor = (0.5 + sin(gAng) * 0.5) * mix(1.2, 1.2 * glareOppositeFactor, farSide) * glareFactor;
        gAngFactor = clamp(pow(max(gAngFactor, 0.0), 0.1 + glareConvergence * 2.0), 0.0, 1.0);

        vec3 glareLCH = srgbToLCH(mix(baseSample, tintRGB, tintA * 0.45));
        glareLCH.x = clamp(glareLCH.x + 115.0 * gAngFactor * glareGeo, 0.0, 110.0);
        glareLCH.y += 22.0 * gAngFactor * glareGeo;
        outCol = mix(outCol, lchToSRGB(glareLCH), clamp(gAngFactor * glareGeo * 0.65, 0.0, 0.85));
    }

    // Crisp 1px physical glass inner bezel rim
    float rim = 1.0 - smoothstep(0.0, 1.35, nmerged);
    if (rim > 0.001 && borderAlpha > 0.001) {
        float lightDir = clamp(dot(normal, normalize(vec2(-0.45, -0.89))) * 0.5 + 0.5, 0.0, 1.0);
        float rimStrength = rim * borderAlpha * mix(0.45, 1.35, lightDir);
        outCol = mix(outCol, vec3(1.0), clamp(rimStrength, 0.0, 0.78));
    }

    float finalAlpha = shapeAlpha * outAlpha;
    fragColor = vec4(outCol * finalAlpha, finalAlpha) * qt_Opacity;
}
