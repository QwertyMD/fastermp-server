const hud = document.getElementById("hud");

window.addEventListener("message", ({ data }) => {
  if (data?.action !== "hud") return;
  const state = data.hud || {};
  hud.hidden = !state.visible;
  if (!state.visible) return;
  for (const id of ["title", "objective", "detail"]) {
    document.getElementById(id).textContent = state[id] || "";
  }
  const seconds = Math.max(0, Number(state.timer) || 0);
  document.getElementById("timer").textContent =
    Math.floor(seconds / 60) + ":" + String(seconds % 60).padStart(2, "0");
  document.getElementById("crew").textContent = "Crew: " + (state.crew || "");
});
