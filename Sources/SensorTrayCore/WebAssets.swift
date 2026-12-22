/// The page served by `WebSite`. Kept in source so the app stays one binary.
/// Scripts and styles are separate files because the page allows no inline ones.
enum WebAssets {
    static let manifest = """
        {"name":"Sensor Tray","short_name":"Sensors","start_url":"/","display":"standalone",
         "background_color":"#111214","theme_color":"#111214",
         "icons":[{"src":"/icon-192.png","sizes":"192x192","type":"image/png"},
                  {"src":"/icon-512.png","sizes":"512x512","type":"image/png"}]}
        """

    static let html = #"""
    <!doctype html>
    <html lang="en">
    <head>
    <meta charset="utf-8">
    <meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">
    <meta name="theme-color" content="#111214" media="(prefers-color-scheme: dark)">
    <meta name="theme-color" content="#f4f4f6" media="(prefers-color-scheme: light)">
    <title>Sensors</title>
    <link rel="manifest" href="/manifest.webmanifest">
    <link rel="icon" href="/icon-192.png">
    <link rel="apple-touch-icon" href="/icon-192.png">
    <link rel="stylesheet" href="/style.css">
    </head>
    <body>
    <main>
      <p id="offline" role="status" hidden>Can't reach the Mac. It may be asleep, or you're away from home.</p>
      <section id="cards"></section>
      <section id="chart">
        <div class="tabs" id="metrics">
          <button data-v="temp">Temperature</button><button data-v="hum">Humidity</button><button data-v="pm25">PM2.5</button>
        </div>
        <div class="tabs" id="ranges">
          <button data-v="6H">6H</button><button data-v="24H">24H</button><button data-v="7D">7D</button><button data-v="30D">30D</button><button data-v="1Y">1Y</button><button data-v="All">All</button>
        </div>
        <div class="nav"><button id="back" aria-label="Earlier">‹</button><span id="readout"></span><button id="fwd" aria-label="Later">›</button><button id="live">Now</button></div>
        <div id="plot"></div>
        <ul id="legend"></ul>
        <p id="focus"></p>
      </section>
      <footer id="updated"></footer>
      <footer><a href="/widget">Compact view for a phone widget</a></footer>
    </main>
    <script src="/app.js"></script>
    </body>
    </html>
    """#

    static let style = #"""
    :root { color-scheme: light dark; --bg:#f4f4f6; --card:#fff; --text:#17181a; --dim:#6d7078; --line:#e2e3e8; --warn:#c2620a; }
    @media (prefers-color-scheme: dark) { :root { --bg:#111214; --card:#1d1f23; --text:#f1f2f4; --dim:#9a9da6; --line:#30333a; --warn:#ff9f43; } }
    * { box-sizing: border-box; }
    body { margin:0; background:var(--bg); color:var(--text); font:15px/1.4 system-ui, -apple-system, Roboto, sans-serif; }
    main { max-width:900px; margin:0 auto; padding:max(12px, env(safe-area-inset-top)) 12px 24px; }
    #cards { display:grid; gap:10px; grid-template-columns:repeat(auto-fill, minmax(280px, 1fr)); }
    .card, #chart { background:var(--card); border-radius:14px; padding:12px 14px; }
    .card.stale .value { opacity:.45; }
    .head { display:flex; justify-content:space-between; gap:8px; align-items:flex-start; }
    .name { font-weight:600; }
    .dot { display:inline-block; width:9px; height:9px; border-radius:50%; margin-right:6px; }
    .sub { color:var(--dim); font-size:12px; margin-top:2px; }
    .warn { color:var(--warn); }
    .value { text-align:right; font-size:30px; line-height:1.1; font-variant-numeric:tabular-nums; white-space:nowrap; }
    .value small { display:block; font-size:14px; color:var(--dim); }
    .card svg { display:block; width:100%; height:36px; margin-top:8px; }
    #chart { margin-top:10px; }
    .tabs { display:flex; gap:4px; margin-bottom:8px; }
    button { font:inherit; font-size:13px; color:var(--text); background:transparent; border:1px solid var(--line); border-radius:8px; padding:6px 4px; min-width:36px; cursor:pointer; }
    .tabs button { flex:1; }
    button.on { background:var(--text); color:var(--card); border-color:var(--text); }
    button:disabled { opacity:.3; cursor:default; }
    [hidden] { display:none !important; }
    .nav { display:flex; gap:6px; align-items:center; }
    #readout { flex:1; text-align:center; font-size:12px; color:var(--dim); min-height:34px; display:flex; align-items:center; justify-content:center; flex-wrap:wrap; gap:0 8px; }
    #plot svg { display:block; width:100%; height:240px; touch-action:pan-y; }
    #plot text { fill:var(--dim); font-size:11px; }
    #legend { list-style:none; padding:0; margin:8px 0 0; display:flex; flex-wrap:wrap; gap:4px 14px; font-size:13px; }
    #focus { font-size:13px; color:var(--dim); margin:8px 0 0; }
    #offline { background:var(--warn); color:#000; border-radius:10px; padding:8px 12px; }
    footer a { color:inherit; }
    footer { color:var(--dim); font-size:12px; text-align:center; margin-top:12px; }
    """#

    static let widgetStyle = #"""
    :root { color-scheme: light dark; --bg:#fff; --tile:#f1f2f4; --text:#17181a; --dim:#6d7078; }
    @media (prefers-color-scheme: dark) { :root { --bg:#111214; --tile:#1d1f23; --text:#f1f2f4; --dim:#9a9da6; } }
    * { box-sizing:border-box; margin:0; padding:0; }
    body { background:var(--bg); color:var(--text); font:15px/1.3 system-ui, -apple-system, Roboto, sans-serif; padding:8px; }
    main { display:grid; grid-template-columns:1fr 1fr; gap:8px; max-width:420px; margin:0 auto; }
    .tile { background:var(--tile); border-radius:14px; padding:10px 12px; min-width:0; }
    .name { font-size:14px; font-weight:600; white-space:nowrap; overflow:hidden; text-overflow:ellipsis; }
    i { display:inline-block; width:9px; height:9px; border-radius:50%; margin-right:6px; }
    .value { font-size:38px; font-weight:500; line-height:1.15; font-variant-numeric:tabular-nums; }
    .detail, p { color:var(--dim); font-size:13px; }
    .stale .value { opacity:.45; }
    svg { display:block; width:100%; height:36px; margin-top:6px; }
    p { text-align:center; margin-top:8px; }
    """#

    static let script = #"""
    "use strict";
    const $ = id => document.getElementById(id);
    const NS = "http://www.w3.org/2000/svg";
    const saved = (k, d) => { try { return localStorage.getItem(k) || d; } catch { return d; } };
    const keep = (k, v) => { try { localStorage.setItem(k, v); } catch {} };
    let metric = saved("metric", "temp"), range = saved("range", "24H"), end = null;
    let now = null, hist = null;

    const unit = () => ({ temp: "°C", hum: "%", pm25: " µg/m³" })[metric];
    const fmt = (v, d) => v == null ? "--" : v.toFixed(d);
    const signed = (v, d) => (v > 0 ? "+" : v < 0 ? "−" : "±") + Math.abs(v).toFixed(d);
    const when = (m, long) => new Date(m * 60000).toLocaleString([], long
      ? { day: "numeric", month: "short", year: "numeric" }
      : { weekday: "short", day: "numeric", month: "short", hour: "numeric", minute: "2-digit" });

    function el(tag, attrs, ...kids) {
      const n = document.createElement(tag);
      for (const [k, v] of Object.entries(attrs || {})) n.setAttribute(k, v);
      n.append(...kids.filter(k => k != null && k !== false));
      return n;
    }
    function svg(tag, attrs, text) {
      const n = document.createElementNS(NS, tag);
      for (const [k, v] of Object.entries(attrs || {})) n.setAttribute(k, v);
      if (text != null) n.textContent = text;
      return n;
    }
    function dot(color) {
      const d = el("span", { class: "dot" });
      d.style.background = color;
      return d;
    }
    function ago(seconds) {
      const m = Math.round((now.time - seconds) / 60);
      if (m < 2) return "just now";
      if (m < 60) return m + " min ago";
      if (m < 48 * 60) return Math.round(m / 60) + " h ago";
      return Math.round(m / 1440) + " days ago";
    }

    // Path through [x, y] pairs, lifting the pen over gaps.
    function path(points, x, y, gap) {
      let d = "", last = null;
      for (const p of points) {
        d += (last == null || p[0] - last > gap ? "M" : "L") + x(p[0]).toFixed(1) + " " + y(p[1]).toFixed(1);
        if (last == null || p[0] - last > gap) d += "h0.1";
        last = p[0];
      }
      return d;
    }

    function spark(card) {
      const s = svg("svg", { viewBox: "0 0 300 36", preserveAspectRatio: "none", "aria-hidden": "true" });
      if (!card.spark.length) return s;
      const values = card.spark.map(p => p[1]);
      let lo = Math.min(...values), hi = Math.max(...values);
      const span = Math.max(hi - lo, card.kind === "air" ? 5 : 1), mid = (hi + lo) / 2;
      const to = now.time / 60, from = to - 1440;
      s.append(svg("path", {
        d: path(card.spark, m => (m - from) / 1440 * 300, v => 18 - (v - mid) / span * 30, 30),
        fill: "none", stroke: card.color, "stroke-width": 1.6, "vector-effect": "non-scaling-stroke",
        "stroke-linecap": "round", "stroke-linejoin": "round" }));
      return s;
    }

    function drawCards() {
      const outdoor = now.sensors.find(s => s.outdoor);
      $("cards").replaceChildren(...now.sensors.map(c => {
        const air = c.kind === "air";
        const lines = [];
        if (air) {
          lines.push([c.level, c.state, c.allergen != null && "Allergens " + c.allergen + "/12"].filter(Boolean).join(" · "));
          lines.push(c.filterPercent != null && !c.warning && "Filter " + c.filterPercent + "%");
        } else {
          lines.push(c.low != null && "24 h " + fmt(c.low, 1) + "° to " + fmt(c.high, 1) + "°");
          if (outdoor && !c.outdoor && c.temp != null && outdoor.temp != null && !c.stale && !outdoor.stale)
            lines.push(signed(c.temp - outdoor.temp, 1) + "°C  " + signed(c.humidity - outdoor.humidity, 0) + "% vs outside");
        }
        lines.push([c.at ? (c.stale ? "Last reading " : "Updated ") + ago(c.at) : "No reading yet",
                    c.battery != null && "Battery " + c.battery + "%", c.calibrated && "Calibrated"].filter(Boolean).join(" · "));
        const value = air
          ? el("div", { class: "value" }, c.pm25 == null ? "--" : String(c.pm25), el("small", {}, "PM2.5 µg/m³"))
          : el("div", { class: "value" }, fmt(c.temp, 1) + "°", el("small", {}, c.humidity == null ? "--" : Math.round(c.humidity) + "% RH"));
        return el("article", { class: "card" + (c.stale ? " stale" : "") },
          el("div", { class: "head" },
            el("div", {},
              el("div", { class: "name" }, dot(c.color), c.name, c.outdoor && " 🌳"),
              ...lines.filter(Boolean).map(t => el("div", { class: "sub" }, t)),
              c.warning && el("div", { class: "sub warn" }, "⚠ " + c.warning)),
            value),
          spark(c));
      }));
    }

    function drawChart() {
      const byID = Object.fromEntries((now ? now.sensors : []).map(s => [s.id, s]));
      const series = hist.series.filter(s => byID[s.id]);
      const W = Math.max($("plot").clientWidth, 280), H = 240, L = 34, R = 6, T = 8, B = 22;
      const s = svg("svg", { viewBox: `0 0 ${W} ${H}`, role: "img", "aria-label": "History chart" });
      const all = series.flatMap(se => se.points);
      let lo = all.length ? Math.min(...all.map(p => p[2])) : 0, hi = all.length ? Math.max(...all.map(p => p[3])) : 1;
      const pad = Math.max((hi - lo) * .08, .5); lo -= pad; hi += pad;
      const x = m => L + (m - hist.from) / Math.max(hist.to - hist.from, 1) * (W - L - R);
      const y = v => T + (hi - v) / (hi - lo) * (H - T - B);
      const raw = (hi - lo) / 4, mag = Math.pow(10, Math.floor(Math.log10(raw)));
      const step = [1, 2, 5, 10].map(f => f * mag).find(v => v >= raw);
      for (let v = Math.ceil(lo / step) * step; v <= hi; v += step) {
        s.append(svg("line", { x1: L, x2: W - R, y1: y(v), y2: y(v), stroke: "var(--line)" }));
        s.append(svg("text", { x: L - 5, y: y(v) + 4, "text-anchor": "end" }, String(+v.toFixed(2))));
      }
      const length = hist.to - hist.from;
      const tick = m => new Date(m * 60000).toLocaleString([], length <= 1500 ? { hour: "numeric", minute: "2-digit" }
        : length <= 45 * 1440 ? { day: "numeric", month: "short" } : { month: "short", year: "2-digit" });
      [["start", hist.from], ["middle", (hist.from + hist.to) / 2], ["end", hist.to]].forEach(([a, m]) =>
        s.append(svg("text", { x: x(m), y: H - 6, "text-anchor": a }, tick(m))));
      for (const e of hist.events) {
        s.append(svg("line", { x1: x(e.minute), x2: x(e.minute), y1: T, y2: H - B, stroke: "var(--dim)", "stroke-dasharray": "3 3" }));
        s.append(svg("text", { x: x(e.minute) + 3, y: T + 10 }, "⚑ " + e.label));
      }
      for (const se of series) {
        const color = byID[se.id].color, gap = hist.bucket * 3;
        if (hist.bucket >= 1440) {
          const band = se.points.map(p => `${x(p[0])},${y(p[3])}`).concat(se.points.slice().reverse().map(p => `${x(p[0])},${y(p[2])}`));
          s.append(svg("polygon", { points: band.join(" "), fill: color, opacity: .15 }));
        }
        s.append(svg("path", { d: path(se.points, x, y, gap), fill: "none", stroke: color, "stroke-width": 1.8,
                               "stroke-linejoin": "round", "stroke-linecap": "round" }));
      }
      if (!all.length) s.append(svg("text", { x: W / 2, y: H / 2, "text-anchor": "middle" }, "No readings in this period"));
      const cursor = svg("line", { y1: T, y2: H - B, stroke: "var(--text)", opacity: 0 });
      s.append(cursor);
      const idle = () => { cursor.setAttribute("opacity", 0); $("readout").textContent = end == null ? "" : "Up to " + when(hist.to); };
      const point = ev => {
        const box = s.getBoundingClientRect();
        const m = hist.from + ((ev.clientX - box.left) * W / box.width - L) / (W - L - R) * (hist.to - hist.from);
        const found = series.map(se => [se, se.points.reduce((a, p) => Math.abs(p[0] - m) < Math.abs(a[0] - m) ? p : a, [-1e12])])
          .filter(([, p]) => Math.abs(p[0] - m) <= hist.bucket * 3);
        if (!found.length) return idle();
        const at = found[0][1][0];
        cursor.setAttribute("x1", x(at)); cursor.setAttribute("x2", x(at)); cursor.setAttribute("opacity", .4);
        $("readout").replaceChildren(el("span", {}, when(at, hist.bucket >= 1440)),
          ...found.map(([se, p]) => el("span", {}, dot(byID[se.id].color), p[1].toFixed(1) + unit())));
      };
      s.addEventListener("pointermove", point);
      s.addEventListener("pointerdown", point);
      s.addEventListener("pointerleave", ev => { if (ev.pointerType === "mouse") idle(); });
      $("plot").replaceChildren(s);
      idle();

      $("legend").replaceChildren(...series.map(se => el("li", {}, dot(byID[se.id].color), byID[se.id].name)));
      const f = hist.focus;
      $("focus").textContent = f && f.changes.length
        ? "Since ⚑ " + (f.label || "marker") + " (" + when(f.minute) + "): " + f.changes.filter(c => byID[c.id])
            .map(c => `${byID[c.id].name} ${c.from.toFixed(1)} → ${c.to.toFixed(1)}${unit()} (${signed(c.to - c.from, 1)})`).join(", ")
        : "";
      $("back").disabled = hist.range === "All" || hist.earliest == null || hist.from <= hist.earliest;
      $("fwd").disabled = $("live").disabled = end == null;
    }

    function marks() {
      for (const [id, v] of [["metrics", metric], ["ranges", range]])
        for (const b of $(id).children) b.classList.toggle("on", b.dataset.v === v);
    }

    async function get(url) {
      const r = await fetch(url, { cache: "no-store", signal: AbortSignal.timeout(10000) });
      if (!r.ok) throw new Error(r.status);
      return r.json();
    }

    let asked = 0;
    async function refresh() {
      const mine = ++asked;
      try {
        const current = await get("/api/now");
        const air = current.sensors.some(s => s.kind === "air");
        if (metric === "pm25" && !air) metric = "temp";
        const history = await get(`/api/history?range=${range}&metric=${metric}` + (end == null ? "" : "&end=" + end));
        if (mine !== asked) return;
        now = current; hist = history;
        $("metrics").querySelector('[data-v="pm25"]').hidden = !air;
        marks(); drawCards(); drawChart();
        $("offline").hidden = true;
        $("updated").textContent = "Updated " + new Date().toLocaleTimeString();
      } catch {
        if (mine === asked) $("offline").hidden = false;
      }
    }

    $("metrics").addEventListener("click", e => { if (e.target.dataset.v) { metric = e.target.dataset.v; keep("metric", metric); marks(); refresh(); } });
    $("ranges").addEventListener("click", e => { if (e.target.dataset.v) { range = e.target.dataset.v; keep("range", range); end = null; marks(); refresh(); } });
    const length = () => hist.to - hist.from;
    $("back").addEventListener("click", () => { if (hist) { end = hist.to - length(); refresh(); } });
    $("fwd").addEventListener("click", () => { if (hist && end != null) { end = hist.to + length(); if (end >= now.time / 60) end = null; refresh(); } });
    $("live").addEventListener("click", () => { end = null; refresh(); });
    addEventListener("resize", () => { if (hist) drawChart(); });
    document.addEventListener("visibilitychange", () => { if (!document.hidden) refresh(); });
    setInterval(() => { if (!document.hidden) refresh(); }, 30000);
    marks();
    refresh();
    """#
}
