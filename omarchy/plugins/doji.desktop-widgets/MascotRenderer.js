.pragma library

// 1:1 procedural Canvas 2D port of Sources/Mascot.swift for Omarchy Rise Bar V3.
// Draws Gemini Sparkle, Gemini Minimal, Gemini Pixel, Claude Pixel, Codex Blossom,
// and Cursor Isometric Cube across idle, working, waiting, and done moods.

var G = {
    body: { x: 11, y: 0, w: 85, h: 60 },
    lArm: { x: 0, y: 22, w: 22, h: 22 },
    rArm: { x: 85, y: 22, w: 22, h: 22 },
    lPivot: { x: 11, y: 33 },
    rPivot: { x: 96, y: 33 },
    eyeX: [20, 76],
    eyeY: 12,
    eyeSize: 11,
    legX: [11, 32, 64, 85],
    legW: 11,
    hip: 60,
    ground: 86,
    bodyPivot: { x: 53.5, y: 60 },
    viewTop: -21,
    viewUnits: 110
};

var PALETTES = {
    gemini: {
        body: "#5B8DEF",
        eye: "#0F172A",
        brick: "#B8C5D6",
        brickNew: "#DCE8F8",
        burstConfetti: ["#4285F4", "#9B72CB", "#D96570"]
    },
    claude: {
        body: "#D97757",
        eye: "#2A1B16",
        brick: "#C9B8A6",
        brickNew: "#F0DCC4",
        burstConfetti: ["#D97757", "#C46686", "#6A9BCC"]
    },
    obsidian: {
        body: "#34343A",
        eye: "#FFFFFF",
        brick: "#71717A",
        brickNew: "#E4E4E7",
        burstConfetti: ["#FFFFFF", "#D4D4D8", "#A1A1AA"],
        mono: true
    }
};

var COLORS = {
    wood: "#8A5A3B",
    steel: "#A7AFB8",
    steelDark: "#7D858F",
    gold: "#F2C14E",
    flagDark: "#4A4A4A",
    paper: "#F4F1EA",
    confetti: ["#4285F4", "#9B72CB", "#4FC3F7", "#D96570", "#8BD17C", "#F4F1EA"],
    codexConfetti: ["#34D399", "#10A37F", "#2DD4BF", "#A7F3D0", "#38BDF8", "#F4F1EA"],
    cursorConfetti: ["#38BDF8", "#E2E8F0", "#818CF8", "#22D3EE", "#94A3B8", "#F8FAFC"],
    monoConfetti: ["#FFFFFF", "#E4E4E7", "#D4D4D8", "#A1A1AA", "#71717A", "#F4F4F5"]
};

var AGENT_META = {
    gemini:   { name: "Antigravity", accent: "#5CA6F5", defaultStyle: "gemini_sparkle" },
    claude:   { name: "Claude",      accent: "#D97757", defaultStyle: "pixel_claude" },
    codex:    { name: "Codex",       accent: "#34D399", defaultStyle: "codex_mascot" },
    cursor:   { name: "Cursor",      accent: "#38BDF8", defaultStyle: "cursor_mascot" },
    opencode: { name: "OpenCode",    accent: "#818CF8", defaultStyle: "cursor_mascot" },
    windsurf: { name: "Windsurf",    accent: "#14B8A6", defaultStyle: "codex_mascot" },
    aider:    { name: "Aider",       accent: "#4ADE80", defaultStyle: "codex_mascot" }
};

var STYLE_LIST = [
    { id: "auto",           label: "Auto" },
    { id: "gemini_sparkle", label: "Sparkle" },
    { id: "pixel_mascot",   label: "Gemini Pixel" },
    { id: "pixel_claude",   label: "Claude Pixel" },
    { id: "codex_mascot",   label: "Codex" },
    { id: "cursor_mascot",  label: "Cursor" },
    { id: "gemini_minimal", label: "Minimal" }
];

function agentInfo(agent) {
    return AGENT_META[agent] || AGENT_META.gemini;
}

function resolveStyle(style, agent) {
    if (!style || style === "auto") return agentInfo(agent).defaultStyle;
    return style;
}

function styleLabel(style) {
    for (var i = 0; i < STYLE_LIST.length; i++) {
        if (STYLE_LIST[i].id === style) return STYLE_LIST[i].label;
    }
    return "Auto";
}

function nextStyle(current) {
    for (var i = 0; i < STYLE_LIST.length; i++) {
        if (STYLE_LIST[i].id === current) {
            return STYLE_LIST[(i + 1) % STYLE_LIST.length].id;
        }
    }
    return "auto";
}

// ── Math & deterministic RNG ──

function clamp01(x) { return Math.min(1, Math.max(0, x)); }
function seg(t, a, b) { return clamp01((t - a) / (b - a)); }
function power2Out(x) { return 1 - (1 - x) * (1 - x); }
function power2InOut(x) { return x < 0.5 ? 2 * x * x : 1 - Math.pow(-2 * x + 2, 2) / 2; }
function power3In(x) { return x * x * x; }
function power1InOut(x) { return power2InOut(x) * 0.5 + x * 0.5; }
function sineOut(x) { return Math.sin(x * Math.PI / 2); }
function lerp(a, b, k) { return a + (b - a) * k; }
function rad(deg) { return deg * Math.PI / 180; }
function fmod(a, b) { var r = a % b; return r < 0 ? r + b : r; }

function makeLCG(seed) {
    var s = ((seed * 2654435761 + 1013904223) >>> 0) | 1;
    return function() {
        s = (Math.imul(s, 1664525) + 1013904223) >>> 0;
        return (s >>> 8) / 16777215.0;
    };
}

function hexAlpha(hex, alpha) {
    var r = parseInt(hex.slice(1, 3), 16);
    var g = parseInt(hex.slice(3, 5), 16);
    var b = parseInt(hex.slice(5, 7), 16);
    return "rgba(" + r + "," + g + "," + b + "," + alpha.toFixed(3) + ")";
}

