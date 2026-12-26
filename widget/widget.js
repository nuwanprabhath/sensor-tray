"use strict";
// Draws Sensor Tray's widget layouts from an encrypted message on ntfy.sh. The
// secret after "#" never leaves the browser: it gives both the name of the
// feed and the key that unlocks it (see HouseholdFeed.swift, which seals it).
// The layouts match WidgetPage.swift, which the Mac serves at home.

const NS = "http://www.w3.org/2000/svg";
const FOOTER = 16;
const SIZES = {
  small: { title: "Small 2×2", width: 360, height: 360, cell: [360, 86], grid: n => [1, n] },
  strip: { title: "Strip 4×1", width: 400, height: 100, cell: [100, 84], grid: n => [n, 1] },
  wide: { title: "Wide 4×2", width: 400, height: 200, cell: [200, 92], grid: n => [2, Math.ceil(n / 2)] },
  large: { title: "Large 4×3", width: 400, height: 300, cell: [200, 142], grid: n => [2, Math.ceil(n / 2)] },
  max: { title: "Max 4×4", width: 400, height: 400, cell: [400, 96], grid: n => [1, n] },
};

const page = document.getElementById("page");
const utf8 = text => new TextEncoder().encode(text);
const sha256 = async text => new Uint8Array(await crypto.subtle.digest("SHA-256", utf8(text)));
const hex = data => Array.from(data, b => b.toString(16).padStart(2, "0")).join("");

function note(text) {
  const p = document.createElement("p");
  p.className = "note";
  p.textContent = text;
  page.className = "";
  page.replaceChildren(p);
}

async function unlock(message, key) {
  const data = Uint8Array.from(atob(message), c => c.charCodeAt(0));
  const packed = await crypto.subtle.decrypt({ name: "AES-GCM", iv: data.slice(0, 12) }, key, data.slice(12));
  const stream = new Blob([packed]).stream().pipeThrough(new DecompressionStream("deflate-raw"));
  return JSON.parse(await new Response(stream).text());
}

// The newest reading that unlocks, from the relay or else the last one seen
// here (the relay forgets after 12 hours, and the Mac may be asleep).
async function load(secret) {
  const topic = "tray-s-" + hex(await sha256("topic:" + secret)).slice(0, 32);
  const key = await crypto.subtle.importKey("raw", await sha256("key:" + secret), "AES-GCM", false, ["decrypt"]);
  const candidates = [];
  let failure = null;
  try {
    const response = await fetch(`https://ntfy.sh/${topic}/json?poll=1&since=12h`, { cache: "no-store" });
    if (!response.ok) throw new Error("the relay answered " + response.status);
    for (const line of (await response.text()).split("\n").filter(Boolean)) {
      const event = JSON.parse(line);
      if (event.event === "message") candidates.push(event.message);
    }
  } catch (error) { failure = error; }
  let saved = null;
  try { saved = localStorage.getItem(topic); } catch {}
  if (saved) candidates.push(saved);
  let best = null;
  // Anything that doesn't unlock with this key is ignored.
  for (const message of candidates) {
    try {
      const feed = await unlock(message, key);
      if (feed.v === 1 && (!best || feed.at > best.feed.at)) best = { feed, message };
    } catch {}
  }
  if (best) {
    try { localStorage.setItem(topic, best.message); } catch {}
    return best.feed;
  }
  if (failure) throw failure;
  return null;
}

// MARK: drawing

const clock = minute => new Date(minute * 60000).toLocaleTimeString([], { hour: "2-digit", minute: "2-digit", hour12: false });
function when(minute) {
  const date = new Date(minute * 60000);
  return date.toDateString() === new Date().toDateString() ? clock(minute)
    : date.toLocaleDateString([], { day: "numeric", month: "short" }) + " " + clock(minute);
}

// For the narrow strip: the time today, else just the date.
function brief(minute) {
  const date = new Date(minute * 60000);
  return date.toDateString() === new Date().toDateString() ? "Last " + clock(minute)
    : "Last " + date.toLocaleDateString([], { day: "numeric", month: "short" });
}

