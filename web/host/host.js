// The page behind the app's interface. It holds the book being read, plays
// page turns together with Android, and talks to the app (Flutter) in JSON
// messages: receive() takes its commands, post() reports back.
//
// It also reads the title, author and cover of newly imported books.
import { shrinkCover } from "./cover.js";

const native = window.UnfurlNative;
const post = (event, data) => native?.post(JSON.stringify({ event, ...data }));
const $ = (id) => document.getElementById(id);

const frames = (count) =>
  new Promise((resolve) => {
    const step = () => (--count <= 0 ? resolve() : requestAnimationFrame(step));
    requestAnimationFrame(step);
  });

// ------------------------------------------------------------------ state

let book = null; // { id, format, title }
let style = null; // everything that decides how a page looks
let motion = "curl"; // curl | cover | slide | none
let position = null;
let marks = null;
let controller = null;
let session = 0; // counts openings and re-layouts; stale callbacks are dropped
let ready = false;
let place = { chapter: "", page: 0, total: 0, percentage: 0 };

// ------------------------------------------------------------------ strips

function paintStrips() {
  $("chapter").textContent = place.chapter || book?.title || "";
  $("page").textContent = place.total > 1 ? `${place.page} / ${place.total}` : "";
  $("percent").textContent = (place.percentage * 100).toFixed(1) + "%";
  $("clock").textContent = style?.clock
    ? new Date().toLocaleTimeString([], { hour: "2-digit", minute: "2-digit" })
    : "";
}

setInterval(() => {
  if (book && style?.clock) paintStrips();
}, 10000);

function applyLook() {
  const root = document.documentElement.style;
  root.setProperty("--paper", style.bg);
  root.setProperty("--sub", style.sub);
  root.setProperty("--pad-left", style.padLeft + "px");
  root.setProperty("--pad-right", style.padRight + "px");
  root.setProperty("--safe-top", style.safeTop + "px");
  root.setProperty("--safe-bottom", style.safeBottom + "px");
  paintStrips();
}

// What cannot change without laying the book out again.
const geometry = ({ padTop, padRight, padBottom, padLeft, scroll }) =>
  JSON.stringify([padTop, padRight, padBottom, padLeft, scroll, innerWidth, innerHeight]);

// ------------------------------------------------------------------ book

async function open(message) {
  book = message.book;
  style = message.style;
  motion = message.motion;
  position = message.position || null;
  marks = message.marks || null;
  place = { chapter: "", page: 0, total: 0, percentage: 0, ...message.place };
  applyLook();
  await layOut();
}

/** Loads the book into a fresh engine frame at the current position. */
async function layOut() {
  const id = ++session;
  const alive = () => id === session;
  controller?.destroy?.();
  controller = null;
  ready = false;
  turning = null;
  queued = 0;
  busy = false;
  laidOut = geometry(style);
  const frame = document.createElement("iframe");
  frame.title = book.title;
  frame.src = "/engine.html";
  const loaded = new Promise((resolve) => (frame.onload = resolve));
  $("book").replaceChildren(frame);
  try {
    const [response] = await Promise.all([fetch("/book/" + book.id), loaded]);
    if (!alive()) return;
    if (!response.ok) throw new Error("The book file is missing");
    const file = await response.blob();
    if (!alive()) return;
    const opened = await frame.contentWindow.openLocalBook(file, book.format, position, {
      key: book.id,
      style,
      marks,
      onLocation: (next) => alive() && locate(next),
      onGesture: (event) => alive() && gesture(event),
    });
    if (!alive()) {
      opened?.destroy?.();
      return;
    }
    controller = opened;
    ready = true;
    await frames(2);
    if (alive())
      post("opened", {
        id: book.id,
        chapters: opened.chapters || [],
        cancelled: opened.cancelled || [],
        marks: opened.marks || null,
      });
  } catch (error) {
    if (alive()) post("failed", { id: book.id, message: String(error?.message || error) });
  }
}

function locate(next) {
  position = next.position;
  place = {
    chapter: next.chapter || "",
    page: next.page || 0,
    total: next.total || 0,
    percentage: next.percentage || 0,
  };
  paintStrips();
  post("location", { id: book.id, position, chapterIndex: next.chapterIndex ?? -1, ...place });
}