function roundedRectPath(ctx, x, y, w, h, r) {
    var rr = Math.min(r, w / 2, h / 2);
    ctx.beginPath();
    ctx.moveTo(x + rr, y);
    ctx.lineTo(x + w - rr, y);
    ctx.quadraticCurveTo(x + w, y, x + w, y + rr);
    ctx.lineTo(x + w, y + h - rr);
    ctx.quadraticCurveTo(x + w, y + h, x + w - rr, y + h);
    ctx.lineTo(x + rr, y + h);
    ctx.quadraticCurveTo(x, y + h, x, y + h - rr);
    ctx.lineTo(x, y + rr);
    ctx.quadraticCurveTo(x, y, x + rr, y);
    ctx.closePath();
}

// ── Entry point ──

function draw(ctx, w, h, scene) {
    ctx.clearRect(0, 0, w, h);
    var style = resolveStyle(scene.style, scene.agent);
    if (style === "codex_mascot") {
        drawCodex(ctx, w, h, scene);
    } else if (style === "cursor_mascot") {
        drawCursor(ctx, w, h, scene);
    } else if (style === "pixel_mascot" || style === "pixel_claude") {
        var pixPal = scene.monochrome ? PALETTES.obsidian : (style === "pixel_claude" ? PALETTES.claude : PALETTES.gemini);
        drawPixelScene(ctx, w, h, scene, pixPal);
    } else {
        drawGemini(ctx, w, h, scene, style === "gemini_sparkle");
    }
}

// ── Gemini Sparkle Renderer ──

function sparklePath(ctx, cx, cy, r, k) {
    var d = r * k;
    ctx.beginPath();
    ctx.moveTo(cx, cy - r);
    ctx.quadraticCurveTo(cx + d, cy - d, cx + r, cy);
    ctx.quadraticCurveTo(cx + d, cy + d, cx, cy + r);
    ctx.quadraticCurveTo(cx - d, cy + d, cx - r, cy);
    ctx.quadraticCurveTo(cx - d, cy - d, cx, cy - r);
    ctx.closePath();
}

function fillSparkle(ctx, cx, cy, r, k, angle, scale, mono) {
    ctx.save();
    ctx.translate(cx, cy);
    if (angle) ctx.rotate(angle);
    if (scale && scale !== 1) ctx.scale(scale, scale);
    sparklePath(ctx, 0, 0, r, k);
    var grad = ctx.createLinearGradient(-r, -r, r, r);
    if (mono) {
        grad.addColorStop(0.0, "#71717A");
        grad.addColorStop(0.45, "#34343A");
        grad.addColorStop(0.82, "#1F1F23");
        grad.addColorStop(1.0, "#52525B");
    } else {
        grad.addColorStop(0.0, "#4FC3F7");
        grad.addColorStop(0.35, "#4285F4");
        grad.addColorStop(0.72, "#9B72CB");
        grad.addColorStop(1.0, "#E06C9F");
    }
    ctx.fillStyle = grad;
    ctx.fill();
    if (mono) {
        ctx.strokeStyle = "rgba(255,255,255,0.22)";
        ctx.lineWidth = Math.max(0.8, r * 0.04);
        ctx.stroke();
    }
    ctx.restore();
}

function drawEyesSimple(ctx, sep, eyeW, eyeH, eyeDX, eyeDY, happyEyes, color, baseR) {
    ctx.fillStyle = color;
    ctx.strokeStyle = color;
    ctx.lineWidth = Math.max(1.2, baseR * 0.11);
    ctx.lineCap = "round";
    var signs = [-1, 1];
    for (var i = 0; i < 2; i++) {
        var ex = signs[i] * sep + eyeDX;
        var ey = eyeDY;
        if (happyEyes) {
            var aw = baseR * 0.13;
            var ah = baseR * 0.10;
            ctx.beginPath();
            ctx.moveTo(ex - aw, ey + ah * 0.4);
            ctx.quadraticCurveTo(ex, ey - ah, ex + aw, ey + ah * 0.4);
            ctx.stroke();
        } else {
            roundedRectPath(ctx, ex - eyeW / 2, ey - eyeH / 2, eyeW, eyeH, eyeW / 2);
            ctx.fill();
        }
    }
}

