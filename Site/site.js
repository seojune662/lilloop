// Two small behaviours; the page reads the same without them.

// 1. The hero film plays on its own, so it needs a way to stop, and it must
//    not start for people who asked their system for less motion.
for (const button of document.querySelectorAll(".screen-toggle")) {
  const video = document.getElementById(button.dataset.video);
  if (!video) continue;
  const show = () => {
    button.textContent = video.paused ? "재생" : "일시 정지";
    button.setAttribute("aria-pressed", String(video.paused));
  };
  if (matchMedia("(prefers-reduced-motion: reduce)").matches) {
    video.removeAttribute("autoplay");
    video.pause();
  }
  button.addEventListener("click", () => {
    if (video.paused) video.play().catch(() => {});
    else video.pause();
  });
  video.addEventListener("play", show);
  video.addEventListener("pause", show);
  show();
}

// 2. The ∞ panel closes like a menu: on Escape, on a click elsewhere, and
//    after one of its own links is chosen.
const status = document.querySelector(".status");
if (status) {
  document.addEventListener("click", (event) => {
    if (!status.open) return;
    if (!status.contains(event.target) || event.target.closest(".status-panel a")) {
      status.open = false;
    }
  });
  document.addEventListener("keydown", (event) => {
    if (event.key === "Escape" && status.open) {
      status.open = false;
      status.querySelector("summary").focus();
    }
  });
}
