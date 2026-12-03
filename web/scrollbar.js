"use strict";

// The range supplies pointer capture and dragging. The content pane still handles
// wheel, trackpad, touch and keyboard scrolling, even when the indicator is hidden.
function connectScrollbar(control) {
  const pane = document.getElementById(control.getAttribute("aria-controls"));
  const rail = control.parentElement;
  pane.classList.add("scroll-controlled");

  function syncPosition() {
    control.value = String(pane.scrollTop);
  }

  function syncSize() {
    const extent = pane.scrollHeight - pane.clientHeight;
    rail.hidden = pane.clientHeight === 0 || extent <= 0;
    if (rail.hidden) return;
    control.max = String(extent);
    // Rotating a horizontal range also supports the older WebKit shipped on macOS 12.
    control.style.width = rail.clientHeight + "px";
    syncPosition();
  }

  control.addEventListener("input", () => { pane.scrollTop = control.valueAsNumber; });
  pane.addEventListener("scroll", syncPosition, {passive: true});
  control.addEventListener("wheel", event => {
    if (event.ctrlKey || !event.deltaY) return;
    event.preventDefault();
    const unit = event.deltaMode === 1 ? 16 : event.deltaMode === 2 ? pane.clientHeight : 1;
    pane.scrollTop += event.deltaY * unit;
  }, {passive: false});
  control.addEventListener("keydown", event => {
    const page = pane.clientHeight;
    const positions = {
      ArrowDown: pane.scrollTop + 32, ArrowUp: pane.scrollTop - 32,
      ArrowRight: pane.scrollTop + 32, ArrowLeft: pane.scrollTop - 32,
      PageDown: pane.scrollTop + page, PageUp: pane.scrollTop - page,
      Home: 0, End: pane.scrollHeight
    };
    if (!Object.prototype.hasOwnProperty.call(positions, event.key)) return;
    event.preventDefault();
    event.stopPropagation();
    pane.scrollTop = positions[event.key];
    syncPosition();
  });

  const sizeObserver = new ResizeObserver(syncSize);
  sizeObserver.observe(pane);
  const article = pane.querySelector("article");
  if (article) sizeObserver.observe(article);
  // Searching and changing cards can replace the content without resizing the pane.
  new MutationObserver(syncSize).observe(pane, {childList: true, subtree: true});
  syncSize();
}

document.querySelectorAll(".scroll-rail input").forEach(connectScrollbar);