function drawGemini(ctx, w, h, sc, withFace) {
    var t = sc.t;
    var mono = !!sc.monochrome;
    var u = Math.min(w, h) / 28.0;
    var baseR = Math.min(w, h) * 0.43;
    var cx = w * 0.5;
    var cy = h * 0.5;
    var fullness = withFace ? 0.28 : 0.16;

    var dy = 0, rot = 0, scale = 1, eyeDX = 0, eyeDY = 0, blinkH = 1, happyEyes = false;
    var bt = fmod(t, 3.6);
    if (bt > 3.46 || (Math.floor(t / 3.6) % 3 === 2 && bt > 3.22 && bt < 3.34)) blinkH = 0.16;

    if (sc.mood === "idle") {
        dy = Math.sin(t * 2.1) * (h * 0.055);
        eyeDX = Math.sin(t * 0.7) * 1.1 * u;
        if (typeof sc.lookX === "number") eyeDX = sc.lookX * 1.7 * u;
        scale = 1 + Math.sin(t * 2.1 + 0.6) * 0.035;
        rot = Math.sin(t * 1.05) * 0.07;
    } else if (sc.mood === "working") {
        dy = Math.sin(t * 5.2) * (h * 0.05);
        scale = 1 + Math.sin(t * 6.0) * 0.08;
        rot = withFace ? Math.sin(t * 4.2) * 0.16 : t * 1.8;
        eyeDX = Math.cos(t * 3.2) * 1.2 * u;
        for (var i = 0; i < 2; i++) {
            var ang = t * 3.6 + i * Math.PI;
            var ox = cx + Math.cos(ang) * (baseR * 1.02);
            var oy = cy + dy + Math.sin(ang) * (baseR * 0.74);
            var sr = baseR * (0.20 + 0.06 * Math.sin(ang * 2));
            fillSparkle(ctx, ox, oy, sr, 0.15, -ang, 1, mono);
        }
    } else if (sc.mood === "waiting") {
        var wu = fmod(t, 1.6);
        var hop = wu < 0.25 ? Math.sin(wu / 0.25 * Math.PI) : 0;
        dy = -hop * (h * 0.10) + Math.sin(t * 2.5) * (h * 0.03);
        rot = Math.sin(t * 3.0) * 0.14;
        eyeDY = -0.8 * u;
    } else if (sc.mood === "done") {
        happyEyes = true;
        var bounce = Math.abs(Math.sin(t * 4.8));
        dy = -bounce * (h * 0.12);
        scale = 1 + bounce * 0.10;
        rot = Math.sin(t * 4.8) * 0.12;
        var cycle = fmod(t, 1.5);
        var confList = mono ? COLORS.monoConfetti : COLORS.confetti;
        var pSz = Math.max(2, Math.round(2 * u));
        for (var p = 0; p < 6; p++) {
            var rng = makeLCG(p * 31 + Math.floor(t / 1.5) * 17);
            var pa = rng() * 2 * Math.PI;
            var spd = (9.0 + rng() * 9.0) * u;
            var dist = cycle * spd;
            var px = cx + Math.cos(pa) * dist;
            var py = cy + Math.sin(pa) * dist * 0.6;
            var alpha = Math.max(0, 1.0 - cycle / 1.4);
            ctx.fillStyle = hexAlpha(confList[p % confList.length], alpha);
            ctx.fillRect(px - pSz * 0.5, py - pSz * 0.5, pSz, pSz);
        }
    }

    var pyPos = cy + dy;
    // Ambient glow
    ctx.beginPath();
    ctx.arc(cx, pyPos, baseR * scale * 1.10, 0, Math.PI * 2);
    ctx.fillStyle = mono ? "rgba(255,255,255,0.12)" : "rgba(92,140,245,0.22)";
    ctx.fill();

    fillSparkle(ctx, cx, pyPos, baseR, fullness, rot, scale, mono);

    if (withFace) {
        ctx.save();
        ctx.translate(cx, pyPos);
        ctx.rotate(rot);
        ctx.scale(scale, scale);
        drawEyesSimple(
            ctx,
            baseR * 0.26,
            Math.max(1.5, baseR * 0.16),
            Math.max(1.5, baseR * 0.24) * blinkH,
            eyeDX, eyeDY, happyEyes, mono ? "#FFFFFF" : "rgba(255,255,255,0.96)", baseR
        );
        ctx.restore();
    }
}

// ── Codex Blossom Renderer ──

function drawCodex(ctx, w, h, sc) {
    var t = sc.t;
    var mono = !!sc.monochrome;
    var u = Math.min(w, h) / 28.0;
    var baseR = Math.min(w, h) * 0.41;
    var cx = w * 0.5;
    var cy = h * 0.5;

    var dy = 0, ringRot = t * 0.45, scale = 1, eyeDX = 0, eyeDY = 0, blinkH = 1, happyEyes = false;
    var bt = fmod(t, 3.8);
    if (bt > 3.66 || (Math.floor(t / 3.8) % 3 === 2 && bt > 3.40 && bt < 3.52)) blinkH = 0.15;

    if (sc.mood === "idle") {
        dy = Math.sin(t * 2.0) * (h * 0.05);
        eyeDX = Math.sin(t * 0.65) * 1.1 * u;
        if (typeof sc.lookX === "number") eyeDX = sc.lookX * 1.7 * u;
        scale = 1 + Math.sin(t * 2.0 + 0.5) * 0.03;
    } else if (sc.mood === "working") {
        ringRot = t * 2.8;
        dy = Math.sin(t * 5.0) * (h * 0.04);
        scale = 1 + Math.sin(t * 6.0) * 0.07;
        eyeDX = Math.cos(t * 3.4) * 1.2 * u;
    } else if (sc.mood === "waiting") {
        var wu = fmod(t, 1.6);
        var hop = wu < 0.25 ? Math.sin(wu / 0.25 * Math.PI) : 0;
        dy = -hop * (h * 0.10) + Math.sin(t * 2.4) * (h * 0.03);
        ringRot = Math.sin(t * 2.6) * 0.25;
        eyeDY = -0.8 * u;
    } else if (sc.mood === "done") {
        happyEyes = true;
        var bounce = Math.abs(Math.sin(t * 4.8));
        dy = -bounce * (h * 0.11);
        scale = 1 + bounce * 0.09;
        ringRot = t * 2.0;
        var cycle = fmod(t, 1.5);
        var confList = mono ? COLORS.monoConfetti : COLORS.codexConfetti;
        var pSz = Math.max(2, Math.round(2 * u));
        for (var p = 0; p < 6; p++) {
            var rng = makeLCG(p * 29 + Math.floor(t / 1.5) * 19);
            var pa = rng() * 2 * Math.PI;
            var spd = (9.0 + rng() * 9.0) * u;
            var dist = cycle * spd;
            ctx.fillStyle = hexAlpha(confList[p % confList.length], Math.max(0, 1 - cycle / 1.4));
            ctx.fillRect(cx + Math.cos(pa) * dist - pSz * 0.5, cy + Math.sin(pa) * dist * 0.6 - pSz * 0.5, pSz, pSz);
        }
    }

    var pyPos = cy + dy;
    ctx.beginPath();
    ctx.arc(cx, pyPos, baseR * scale * 1.14, 0, Math.PI * 2);
    ctx.fillStyle = mono ? "rgba(255,255,255,0.11)" : "rgba(16,163,127,0.22)";
    ctx.fill();

    // 6-petal rotating blossom ring
    ctx.save();
    ctx.translate(cx, pyPos);
    ctx.scale(scale, scale);
    ctx.rotate(ringRot);
    ctx.strokeStyle = mono ? "#A1A1AA" : "#34D399";
    ctx.lineWidth = Math.max(1.4, baseR * 0.15);
    var petalR = baseR * 0.26;
    var ringDist = baseR * 0.44;
    for (var i = 0; i < 6; i++) {
        var a = i * (Math.PI / 3);
        ctx.beginPath();
        ctx.arc(Math.cos(a) * ringDist, Math.sin(a) * ringDist, petalR, 0, Math.PI * 2);
        ctx.stroke();
    }
    ctx.restore();

    // Core gradient orb
    ctx.save();
    ctx.translate(cx, pyPos);
    ctx.scale(scale, scale);
    var coreR = baseR * 0.66;
    ctx.beginPath();
    ctx.arc(0, 0, coreR, 0, Math.PI * 2);
    var grad = ctx.createLinearGradient(-coreR, -coreR, coreR, coreR);
    if (mono) {
        grad.addColorStop(0.0, "#52525B");
        grad.addColorStop(0.5, "#27272A");
        grad.addColorStop(1.0, "#18181B");
    } else {
        grad.addColorStop(0.0, "#34D399");
        grad.addColorStop(0.5, "#10A37F");
        grad.addColorStop(1.0, "#0D9488");
    }
    ctx.fillStyle = grad;
    ctx.fill();

    drawEyesSimple(
        ctx,
        baseR * 0.24,
        Math.max(1.5, baseR * 0.15),
        Math.max(1.5, baseR * 0.23) * blinkH,
        eyeDX, eyeDY, happyEyes, mono ? "#FFFFFF" : "rgba(255,255,255,0.97)", baseR
    );
    ctx.restore();
}

