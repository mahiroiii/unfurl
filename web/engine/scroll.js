// Reading by scrolling instead of turning pages. The engine lays a chapter out
// in a frame as tall as its text and leaves the scrolling to the page area
// around it; what happens while it scrolls is up to this file.

let movedAt = -Infinity;

/** Whether the text is on the move, so that a touch only stops it. */
export const inMotion = () => performance.now() - movedAt < 90;

/** Calls `moved` once a frame while the area scrolls, `rested` when it stops. */
export function watchScrolling(area, moved, rested) {
  let frame = 0;
  let timer = 0;
  area.addEventListener(
    "scroll",
    () => {
      movedAt = performance.now();
      frame ||= requestAnimationFrame(() => {
        frame = 0;
        moved();
      });
      clearTimeout(timer);
      timer = setTimeout(rested, 140);
    },
    { passive: true }
  );
}

/** How far the area can still scroll, up (-1) or down (1). */
export const room = (area, step) =>
  step < 0 ? area.scrollTop : area.scrollHeight - area.clientHeight - area.scrollTop;

/** Moves on by one screen, less the line or two that keep the eye in place. */
export function glide(area, step, { fontSize, lineHeight }) {
  if (room(area, step) < 2) return false;
  const kept = Math.min(area.clientHeight / 3, fontSize * lineHeight * 1.6);
  area.scrollBy({ top: step * (area.clientHeight - kept), behavior: "smooth" });
  return true;
}

const pullDocs = new WeakSet();

/** Reports a finger that pulls on although the text has come to its end. */
export function bindPull(doc, area, onPull) {
  if (!doc || pullDocs.has(doc)) return;
  pullDocs.add(doc);
  let pull = null;
  const at = (event) => event.changedTouches[0].screenY;
  doc.addEventListener(
    "touchstart",
    (event) => {
      pull =
        event.touches.length > 1
          ? null
          : { from: at(event), up: room(area, -1) < 2, down: room(area, 1) < 2 };
    },
    { passive: true }
  );
  doc.addEventListener(
    "touchend",
    (event) => {
      if (!pull) return;
      const { from, up, down } = pull;
      pull = null;
      if (doc.getSelection()?.toString()) return;
      const way = at(event) - from;
      if (down && way < -72) onPull(1);
      else if (up && way > 72) onPull(-1);
    },
    { passive: true }
  );
  doc.addEventListener("touchcancel", () => (pull = null), { passive: true });
}

/**
 * A plain text as one long scroll: its sections stand one below the other in
 * the engine's frame, as many as are needed around the screen.
 */
export class Flow {
  constructor(area, book, frame) {
    this.area = area;
    this.book = book;
    this.frame = frame;
    this.from = 0;
    this.to = 0;
  }

  get body() {
    return this.frame().contentDocument.body;
  }

  has(index) {
    return index >= this.from && index < this.to;
  }

  /** The engine has just laid out this section, and nothing else. */
  start(index) {
    this.from = index;
    this.to = index + 1;
    this.fit();
  }

  get end() {
    return this.body.lastElementChild?.getBoundingClientRect().bottom || 0;
  }

  /** The top of a section that is in the document. */
  topOf(index) {
    const { start } = this.book.sections[index];
    const blocks = this.body.children;
    let low = 0;
    let high = blocks.length - 1;
    while (low < high) {
      const middle = (low + high) >> 1;
      if (Number(blocks[middle].dataset.o) >= start) high = middle;
      else low = middle + 1;
    }
    return blocks[low]?.getBoundingClientRect().top || 0;
  }

  /** Makes the frame as tall as its text. */
  fit() {
    const last = this.book.sections.length;
    const view = this.area.clientHeight;
    // The last chapter can be read to its end at a comfortable height, and
    // come up to the top even if it is short.
    const tail =
      this.to === last ? Math.max(view * 0.35, view - (this.end - this.topOf(last - 1))) : 0;
    this.frame().height = Math.ceil(this.end + tail) + "px";
  }

  /** Adds the sections that come next, above and below. */
  fill() {
    const { area, body, book } = this;
    const view = area.clientHeight;
    const { from, to } = this;
    while (this.to < book.sections.length && this.end - area.scrollTop < view * 3)
      body.insertAdjacentHTML("beforeend", book.sectionHtml(this.to++));
    // Text added above pushes the rest down, and the scroll position with it.
    let pushed = 0;
    while (this.from > 0 && area.scrollTop + pushed < view * 2) {
      const first = body.firstElementChild;
      const before = first.getBoundingClientRect().top;
      body.insertAdjacentHTML("afterbegin", book.sectionHtml(--this.from));
      pushed += first.getBoundingClientRect().top - before;
    }
    if (from === this.from && to === this.to) return;
    this.fit();
    if (pushed) area.scrollTop += pushed;
  }

  /** Lets go of sections far from the screen. */
  trim() {
    const { area, body, book } = this;
    const reach = area.clientHeight * 10;
    const { from, to } = this;
    while (this.to - this.from > 1 && this.topOf(this.to - 1) > area.scrollTop + reach) {
      const { start } = book.sections[--this.to];
      while (Number(body.lastElementChild.dataset.o) >= start) body.lastElementChild.remove();
    }
    let pulled = 0;
    while (this.to - this.from > 1) {
      const next = this.topOf(this.from + 1);
      if (next + pulled > area.scrollTop - reach) break;
      const { start } = book.sections[++this.from];
      while (Number(body.firstElementChild.dataset.o) < start) body.firstElementChild.remove();
      pulled += next - this.topOf(this.from);
    }
    if (from === this.from && to === this.to) return;
    if (pulled) area.scrollTop -= pulled;
    this.fit();
  }
}
