(function () {
  "use strict";

  const VS = `#version 300 es
    in vec2 aPos;
    out vec2 vUV;
    void main() {
      vUV = aPos * 0.5 + 0.5;
      vUV.y = 1.0 - vUV.y;
      gl_Position = vec4(aPos, 0.0, 1.0);
    }
  `;

  const FS = `#version 300 es
    precision highp float;
    in vec2 vUV;
    out vec4 fragColor;

    uniform sampler2D bgTex;
    uniform sampler2D blurredBgTex;
    uniform vec2 screenSize;
    uniform vec2 cardCenter;
    uniform vec2 itemSize;
    uniform float cornerRadius;
    uniform float squircleSmooth;
    uniform vec2 aimDir;
    uniform float cardOpacity;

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

    float faceLuma(vec3 c) { return dot(c, vec3(0.2126, 0.7152, 0.0722)); }
    float dimCurve(float k) { return pow(clamp(k, 0.0, 1.0), 1.0 / 2.2); }
    vec3 dimCurve3(vec3 k) { return pow(clamp(k, 0.0, 1.0), vec3(1.0 / 2.2)); }

    vec3 sampleBg(vec2 uv) {
      return texture(bgTex, clamp(uv, vec2(0.0005), vec2(0.9995))).rgb;
    }
    vec3 sampleBlurred(vec2 uv) {
      return texture(blurredBgTex, clamp(uv, vec2(0.0005), vec2(0.9995))).rgb;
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

    float tabProfile(float within, float band) {
      float t = clamp(within / max(band, 1e-4), 0.0, 1.0);
      return 1.0 - sqrt(t * (2.0 - t));
    }

    float faceCover(float d, float px) {
      return 1.0 - smoothstep(-0.8 * px, 0.8 * px, d);
    }

    float bevelHeight(float d, float bezelPx) {
      float t = pow(clamp(-d / max(bezelPx, 1.0), 0.0, 1.0), 1.0 / 1.4);
      return sqrt(max(1.0 - (1.0 - t) * (1.0 - t), 0.0));
    }

    vec3 faceFrost(vec2 centerUv, float sigmaPx, float gamma) {
      float g = max(gamma, 0.25);
      float invG = 1.0 / g;
      vec2 scaleUv = sigmaPx / screenSize;
      vec3 sum = vec3(0.0);
      for (int i = 0; i < 8; i++) {
        vec3 k = K_FROST_8[i];
        vec3 c = sampleBg(centerUv + k.xy * scaleUv);
        sum += pow(max(c, vec3(0.0)), vec3(g)) * k.z;
      }
      return pow(max(sum, vec3(0.0)), vec3(invG));
    }

    void main() {
      vec2 bgUV = vUV;
      vec3 baseScene = sampleBg(bgUV);
      vec2 pxPos = bgUV * screenSize;
      vec2 local = pxPos - cardCenter;
      vec2 halfSize = itemSize * 0.5;
      float halfMin = min(halfSize.x, halfSize.y);
      float cr = min(cornerRadius, halfMin);
      float px = 1.0;

      float dist = squircle(local, halfSize, cr, squircleSmooth);
      float cover = faceCover(dist, px) * cardOpacity;

      float shDist = squircle(local - vec2(0.0, 10.0), halfSize, cr, squircleSmooth);
      float shAlpha = (1.0 - smoothstep(-6.0, 32.0, shDist)) * 0.34 * cardOpacity * (1.0 - cover);
      vec3 colOut = baseScene * (1.0 - shAlpha);

      if (cover <= 0.0005) {
        fragColor = vec4(colOut, 1.0);
        return;
      }

      float within = max(-dist, 0.0);
      float bezelPx = 28.0;
      float pullStrength = 0.80;
      float dispAmt = 0.38;
      float blurSigma = 2.6;
      float frostGamma = 0.8;
      vec3 tintRGB = vec3(24.0, 28.0, 38.0) / 255.0;
      float tintA = 0.17;
      float adaptiveScrim = 0.42;
      float rimIntensity = 0.58;
      float innerShading = 0.10;
      float topReflection = 0.28;
      float fresnelAmt = 0.04;
      float causticAmt = 0.09;
      float bezelShine = 0.22;
      vec3 accentCol = vec3(0.675, 0.788, 0.918);
      float accentRimA = 0.24;
      vec4 mirrorParams = vec4(1.0, 0.70, 56.0, 1.80);

      float e = 0.6;
      vec2 g = vec2(
        squircle(local + vec2(e, 0.0), halfSize, cr, squircleSmooth) - squircle(local - vec2(e, 0.0), halfSize, cr, squircleSmooth),
        squircle(local + vec2(0.0, e), halfSize, cr, squircleSmooth) - squircle(local - vec2(0.0, e), halfSize, cr, squircleSmooth)
      );
      float glen = length(g);
      vec2 n = (glen > 1e-6) ? (g / glen) : vec2(0.0, -1.0);

      float pullPx = (within < bezelPx) ? (halfMin * pullStrength * tabProfile(within, bezelPx)) : 0.0;
      vec2 baseUV = bgUV - (n * pullPx) / screenSize;

      vec3 frost = faceFrost(baseUV, blurSigma, frostGamma);
      vec2 spreadPx = n * pullPx * dispAmt * 0.55;
      if (within < bezelPx && length(spreadPx) > 0.15) {
        vec2 spUV = spreadPx / screenSize;
        vec3 a = sampleBg(baseUV + spUV);
        vec3 b = sampleBg(baseUV + spUV * 0.6667);
        vec3 c = sampleBg(baseUV + spUV * 0.3333);
        vec3 d = sampleBg(baseUV);
        vec3 f = sampleBg(baseUV - spUV * 0.3333);
        vec3 gg = sampleBg(baseUV - spUV * 0.6667);
        vec3 k = sampleBg(baseUV - spUV);
        vec3 spec = vec3(
          (a.r + b.r * 0.6667 + c.r * 0.3333) * 0.5,
          (b.g * 0.3333 + c.g * 0.6667 + d.g + f.g * 0.6667 + gg.g * 0.3333) / 3.0,
          (f.b * 0.3333 + gg.b * 0.6667 + k.b) * 0.5
        );
        frost = mix(frost, spec, 0.72);
      }

      float luma = faceLuma(frost);
      float most = max(max(frost.r, frost.g), frost.b);
      float chroma = most - min(min(frost.r, frost.g), frost.b);
      float sat = 0.62 * (1.0 - 0.38 * smoothstep(0.12, 0.72, chroma));
      vec3 seen = clamp(vec3(0.08 + luma * (0.78 - 0.24 * luma)) + (frost - luma) * sat, 0.0, 1.0);
      if (within < 1.2) {
        float outer = max(16.0, halfMin * 0.5) * tabProfile(within, max(16.0, halfMin * 0.4));
        vec3 outerCol = sampleBlurred(bgUV + (n * outer) / screenSize);
        seen = mix(seen, outerCol, 0.55 * (1.0 - within / 1.2));
      }
      seen = mix(seen, clamp(tintRGB * (0.75 + 0.5 * faceLuma(seen)), 0.0, 1.0), tintA);
      float bgL = faceLuma(seen);
      float darkScrim = smoothstep(0.55, 0.98, bgL) * adaptiveScrim * 0.32;
      seen = mix(seen, vec3(0.06, 0.07, 0.10), darkScrim);

      vec3 lightCol = vec3(0.88, 0.93, 1.0);
      vec3 kitLit = seen;
      float ny = local.y / max(halfSize.y, 1.0);
      float nx = local.x / max(halfSize.x, 1.0);
      float topRefl = (1.0 - smoothstep(-0.05, 0.75, ny)) * (1.0 - nx * 0.12) * topReflection * 0.55;
      kitLit *= dimCurve3(1.0 - vec3(1.0, 1.0, 0.75) * topRefl);

      float up = clamp(-n.y, 0.0, 1.0);
      float right = clamp(n.x, 0.0, 1.0);
      float left = clamp(-n.x, 0.0, 1.0);
      float down = clamp(n.y, 0.0, 1.0);

      float innerBand = smoothstep(-bezelPx * 0.19, -bezelPx * 0.024, dist);
      kitLit *= dimCurve(1.0 - innerBand * (up + left * 0.6 + right * 0.3 + down * 0.15) * innerShading * 2.2);
      float deepBand = smoothstep(-bezelPx * 0.73, -bezelPx * 0.13, dist);
      kitLit *= dimCurve(1.0 - deepBand * left * innerShading * 2.0);
      float hx = (dist + bezelPx * 0.45) / max(bezelPx * 0.26, 0.5);
      kitLit *= dimCurve(1.0 - exp(-hx * hx) * (right * 0.9 + up * 0.5 + left * 0.4 + down * 0.3) * innerShading * 1.5);

      float h0 = bevelHeight(dist, bezelPx);
      float depth = clamp(1.0 - h0, 0.0, 1.0);
      float rimW = 1.25;
      float rimLine = 1.0 - smoothstep(0.0, rimW * 1.8, abs(dist + rimW * 1.6));
      float lightCos = dot(n, normalize(aimDir));
      float facing = clamp(lightCos, 0.0, 1.0);
      float away = clamp(-lightCos, 0.0, 1.0);
      float rimDir = facing * facing * 0.95 + away * away * 0.55;

      float mirrorDepth = max(0.58 * min(halfMin, mirrorParams.z), 1.0);
      float into = clamp(within / mirrorDepth, 0.0, 1.0);
      vec3 seenOut = vec3(0.0);
      vec3 underIn = vec3(0.0);
      if (into < 1.0) {
        float look = mirrorParams.z * (1.0 - into);
        vec2 rimUV = bgUV - (n * dist) / screenSize;
        vec2 dirUV = n / screenSize;
        float w3[3] = float[3](0.25, 0.35, 0.40);
        for (int i = 0; i < 3; i++) {
          float ahead = look * (0.4 + 0.3 * float(i));
          seenOut += sampleBlurred(rimUV + dirUV * ahead) * w3[i];
          underIn += sampleBlurred(rimUV - dirUV * min(ahead, halfMin)) * w3[i];
        }
      }
      float seenMax = max(max(seenOut.r, seenOut.g), seenOut.b);
      vec3 bounce = mix(vec3(1.0), seenOut / max(seenMax, 1e-3), smoothstep(0.08, 0.5, seenMax));
      vec3 rimCol = mix(lightCol, bounce, down * 0.55);
      kitLit += rimCol * (rimLine * rimDir * rimIntensity + pow(depth, 3.0) * facing * fresnelAmt);

      if (into < 1.0) {
        vec3 differs = (seenOut - underIn) * mirrorParams.w;
        float much = max(max(abs(differs.r), abs(differs.g)), abs(differs.b));
        vec3 hue = differs / max(much, 1e-4);
        much = min(much, 1.0);
        float band = (1.0 - into) * mirrorParams.y * smoothstep(0.0, rimW * 1.8, within);
        float mir = min(max(rimLine * mirrorParams.x, band), 1.0) * much;
        kitLit *= 1.0 - max(-hue, 0.0) * mir * 0.55;
        kitLit += max(clamp(underIn + hue, 0.0, 1.0) - kitLit, 0.0) * mir;
      }

      kitLit += vec3(1.0, 0.92, 0.86) * smoothstep(0.72, 0.98, depth) * down * causticAmt;
      float toLight = abs(n.x + n.y);
      float along = within / (1.5 * sqrt(max(1.0, toLight)));
      if (along < 1.0) {
        kitLit = mix(kitLit, lightCol, bezelShine * pow(min(1.0, toLight), 1.5) * (1.0 - pow(along, 1.5)));
      }

      if (within < 16.0) {
        float accMask = max(dot(n, normalize(-aimDir + vec2(0.0, 0.25))), 0.0);
        float accBand = (1.0 - smoothstep(0.0, 14.0, within)) * accMask * accMask;
        kitLit += (1.0 - kitLit) * mix(accentCol, vec3(1.0), 0.30) * accBand * accentRimA * 0.65;
      }

      vec3 finalCol = mix(colOut, clamp(kitLit, 0.0, 1.0), cover);
      fragColor = vec4(finalCol, 1.0);
    }
  `;

  function createEndcardGlass(canvas, opts) {
    const gl = canvas.getContext("webgl2", { antialias: true, alpha: false, preserveDrawingBuffer: true });
    const state = { cx: 240, cy: 488, w: 880, h: 204, angle: -1.45, opacity: 0 };
    let prog = null;
    let uniforms = {};
    let ready = false;

    function compile(type, src) {
      const s = gl.createShader(type);
      gl.shaderSource(s, src);
      gl.compileShader(s);
      return s;
    }

    function uploadTex(unit, srcCanvas) {
      const tex = gl.createTexture();
      gl.activeTexture(gl.TEXTURE0 + unit);
      gl.bindTexture(gl.TEXTURE_2D, tex);
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE);
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE);
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.LINEAR);
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.LINEAR);
      gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, gl.RGBA, gl.UNSIGNED_BYTE, srcCanvas);
      return tex;
    }

    if (gl) {
      prog = gl.createProgram();
      gl.attachShader(prog, compile(gl.VERTEX_SHADER, VS));
      gl.attachShader(prog, compile(gl.FRAGMENT_SHADER, FS));
      gl.linkProgram(prog);
      gl.useProgram(prog);

      const buf = gl.createBuffer();
      gl.bindBuffer(gl.ARRAY_BUFFER, buf);
      gl.bufferData(gl.ARRAY_BUFFER, new Float32Array([-1, -1, 1, -1, -1, 1, 1, 1]), gl.STATIC_DRAW);
      const loc = gl.getAttribLocation(prog, "aPos");
      gl.enableVertexAttribArray(loc);
      gl.vertexAttribPointer(loc, 2, gl.FLOAT, false, 0, 0);

      for (const u of [
        "bgTex", "blurredBgTex", "screenSize", "cardCenter", "itemSize",
        "cornerRadius", "squircleSmooth", "aimDir", "cardOpacity",
      ]) {
        uniforms[u] = gl.getUniformLocation(prog, u);
      }
    }

    function draw() {
      if (!gl || !ready) return;
      gl.viewport(0, 0, 1920, 1080);
      gl.useProgram(prog);
      gl.uniform1i(uniforms.bgTex, 0);
      gl.uniform1i(uniforms.blurredBgTex, 1);
      gl.uniform2f(uniforms.screenSize, 1920, 1080);
      gl.uniform2f(uniforms.cardCenter, state.cx, state.cy);
      gl.uniform2f(uniforms.itemSize, state.w, state.h);
      gl.uniform1f(uniforms.cornerRadius, state.h * 0.5);
      gl.uniform1f(uniforms.squircleSmooth, 1.0);
      gl.uniform2f(uniforms.aimDir, Math.cos(state.angle), Math.sin(state.angle));
      gl.uniform1f(uniforms.cardOpacity, state.opacity);
      gl.drawArrays(gl.TRIANGLE_STRIP, 0, 4);
    }

    const buildPromise = (async () => {
      await document.fonts.ready;
      const img = new Image();
      img.src = (opts && opts.bgSrc) || "assets/unika.png";
      await new Promise((res) => {
        img.onload = res;
        img.onerror = res;
      });

      const cSharp = document.createElement("canvas");
      cSharp.width = 1920;
      cSharp.height = 1080;
      const ctx = cSharp.getContext("2d");

      ctx.fillStyle = "#0b0d14";
      ctx.fillRect(0, 0, 1920, 1080);
      if (img.naturalWidth > 0) {
        const scale = Math.max(1920 / img.naturalWidth, 1080 / img.naturalHeight) * 1.06;
        const dw = img.naturalWidth * scale;
        const dh = img.naturalHeight * scale;
        ctx.save();
        ctx.filter = "blur(26px) brightness(0.76) saturate(1.15)";
        ctx.drawImage(img, (1920 - dw) * 0.5, (1080 - dh) * 0.5, dw, dh);
        ctx.restore();
      }
      const vig = ctx.createLinearGradient(0, 0, 0, 1080);
      vig.addColorStop(0.0, "rgba(8,10,16,0.44)");
      vig.addColorStop(0.48, "rgba(8,10,16,0.18)");
      vig.addColorStop(1.0, "rgba(8,10,16,0.58)");
      ctx.fillStyle = vig;
      ctx.fillRect(0, 0, 1920, 1080);

      ctx.save();
      ctx.font = '800 108px "Adwaita Sans", Inter, sans-serif';
      ctx.fillStyle = "#eef1f6";
      ctx.textAlign = "center";
      ctx.textBaseline = "middle";
      ctx.shadowColor = "rgba(0, 0, 0, 0.35)";
      ctx.shadowBlur = 18;
      ctx.shadowOffsetY = 3;
      ctx.fillText((opts && opts.title) || "Material Glass", 960, 488);
      ctx.restore();

      const cBlur = document.createElement("canvas");
      cBlur.width = 1920;
      cBlur.height = 1080;
      const bctx = cBlur.getContext("2d");
      bctx.filter = "blur(14px)";
      bctx.drawImage(cSharp, 0, 0);

      if (gl) {
        uploadTex(0, cSharp);
        uploadTex(1, cBlur);
        ready = true;
        draw();
      }
    })();

    return { state, draw, buildPromise };
  }

  window.__mgEndcardGlass = { createEndcardGlass };
})();
