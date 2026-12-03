"use strict";

const audioError = document.getElementById("audio-error");
let pronunciation = null;

function stopPronunciation() {
  audioError.hidden = true;
  if (!pronunciation) return;
  const {player, button} = pronunciation;
  pronunciation = null;
  button.setAttribute("aria-pressed", "false");
  button.title = button.getAttribute("aria-label");
  player.pause();
  player.removeAttribute("src");
  player.load();
}

function playPronunciation(button, clip) {
  const sameButton = pronunciation?.button === button;
  stopPronunciation();
  if (sameButton) return;

  const player = new Audio();
  const rate = Number(button.dataset.rate);
  player.src = "audio/" + String(CARDS[index].id).padStart(4, "0") + "-" + clip + ".mp3";
  player.defaultPlaybackRate = rate;
  player.playbackRate = rate;
  player.preservesPitch = true;
  if ("webkitPreservesPitch" in player) player.webkitPreservesPitch = true;
  pronunciation = {player, button};
  button.setAttribute("aria-pressed", "true");
  button.title = "উচ্চারণ থামান";

  function playbackFailed() {
    if (pronunciation?.player !== player) return;
    stopPronunciation();
    audioError.hidden = false;
    audioError.textContent = "উচ্চারণ চালানো যায়নি। আবার শুনতে বোতামটি চাপুন।";
    audioError.scrollIntoView({block: "nearest"});
  }
  player.addEventListener("error", playbackFailed, {once: true});
  function finish() {
    if (pronunciation?.player === player) stopPronunciation();
  }
  player.addEventListener("ended", finish, {once: true});
  player.addEventListener("pause", () => {
    if (!player.ended) finish();
  }, {once: true});
  player.play().catch(playbackFailed);
}

for (const group of document.querySelectorAll(".listen-controls")) {
  const buttons = document.getElementById("listen-buttons").content.cloneNode(true);
  for (const button of buttons.querySelectorAll("button")) {
    const speed = button.dataset.rate === "1" ? "স্বাভাবিক গতিতে" : "ধীরে";
    const label = group.getAttribute("aria-label") + " " + speed + " শুনুন";
    button.setAttribute("aria-label", label);
    button.title = label;
    button.addEventListener("click", () => playPronunciation(button, group.dataset.clip));
  }
  group.append(buttons);
}
fitCard();
window.addEventListener("pagehide", stopPronunciation);
document.addEventListener("visibilitychange", () => {
  if (document.hidden) stopPronunciation();
});
