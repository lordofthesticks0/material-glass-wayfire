(function () {
  "use strict";

  function addTitle(tl, container, opts) {
    // opts: { text, accentWord?, mode, pos?, start, end }
    const el = document.createElement("div");
    el.className = "mg-title " + (opts.mode || "light") + (opts.pos ? " " + opts.pos : "");
    if (opts.accentColor) el.style.setProperty("--mg-accent", opts.accentColor);
    if (opts.beat) el.setAttribute("data-beat", opts.beat);

    const words = opts.text.split(" ");
    const spans = words.map((w) => {
      const sp = document.createElement("span");
      sp.className = "w" + (opts.accentWord && w.toLowerCase() === opts.accentWord.toLowerCase() ? " acc" : "");
      sp.textContent = w;
      el.appendChild(sp);
      return sp;
    });
    container.appendChild(el);

    // Per-word entrance: blur(6px) -> 0, opacity 0 -> 1 in 0.133s (8f), staggered 0.067s (4f), zero translate
    spans.forEach((sp, i) => {
      tl.fromTo(
        sp,
        { opacity: 0, filter: "blur(6px)" },
        { opacity: 1, filter: "blur(0px)", duration: 0.14, ease: "expo.out" },
        opts.start + i * 0.067,
      );
    });
    // Dead still once landed; exit with 0.20s (12f) blur-out
    const exitStart = Math.max(opts.start + words.length * 0.067 + 0.5, opts.end - 0.20);
    tl.fromTo(
      el,
      { opacity: 1, filter: "blur(0px)" },
      { opacity: 0, filter: "blur(10px)", duration: 0.20, ease: "power3.in", immediateRender: false },
      exitStart,
    );
    return el;
  }

  function addHeroName(tl, container, opts) {
    // Per-letter entrance: 6f (0.10s) apart, opacity 0.3 -> 1, blur 4px -> 0
    const el = document.createElement("div");
    el.className = "mg-hero " + (opts.mode || "light");
    if (opts.beat) el.setAttribute("data-beat", opts.beat);
    const chars = [];
    for (let i = 0; i < opts.text.length; i++) {
      const c = opts.text[i];
      const sp = document.createElement("span");
      sp.className = "ch";
      sp.textContent = c === " " ? "\u00A0" : c;
      el.appendChild(sp);
      if (c !== " ") chars.push(sp);
    }
    container.appendChild(el);

    chars.forEach((sp, i) => {
      tl.fromTo(
        sp,
        { opacity: 0, filter: "blur(4px)" },
        { opacity: 1, filter: "blur(0px)", duration: 0.20, ease: "expo.out" },
        opts.start + i * 0.075,
      );
    });
    tl.fromTo(
      el,
      { opacity: 1, filter: "blur(0px)" },
      { opacity: 0, filter: "blur(10px)", duration: 0.22, ease: "power3.in", immediateRender: false },
      opts.end - 0.22,
    );
    return el;
  }

  function addKeycapChord(tl, container, opts) {
    // opts: { keys: [{label, sym?}], mode, enterAt, pressAt, holdSec? }
    const wrap = document.createElement("div");
    wrap.className = "mg-chord " + (opts.mode || "light");
    if (opts.beat) wrap.setAttribute("data-beat", opts.beat);
    const keyEls = opts.keys.map((k) => {
      const d = document.createElement("div");
      d.className = "mg-key" + (k.sym ? " sym" : "");
      d.textContent = typeof k === "string" ? k : k.label;
      wrap.appendChild(d);
      return d;
    });
    container.appendChild(wrap);

    gsap.set(wrap, { xPercent: -50 });
    // Enter: drop 8px in 12f (0.20s) expo.out
    tl.fromTo(
      wrap,
      { opacity: 0, y: -8, filter: "blur(4px)" },
      { opacity: 1, y: 0, filter: "blur(0px)", duration: 0.20, ease: "expo.out" },
      opts.enterAt,
    );
    // Depress 4px over 3f (0.05s), release over 5f (0.083s), left-to-right 3f apart, zero bounce
    keyEls.forEach((kEl, i) => {
      const tPress = opts.pressAt + i * 0.045;
      tl.fromTo(
        kEl,
        { y: 0, scale: 1 },
        { y: 4, scale: 0.97, duration: 0.05, ease: "power2.out", immediateRender: false },
        tPress,
      );
      tl.fromTo(
        kEl,
        { y: 4, scale: 0.97 },
        { y: 0, scale: 1, duration: 0.083, ease: "power2.out", immediateRender: false },
        tPress + 0.06,
      );
    });
    const hold = opts.holdSec != null ? opts.holdSec : 0.62;
    const exitAt = opts.pressAt + keyEls.length * 0.045 + hold;
    tl.fromTo(
      wrap,
      { opacity: 1, filter: "blur(0px)" },
      { opacity: 0, filter: "blur(8px)", duration: 0.17, ease: "power3.in", immediateRender: false },
      exitAt,
    );
    return wrap;
  }

  window.__mgUI = { addTitle, addHeroName, addKeycapChord };
})();