function node(tag, attrs, ...kids) {
  const n = document.createElementNS(NS, tag);
  for (const [k, v] of Object.entries(attrs)) n.setAttribute(k, v);
  n.append(...kids);
  return n;
}
const text = (x, y, size, content, css, anchor = "start") =>
  node("text", { class: css, x, y, "font-size": size, "text-anchor": anchor }, content);
const safeColor = color => /^#[0-9a-fA-F]{6}$/.test(color) ? color : "#888888";

// The last 24 hours as a line, broken where readings are missing.
function trend(card, x, y, width, height) {
  const slots = card.sp || [], step = 1440 / (slots.length || 1);
  const points = slots.map((v, i) => [i * step + step / 2, v]).filter(p => p[1] != null).map(p => [p[0], p[1] / 10]);
  if (!points.length) return "";
  const values = points.map(p => p[1]), lowest = Math.min(...values), highest = Math.max(...values);
  // A minimum span, so a steady reading doesn't look like a mountain range.
  const span = Math.max(highest - lowest, card.k === "air" ? 5 : 1), middle = (highest + lowest) / 2;
  let d = "", last = null;
  for (const [minute, value] of points) {
    const lifted = last == null || minute - last > 30;
    d += (lifted ? "M" : "L") + (x + minute / 1440 * width).toFixed(1) + " " + (y + height / 2 - (value - middle) / span * height).toFixed(1);
    if (lifted) d += "h0.1";
    last = minute;
  }
  return node("path", { d, fill: "none", stroke: safeColor(card.c), "stroke-width": 2, "stroke-linecap": "round", "stroke-linejoin": "round" });
}

function contents(size, card, outdoor) {
  const air = card.k === "air";
  const value = air ? (card.p == null ? "--" : String(card.p)) : (card.t == null ? "--" : (card.t / 10).toFixed(1) + "°");
  const last = card.x ? (card.m ? "Last " + when(card.m) : "No signal") : null;
  const short = air ? "PM2.5" : (card.h == null ? "--" : card.h + "%");
  const detail = last || (air ? ["PM2.5", card.lv].filter(Boolean).join(" · ") : short);
  const valueClass = card.x ? "old" : "text";
  const name = (x, y, points, room) => {
    const fits = Math.max(Math.floor((room - points) / (points * 0.52)), 3);
    // A cut-off purifier name can read like the room's thermometer.
    const label = card.n.length <= fits ? card.n : air ? "Purifier" : card.n.slice(0, fits - 1) + "…";
    return [node("circle", { cx: x + points * 0.3, cy: y - points * 0.33, r: points * 0.3, fill: safeColor(card.c) }),
            text(x + points * 0.9, y, points, label, "name")];
  };
  const range = card.lo == null || card.hi == null ? ""
    : air ? `24 h ${Math.trunc(card.lo / 10)} to ${Math.trunc(card.hi / 10)}` : `24 h ${(card.lo / 10).toFixed(1)}° to ${(card.hi / 10).toFixed(1)}°`;

  switch (size) {
    case "small":
      return [...name(16, 34, 19, air ? 290 : 215), text(16, 66, 16, last || short, "dim"),
              trend(card, 104, 46, 100, 30), text(346, 62, 48, value, valueClass, "end")];
    case "strip":
      return [...name(9, 20, 11, 84), text(9, 51, 29, value, valueClass), text(9, 65, 11, (card.x && card.m ? brief(card.m) : last) || short, "dim"),
              trend(card, 9, 70, 82, 9)];
    case "wide":
      return [...name(11, 23, 14, 186), text(11, 57, 32, value, valueClass), text(11, 77, 12, detail, "dim"),
              trend(card, 108, 36, 80, 42)];
    case "large":
      return [...name(12, 24, 15, 184), text(12, 66, 40, value, valueClass), text(12, 85, 13, detail, "dim"),
              text(188, 85, 11, range, "dim", "end"), trend(card, 12, 94, 176, 38)];
    default: {
      const extra = [range];
      if (air) {
        extra.push(card.lv, card.st, card.al != null && `Allergens ${card.al}/12`,
                   card.w || (card.fp != null && `Filter ${card.fp}%`));
      } else {
        if (outdoor && !card.o && !card.x && !outdoor.x && card.t != null && outdoor.t != null) {
          const difference = (card.t - outdoor.t) / 10;
          extra.push((difference >= 0 ? "+" : "") + difference.toFixed(1) + "° vs outside");
        }
        if (card.b != null) extra.push(`Battery ${card.b}%`);
      }
      return [...name(14, 24, 15, 372), text(14, 65, 38, value, valueClass), text(14, 85, 13, last || short, "dim"),
              trend(card, 148, 30, 238, 42), text(386, 85, 11, extra.filter(Boolean).join(" · "), "dim", "end")];
    }
  }
}

