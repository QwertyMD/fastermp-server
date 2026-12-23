"use strict";
// One way to move through a page with a controller, the arrow keys or a mouse.
// FasterMP sends the controller's buttons to the page that has the focus.
//
// A page marks its rows with data-row, from top to bottom. Up and down change
// the row, left and right move inside it. A strip with role=tablist is
// stepped through with LB and RB.
const Pad = (() => {
  const html = document.documentElement;
  let page = null; // { root, back }
  const mode = (name) => { html.dataset.input = name; };
  mode("mouse");

  const seen = (el) => !el.disabled && !el.closest("[hidden]") && el.getClientRects().length > 0;
  const items = (row) => [...row.querySelectorAll("button, input")].filter(seen);
  const rows = () => [...page.root.querySelectorAll("[data-row]")].filter((r) => items(r).length);
  const middle = (el) => { const r = el.getBoundingClientRect(); return r.x + r.width / 2; };
  const focus = (el) => { if (el) { el.focus({ preventScroll: true }); el.scrollIntoView({ block: "nearest", inline: "nearest" }); } };
  // What is set now, else the first.
  const landing = (row, x) => {
    const all = items(row), on = all.find((el) => el.classList.contains("on"));
    if (on || x === undefined || !row.hasAttribute("data-columns")) return on || all[0];
    return all.reduce((a, b) => (Math.abs(middle(b) - x) < Math.abs(middle(a) - x) ? b : a));
  };

  function move(dir) {
    const all = rows(), at = document.activeElement, i = all.findIndex((r) => r.contains(at));
    if (i < 0) return focus(all.length ? landing(all[0]) : null);
    if (dir === "up" || dir === "down") {
      const next = all[i + (dir === "down" ? 1 : -1)];
      if (next) focus(landing(next, middle(at)));
    } else {
      const inside = items(all[i]);
      focus(inside[inside.indexOf(at) + (dir === "right" ? 1 : -1)]);
    }
  }
  function tab(step) {
    const tabs = [...page.root.querySelectorAll("[role=tab]")].filter(seen);
    const next = tabs[tabs.findIndex((t) => t.getAttribute("aria-selected") === "true") + step];
    // Names one can move along are only looked at, the others open.
    if (next) next.tabIndex < 0 ? next.click() : focus(next);
  }
  // True when it did something with it.
  function act(action, from) {
    if (!page) return false;
    mode(from);
    if (["up", "down", "left", "right"].includes(action)) move(action);
    else if (action === "back") page.back();
    else if (action === "page_up") tab(-1);
    else if (action === "page_down") tab(1);
    else if (action === "accept") {
      const at = document.activeElement;
      if (!page.root.contains(at) || !at.matches("button, input")) move("down");
      else if (at.matches("input") && window.SixMPad) window.SixMPad.openKeyboard(at);
      else at.click();
    }
    return true;
  }

  // FasterMP's helper also owns the on-screen keyboard, so it goes first.
  if (window.SixMPad) window.SixMPad.bind(document.body, { handle: (action, _, from) => act(action, from === "keyboard" ? "key" : "pad") });
  else window.addEventListener("message", ({ data }) => { if (data && data.type === "sixm-controller") act(data.action, "pad"); });

  window.addEventListener("keydown", (e) => {
    if (!page) return;
    const typing = e.target.matches && e.target.matches("input");
    const action = { ArrowUp: "up", ArrowDown: "down", ArrowLeft: "left", ArrowRight: "right", Escape: "back", PageUp: "page_up", PageDown: "page_down", q: "page_up", e: "page_down" }[e.key];
    if (e.key === "Enter" || e.key === "Tab") return mode("key");
    if (!action || (typing && (e.key.length === 1 || action === "left" || action === "right"))) return;
    e.preventDefault();
    act(action, "key");
  });
  for (const type of ["mousemove", "pointerdown"]) window.addEventListener(type, (e) => { if (type === "pointerdown" || e.movementX || e.movementY) mode("mouse"); });

  // The face buttons by their place, so they fit every make of controller.
  const PLACES = { up: [12, 4.6], down: [12, 19.4], left: [4.6, 12], right: [19.4, 12] };
  const face = (hit) => Object.entries(PLACES).map(([k, [x, y]]) => `<circle cx="${x}" cy="${y}" r="4"${k === hit ? ' class="hit"' : ""}/>`).join("");
  const ARMS = { up: "M9 9V3.5Q9 2 10.500 2h3Q15 2 15 3.500V9l-3 3z", down: "M9 15v5.500Q9 22 10.500 22h3q1.500 0 1.500-1.500V15l-3-3z", left: "M9 9H3.500Q2 9 2 10.500v3Q2 15 3.500 15H9l3-3z", right: "M15 9h5.500Q22 9 22 10.500v3q0 1.500-1.500 1.500H15l-3-3z" };
  const cross = (hit) => Object.entries(ARMS).map(([k, d]) => `<path d="${d}"${k === hit ? ' class="hit"' : ""}/>`).join("");
  const shoulder = (side) => `<path class="hit" d="${side === "L" ? "M2 19V11q0-6 6-6h12q2 0 2 2v12q0 1-1 1H3q-1 0-1-1z" : "M22 19V11q0-6-6-6H4Q2 5 2 7v12q0 1 1 1h18q1 0 1-1z"}"/><text x="12" y="16.500">${side}</text>`;
  const DRAW = { accept: () => face("down"), back: () => face("right"), prev: () => shoulder("L"), next: () => shoulder("R"), act: () => cross("right"), other: () => cross("left") };
  function glyph(name, key) {
    const node = document.createElement("span");
    node.className = "glyph";
    node.innerHTML = `<svg viewBox="0 0 24 24" aria-hidden="true">${DRAW[name]()}</svg>`;
    const kbd = document.createElement("kbd");
    kbd.textContent = key;
    node.prepend(kbd);
    return node;
  }
  // [[glyphs, words], …] along the bottom of a page.
  function hints(...list) {
    const node = document.createElement("div");
    node.className = "hints";
    node.append(...list.map(([glyphs, words]) => { const span = document.createElement("span"); span.append(...glyphs, words); return span; }));
    return node;
  }

  return {
    glyph, hints, focus,
    // The buttons to show while nobody has the page open.
    set: (pad) => mode(pad ? "pad" : "mouse"),
    open(root, back, pad) {
      page = { root, back };
      if (pad !== undefined) mode(pad ? "pad" : "mouse");
    },
    first() { if (page && !page.root.contains(document.activeElement)) { const all = rows(); const at = [...page.root.querySelectorAll("[data-first]")].find(seen); focus(at || (all.length ? landing(all[0]) : null)); } },
    shut() { page = null; },
  };
})();