function close() {
  session++;
  controller?.destroy?.();
  controller = null;
  book = null;
  ready = false;
  $("book").replaceChildren();
}

// ------------------------------------------------------------------ turning

let laidOut = "";
let turning = null;
let queued = 0;
let busy = false;

const turns = new Map();
let turnCount = 0;
window.__nativeTurn = (id, event) => turns.get(id)?.(event);

/**
 * Asks Android to cover the page with a picture of itself and animate that
 * away. `onEvent` receives "ready", "commit", "cancel", "cancelled",
 * "failed" and "done".
 */
function cover(kind, direction, drag, onEvent) {
  const id = "turn" + ++turnCount;
  turns.set(id, (event) => {
    if (event === "done" || event === "failed") turns.delete(id);
    onEvent(event);
  });
  native.turnBegin(id, kind, direction, style.bg, !!drag);
  return { run: () => native.turnRun(id), end: () => native.turnEnd(id) };
}

async function instantTurn(direction) {
  if (!controller || busy) return;
  busy = true;
  try {
    if (!(await controller.turn(direction))) post("edge", { direction });
  } catch {
    // A failed turn leaves the current page in place.
  } finally {
    busy = false;
  }
}

/**
 * A turn runs in four steps: Android takes a picture of the page, the engine
 * turns underneath it, Android animates the picture away, and a cancelled
 * drag turns back before the picture is removed.
 */
function turn(direction, drag = false) {
  const target = controller;
  if (!target || !ready) return;
  if (target.scrolls) {
    if (!target.glide(direction)) cross(direction);
    return;
  }
  if (!native || motion === "none") {
    instantTurn(direction);
    return;
  }
  if (busy || (turning && turning.stage !== "animating")) {
    if (!drag) queued = direction;
    return;
  }
  const state = { stage: "capture", turned: false };
  turning = state;
  const runQueued = () => {
    const next = queued;
    queued = 0;
    if (next) turn(next);
  };
  const handle = cover(motion, direction, drag, async (event) => {
    if (target !== controller) {
      if (event === "ready" || event === "cancelled") handle.end();
      return;
    }
    if (event === "ready") {
      state.stage = "turning";
      let changed = false;
      try {
        changed = await target.turn(direction);
      } catch {
        changed = false;
      }
      state.turned = changed;
      if (!changed) {
        queued = 0;
        handle.end();
        post("edge", { direction });
        return;
      }
      await frames(2);
      state.stage = "animating";
      handle.run();
      runQueued();
    } else if (event === "cancelled") {
      if (state.turned) {
        try {
          await target.turn(-direction);
        } catch {
          // The picture is removed either way.
        }
        await frames(2);
      }
      handle.end();
    } else if (event === "failed") {
      if (turning === state) turning = null;
      instantTurn(direction);
    } else if (event === "done") {
      if (turning === state) turning = null;
      runQueued();
    }
  });
}

/** Goes on into the next chapter, or back, where the text scrolls. */
async function cross(direction) {
  if (busy) return;
  const crossed = await change((target) => target.cross(direction)).catch(() => true);
  if (crossed === false) post("edge", { direction });
}

/**
 * Runs a change that swaps the page for another one (a jump, new chapters,
 * new type), fading from the old page to the new. Changes run one at a time.
 */
let changes = Promise.resolve();
function change(action) {
  const run = changes.then(async () => {
    for (let i = 0; i < 40 && (turning || busy); i++) await new Promise((r) => setTimeout(r, 25));
    const target = controller;
    if (!target || !ready) return undefined;
    busy = true;
    let handle = null;
    if (native && motion !== "none") {
      await new Promise((resolve) => {
        let late = false;
        const limit = setTimeout(() => {
          late = true;
          resolve();
        }, 700);
        const covered = cover("fade", 1, false, (event) => {
          if (event !== "ready" && event !== "failed") return;
          clearTimeout(limit);
          // A picture that took too long must not stay over the new page.
          if (event === "ready" && late) covered.end();
          else if (event === "ready") handle = covered;
          resolve();
        });
      });
    }
    try {
      const result = await action(target);
      await frames(2);
      return result;
    } finally {
      busy = false;
      handle?.run();
    }
  });
  changes = run.catch(() => {});
  return run;
}

// ------------------------------------------------------------------ gestures