// ── Cursor Isometric Cube Renderer ──

function drawCursor(ctx, w, h, sc) {
    var t = sc.t;
    var mono = !!sc.monochrome;
    var u = Math.min(w, h) / 28.0;
    var baseR = Math.min(w, h) * 0.42;
    var cx = w * 0.5;
    var cy = h * 0.5;

    var dy = 0, rot = 0, scale = 1, eyeDX = 0, eyeDY = 0, blinkH = 1, happyEyes = false;
    var bt = fmod(t, 3.5);
    if (bt > 3.36 || (Math.floor(t / 3.5) % 3 === 2 && bt > 3.12 && bt < 3.24)) blinkH = 0.15;

    if (sc.mood === "idle") {
        dy = Math.sin(t * 2.1) * (h * 0.055);
        eyeDX = Math.sin(t * 0.65) * 1.1 * u;
        if (typeof sc.lookX === "number") eyeDX = sc.lookX * 1.7 * u;
        rot = Math.sin(t * 1.1) * 0.07;
        scale = 1 + Math.sin(t * 2.1 + 0.5) * 0.03;
    } else if (sc.mood === "working") {
        dy = Math.sin(t * 5.2) * (h * 0.045);
        rot = Math.sin(t * 4.4) * 0.14;
        scale = 1 + Math.sin(t * 6.2) * 0.075;
        eyeDX = Math.cos(t * 3.6) * 1.2 * u;
    } else if (sc.mood === "waiting") {
        var wu = fmod(t, 1.6);
        var hop = wu < 0.25 ? Math.sin(wu / 0.25 * Math.PI) : 0;
        dy = -hop * (h * 0.10) + Math.sin(t * 2.5) * (h * 0.03);
        rot = Math.sin(t * 2.8) * 0.12;
        eyeDY = -0.8 * u;
    } else if (sc.mood === "done") {
        happyEyes = true;
        var bounce = Math.abs(Math.sin(t * 4.8));
        dy = -bounce * (h * 0.11);
        scale = 1 + bounce * 0.09;
        rot = Math.sin(t * 4.8) * 0.11;
        var cycle = fmod(t, 1.5);
        var confList = mono ? COLORS.monoConfetti : COLORS.cursorConfetti;
        var pSz = Math.max(2, Math.round(2 * u));
        for (var p = 0; p < 6; p++) {
            var rng = makeLCG(p * 37 + Math.floor(t / 1.5) * 23);
            var pa = rng() * 2 * Math.PI;
            var spd = (9.0 + rng() * 9.0) * u;
            var dist = cycle * spd;
            ctx.fillStyle = hexAlpha(confList[p % confList.length], Math.max(0, 1 - cycle / 1.4));
            ctx.fillRect(cx + Math.cos(pa) * dist - pSz * 0.5, cy + Math.sin(pa) * dist * 0.6 - pSz * 0.5, pSz, pSz);
        }
    }

    var pyPos = cy + dy;
    ctx.beginPath();
    ctx.arc(cx, pyPos, baseR * scale * 1.15, 0, Math.PI * 2);
    ctx.fillStyle = mono ? "rgba(255,255,255,0.11)" : "rgba(56,189,248,0.22)";
    ctx.fill();

    ctx.save();
    ctx.translate(cx, pyPos);
    ctx.rotate(rot);
    ctx.scale(scale, scale);

    var r = baseR;
    var dxH = r * 0.866;
    var dyH = r * 0.5;

    // Top face
    ctx.beginPath();
    ctx.moveTo(0, -r); ctx.lineTo(dxH, -dyH); ctx.lineTo(0, 0); ctx.lineTo(-dxH, -dyH); ctx.closePath();
    ctx.fillStyle = mono ? "#71717A" : "#E2E8F0"; ctx.fill();
    // Right face
    ctx.beginPath();
    ctx.moveTo(0, 0); ctx.lineTo(dxH, -dyH); ctx.lineTo(dxH, dyH); ctx.lineTo(0, r); ctx.closePath();
    ctx.fillStyle = mono ? "#3F3F46" : "#38BDF8"; ctx.fill();
    // Left face
    ctx.beginPath();
    ctx.moveTo(-dxH, -dyH); ctx.lineTo(0, 0); ctx.lineTo(0, r); ctx.lineTo(-dxH, dyH); ctx.closePath();
    ctx.fillStyle = mono ? "#27272A" : "#475569"; ctx.fill();

    // Center visor
    ctx.beginPath();
    ctx.arc(0, 0, r * 0.50, 0, Math.PI * 2);
    ctx.fillStyle = mono ? "#141417" : "#0F172A"; ctx.fill();

    drawEyesSimple(
        ctx,
        r * 0.21,
        Math.max(1.4, r * 0.14),
        Math.max(1.4, r * 0.22) * blinkH,
        eyeDX, eyeDY, happyEyes, mono ? "#FFFFFF" : "#E0F2FE", r
    );
    ctx.restore();
}

