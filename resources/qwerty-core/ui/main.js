const panel = document.getElementById("panel");
const list = document.getElementById("characters");

function post(name, body) {
  return fetch("/" + name, {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify(body || {}),
  }).catch(() => {});
}

window.addEventListener("message", ({ data }) => {
  if (data?.action === "close") panel.hidden = true;
  if (data?.action !== "open") return;
  document.getElementById("player").textContent = data.player || "";
  const characters = Array.isArray(data.characters) ? data.characters : [];
  list.replaceChildren(...characters.map((c, i) => {
    const button = document.createElement("button");
    const kind = document.createElement("small");
    kind.textContent = c.kind;
    button.append(c.name, kind);
    button.onclick = () => post("choose", { number: i + 1 });
    return button;
  }));
  panel.hidden = false;
  list.firstElementChild?.focus();
});

document.getElementById("later").onclick = () => post("close");
window.addEventListener("keydown", (e) => {
  if (!panel.hidden && e.key === "Escape") post("close");
});
