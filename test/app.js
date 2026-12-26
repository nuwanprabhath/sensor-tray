"use strict";
// The secret after "#" never leaves the browser. It gives both the name of the
// ntfy.sh feed to read and the key that unlocks its messages.
const $ = id => document.getElementById(id);
const utf8 = text => new TextEncoder().encode(text);
const bytes = base64 => Uint8Array.from(atob(base64), c => c.charCodeAt(0));
const sha256 = async text => new Uint8Array(await crypto.subtle.digest("SHA-256", utf8(text)));
const hex = data => Array.from(data, b => b.toString(16).padStart(2, "0")).join("");
const clock = date => date.toLocaleTimeString([], { hour: "2-digit", minute: "2-digit", second: "2-digit" });

async function show() {
  $("checked").textContent = "Page checked " + clock(new Date());
  const secret = location.hash.slice(1);
  if (!/^[A-Za-z0-9_-]{32,}$/.test(secret)) { $("status").textContent = "No key in the address."; return; }
  try {
    const topic = "tray-s-" + hex(await sha256("topic:" + secret)).slice(0, 32);
    const response = await fetch(`https://ntfy.sh/${topic}/json?poll=1&since=12h`, { cache: "no-store" });
    if (!response.ok) throw new Error("ntfy.sh answered " + response.status);
    const messages = (await response.text()).split("\n").filter(Boolean).map(JSON.parse).filter(m => m.event === "message");
    if (!messages.length) { $("status").textContent = "Key received, but no message in the last 12 hours."; return; }
    const key = await crypto.subtle.importKey("raw", await sha256("key:" + secret), "AES-GCM", false, ["decrypt"]);
    // Newest first; anything that doesn't unlock with this key is ignored.
    for (const message of messages.reverse()) {
      try {
        const data = bytes(message.message);
        const plain = await crypto.subtle.decrypt({ name: "AES-GCM", iv: data.slice(0, 12) }, key, data.slice(12));
        const reading = JSON.parse(new TextDecoder().decode(plain));
        $("status").textContent = "Unlocked ✓";
        $("value").textContent = reading.temp.toFixed(1) + "° " + reading.humidity + "%";
        $("sent").textContent = "Sent " + clock(new Date(reading.at * 1000));
        return;
      } catch {}
    }
    $("status").textContent = "No message unlocks with this key.";
  } catch (error) {
    $("status").textContent = "Couldn't load: " + error.message;
  }
}
addEventListener("hashchange", show);
setInterval(show, 300000);
show();