// ── Pixel Mascot Renderer (Gemini & Claude) ──

function makePose() {
    return {
        gx: 0, gy: 0,
        bodyDX: 0, bodyDY: 0, bodyRot: 0, bodySY: 1,
        eyeDX: 0, eyeDY: 0, blink: 1, eyes: "normal",
        lArm: { dx: 0, dy: 0, rot: 0 },
        rArm: { dx: 0, dy: 0, rot: 0 },
        legRot: [0, 0, 0, 0],
        legSY: [1, 1, 1, 1],
        legLift: [0, 0, 0, 0],
        rArmHidden: false,
        rArmReach: 0,
        legUpperDX: 0,
        legHipPivot: false
    };
}

function breathe(p, t) {
    var b = Math.sin(t * 2 * Math.PI / 2.8);
    p.bodySY = 1 + 0.02 * b;
    p.lArm.dy -= 0.7 * b;
    p.rArm.dy -= 0.7 * b;
}

function blink(p, t) {
    var bt = fmod(t, 3.7);
    if (bt > 3.56 || (Math.floor(t / 3.7) % 3 === 2 && bt > 3.30 && bt < 3.42)) p.blink = 0.15;
}

function lean(p, k) {
    var a = Math.abs(k), s = k < 0 ? -1 : 1;
    p.eyeDX += 3 * s * a;
    p.bodyRot += 3 * s * a;
    p.bodyDX += 3 * s * a;
    p.bodyDY -= 5 * a;
    var rot = k < 0 ? [-7, -8, -8, -9] : [9, 8, 8, 7];
    var sy = k < 0 ? [0.35, 0.3, 0.2, 0.15] : [0.15, 0.2, 0.3, 0.35];
    for (var i = 0; i < 4; i++) { p.legRot[i] += rot[i] * a; p.legSY[i] += sy[i] * a; }
}

var LOOK_DUR = 3.4, WALK_DUR = 1.5, REST_DUR = 0.6, REST_AFTER = 1.8;
var IDLE_HALF = REST_DUR + LOOK_DUR + WALK_DUR + REST_AFTER;
var IDLE_LOOP = IDLE_HALF * 2;

// Standing still while a thought is on screen; eyes follow the marquee (lookX: -1..1).
function readPose(t, lookX) {
    var p = makePose();
    breathe(p, t);
    blink(p, t);
    p.eyeDX = 4 * Math.max(-1, Math.min(1, lookX));
    return p;
}

function idlePose(t) {
    var p = makePose();
    var lt = fmod(t, IDLE_LOOP);
    var goingBack = lt >= IDLE_HALF;
    var u = goingBack ? lt - IDLE_HALF : lt;
    var dir = goingBack ? -1 : 1;
    if (u < REST_DUR) { breathe(p, u); blink(p, t); return p; }
    var v = u - REST_DUR;
    if (v < LOOK_DUR) {
        var k = 0;
        if (v < 1.0) k = -power2Out(seg(v, 0, 0.35));
        else if (v < 2.0) k = lerp(-1, 1, power2InOut(seg(v, 1.0, 1.35)));
        else k = 1 - power2Out(seg(v, 2.0, 2.3));
        lean(p, k);
        if (v < 2.3) blink(p, t);
        if (v >= 2.3) p.eyeDY = 4 * power2Out(seg(v, 2.3, 2.45));
        if (v >= 2.55 && v < 2.65) {
            var c = power3In(seg(v, 2.55, 2.65));
            p.bodyDY = 8 * c; p.lArm.dy = 4 * c; p.rArm.dy = 4 * c;
        } else if (v >= 2.65 && v < 3.15) {
            var h = v < 2.9 ? sineOut(seg(v, 2.65, 2.9)) : 1 - power3In(seg(v, 2.9, 3.15));
            p.gy = -14 * h;
        } else if (v >= 3.15) {
            var c2 = power2Out(seg(v, 3.15, 3.4));
            p.bodyDY = 9 * c2; p.lArm.dy = -2 * c2; p.rArm.dy = -2 * c2;
            p.legHipPivot = true;
            p.eyeDY = 4 * (1 - c2);
            p.eyeDX = 4 * dir * c2;
        }
        return p;
    }
    var w = v - LOOK_DUR;
    if (w < WALK_DUR) {
        p.legHipPivot = true;
        var phase = w / 0.26 * 2 * Math.PI;
        var standUp = seg(w, WALK_DUR - 0.2, WALK_DUR);
        var low = 9 * (1 - power2Out(standUp));
        p.bodyDY = low + 1.5 * Math.abs(Math.sin(phase)) * (1 - standUp);
        p.eyeDX = 4 * dir;
        for (var i = 0; i < 4; i++) {
            var s = Math.sin(phase + (i % 2 === 0 ? 0 : Math.PI)) * (1 - standUp);
            p.legLift[i] = low + (s > 0.15 ? 7 : 0);
        }
        p.lArm.dy = -2 * (1 - standUp); p.rArm.dy = p.lArm.dy;
    } else {
        breathe(p, w - WALK_DUR);
        blink(p, t);
    }
    return p;
}

