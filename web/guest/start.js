// Runs before the page itself. If a file of the page did not arrive, or the page has not started within 10 seconds, it
// shows the sentence that is already in index.html, instead of a progress sign that never ends (PRD section 8, rule 8).
(function () {
  const giveUp = () => {
    const card = document.getElementById("card");
    if (!card || card.dataset.started !== undefined) return;
    card.dataset.state = "failed";
    document.getElementById("failed").hidden = false;
  };
  addEventListener("error", (event) => {
    if (event.target instanceof HTMLScriptElement) giveUp();
  }, true);
  setTimeout(giveUp, 10_000);
  document.addEventListener("DOMContentLoaded", () => {
    document.getElementById("reload").addEventListener("click", () => location.reload());
  });
})();