function gesture(event) {
  if (event.type === "selection") {
    post("selection", { ...event, event: "selection" });
    return;
  }
  if (!ready) return;
  const scrolling = !!controller?.scrolls;
  const drags = native && motion !== "none" && !scrolling;
  if (event.type === "tap") {
    if (!scrolling && event.x < 0.3) turn(-1);
    else if (!scrolling && event.x > 0.7) turn(1);
    else post("tap", { x: event.x, y: event.y });
  } else if (event.type === "pull") cross(event.dir);
  else if (event.type === "dragstart" && drags) turn(event.dir, true);
  else if (event.type === "swipe" && !drags && !scrolling) turn(event.dir);
}

function clearSelection() {
  const visit = (view) => {
    try {
      view.getSelection()?.removeAllRanges();
      for (let i = 0; i < view.frames.length; i++) visit(view.frames[i]);
    } catch {
      // Not a frame of ours.
    }
  };
  visit(window);
}

// ------------------------------------------------------------------ layout

let relayout = 0;
function checkGeometry() {
  clearTimeout(relayout);
  if (!book || geometry(style) === laidOut) return;
  relayout = setTimeout(() => {
    if (book && geometry(style) !== laidOut) {
      post("loading", { id: book.id });
      layOut();
    }
  }, 260);
}
addEventListener("resize", checkGeometry);

let restyle = 0;
function setStyle(next) {
  const before = style;
  style = next.style;
  motion = next.motion;
  applyLook();
  if (!book) return;
  if (geometry(style) !== laidOut) {
    checkGeometry();
    return;
  }
  const look = ({ clock, safeTop, safeBottom, sub, ...rest }) => JSON.stringify(rest);
  if (look(before) === look(style)) return;
  clearTimeout(restyle);
  restyle = setTimeout(() => {
    const id = session;
    controller?.applyStyle(style).catch(() => {}).then(() => {
      if (id === session) post("styled", {});
    });
  }, 90);
}

// ------------------------------------------------------------------ metadata

/**
 * Reads metadata in an engine frame of its own, so that the parsed book is
 * released as soon as the frame is removed.
 */
async function inspect({ id, format }) {
  const frame = document.createElement("iframe");
  frame.className = "inspector";
  frame.src = "/engine.html";
  const loaded = new Promise((resolve) => (frame.onload = resolve));
  document.body.append(frame);
  try {
    const file = await (await fetch("/book/" + id)).blob();
    await loaded;
    const meta = await Promise.race([
      frame.contentWindow.inspectLocalBook(file, format),
      new Promise((resolve) => setTimeout(() => resolve({}), 30000)),
    ]);
    const { cover: picture, ...rest } = meta || {};
    if (!picture) return rest;
    try {
      return { ...rest, ...(await shrinkCover(picture)) };
    } catch {
      return rest; // The app draws a cover of its own.
    }
  } catch {
    return {};
  } finally {
    frame.remove();
  }
}
let inspections = Promise.resolve();

// ------------------------------------------------------------------ commands

const commands = {
  open,
  close,
  style: setStyle,
  turn: ({ direction }) => turn(direction),
  jump: ({ index }) => change((target) => target.jump(index)),
  seek: ({ value }) => change((target) => target.goToPercent(value)),
  chapter: ({ step }) => change((target) => target.chapterStep(step)),
  clearSelection,
  setHeadings: ({ ranges, offset }) =>
    change((target) => target.setHeadings(ranges, offset)).then(keepMarks),
  dropHeadings: ({ starts, offset }) =>
    change((target) => target.dropHeadings(starts, offset)).then(keepMarks),
  setMarks: ({ marks: next, offset }) =>
    change((target) => target.setMarks(next, offset)).then(keepMarks),
  similar: ({ start, cancel }) => controller?.similar(start, cancel),
  inspect: (message) => (inspections = inspections.then(() => inspect(message))),
};

function keepMarks(result) {
  if (result) marks = result.marks;
  return result;
}

window.receive = async (text) => {
  const { command, request, ...message } = JSON.parse(text);
  try {
    const value = await commands[command]?.(message);
    if (request) post("reply", { request, value: value ?? null });
  } catch (error) {
    if (request) post("reply", { request, error: String(error?.message || error) });
  }
};

post("ready", {});
