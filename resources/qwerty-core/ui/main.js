"use strict";
const $ = (id) => document.getElementById(id);
const post = (name, data) => fetch("/" + name, { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify(data || {}) }).catch(() => {});
const STAR = "M12 1.6l3.1 6.9 7.5.8-5.6 5 1.6 7.4L12 17.9l-6.6 3.8L7 14.3l-5.6-5 7.5-.8z";

// Health, weapon and stars --------------------------------------------------------
let stars = 0, rest;
$("stars").innerHTML = Array(6).fill(`<svg viewBox="0 0 24 24"><path d="${STAR}"/></svg>`).join("");
function vitals(v) {
  $("vitals").hidden = false;
  $("health").firstElementChild.style.width = v.health + "%";
  $("health").classList.toggle("low", v.health <= 30);
  $("armour").firstElementChild.style.width = v.armour + "%";
  $("armour").style.visibility = v.armour > 0 ? "" : "hidden";
  $("weapon").classList.toggle("rest", !v.weapon);
  if (v.weapon) {
    $("weapon-name").textContent = v.weapon;
    $("rounds").textContent = v.rounds === undefined ? "" : v.rounds;
  }
  $("stars").hidden = !v.stars;
  [...$("stars").children].forEach((s, i) => { s.classList.toggle("on", i < v.stars); s.classList.toggle("new", i < v.stars && i >= stars); });
  stars = v.stars;
  // Full health and nothing in hand: nothing to show after a moment.
  clearTimeout(rest);
  $("vitals").classList.remove("rest");
  if (v.health >= 100 && !v.weapon && !v.stars) rest = setTimeout(() => $("vitals").classList.add("rest"), 4000);
}

function welcome(m) {
  $("welcome-name").textContent = m.name;
  $("welcome-server").textContent = "Welcome to " + m.server;
  $("welcome").hidden = false;
  setTimeout(() => { $("welcome").hidden = true; }, 6000);
}

// Who you are ------------------------------------------------------------------------
let now = 0, busy = false;
function look(i, quiet) {
  const tabs = [...$("people").children];
  if (!tabs[i]) return;
  now = i;
  tabs.forEach((t, n) => t.setAttribute("aria-selected", String(n === i)));
  tabs[i].scrollIntoView({ inline: "center", block: "nearest" });
  if (!quiet) post("look", { number: i + 1 });
}
function choose() {
  if (busy) return;
  busy = true;
  post("choose", { number: now + 1 });
}
const leave = () => post("close");
function open(m) {
  busy = false;
  $("people").replaceChildren(...(Array.isArray(m.characters) ? m.characters : []).map((p, i) => {
    const button = document.createElement("button"), name = document.createElement("b"), style = document.createElement("span");
    button.setAttribute("role", "tab");
    name.textContent = p.name;
    style.textContent = p.style;
    button.append(name, style);
    // Moving along the names is looking at them; choosing one is playing it.
    button.addEventListener("focus", () => { if (now !== i) look(i); });
    button.addEventListener("click", () => { if (document.documentElement.dataset.input === "mouse") look(i); else choose(); });
    return button;
  }));
  const play = document.createElement("button");
  play.className = "pill";
  play.textContent = "Play";
  play.addEventListener("click", choose);
  $("actions").replaceChildren(play, Pad.hints([[Pad.glyph("prev", "\u2190"), Pad.glyph("next", "\u2192")], "Look around"], [[Pad.glyph("accept", "Enter")], "Play"], [[Pad.glyph("back", "Esc")], "Stay who you are"]));
  $("studio").classList.toggle("plain", !m.stage);
  $("studio").hidden = false;
  $("vitals").classList.add("away");
  Pad.open($("studio"), leave, m.pad === true);
  now = 0;
  look(0);
  $("people").firstElementChild.focus();
}
window.addEventListener("message", (e) => {
  const m = e.data || {};
  if (m.action === "vitals") vitals(m);
  else if (m.action === "welcome") welcome(m);
  else if (m.action === "open") open(m);
  else if (m.action === "close") { $("studio").hidden = true; $("vitals").classList.remove("away"); Pad.shut(); }
});