var HAMMER_PERIOD = 0.72, HAMMER_IMPACT = 0.58;
function hammerAngle(u) {
    if (u < 0.34) return lerp(95, -35, power2Out(u / 0.34));
    if (u < 0.48) return -35 - 5 * Math.sin(Math.PI * (u - 0.34) / 0.14);
    if (u < HAMMER_IMPACT) return lerp(-35, 95, power3In((u - 0.48) / 0.10));
    return 95 - 10 * Math.sin(Math.PI * (u - HAMMER_IMPACT) / (HAMMER_PERIOD - HAMMER_IMPACT));
}

function workingPose(t) {
    var p = makePose();
    var u = fmod(t, HAMMER_PERIOD);
    var ang = hammerAngle(u);
    p.rArm.rot = ang;
    p.bodyRot = (ang - 30) / 65 * 2.5;
    p.bodyDX = (ang - 30) / 65 * 1.5;
    if (u >= HAMMER_IMPACT) {
        var k = 1 - (u - HAMMER_IMPACT) / (HAMMER_PERIOD - HAMMER_IMPACT);
        p.bodySY = 1 - 0.05 * k;
        p.lArm.dy = 2 * k;
    }
    p.eyeDX = 3;
    p.rArmReach = 11;
    for (var i = 0; i < 4; i++) p.legRot[i] = p.bodyRot * 0.8;
    return p;
}

function waitingPose(t) {
    var p = makePose();
    breathe(p, t); blink(p, t);
    p.eyeDY = -2;
    var u = fmod(t, 1.6);
    var lift = 0;
    if (u < 0.14) lift = power2Out(u / 0.14);
    else if (u < 0.55) lift = 1;
    else if (u < 0.68) lift = lerp(1, -0.45, power3In(seg(u, 0.55, 0.68)));
    else if (u < 0.84) lift = lerp(-0.45, 0.15, power2Out(seg(u, 0.68, 0.84)));
    else if (u < 0.96) lift = lerp(0.15, 0, power2InOut(seg(u, 0.84, 0.96)));
    p.lArm.dx = -11; p.rArm.dx = 11;
    p.lArm.dy += 9 - 8 * lift;
    p.rArm.dy += 9 - 8 * lift;
    p.bodyDY -= 3 * Math.max(0, lift);
    p.eyeDY -= Math.max(0, lift);
    return p;
}

var CELEBRATE_DUR = 3.0, STOMP_FRAME = 0.125, FLAG_FRAME = 0.08;
var FLAG_RISE = [
    { shape: "limp", sway: 0, hand: 0, lhand: 0 },
    { shape: "half", sway: 0, hand: 0, lhand: 0 },
    { shape: "edge", sway: -2, hand: -1, lhand: 0 }
];
var FLAG_LOOP = [
    { shape: "right", sway: -5, hand: -3, lhand: 4 },
    { shape: "right", sway: -5, hand: -4, lhand: 4 },
    { shape: "edge", sway: 0, hand: 0, lhand: 0 },
    { shape: "edge", sway: 0, hand: 0, lhand: 0 },
    { shape: "left", sway: 4, hand: 3, lhand: 0 },
    { shape: "left", sway: 4, hand: 4, lhand: 0 },
    { shape: "leftHigh", sway: 4, hand: 5, lhand: 0 },
    { shape: "leftHigh", sway: 0, hand: 5, lhand: 0 },
    { shape: "edge", sway: 0, hand: 0, lhand: 0 }
];

function flagKey(tf) {
    var step = Math.floor(tf / FLAG_FRAME);
    return step < FLAG_RISE.length ? FLAG_RISE[step] : FLAG_LOOP[(step - FLAG_RISE.length) % FLAG_LOOP.length];
}

function flagPose(tf) {
    var p = makePose();
    var k = flagKey(tf);
    p.eyes = "happy";
    p.rArmHidden = true;
    p.bodyDX = k.sway;
    p.legUpperDX = k.sway;
    p.lArm.dx = -11;
    p.lArm.dy = 10 + k.lhand;
    return p;
}

function flagCells(shape) {
    var cells = [];
    function col(c, top, bot, ragged) {
        for (var r = top; r <= bot; r++) {
            if (!(ragged && (r - top) % 2 === 1)) cells.push([c, r]);
        }
    }
    if (shape === "limp") { col(1, 0, 4, false); col(2, 1, 5, true); }
    else if (shape === "half") { for (var c = 1; c <= 5; c++) col(c, Math.floor(c / 2), Math.floor(c / 2) + 3, c === 5); }
    else if (shape === "edge") { col(-1, 0, 3, false); for (var c2 = 1; c2 <= 4; c2++) col(c2, Math.floor(c2 / 3), 5 - Math.floor(c2 / 2), c2 === 4); }
    else if (shape === "right") { for (var c3 = 1; c3 <= 7; c3++) { var top = Math.max(0, Math.floor((c3 - 2) / 2)); col(c3, top, top + 3, c3 === 7); } }
    else if (shape === "left") { for (var c4 = 1; c4 <= 6; c4++) col(-c4, c4 <= 4 ? 0 : c4 - 4, c4 <= 3 ? 3 : c4, c4 === 6); }
    else if (shape === "leftHigh") { for (var c5 = 1; c5 <= 7; c5++) col(-c5, c5 >= 4 ? -1 : 0, c5 <= 3 ? 4 : 3, c5 === 7); }
    return cells;
}

