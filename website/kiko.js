// Kiko on the web: her real animation frames, walking, dancing and napping on a little Mac screen.
(() => {
  const reduceMotion = matchMedia("(prefers-reduced-motion: reduce)").matches;
  const $ = (s) => document.querySelector(s);
  const screen = $("#screen"), kikoEl = $("#kiko"), bubble = $("#bubble");
  let F = {};                                   // frame sizes: w, h in Kiko units, b = baseline
  const src = (n) => `/assets/kiko/${n}.webp`;

  // ---- sounds -----------------------------------------------------------
  const sounds = {};
  let userTouched = false;                      // browsers only allow sound after a click
  ["chirp", "alert", "purr", "munch", "snore", "yawn", "startled"].forEach((s) => {
    const a = new Audio(`/assets/sounds/${s}.m4a`); a.preload = "auto"; sounds[s] = a;
  });
  function play(s, vol = 0.6) {
    if (!userTouched || !sounds[s]) return;
    const a = sounds[s]; a.currentTime = 0; a.volume = vol; a.play().catch(() => {});
  }
  addEventListener("pointerdown", () => { userTouched = true; }, { once: true, capture: true });

  // ---- animations ---------------------------------------------------------
  const range = (p, a, b, pad) => Array.from({ length: b - a + 1 }, (_, i) => p + String(a + i).padStart(pad || 1, "0"));
  const A = {
    idle: range("idle20_", 1, 20, 2),
    walk: range("walk_", 1, 6), trot: range("trot_", 1, 4), run: range("run8_", 1, 8),
    wave: range("wave_", 1, 6), eat: ["life_eat", "life_eat_2"], sniff: ["sniff_1", "sniff_2", "sniff_3", "sniff_2", "sniff_3", "sniff_4"],
    peek: range("edgepeek_", 1, 4),
    moves: ["shuffle", "roof", "twirl", "robot", "floss", "moonwalk", "headphones", "wiggle"],
  };

  // ---- state --------------------------------------------------------------
  const K = { x: 0.62, face: 1, frame: "idle20_01", mode: "idle", t: 0, target: 0, speed: 0, anim: null, until: 0, then: null };
  let unit = 120, W = 1000, H = 600, groundY = 0;
  let lastT = performance.now(), clock = 0;

  function measure() {
    const r = screen.getBoundingClientRect();
    W = r.width; H = r.height;
    unit = Math.max(40, Math.min(120, W * 0.085));
    groundY = W * 0.066;                       // she walks just above the Dock
  }

  function draw() {
    const f = F[K.frame] || F.idle20_01 || { w: 0.83, h: 1, b: 0 };
    const h = f.h * unit, w = f.w * unit;
    if (kikoEl.dataset.f !== K.frame) { kikoEl.src = src(K.frame); kikoEl.dataset.f = K.frame; }
    kikoEl.style.height = h + "px"; kikoEl.style.width = w + "px";
    const x = K.x * W;
    kikoEl.style.left = (x - w / 2) + "px";
    kikoEl.style.bottom = (groundY - f.b * h + (K.lift || 0)) + "px";
    kikoEl.style.transform = `scaleX(${K.face < 0 ? -1 : 1}) scaleY(${1 + (K.squash || 0)})`;
    if (bubble.classList.contains("show")) {
      bubble.style.left = x + "px";
      bubble.style.bottom = (groundY + h * 1.02 + 8) + "px";
    }
  }

  function say(text, secs = 2.6) {
    bubble.textContent = text;
    bubble.classList.add("show");
    clearTimeout(say.t);
    say.t = setTimeout(() => bubble.classList.remove("show"), secs * 1000);
  }

  // Modes: each is a function of dt that sets K.frame and moves her.
  function setMode(mode, opts = {}) {
    K.mode = mode; K.t = 0; K.until = opts.secs ? clock + opts.secs : Infinity; K.then = opts.then || null; K.anim = opts.anim || null;
    K.rate = opts.rate || 6; K.once = !!opts.once;
    if (opts.target != null) { K.target = Math.min(0.93, Math.max(0.06, opts.target)); }
    if (opts.speed) K.speed = opts.speed;
    document.querySelectorAll(".actions button").forEach((b) => b.setAttribute("aria-pressed", String(b.dataset.do === opts.button)));
  }
  function finish() {
    const next = K.then; K.then = null;
    if (next) next(); else idle();
  }
  function idle() { setMode("idle", { anim: A.idle, rate: 7, secs: 4 + Math.random() * 5, then: wanderChoice }); }

  function goTo(target, gait, then) {
    const speeds = { walk: 0.55, trot: 1.0, run: 2.2 };      // Kiko units per second
    const rates = { walk: 8, trot: 9, run: 12 };
    setMode("move", { target, speed: speeds[gait], anim: A[gait], rate: rates[gait], then });
  }

  function act(anim, secs, rate, then, once) { setMode("act", { anim, secs, rate, then, once }); }

  let danceMove = 0, danceBeat = 0;
  function dance(secs = 9, button) {
    setMode("dance", { secs, button, then: () => { say("phew! 🎶", 1.8); idle(); } });
    danceMove = Math.floor(Math.random() * A.moves.length); danceBeat = 0;
    say(["music! 🎶", "dance with me!", "bop bop bop 🎵"][Math.floor(Math.random() * 3)]);
  }

  function nap(button) {
    say("z z z", 3);
    setMode("act", { anim: ["sw_1", "sw_2"], rate: 1.4, once: true, secs: 1.5, button, then: () => {
      setMode("sleep", { secs: 7, then: () => {
        act(["sw_5", "sw_6"], 1.8, 1.2, () => { say("*big stretch*", 1.6); idle(); }, true);
      } });
      play("snore", 0.4);
    } });
  }

  function peek(button) {
    // Walk off the left edge, then peek back in.
    goTo(0.04, "trot", () => {
      kikoEl.style.opacity = "0";
      setTimeout(() => {
        K.x = 0; K.face = 1;
        kikoEl.style.opacity = "1";
        setMode("peekin", { secs: 4.2, button, then: () => { K.x = 0.1; goTo(0.3, "trot"); } });
        say("peekaboo!", 2.2);
      }, 700);
    });
  }

  function wanderChoice() {
    if (reduceMotion) { idle(); return; }
    const r = Math.random();
    if (r < 0.5) {
      const t = 0.12 + Math.random() * 0.76;
      goTo(t, Math.abs(t - K.x) > 0.3 ? "trot" : "walk");
    } else if (r < 0.68) {
      act(A.sniff, 2.6, 2.4, () => { say("smells like bamboo!", 1.8); idle(); }, true);
    } else if (r < 0.8) {
      act(A.wave, 2.2, 3, idle); if (Math.random() < 0.5) say(["hi!", "hello there", "*waves*"][Math.floor(Math.random() * 3)], 1.8);
    } else {
      idle();
    }
  }

  // ---- the frame loop -----------------------------------------------------
  function tick(now) {
    const dt = Math.min(0.05, (now - lastT) / 1000); lastT = now; clock += dt; K.t += dt;
    K.lift = 0; K.squash = 0;
    switch (K.mode) {
      case "idle": {
        const i = Math.floor(K.t * K.rate) % K.anim.length;
        K.frame = K.anim[i];
        K.squash = Math.sin(clock * 3.2) * 0.012;
        if (clock > K.until) finish();
        break;
      }
      case "move": {
        const dx = K.target - K.x, dir = Math.sign(dx);
        K.face = dir || K.face;
        const step = (K.speed * unit / W) * dt;
        if (Math.abs(dx) <= step) { K.x = K.target; finish(); break; }
        K.x += dir * step;
        K.frame = K.anim[Math.floor(K.t * K.rate) % K.anim.length];
        K.lift = Math.abs(Math.sin(K.t * K.rate * Math.PI / 2)) * (K.anim === A.run ? 4 : 1.5);
        break;
      }
      case "act": {
        const n = K.anim.length, i = Math.floor(K.t * K.rate);
        K.frame = K.anim[K.once ? Math.min(i, n - 1) : i % n];
        if (clock > K.until) finish();
        break;
      }
      case "sleep": {
        K.frame = (K.t % 6 < 0.5) ? "sw_4" : "sw_3";
        K.squash = Math.sin(clock * 1.2) * 0.02;
        if (clock > K.until) finish();
        break;
      }
      case "dance": {
        const beat = Math.floor(K.t * 3);
        if (beat !== danceBeat) {
          danceBeat = beat;
          if (beat % 8 === 0 && beat > 0) danceMove = (danceMove + 1 + Math.floor(Math.random() * 3)) % A.moves.length;
        }
        const mv = A.moves[danceMove];
        K.frame = `dm_${mv}_${(beat % 4) + 1}`;
        K.lift = mv === "robot" ? 0 : Math.abs(Math.sin(K.t * 3 * Math.PI)) * 3;
        if (mv === "moonwalk" || mv === "shuffle") {
          K.x += K.face * (0.35 * unit / W) * dt * (mv === "moonwalk" ? -1 : 1);
          if (K.x < 0.1 || K.x > 0.9) K.face *= -1;
        }
        if (clock > K.until) finish();
        break;
      }
      case "peekin": {
        const t = K.t;
        K.frame = t < 0.8 ? "edgepeek_1" : t < 1.6 ? "edgepeek_2" : t < 2.9 ? "edgepeek_3" : "edgepeek_4";
        const f = F[K.frame] || { w: 0.6 };
        K.x = (f.w * unit / 2) / W;        // her cut edge sits on the screen edge
        if (clock > K.until) finish();
        break;
      }
    }
    draw();
    requestAnimationFrame(tick);
  }

  // ---- talking to her -----------------------------------------------------
  const doers = {
    trot: () => { const t = K.x > 0.5 ? 0.15 + Math.random() * 0.2 : 0.65 + Math.random() * 0.2; goTo(t, "trot"); },
    dance: (b) => { dance(10, b); play("chirp", 0.4); },
    nap: (b) => { play("yawn", 0.5); nap(b); },
    snack: (b) => { say("munch munch 🎋", 3); play("munch", 0.6); setMode("act", { anim: A.eat, secs: 3.6, rate: 1.6, button: b, then: () => { say("yum!", 1.4); idle(); } }); },
    peek: (b) => peek(b),
    wave: (b) => { play("chirp", 0.5); say("hi! i'm Kiko 🎋", 2.2); setMode("act", { anim: A.wave, secs: 2.4, rate: 3, button: b, then: idle }); },
    claude: () => runDemo(),
  };
  document.querySelectorAll(".actions button").forEach((b) => b.addEventListener("click", () => { userTouched = true; doers[b.dataset.do](b.dataset.do); }));

  kikoEl.addEventListener("click", () => {
    userTouched = true;
    if (K.mode === "sleep") { play("startled", 0.5); say("! you woke me", 1.6); act(["sw_5", "sw_6"], 1.6, 1.3, idle, true); return; }
    play("chirp", 0.5);
    say(["hehe", "hi!", "that tickles", "♥"][Math.floor(Math.random() * 4)], 1.6);
    setMode("act", { anim: A.wave, secs: 1.8, rate: 3, then: idle });
  });

  // The pointer coming to rest near her: she pads over for a look.
  let lastMove = 0, mx = -1, visitedAt = -99;
  screen.addEventListener("pointermove", (e) => {
    const r = screen.getBoundingClientRect();
    mx = (e.clientX - r.left) / r.width; lastMove = clock;
    const my = (r.bottom - e.clientY) / r.height;
    clearTimeout(screen._rest);
    screen._rest = setTimeout(() => {
      if (reduceMotion || clock - visitedAt < 8 || !["idle"].includes(K.mode)) return;
      const d = Math.abs(mx - K.x) * W / unit;
      if (my < 0.45 && d > 1.2 && d < 7) {
        visitedAt = clock;
        goTo(mx - Math.sign(mx - K.x) * (0.7 * unit / W), d > 3 ? "trot" : "walk", () => {
          K.face = mx < K.x ? -1 : 1;
          say(["hm? what's this?", "*sniff sniff*", "ooh, a pointer!"][Math.floor(Math.random() * 3)], 1.8);
          act(A.sniff, 2.2, 2.4, idle, true);
        });
      }
    }, 700);
  });

  // ---- the notch island ---------------------------------------------------
  const islKiko = $("#islandKiko"), songTime = $("#songTime"), bigKiko = $("#bigIslandKiko");
  let song = 84;
  setInterval(() => {
    song = (song + 1) % 214;
    songTime.textContent = `${Math.floor(song / 60)}:${String(song % 60).padStart(2, "0")}`;
  }, 1000);
  let islBeat = 0;
  setInterval(() => {
    islBeat++;
    const mv = A.moves[Math.floor(islBeat / 8) % A.moves.length];
    const f = `dm_${mv}_${(islBeat % 4) + 1}`;
    islKiko.src = src(f); if (bigKiko) bigKiko.src = src(f);
  }, reduceMotion ? 1200 : 340);

  // Live clock in the menu bar.
  const clockEl = $("#clock");
  const setClock = () => { clockEl.textContent = new Date().toLocaleTimeString([], { weekday: "short", hour: "numeric", minute: "2-digit" }); };
  setClock(); setInterval(setClock, 20000);

  // ---- Kiko on the lid: peeks, ducks, waves -------------------------------------
  const lid = $("#lidKiko"), lidImg = $("#lidImg");
  const lidPose = (pose, cls) => { lidImg.src = `/assets/lid_${pose}.webp`; lid.className = "lid-kiko" + (cls ? " " + cls : ""); };
  function lidWave(secs = 2.2) { lidPose("peek_3", "wave"); clearTimeout(lidWave.t); lidWave.t = setTimeout(() => lidPose("peek_2"), secs * 1000); }
  if (!reduceMotion) {
    setInterval(() => {
      if (lid.classList.contains("wave")) return;
      if (Math.random() < 0.5) { lidPose("peek_1", "ears"); setTimeout(() => lidPose("peek_2"), 1300); }
      else lidWave(1.8);
    }, 6500);
  }
  $("#sayHi").addEventListener("click", () => {
    userTouched = true; play("chirp", 0.6); lidWave(2.6);
    say("hi there! 🎋", 2.2); setMode("act", { anim: A.wave, secs: 2.4, rate: 3, then: idle });
  });

  // ---- Claude Code finishes in the terminal; Kiko runs over ------------------------
  const term = $("#term");
  const script = [
    ["you", "~/kiko $ claude"],
    ["", "> make mini Kiko bigger on Macs without a notch"],
    ["dim", "  ✻ Reading NotchBar.swift"],
    ["dim", "  ✻ Editing makeMini and the island size"],
    ["ok", "  ✓ Done. Mini Kiko is 25% bigger; the island is 5 pt taller."],
  ];
  let running = false;
  async function runDemo() {
    if (running) return; running = true;
    term.innerHTML = "";
    const wait = (ms) => new Promise((r) => setTimeout(r, reduceMotion ? 0 : ms));
    for (const [cls, line] of script) {
      const span = document.createElement("span"); if (cls) span.className = cls; term.appendChild(span);
      for (const ch of line) { span.textContent += ch; await wait(cls === "" ? 24 : 10); }
      term.appendChild(document.createTextNode("\n")); await wait(380);
    }
    await wait(300);
    // She runs over to the terminal and tells you what Claude did.
    goTo(0.58, "run", () => {
      K.face = -1;
      play("alert", 0.5);
      say("Claude Code · kiko: made mini Kiko 25% bigger in the notch!", 5);
      setMode("act", { anim: A.wave, secs: 3, rate: 3, then: idle });
      lidWave(2);
    });
    running = false;
  }
  new IntersectionObserver((es, o) => { if (es[0].isIntersecting) { setTimeout(runDemo, 1800); o.disconnect(); } }, { threshold: 0.5 }).observe(screen);
  if (!reduceMotion) setInterval(() => { if (K.mode === "idle") runDemo(); }, 42000);

  // ---- sounds section -------------------------------------------------------
  document.querySelectorAll("[data-sound]").forEach((b) => b.addEventListener("click", () => {
    userTouched = true; play(b.dataset.sound, 0.8);
    b.classList.add("playing"); setTimeout(() => b.classList.remove("playing"), 900);
  }));

  // ---- start ---------------------------------------------------------------
  fetch("/assets/kiko/frames.json").then((r) => r.json()).then((j) => {
    F = j;
    Object.keys(F).forEach((n) => { const i = new Image(); i.src = src(n); });   // warm the cache
    measure(); addEventListener("resize", measure);
    K.x = 0.62; idle();
    setTimeout(() => say("hi! i'm Kiko 🎋", 2.6), 900);
    requestAnimationFrame((t) => { lastT = t; tick(t); });
  });
})();
