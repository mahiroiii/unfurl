import { AnimatePresence, motion } from "motion/react";
import { useSyncExternalStore } from "react";

let items = [];
let counter = 0;
const listeners = new Set();
const emit = () => {
  for (const listener of listeners) listener();
};

export function dismiss(key) {
  const item = items.find((entry) => entry.key === key);
  if (!item) return;
  clearTimeout(item.timer);
  items = items.filter((entry) => entry.key !== key);
  emit();
}

/**
 * Shows a short message. Passing an `id` replaces an earlier toast with the
 * same id (used for progress); `duration: 0` keeps it until dismissed.
 */
export function toast(message, { id, duration = 2400 } = {}) {
  const key = id || "toast" + ++counter;
  const previous = items.find((entry) => entry.key === key);
  if (previous) clearTimeout(previous.timer);
  const timer = duration > 0 ? setTimeout(() => dismiss(key), duration) : 0;
  const item = { key, message, timer };
  items = previous
    ? items.map((entry) => (entry.key === key ? item : entry))
    : [...items.slice(-2), item];
  emit();
  return key;
}

const subscribe = (listener) => {
  listeners.add(listener);
  return () => listeners.delete(listener);
};

export function Toaster() {
  const list = useSyncExternalStore(subscribe, () => items);
  return (
    <div className="toasts" role="status" aria-live="polite">
      <AnimatePresence initial={false}>
        {list.map((item) => (
          <motion.div
            key={item.key}
            layout
            className="toast"
            initial={{ opacity: 0, y: 14, scale: 0.96 }}
            animate={{ opacity: 1, y: 0, scale: 1 }}
            exit={{ opacity: 0, y: 6, scale: 0.97 }}
            transition={{ type: "spring", stiffness: 420, damping: 34 }}
          >
            {item.message}
          </motion.div>
        ))}
      </AnimatePresence>
    </div>
  );
}