function applyArm(ctx, a, pivot) {
    ctx.translate(a.dx, a.dy);
    ctx.translate(pivot.x, pivot.y);
    ctx.rotate(rad(a.rot));
    ctx.translate(-pivot.x, -pivot.y);
}

function applyBody(ctx, p) {
    ctx.translate(p.bodyDX, p.bodyDY);
    ctx.translate(G.bodyPivot.x, G.bodyPivot.y);
    ctx.rotate(rad(p.bodyRot));
    ctx.scale(1, p.bodySY);
    ctx.translate(-G.bodyPivot.x, -G.bodyPivot.y);
}

function drawPixelMascot(ctx, p, pal, propFn, bodyPropFn) {
    ctx.save();
    ctx.translate(p.gx, p.gy);

    // Legs clipped at ground
    ctx.save();
    ctx.beginPath();
    ctx.rect(-60, -80, 300, 80 + G.ground);
    ctx.clip();
    ctx.fillStyle = pal.body;
    for (var i = 0; i < 4; i++) {
        ctx.save();
        if (p.legHipPivot) {
            ctx.translate(G.legX[i] + G.legW / 2, G.hip + p.bodyDY);
            ctx.rotate(rad(p.legRot[i]));
            var len = G.ground - G.hip - p.legLift[i];
            ctx.fillRect(-G.legW / 2, -6, G.legW, len + 6);
            ctx.restore();
            continue;
        }
        ctx.translate(G.legX[i] + G.legW / 2, G.ground);
        ctx.rotate(rad(p.legRot[i]));
        ctx.scale(1, p.legSY[i]);
        var full = G.ground - G.hip + 6;
        if (p.legUpperDX !== 0) {
            ctx.fillRect(-G.legW / 2, -9, G.legW, 9);
            ctx.fillRect(-G.legW / 2 + p.legUpperDX, -full, G.legW, full - 8.5);
        } else {
            ctx.fillRect(-G.legW / 2, -full, G.legW, full - p.legLift[i]);
        }
        ctx.restore();
    }
    ctx.restore();

    ctx.save();
    applyBody(ctx, p);
    ctx.fillStyle = pal.body;
    ctx.save(); applyArm(ctx, p.lArm, G.lPivot); ctx.fillRect(G.lArm.x, G.lArm.y, G.lArm.w, G.lArm.h); ctx.restore();
    if (!p.rArmHidden) {
        ctx.save(); applyArm(ctx, p.rArm, G.rPivot); ctx.fillRect(G.rArm.x, G.rArm.y, G.rArm.w + p.rArmReach, G.rArm.h); ctx.restore();
    }
    ctx.fillRect(G.body.x, G.body.y, G.body.w, G.body.h);

    // Eyes
    ctx.fillStyle = pal.eye;
    var bodyMidX = G.body.x + G.body.w / 2;
    for (var e = 0; e < 2; e++) {
        var ex = G.eyeX[e] + p.eyeDX;
        var ey = G.eyeY + p.eyeDY;
        if (p.eyes === "happy") {
            var cx = (G.eyeX[e] < bodyMidX ? bodyMidX - 24 : bodyMidX + 24) + p.eyeDX;
            var hy = G.body.y + 8.5 + p.eyeDY;
            ctx.fillRect(cx - 6, hy, 12, 6);
            ctx.fillRect(cx - 12, hy + 6, 6, 6);
            ctx.fillRect(cx + 6, hy + 6, 6, 6);
        } else {
            var eh = G.eyeSize * p.blink;
            ctx.fillRect(ex, ey + (G.eyeSize - eh) / 2, G.eyeSize, eh);
        }
    }

    if (bodyPropFn) bodyPropFn(ctx);
    if (propFn) {
        ctx.save(); applyArm(ctx, p.rArm, G.rPivot); propFn(ctx); ctx.restore();
    }
    ctx.restore();
    ctx.restore();
}

function drawHammer(ctx, pal) {
    ctx.fillStyle = pal.mono ? "#71717A" : COLORS.wood; ctx.fillRect(110, 4, 5, 30);
    ctx.fillStyle = pal.mono ? "#E4E4E7" : COLORS.steel; ctx.fillRect(101, -4, 23, 11);
    ctx.fillStyle = pal.mono ? "#A1A1AA" : COLORS.steelDark; ctx.fillRect(119, -4, 5, 11);
    ctx.fillStyle = pal.body; ctx.fillRect(G.rArm.x, G.rArm.y, G.rArm.w + 11, G.rArm.h);
}

function drawSparks(ctx, t, mono) {
    if (t < HAMMER_IMPACT) return;
    var k = Math.floor((t - HAMMER_IMPACT) / HAMMER_PERIOD);
    var age = t - (HAMMER_IMPACT + k * HAMMER_PERIOD);
    if (age >= 0.26) return;
    var rng = makeLCG(k);
    for (var i = 0; i < 6; i++) {
        var ang = -Math.PI * (0.15 + 0.7 * rng());
        var v = 90 + 80 * rng();
        var x = 133 + Math.cos(ang) * v * age;
        var y = 52 + Math.sin(ang) * v * age + 260 * age * age;
        ctx.fillStyle = mono ? (i % 2 === 0 ? "#FFFFFF" : "#A1A1AA") : (i % 2 === 0 ? COLORS.gold : COLORS.paper);
        var sz = age < 0.15 ? 4 : 3;
        ctx.fillRect(Math.round(x / 2) * 2, Math.round(y / 2) * 2, sz, sz);
    }
}