function draw(size, feed) {
  const spec = SIZES[size], cards = feed.s;
  const [columns, rows] = spec.grid(Math.max(cards.length, 1)), [designWidth, designHeight] = spec.cell;
  const cellWidth = spec.width / columns, cellHeight = (spec.height - FOOTER) / rows;
  const scale = Math.min(cellWidth / designWidth, cellHeight / designHeight);
  const outdoor = cards.find(c => c.o && c.k !== "air");
  const svg = node("svg", { class: size, viewBox: `0 0 ${spec.width} ${spec.height}`, role: "img", "aria-label": "Sensor readings" });
  cards.forEach((card, index) => {
    const x = (index % columns) * cellWidth, y = Math.floor(index / columns) * cellHeight;
    // Tiles stretch to their cell; the contents keep their shape.
    const width = cellWidth / scale, height = cellHeight / scale;
    svg.append(node("g", { transform: `translate(${x} ${y}) scale(${scale})` },
      node("rect", { class: "tile", x: 3, y: 3, width: width - 6, height: height - 6, rx: 10 }),
      node("g", { transform: `translate(${(width - designWidth) / 2} ${(height - designHeight) / 2})` }, ...contents(size, card, outdoor))));
  });
  svg.append(text(spec.width / 2, spec.height - 4, 11, `As of ${when(feed.at)} · lines show 24 h`, "dim", "middle"));
  return svg;
}

function chooser(feed) {
  const intro = document.createElement("p");
  intro.textContent = "Pick your widget's size, copy its address, and paste it into your widget app. " +
    "These addresses unlock the readings, so share them only with your household.";
  const sections = Object.entries(SIZES).map(([size, spec]) => {
    const address = `${location.origin}${location.pathname}?size=${size}${location.hash}`;
    const section = document.createElement("section");
    section.className = size;
    const title = document.createElement("h2");
    title.textContent = spec.title;
    const copy = document.createElement("button");
    copy.textContent = "Copy address";
    copy.addEventListener("click", async () => {
      try { await navigator.clipboard.writeText(address); copy.textContent = "Copied"; }
      catch { prompt("Copy this address", address); }
    });
    const link = document.createElement("a");
    link.href = address;
    link.append(draw(size, feed));
    section.append(title, copy, link);
    return section;
  });
  page.className = "choose";
  page.replaceChildren(intro, ...sections);
}

let shown = "";
async function show() {
  const secret = location.hash.slice(1);
  if (!/^[A-Za-z0-9_-]{32,}$/.test(secret)) return note("No key in the address. Open the link shared with your household.");
  try {
    const feed = await load(secret);
    if (!feed) return note("No readings yet. Check that sharing is switched on in Sensor Tray and the Mac is awake.");
    // Readings from a Mac that has gone quiet are old, whatever they said then.
    if (Date.now() / 60000 - feed.at > 2 * feed.every + 5) for (const card of feed.s) { card.x = 1; card.m = card.m || feed.at; }
    const size = new URLSearchParams(location.search).get("size");
    const state = JSON.stringify(feed) + size + new Date().toDateString();
    if (state === shown) return;
    shown = state;
    if (SIZES[size]) { page.className = ""; page.replaceChildren(draw(size, feed)); }
    else chooser(feed);
  } catch (error) {
    note("Couldn't load: " + error.message);
  }
}
addEventListener("hashchange", () => { shown = ""; show(); });
document.addEventListener("visibilitychange", () => { if (!document.hidden) show(); });
setInterval(show, 60000);
show();
