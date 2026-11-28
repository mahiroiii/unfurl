// Thin wrapper around the Android bridge (window.UnfurlNative). Everything
// degrades to no-ops in a desktop browser so the UI can be developed there.
import { useEffect, useRef, useSyncExternalStore } from "react";

const bridge = window.UnfurlNative;
export const isNative = !!bridge;

// ------------------------------------------------------------------ insets

let insets = { top: 0, right: 0, bottom: 0, left: 0, keyboard: 0 };
const insetListeners = new Set();

function applyInsets(next) {
  const style = document.documentElement.style;
  const merged = { ...insets };
  for (const side of ["top", "right", "bottom", "left", "keyboard"]) {
    const value = Number(next?.[side]);
    if (!Number.isFinite(value)) continue;
    merged[side] = value;
    if (side !== "keyboard") style.setProperty(`--safe-${side}`, value + "px");
  }
  insets = merged;
  for (const listener of insetListeners) listener();
}
window.__nativeInsets = applyInsets;

/** System bar and cutout insets in CSS pixels (all zero in a browser). */
export function useInsets() {
  return useSyncExternalStore(
    (listener) => {
      insetListeners.add(listener);
      return () => insetListeners.delete(listener);
    },
    () => insets
  );
}
if (bridge) {
  try {
    applyInsets(JSON.parse(bridge.insets()));
  } catch {
    // The listener pushes insets again once the window is laid out.
  }
}

// ------------------------------------------------------------------ system UI

const call = (method, ...args) => {
  try {
    bridge?.[method]?.(...args);
  } catch {
    // Older builds without this method simply ignore the request.
  }
};

export const system = {
  theme: (dark, color) => call("setTheme", dark, color),
  immersive: (enabled) => call("setImmersive", enabled),
  keepAwake: (enabled) => call("setKeepAwake", enabled),
  brightness: (value) => call("setBrightness", value),
  /** The system brightness as linear light (0..1), or -1 when unknown. */
  systemBrightness: () => {
    try {
      return bridge ? bridge.systemBrightness() : -1;
    } catch {
      return -1;
    }
  },
  volumeKeys: (enabled) => call("setVolumeKeys", enabled),
  haptic: () => call("haptic"),
  curlSupported: () => {
    try {
      return bridge ? bridge.curlSupported() : false;
    } catch {
      return false;
    }
  },
};

// ------------------------------------------------------------------ back key

const backHandlers = [];
window.readerBack = () => {
  for (let i = backHandlers.length - 1; i >= 0; i--) {
    if (backHandlers[i].current() !== false) return true;
  }
  return false;
};

/** Registers a handler for the Android back key while `active` is true. */
export function useBack(active, handler) {
  const ref = useRef(handler);
  ref.current = handler;
  useEffect(() => {
    if (!active) return undefined;
    const entry = { current: () => ref.current() };
    backHandlers.push(entry);
    return () => {
      const index = backHandlers.indexOf(entry);
      if (index >= 0) backHandlers.splice(index, 1);
    };
  }, [active]);
}

// ------------------------------------------------------------------ keys

let keyHandler = null;
window.__nativeKey = (direction) => keyHandler?.(direction);
export function onVolumeKey(handler) {
  keyHandler = handler;
  return () => {
    if (keyHandler === handler) keyHandler = null;
  };
}

// ------------------------------------------------------------------ page turns

const turns = new Map();
let turnCount = 0;
window.__nativeTurn = (id, event) => turns.get(id)?.(event);

/**
 * Asks Android to cover the WebView with a snapshot of the current page and
 * animate it away. `onEvent` receives "ready", "commit", "cancel",
 * "cancelled", "failed" and "done".
 */
export function beginTurn({ style, direction, paper, drag }, onEvent) {
  if (!bridge) return null;
  const id = "turn" + ++turnCount;
  turns.set(id, (event) => {
    if (event === "done" || event === "failed") turns.delete(id);
    onEvent(event);
  });
  try {
    bridge.turnBegin(id, style, direction, paper, !!drag);
  } catch {
    turns.delete(id);
    return null;
  }
  return {
    id,
    run: () => call("turnRun", id),
    end: () => call("turnEnd", id),
  };
}

// ------------------------------------------------------------------ page cache

const pictures = new Map();
let pictureCount = 0;
window.__nativePage = (id, saved) => {
  const done = pictures.get(id);
  pictures.delete(id);
  done?.(!!saved);
};

/**
 * Asks Android to save the screen between `top` and `bottom` (CSS pixels)
 * as the cached page of `book`. Resolves to whether it was saved.
 */
export function capturePage(book, top, bottom) {
  if (typeof bridge?.capturePage !== "function") return Promise.resolve(false);
  const id = "page" + ++pictureCount;
  return new Promise((resolve) => {
    pictures.set(id, resolve);
    setTimeout(() => pictures.delete(id) && resolve(false), 4000);
    try {
      bridge.capturePage(id, book, top, bottom);
    } catch {
      pictures.delete(id);
      resolve(false);
    }
  });
}

export const dropPage = (book) => call("dropPage", book);
