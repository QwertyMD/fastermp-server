"use strict";
const $ = (id) => document.getElementById(id);
const post = (name, data) => fetch("/" + name, { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify(data || {}) }).catch(() => {});
const money = (n) => "$" + Math.round(n).toLocaleString("en-US");
// An empty Lua table arrives as an object.
const list = (v) => (Array.isArray(v) ? v : []);
function el(tag, props, ...children) {
  const node = document.createElement(tag);
  for (const [k, v] of Object.entries(props || {})) {
    if (v === undefined || v === null || v === false) continue;
    if (k === "class") node.className = v;
    else if (k.startsWith("on")) node.addEventListener(k.slice(2), v);
    else if (k === "style") node.style.cssText = v;
    else node.setAttribute(k, v === true ? "" : v);
  }
  node.append(...children.flat().filter((c) => c !== null && c !== undefined && c !== false));
  return node;
}
const text = (id, value) => { const node = $(id); if (node.textContent !== (value || "")) node.textContent = value || ""; };

// Money counts up instead of jumping -----------------------------------------
const shown = { taken: 0, left: 0 }, target = { taken: 0, left: 0 };
let counting = 0;
function count() {
  counting = 0;
  let moving = false;
  for (const key of ["taken", "left"]) {
    const gap = target[key] - shown[key];
    if (Math.abs(gap) < 1) shown[key] = target[key];
    else { shown[key] += gap * 0.18; moving = true; }
  }
  text("taken", money(shown.taken));
  text("left", money(shown.left));
  if (moving) counting = requestAnimationFrame(count);
}

let hud = { visible: false }, last_cash = 0;
function draw_hud(next) {
  const before = hud;
  hud = next;
  $("hud").hidden = !hud.visible;
  Sound.loop("bell", hud.visible && hud.bell);
  Sound.loop("drill", hud.visible && hud.drill);
  Sound.loop("pulse", hud.visible && hud.suspicion >= 60 && !hud.call);
  $("mood").hidden = !hud.visible || (hud.call ? true : hud.police === undefined && hud.suspicion === undefined);
  $("call").hidden = !hud.visible || !hud.call;
  if (!hud.visible) return;
  if (!before.visible) { shown.taken = 0; shown.left = hud.left; }
  target.taken = hud.taken; target.left = hud.left;
  if (hud.taken > (before.taken || 0) && Date.now() - last_cash > 110) { last_cash = Date.now(); Sound.play("cash"); }
  if (!counting) counting = requestAnimationFrame(count);
  text("where", hud.kind === "store" ? "In the till" : "In the bank");
  $("split").firstElementChild.style.width = (hud.total ? hud.taken / hud.total * 100 : 0) + "%";
  text("objective", hud.objective);
  text("detail", hud.detail);
  $("vault").hidden = !hud.vault;
  if (hud.vault) {
    $("vault").classList.toggle("paused", !!hud.vault.paused);
    $("vault").querySelector("i").style.width = hud.vault.part + "%";
    $("vault").querySelector("span").textContent = hud.vault.paused ? "Paused" : hud.vault.left + "s";
  }
  const crew = list(hud.crew);
  $("crew").hidden = crew.length < 2;
  $("crew").replaceChildren(...crew.map((m) => el("li", {},
    el("span", {}, m.name),
    el("span", { class: "num" }, m.bag >= m.cap ? money(m.bag) + ", full" : m.bag > 0 ? money(m.bag) : m.banked ? "Safe" : "Empty bag"))));
  if (hud.call) {
    if (!before.call) Sound.play("warn");
    text("call-left", String(Math.max(0, hud.call.left)));
    text("call-text", hud.call.text);
    text("call-help", hud.call.stop ? "Aim at them, or take the phone away" : hud.call.text.startsWith("The alarm") ? "Get to the security panel" : "You can't stop this one");
  } else if (hud.police !== undefined) {
    text("mood-text", "Police arrive in " + hud.police + " seconds");
    $("mood").classList.add("hot");
    $("mood-bar").style.width = Math.min(100, hud.police * 4) + "%";
  } else if (hud.suspicion !== undefined) {
    const s = hud.suspicion;
    text("mood-text", hud.why || (s < 20 ? "Nobody suspects you" : s < 45 ? "They look at you" : s < 100 ? "They don't trust you" : "They know"));
    $("mood").classList.toggle("hot", s >= 45);
    $("mood-bar").style.width = Math.max(2, s) + "%";
  }
}