function drawFlag(ctx, tf, pal) {
    var k = flagKey(tf);
    var g = 6.5;
    var handTop = G.rArm.y;
    var hx = G.rArm.x + k.hand;
    ctx.fillStyle = pal.body;
    ctx.fillRect(hx, handTop, G.rArm.w, G.rArm.h);
    var poleX = hx + 15;
    var topShift = k.shape === "leftHigh" ? g : 0;
    var poleTopY = handTop - 7 * g;
    var cells = flagCells(k.shape);
    for (var i = 0; i < cells.length; i++) {
        var c = cells[i][0], r = cells[i][1];
        ctx.fillStyle = ((r + c) & 1) === 0 ? COLORS.paper : COLORS.flagDark;
        ctx.fillRect(poleX + topShift + c * g, poleTopY + r * g, g, g);
    }
    ctx.fillStyle = "#FFFFFF";
    for (var y = poleTopY; y < handTop; y += g) {
        var lower = y >= handTop - 3 * g;
        ctx.fillRect(lower ? poleX : poleX + topShift, y, g, g + 0.3);
    }
}

function drawStompSprite(ctx, frame, pal) {
    var P = G.legW;
    var mirrored = frame >= 5;
    var f = frame >= 4 ? frame - 4 : frame;
    function px(x) { return mirrored ? 8 - x : x; }
    function cell(x0, y0, x1, y1) {
        var a = px(x0), b = px(x1);
        ctx.fillRect(G.body.x + Math.min(a, b) * P, G.ground - y1 * P, Math.abs(b - a) * P, (y1 - y0) * P);
    }
    ctx.fillStyle = pal.body;
    var eyes = [];
    if (f === 0) {
        var lxs = [0, 2, 5, 7];
        for (var i = 0; i < 4; i++) cell(lxs[i], 0, lxs[i] + 1, 1.5);
        cell(0, 1, 8, 6.75); cell(-2, 1.75, 0, 3.75); cell(8, 1.75, 10, 3.75);
        eyes = [[0.9, 3.75], [5.9, 3.75]];
    } else {
        var reachHigh = f === 2;
        var lift = (f === 2 || f === 3) ? 0.3 : 0;
        var drop = reachHigh ? -0.25 : 0;
        cell(0, 0, 1, 2.6); cell(2, 0, 3, 2.6);
        cell(5, lift, 6, 3.1); cell(7, lift, 8, 3.1);
        cell(0, 2.33 + drop, 2, 8.5 + drop);
        cell(2, 2.33 + drop, 4, 9.0 + drop);
        cell(4, 2.8 + drop, 8, 9.5 + drop);
        if (reachHigh) {
            cell(7.5, 8.2, 8, 9.6); cell(7.9, 8.25, 9.5, 10.45);
            cell(8, 7.9, 9.0, 8.3); cell(8, 7.6, 8.5, 7.95);
            cell(-2, 2.9, 0, 4.9);
        } else {
            cell(7.75, 7.5, 9.75, 10.4);
            cell(-2, 4.25, 0, 6.3);
        }
        eyes = [[0.9, 6.45 + drop], [6.0, 7.5 + drop]];
    }
    ctx.fillStyle = pal.eye;
    for (var e = 0; e < eyes.length; e++) cell(eyes[e][0], eyes[e][1], eyes[e][0] + 1, eyes[e][1] + 1);
}

var QUESTION_GLYPH = [".###.", "#...#", "....#", "..##.", "..#..", ".....", "..#.."];

function drawBubble(ctx, t, pal) {
    var u = fmod(t, 1.6);
    var hop = 0, tilt = 0;
    if (u < 0.16) hop = Math.sin(u / 0.16 * Math.PI / 2);
    else if (u < 0.55) { hop = 1; tilt = 12 * Math.sin((u - 0.16) / 0.39 * 2 * Math.PI); }
    else if (u < 0.7) hop = 1 - power3In(seg(u, 0.55, 0.7)) * 1.25;
    else if (u < 0.86) hop = lerp(-0.25, 0, power2Out(seg(u, 0.7, 0.86)));
    var px = 3.8, bw = px * 5, bh = px * 7;
    var ox = 104, oy = -14 - hop * 5;
    ctx.save();
    ctx.translate(ox + bw / 2, oy + bh);
    ctx.rotate(rad(tilt));
    ctx.translate(-bw / 2, -bh);
    ctx.fillStyle = pal.body;
    for (var r = 0; r < QUESTION_GLYPH.length; r++) {
        for (var c = 0; c < QUESTION_GLYPH[r].length; c++) {
            if (QUESTION_GLYPH[r][c] === "#") ctx.fillRect(c * px, r * px, px, px);
        }
    }
    ctx.restore();
}

function drawPixelScene(ctx, w, h, sc, pal) {
    var top = G.viewTop;
    if (sc.mood === "done") {
        var cTop = -76;
        top = sc.t <= CELEBRATE_DUR ? cTop : lerp(cTop, -38, power2InOut(seg(sc.t - CELEBRATE_DUR, 0, 0.35)));
    }
    var s = h / (G.ground + 3 - top);
    var x0 = (w - 107 * s) * 0.5;

    ctx.save();
    ctx.translate(x0, -top * s);
    ctx.scale(s, s);

    if (sc.mood === "idle") {
        var pose = typeof sc.lookX === "number" ? readPose(sc.t, sc.lookX) : idlePose(sc.t);
        drawPixelMascot(ctx, pose, pal, null, null);
    } else if (sc.mood === "waiting") {
        drawPixelMascot(ctx, waitingPose(sc.t), pal, null, null);
        drawBubble(ctx, sc.t, pal);
    } else if (sc.mood === "working") {
        drawPixelMascot(ctx, workingPose(sc.t), pal, function(c) { drawHammer(c, pal); }, null);
        drawSparks(ctx, sc.t, !!pal.mono);
    } else if (sc.mood === "done") {
        if (sc.t < CELEBRATE_DUR) {
            drawStompSprite(ctx, Math.floor(sc.t / STOMP_FRAME) % 8, pal);
        } else {
            var tf = sc.t - CELEBRATE_DUR;
            drawPixelMascot(ctx, flagPose(tf), pal, null, function(c) { drawFlag(c, tf, pal); });
        }
    }
    ctx.restore();
}
