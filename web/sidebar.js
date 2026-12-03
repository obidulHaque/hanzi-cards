"use strict";

const sidebar = byId("card-sidebar");
const opener = byId("open-sidebar");
const search = byId("card-search");
const list = byId("card-list");
const filters = byId("level-filters");
const filterButtons = Array.from(filters.querySelectorAll("button"));
let levelFilter = 0;
let activeRow;

function foldPinyin(value) {
  return value.toLowerCase().normalize("NFD").replace(/[\u0300-\u036f]/g, "")
    .replace(/u:|v/g, "u").replace(/[\s’']/g, "");
}
const searchEntries = CARDS.map((card, position) => ({
  card, position, pinyin: foldPinyin(card.pinyin), meaning: card.meaning.normalize("NFC")
}));

function setActiveRow(row, reveal) {
  if (activeRow) activeRow.setAttribute("aria-selected", "false");
  activeRow = row;
  if (!row) {
    list.removeAttribute("aria-activedescendant");
    return;
  }
  row.setAttribute("aria-selected", "true");
  list.setAttribute("aria-activedescendant", row.id);
  if (reveal) row.scrollIntoView({block: "nearest"});
}

function makeCardRow(entry) {
  const {card, position} = entry;
  const row = document.createElement("div");
  row.className = "card-row";
  row.id = "card-row-" + card.id;
  row.dataset.id = card.id;
  row.dataset.position = position;
  row.setAttribute("role", "option");
  row.setAttribute("aria-selected", "false");
  if (position === index) row.setAttribute("aria-current", "true");
  const numberLabel = document.createElement("span");
  numberLabel.className = "row-number";
  numberLabel.textContent = number.format(card.id);
  const text = document.createElement("div");
  text.className = "row-text";
  const wordLine = document.createElement("div");
  wordLine.className = "row-reading";
  const wordLabel = document.createElement("span");
  wordLabel.className = "row-word";
  wordLabel.lang = "zh-CN";
  wordLabel.textContent = card.word;
  const romanization = document.createElement("span");
  romanization.className = "row-pinyin";
  romanization.lang = "zh-Latn";
  romanization.textContent = card.pinyin;
  const translation = document.createElement("div");
  translation.className = "row-meaning";
  translation.textContent = card.meaning;
  wordLine.append(wordLabel, romanization);
  text.append(wordLine, translation);
  row.append(numberLabel, text);
  return row;
}

function showResults(preferCurrent = false) {
  const query = search.value.normalize("NFC").trim();
  const digits = query.replace(/[০-৯]/g, digit => String(digit.charCodeAt(0) - 0x09e6));
  const idMatch = /^#?\s*(\d[\d,]*)$/.exec(digits);
  const cardId = idMatch ? Number(idMatch[1].replace(/,/g, "")) : null;
  const syllables = foldPinyin(query);
  const matches = searchEntries.filter(({card, pinyin, meaning}) => {
    if (levelFilter && card.level !== levelFilter) return false;
    if (cardId !== null) return card.id === cardId;
    return !query || card.word.includes(query) || meaning.includes(query) ||
      (syllables.length > 0 && pinyin.includes(syllables));
  });
  const rows = document.createDocumentFragment();
  for (const entry of matches) rows.append(makeCardRow(entry));
  list.replaceChildren(rows);
  list.hidden = matches.length === 0;
  byId("card-empty").hidden = matches.length !== 0;
  byId("result-count").textContent = number.format(matches.length) + "টি কার্ড";
  list.scrollTop = 0;
  const currentRow = preferCurrent ? list.querySelector('[aria-current="true"]') : null;
  setActiveRow(currentRow || list.firstElementChild, Boolean(currentRow));
}

function openSidebar() {
  stopPronunciation();
  sidebar.hidden = false;
  opener.setAttribute("aria-expanded", "true");
  search.value = "";
  levelFilter = 0;
  for (const button of filterButtons) button.setAttribute("aria-pressed", String(button.dataset.level === "0"));
  search.focus();
  for (const element of document.body.children) {
    if (element !== sidebar) element.inert = true;
  }
  showResults(true);
}

function closeSidebar() {
  sidebar.hidden = true;
  for (const element of document.body.children) {
    if (element !== sidebar) element.inert = false;
  }
  opener.setAttribute("aria-expanded", "false");
  opener.focus();
}

function chooseRow(row) {
  if (!row) return;
  closeSidebar();
  selectCard(Number(row.dataset.position));
}

opener.addEventListener("click", openSidebar);
byId("close-sidebar").addEventListener("click", closeSidebar);
sidebar.addEventListener("click", event => {
  if (event.target === sidebar) closeSidebar();
});
search.addEventListener("input", () => showResults());
filters.addEventListener("click", event => {
  const button = event.target.closest("button[data-level]");
  if (!button) return;
  levelFilter = Number(button.dataset.level);
  for (const option of filterButtons) option.setAttribute("aria-pressed", String(option === button));
  showResults(true);
});
list.addEventListener("click", event => chooseRow(event.target.closest(".card-row")));
sidebar.addEventListener("keydown", event => {
  if (event.isComposing) return;
  if (event.key === "Escape") {
    event.preventDefault();
    event.stopPropagation();
    closeSidebar();
    return;
  }
  const fromSearch = event.target === search;
  const fromList = event.target === list;
  if (event.key === "Tab") {
    const first = byId("close-sidebar");
    const scrollControl = byId("list-scroll");
    const last = !scrollControl.parentElement.hidden ? scrollControl
      : list.hidden ? filterButtons[filterButtons.length - 1] : list;
    if (event.shiftKey && event.target === first) { event.preventDefault(); last.focus(); }
    if (!event.shiftKey && event.target === last) { event.preventDefault(); first.focus(); }
    return;
  }
  if (event.altKey || event.ctrlKey || event.metaKey || (!fromSearch && !fromList)) return;
  if (event.key === "Enter" || (fromList && event.key === " ")) {
    event.preventDefault();
    chooseRow(activeRow);
  } else if (activeRow && (event.key === "ArrowDown" || event.key === "ArrowUp")) {
    event.preventDefault();
    let row = activeRow;
    if (fromList) {
      const adjacent = event.key === "ArrowDown" ? row.nextElementSibling : row.previousElementSibling;
      if (adjacent) row = adjacent;
    }
    list.focus();
    setActiveRow(row, true);
  } else if (fromList && (event.key === "Home" || event.key === "End")) {
    event.preventDefault();
    setActiveRow(event.key === "Home" ? list.firstElementChild : list.lastElementChild, true);
  }
});