// What the keys do here ---------------------------------------------------------
let keys = { act: "e", other: "g" };
const held = {};
const RING = '<svg class="ring" viewBox="0 0 48 48"><circle cx="24" cy="24" r="22"/><circle class="run" cx="24" cy="24" r="22" pathLength="1"/></svg>';
function draw_prompts(items) {
  $("prompts").replaceChildren(...list(items).map((p) => {
    if (p.note) return el("li", { class: "note" }, p.label);
    const key = el("span", { class: "key" });
    key.innerHTML = RING;
    key.append(Pad.glyph(p.key, keys[p.key].toUpperCase()));
    return el("li", { class: (p.stream ? "stream " : "") + (held[p.key] && (p.on || p.stream) ? "held" : ""), "data-key": p.key, style: "--hold:" + p.hold + "s" },
      key, p.hold > 0 || p.stream ? "Hold to " + p.label.charAt(0).toLowerCase() + p.label.slice(1) : p.label);
  }));
}
function hold(key, down) {
  held[key] = down;
  for (const li of $("prompts").querySelectorAll("li[data-key='" + key + "']")) li.classList.toggle("held", down);
}

// Messages ------------------------------------------------------------------------
function feed(line) {
  const li = el("li", { class: line.tone }, line.text);
  $("feed").append(li);
  while ($("feed").children.length > 4) $("feed").firstChild.remove();
  Sound.play({ good: "good", bad: "bad", warn: "warn" }[line.tone] || "tick");
  setTimeout(() => { li.classList.add("out"); setTimeout(() => li.remove(), 400); }, 6000);
}
let news_timer;
function news(line) {
  clearTimeout(news_timer);
  text("news-title", line.title);
  text("news-text", line.text);
  $("news").className = line.tone;
  $("news").hidden = true;
  void $("news").offsetWidth;
  $("news").hidden = false;
  Sound.play(line.tone === "radio" ? "radio" : "good");
  news_timer = setTimeout(() => { $("news").hidden = true; }, 9000);
}

// The result -------------------------------------------------------------------------
const clock = (s) => Math.floor(s / 60) + ":" + String(s % 60).padStart(2, "0");
function result(r) {
  text("result-name", r.name);
  text("result-money", money(r.taken));
  text("result-line", r.failed ? r.failed + "."
    : !r.reported ? "Nobody called the police. They will find out in the morning."
      : r.loud ? "The whole street heard you, and you still got out." : "Somebody noticed you, and you still got out.");
  const rows = [["Grade", r.grade], [r.kind === "store" ? "Left in the till" : "Left in the bank", money(r.left)], ["Time", clock(r.time)], ["Police", r.reported ? "Called" : "Never called"]];
  if (r.hurt > 0) rows.push(["Hurt", String(r.hurt)]);
  $("result-list").replaceChildren(...rows.map(([a, b]) => el("div", {}, el("dt", {}, a), el("dd", { class: "num" }, b))));
  $("result").className = "sky" + (r.failed ? " night" : "");
  $("result").hidden = false;
  Pad.open($("result"), () => post("close"), r.pad);
  $("result-close").focus();
  Sound.play("stamp");
}
$("result-close").addEventListener("click", () => post("close"));

const on = {
  hud: (m) => draw_hud(m.hud || { visible: false }),
  prompts: (m) => { keys = m.keys || keys; draw_prompts(m.list); },
  hold: (m) => hold(m.key, m.down),
  feed: (m) => feed(m.line),
  news: (m) => news(m.line),
  result: (m) => result({ ...m.result, pad: m.pad === true }),
  input: (m) => Pad.set(m.pad),
  skip: (m) => { $("skip").hidden = true; void $("skip").offsetWidth; $("skip").textContent = m.text; $("skip").hidden = false; setTimeout(() => { $("skip").hidden = true; }, 2800); },
  close: () => { $("result").hidden = true; Pad.shut(); },
};
window.addEventListener("message", (e) => { const m = e.data; if (m && on[m.action]) on[m.action](m); });
