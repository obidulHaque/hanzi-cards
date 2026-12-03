"use strict";

const byId = id => document.getElementById(id);
const number = new Intl.NumberFormat("bn-BD", {numberingSystem: "beng"});
const host = window.flashcardHost;
const lastIndex = CARDS.length - 1;
let index = Number.isInteger(host?.initialIndex)
  ? Math.max(0, Math.min(host.initialIndex, lastIndex))
  : 0;

const main = document.querySelector("main");
const word = byId("word");
const previous = byId("previous");
const next = byId("next");

function fitCard() {
  main.classList.remove("compact");
  if (main.scrollHeight > main.clientHeight) main.classList.add("compact");
}

function showOptional(id, value) {
  const element = byId(id);
  element.textContent = value;
  element.hidden = !value;
}

function showWord(value) {
  const characters = Array.from(value);
  word.className = "count-" + characters.length;
  word.setAttribute("aria-label", value);
  word.replaceChildren(...characters.map(character => {
    const cell = document.createElement("span");
    cell.className = "glyph";
    cell.textContent = character;
    cell.setAttribute("aria-hidden", "true");
    return cell;
  }));
}

function render() {
  const card = CARDS[index];
  byId("level").textContent = "HSK " + card.level;
  byId("current").textContent = number.format(card.id);
  byId("progress").style.transform = "scaleX(" + ((index + 1) / CARDS.length) + ")";
  showWord(card.word);
  showOptional("sense", card.sense);
  showOptional("context", card.context);
  byId("pinyin").textContent = card.pinyin;
  byId("meaning").textContent = card.meaning;
  byId("example-zh").textContent = card.exampleChinese;
  byId("example-pinyin").textContent = card.examplePinyin;
  byId("example-bn").textContent = card.exampleBangla;
  previous.disabled = index === 0;
  next.disabled = index === lastIndex;
  byId("announcement").textContent = "কার্ড " + number.format(card.id) + "। " + card.word + "। " + card.meaning;
  fitCard();
  main.scrollTop = 0;
}

function selectCard(target) {
  if (!Number.isInteger(target) || target < 0 || target > lastIndex) return;
  stopPronunciation();
  index = target;
  host?.saveIndex(index);
  render();
}

function move(step) { selectCard(index + step); }

previous.addEventListener("click", () => move(-1));
next.addEventListener("click", () => move(1));
document.addEventListener("keydown", event => {
  if (!byId("card-sidebar").hidden || event.defaultPrevented || event.isComposing) return;
  if (event.altKey || event.ctrlKey || event.metaKey || event.shiftKey) return;
  if (event.key === "ArrowLeft" || event.key === "ArrowRight") {
    event.preventDefault();
    move(event.key === "ArrowRight" ? 1 : -1);
  } else if (event.key === "Escape" && host) {
    event.preventDefault();
    host.close();
  }
});
byId("total").textContent = number.format(CARDS.length);
render();
new ResizeObserver(fitCard).observe(main);
