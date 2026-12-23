"use strict";
// The planning board. The server sends the whole view after every change.
// Every choice is a word in a row; the line under the rows explains the word
// the player is on.
(() => {
  const board = $("board"), photos = {}, SVG = "http://www.w3.org/2000/svg";
  let view = null, editor = null, chosen = null, drawn = "", idle = "";
  const act = (op, value) => { Sound.play("pick"); post("do", { op, value }); };
  const minutes = (s) => Math.ceil(s / 60) + " min";

  const svg = (tag, props, ...children) => {
    const node = document.createElementNS(SVG, tag);
    for (const [k, v] of Object.entries(props)) node.setAttribute(k, v);
    node.append(...children);
    return node;
  };

  // One word. `about` is what the line below says about it.
  const word = (id, name, { on, state, locked, about, find, click }) => el("button", {
    class: "word " + (on ? "on " : "") + (state || "") + (locked ? " locked" : ""), "data-id": id, "data-about": about, "data-find": find,
    "aria-pressed": on === undefined ? null : String(!!on), onclick: click,
  }, name);
  const row = (title, words) => el("div", { class: "row", "data-row": true, role: "group", "aria-label": title }, el("h2", {}, title), el("div", { class: "words" }, words));
  const strip = (tabs) => el("div", { class: "top" }, el("div", { class: "strip", role: "tablist" }, tabs), tabs.length > 1 ? Pad.hints([[Pad.glyph("prev", "Q"), Pad.glyph("next", "E")], ""]) : null);

  function places() {
    return strip(list(view.list).map((p) => el("button", {
      role: "tab", class: p.tip ? "tip" : "", tabindex: -1, "aria-selected": String(p.id === view.place), onclick: () => { Sound.play("tick"); post("open", { place: p.id }); },
    }, el("b", {}, p.name), el("span", {}, p.live ? "Being robbed right now" : p.crew ? p.crew + " is planning" : p.ready_in > 0 ? "Closed for " + minutes(p.ready_in) : p.tip ? "Cash delivery today" : p.kind === "store" ? "Open, no plan needed" : "Open"))));
  }

  // A plan drawn from the marked spots, with the way the crew has chosen.
  function plan_map() {
    const spots = list(view.map), W = 1000, H = 560, box = el("div", { class: "map" });
    const xs = spots.map((p) => p.x), ys = spots.map((p) => p.y);
    const wide = Math.max(12, Math.max(...xs) - Math.min(...xs)), high = Math.max(8, Math.max(...ys) - Math.min(...ys));
    const scale = Math.min((W - 260) / wide, (H - 90) / high);
    const cx = (Math.max(...xs) + Math.min(...xs)) / 2, cy = (Math.max(...ys) + Math.min(...ys)) / 2;
    const at = (p) => [W / 2 + (p.x - cx) * scale, H / 2 - (p.y - cy) * scale];
    const root = svg("svg", { viewBox: `0 0 ${W} ${H}`, role: "img", "aria-label": "Plan of " + view.name }), step = 5 * scale;
    root.append(svg("defs", {}, svg("pattern", { id: "dots", width: step, height: step, patternUnits: "userSpaceOnUse", x: W / 2, y: H / 2 }, svg("circle", { cx: step / 2, cy: step / 2, r: 1.3, fill: "#fff", opacity: 0.3 })),
      svg("radialGradient", { id: "edge" }, svg("stop", { offset: 0.35, "stop-color": "#fff" }), svg("stop", { offset: 1, "stop-color": "#000" })),
      svg("mask", { id: "soft" }, svg("rect", { x: -100, y: -60, width: W + 200, height: H + 120, fill: "url(#edge)" }))),
    svg("rect", { class: "dots", x: -100, y: -60, width: W + 200, height: H + 120, mask: "url(#soft)" }));
    const way = list(view.steps).map((s) => spots.find((p) => p.id === s.id)).filter(Boolean);
    if (way.length > 1) root.append(svg("path", { class: "route", d: way.map((p, i) => (i ? "L" : "M") + at(p).join(" ")).join(" "), pathLength: 1 }));
    // Points along the way, so no name is written across the line.
    const line = way.slice(1).flatMap((p, i) => { const [ax, ay] = at(way[i]), [bx, by] = at(p); return Array.from({ length: 41 }, (_, n) => [ax + (bx - ax) * n / 40, ay + (by - ay) * n / 40]); });
    // Names that would sit on top of each other go to the other side.
    const taken = [];
    for (const p of spots) {
      const [x, y] = at(p), risk = p.id === "guards" || p.id === "cameras";
      const group = svg("g", { "data-spot": p.id }, svg("circle", { class: "halo", cx: x, cy: y, r: 15 }), svg("circle", { class: "spot" + (p.id === "vault" ? " goal" : risk ? " risk" : ""), cx: x, cy: y, r: p.id === "vault" ? 9 : 5.5 }));
      root.append(group);
      const width = p.name.length * 8.2, tries = [[18, 5, "start"], [-18, 5, "end"], [0, -20, "middle"], [0, 30, "middle"]];
      const box_of = ([dx, dy, side]) => [x + dx - (side === "end" ? width : side === "middle" ? width / 2 : 0), y + dy];
      const spot = tries.find((t) => {
        const [left, top] = box_of(t);
        return !taken.some((b) => left < b[0] + b[2] && left + width > b[0] && Math.abs(top - b[1]) < 18)
          && !line.some(([lx, ly]) => lx > left - 3 && lx < left + width + 3 && ly > top - 16 && ly < top + 6)
          && !spots.some((o) => { const [ox, oy] = at(o); return o !== p && ox > left - 8 && ox < left + width + 8 && Math.abs(oy - top + 5) < 14; });
      });
      if (!spot) continue;
      taken.push([...box_of(spot), width]);
      group.append(svg("text", { x: x + spot[0], y: y + spot[1], "text-anchor": spot[2] }, p.name));
    }
    box.append(root);
    return box;
  }

  const pick = (title, field, items) => (items.length > 1 ? row(title, items.map((c) => word(field + c.id, c.name, { on: !!c.on, locked: c.why, about: c.why || c.text, click: () => act(field, c.id) }))) : null);

  function known() {
    const facts = Object.fromEntries(list(view.facts).map((f) => [f.find, f.text])), all = list(view.finds);
    return all.length ? row("Scouted", all.map((f) => word("find" + f.id, f.name, { state: f.known ? "on" : "", locked: !f.known, find: f.id, click: () => Sound.play("tick"),
      about: f.known ? facts[f.id] || "Found." : "Not found yet. Go in as a customer and look at it from close by." }))) : null;
  }
  function roles() {
    const people = list(view.crew), all = list(view.roles), me = people.find((m) => m.id === view.me) || {};
    return [row("Your role", all.map((r) => {
      const other = people.find((m) => m.role === r.id && m.id !== view.me);
      return word("role" + r.id, r.name, { on: me.role === r.id, locked: other, about: other ? other.name + " does that." : r.text, click: () => act("role", me.role === r.id ? "" : r.id) });
    })), people.length > 1 ? el("div", { class: "row" }, el("h2", {}, "Crew"), el("div", { class: "words" }, people.map((m) => el("span", { class: "said" }, m.name, el("span", { class: "soft" }, " " + (all.find((r) => r.id === m.role) || { name: "no role yet" }).name.toLowerCase()))))) : null];
  }
  function preps() {
    const items = list(view.preps), used = items.filter((p) => p.state).length;
    return row("Prepare " + used + " of " + view.max_preps, items.map((p) => word("prep" + p.id, p.name, { on: !!p.state, state: p.state, locked: p.why, click: () => p.state !== "done" && act("prep", p.id),
      about: p.why || (p.state === "todo" ? "It is on your map. " + p.how : p.state === "done" ? "Done. " + p.text : p.text) })));
  }

  function side() {
    const rows = [], go = [];
    let lead = null;
    const route = el("button", { class: "word", "data-id": "route", onclick: () => post("route", { place: view.place }) }, "Set the route");
    if (view.kind === "store") {
      lead = "Walk in and aim at the clerk until the till opens.";
      idle = "The clerk calls the police when nobody watches them, or when they feel brave.";
      route.className = "pill";
      go.push(route);
    } else if (view.mine) {
      idle = view.risk || "";
      rows.push(pick("Approach", "approach", list(view.approach)), pick("Way in", "entry", list(view.entry)), pick("Time", "time", list(view.time)), pick("Bags go to", "drop", list(view.drops)), roles(), preps(), known());
      go.push(view.live ? el("button", { class: "pill", disabled: true }, "The job is running")
        : view.leader ? el("button", { class: "pill", "data-id": "go", onclick: () => { Sound.play("open"); post("do", { op: "go" }); } }, "Start the job")
          : el("button", { class: "pill", disabled: true }, "The leader starts the job"),
      el("button", { class: "word", "data-id": "leave", onclick: () => act("leave") }, "Leave the crew"));
    } else {
      lead = view.busy ? "Your crew is on " + view.busy + ". Leave it to start here." : view.joinable ? "A crew is planning this one. You can join them." : view.ready_in > 0 ? "It was just robbed. It opens again in " + minutes(view.ready_in) + "."
        : "Plan it first, or walk in and take it as it comes.";
      idle = "What you scout and prepare changes what you can do inside.";
      rows.push(known());
      if (!view.busy) go.push(view.joinable ? el("button", { class: "pill", "data-id": "main", "data-first": true, onclick: () => act("join", view.place) }, "Join the crew")
        : el("button", { class: "pill", "data-id": "main", "data-first": true, disabled: view.ready_in > 0, onclick: () => act("plan", view.place) }, "Plan this job"));
      go.push(route);
    }
    return el("aside", { class: "choices" }, lead ? el("p", { class: "lead" }, lead) : el("i"), el("div", { class: "rows" }, rows.flat()), el("p", { class: "about", style: rows.length ? null : "padding-left:0;margin-top:0" }, idle), el("div", { class: "go", "data-row": true }, go));
  }
  const bottom = (admin, ...words) => el("footer", {}, Pad.hints([[Pad.glyph("accept", "Enter")], "Select"], [[Pad.glyph("back", "Esc")], "Close"]),
    el("div", { "data-row": true, "data-columns": true }, words, admin ? word("mark", "Mark places", { click: () => post("mark") }) : null, word("close", "Close", { click: () => post("close") })));

  // Says what the word under the stick, the arrow keys or the mouse means.
  function explain(target) {
    const at = target && target.closest && target.closest("[data-id]"), line = board.querySelector(".about");
    if (!line) return;
    const about = (at && at.dataset.about) || idle, find = at && at.dataset.find;
    if (line.textContent !== about) line.textContent = about;
    for (const g of board.querySelectorAll("[data-spot]")) g.classList.toggle("lit", !!find && g.dataset.spot === find);
    const map = board.querySelector(".map"), shot = find && photos[view.place + ":" + find], old = board.querySelector(".shot");
    if (old) old.remove();
    if (map && shot) map.append(el("div", { class: "shot", style: "background-image:url(data:image/png;base64," + shot + ")" }));
  }
  board.addEventListener("focusin", (e) => explain(e.target));
  board.addEventListener("mouseover", (e) => explain(e.target.closest("[data-id]") || document.activeElement));

  // The same word keeps the focus when the page is drawn again.
  function put(parts, night) {
    const old = board.contains(document.activeElement) && document.activeElement.dataset.id, fresh = board.hidden;
    const seen = board.querySelector(".strip"), left = seen ? seen.scrollLeft : 0;
    board.className = "sky" + (night ? " night" : "");
    board.replaceChildren(...parts);
    board.hidden = false;
    const names = board.querySelector(".strip"), tab = names && names.querySelector("[aria-selected=true]");
    if (tab) { names.style.scrollBehavior = "auto"; names.scrollLeft = left; names.style.scrollBehavior = ""; tab.scrollIntoView({ inline: "center", block: "nearest" }); }
    const again = old && board.querySelector("[data-id='" + CSS.escape(old) + "']");
    if (again && !again.disabled) Pad.focus(again); else { Pad.first(); if (fresh && document.documentElement.dataset.input === "mouse") document.activeElement.blur(); }
    explain(document.activeElement);
  }

  function draw() {
    const me = word("character", "Change character", { click: () => post("character") });
    if (view.empty) {
      idle = "";
      return put([el("div", { class: "top" }, el("h1", { style: "font-size:3.5rem" }, "No banks yet")), el("p", { class: "lead" }, view.admin ? "Stand at the front door of a bank, then choose Mark places." : "An admin has to mark the first bank."), bottom(view.admin, me)]);
    }
    const sign = JSON.stringify([view.place, view.map, view.steps]), old = board.querySelector(".map");
    const map = view.kind === "store" ? el("div") : sign === drawn && old ? old : plan_map(), steps = list(view.steps);
    drawn = sign;
    const night = view.mine && (list(view.time).find((t) => t.on) || {}).id === "night";
    put([places(), el("div", { class: "halves" }, el("section", { class: "where" }, map,
      steps.length ? el("ol", { class: "steps" }, steps.map((s) => el("li", {}, el("b", {}, s.name), el("span", {}, s.text)))) : null), side()), bottom(view.admin, me)], night);
  }

  // Marking places ------------------------------------------------------------------
  function draw_editor() {
    const items = list(editor.list), place = items.find((p) => p.id === chosen);
    const send = (data) => { Sound.play("pick"); post("admin", data); };
    const tab = (id, name, note) => el("button", { role: "tab", tabindex: -1, "aria-selected": String((place ? place.id : null) === id), onclick: () => { Sound.play("tick"); chosen = id; draw_editor(); } }, el("b", {}, name), el("span", {}, note));
    const point = (id, p) => el("li", { "data-row": true, "data-columns": true }, el("b", {}, p.name),
      el("span", { class: p.needed && !p.count ? "need" : "" }, p.count ? (p.many ? p.count + " of " + p.many : "Set") : p.needed ? "Needed" : "Optional"),
      el("div", {}, word("set" + p.id, p.many ? "Add here" : "Set here", { click: () => send({ op: "set", place: id, point: p.id }) }),
        p.count && p.id !== "entrance" ? word("clear" + p.id, "Clear", { click: () => send({ op: "clear", place: id, point: p.id }) }) : null));
    const name = el("input", { placeholder: "Name of a new place", maxlength: 28, "aria-label": "Name of a new place", "data-id": "name" });
    const make = (kind) => (e) => { e.preventDefault(); if (name.value.trim()) send({ op: "create", name: name.value, kind }); else name.focus(); };
    const sure = (e) => { if (e.target.dataset.sure) { chosen = null; send({ op: "delete", place: place.id }); } else { e.target.dataset.sure = "1"; e.target.textContent = "Press again to delete"; } };
    put([strip([tab(null, "Whole city", "Safehouse, prep spots, drop-offs"), ...items.map((p) => tab(p.id, p.name, p.busy ? "In use right now" : p.missing ? p.missing + " still needed" : "Ready"))]),
      el("section", { class: "marks" },
        el("p", { class: "soft" }, place ? "Close this, walk to the spot, face the way the person there should look, then open it again and choose the word." : "Prep spots are street corners where contacts wait. Three or more keep it interesting."),
        el("ul", {}, (place ? list(place.points) : list(editor.city)).map((p) => point(place ? place.id : "city", p))),
        place ? el("div", { class: "go", "data-row": true }, el("button", { class: "pill", "data-id": "ready", onclick: () => send({ op: "ready", place: place.id }) }, "Open it for robbing now"), word("delete", "Delete", { click: sure }))
          : el("form", { "data-row": true, onsubmit: make("bank") }, name, el("button", { class: "pill", "data-id": "bank" }, "New bank here"), el("button", { class: "word", type: "button", "data-id": "store", onclick: make("store") }, "New store here"))),
      bottom(false)]);
  }

  const start = (m) => Pad.open(board, () => post("close"), board.hidden ? m.pad === true : undefined);
  on.board = (m) => { if (board.hidden) Sound.play("open"); start(m); editor = null; view = m.view; draw(); };
  on.editor = (m) => { start(m); view = null; editor = m.view; if (editor.open) chosen = editor.open === "city" ? null : editor.open; draw_editor(); };
  on.photo = (m) => { photos[m.place + ":" + m.find] = m.png; };
  const close = on.close;
  on.close = () => { close(); board.hidden = true; board.replaceChildren(); view = editor = null; drawn = ""; };
})();
