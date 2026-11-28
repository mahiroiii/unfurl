// Locale-aware number and date formatting used across the UI.

export function formatPercent(value, language, digits) {
  const fraction = Math.min(1, Math.max(0, Number(value) || 0));
  const places = digits ?? (fraction > 0 && fraction < 0.1 ? 1 : 0);
  return new Intl.NumberFormat(language, {
    style: "percent",
    minimumFractionDigits: places,
    maximumFractionDigits: places,
  }).format(fraction);
}

export function formatSize(bytes, language) {
  const megabytes = bytes >= 1e6;
  return new Intl.NumberFormat(language, {
    style: "unit",
    unit: megabytes ? "megabyte" : "kilobyte",
    maximumFractionDigits: 1,
  }).format((bytes || 0) / (megabytes ? 1e6 : 1e3));
}

export const formatDate = (time, language) =>
  new Intl.DateTimeFormat(language, { dateStyle: "medium" }).format(time);

export const formatTime = (time, language) =>
  new Intl.DateTimeFormat(language, {
    hour: "2-digit",
    minute: "2-digit",
  }).format(time);
