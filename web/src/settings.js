import { useSyncExternalStore } from "react";

const KEY = "unfurl-settings";
// Where settings were kept before the app was renamed.
const OLD_KEY = "koodo-offline-settings";

export const defaults = {
  // Library
  appearance: "system", // system | light | dark
  shelfStyle: "shelf", // shelf | grid
  spineStyle: "paper", // paper | tint
  sort: "recent", // recent | added | title
  // Reading
  theme: "paper",
  dayTheme: "paper", // remembered by the day/night switch
  nightTheme: "dusk",
  fontSize: 19,
  lineHeight: 1.8,
  letterSpacing: 0,
  paraSpacing: 6,
  margin: 26,
  fontFamily: "default",
  justify: true,
  indent: true,
  bold: false,
  animation: "mimical", // none | sliding | overlay | mimical
  readerMode: "paged", // paged | scroll
  volumeKeys: true,
  keepAwake: true,
  immersive: true,
  // A level on the scale of Android's brightness slider; negative follows
  // the system.
  brightnessLevel: -1,
};

function load() {
  try {
    // A custom brightness never outlives the app's visit (see below), so it
    // is not restored, nor is `brightness` from earlier builds.
    const { brightness, brightnessLevel, ...stored } = JSON.parse(
      localStorage.getItem(KEY) ?? localStorage.getItem(OLD_KEY) ?? "{}"
    );
    return { ...defaults, ...stored };
  } catch {
    return { ...defaults };
  }
}

let state = load();
const listeners = new Set();

export function getSettings() {
  return state;
}

export function setSettings(patch) {
  state = { ...state, ...patch };
  try {
    localStorage.setItem(KEY, JSON.stringify(state));
  } catch {
    // Settings still apply for this session.
  }
  for (const listener of listeners) listener();
}

// A custom brightness lasts while the app stays on screen. Once it leaves,
// books follow the system brightness again.
document.addEventListener("visibilitychange", () => {
  if (document.hidden && state.brightnessLevel >= 0)
    setSettings({ brightnessLevel: -1 });
});

function subscribe(listener) {
  listeners.add(listener);
  return () => listeners.delete(listener);
}

/** Subscribes to one settings field. */
export function useSetting(name) {
  return useSyncExternalStore(subscribe, () => state[name]);
}

export function useSettings() {
  return useSyncExternalStore(subscribe, () => state);
}

// ------------------------------------------------------------------ themes

export const readerThemes = [
  { id: "paper", name: "Paper", bg: "#FBFAF6", fg: "#2B2A27", sub: "#8D8A83", dark: false },
  { id: "cream", name: "Cream", bg: "#F4EBD9", fg: "#4A3927", sub: "#9C8A70", dark: false },
  { id: "mint", name: "Mint", bg: "#E0ECDF", fg: "#2D3D31", sub: "#7C8F7E", dark: false },
  { id: "mist", name: "Mist", bg: "#E5E9EF", fg: "#29313B", sub: "#85909D", dark: false },
  { id: "dusk", name: "Dusk", bg: "#232428", fg: "#C9C6BF", sub: "#7C7A75", dark: true },
  { id: "black", name: "Black", bg: "#000000", fg: "#A8A69F", sub: "#5E5D59", dark: true },
];

export const themeById = (id) =>
  readerThemes.find((theme) => theme.id === id) || readerThemes[0];

/** Font stacks resolved by Android's font configuration. */
export const fontChoices = [
  { id: "default", label: "Default", stack: "" },
  { id: "serif", label: "Serif", stack: "serif" },
  { id: "sans", label: "Sans-serif", stack: "sans-serif" },
];

export function fontStack(id) {
  if (id?.startsWith("custom:")) return `"${id.slice(7)}", serif`;
  return fontChoices.find((font) => font.id === id)?.stack || "";
}
