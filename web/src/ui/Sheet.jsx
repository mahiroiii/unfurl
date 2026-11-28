import { AnimatePresence, motion, useDragControls } from "motion/react";
import { useBack } from "../native.js";

const spring = { type: "spring", stiffness: 380, damping: 38, mass: 0.9 };

/**
 * Bottom sheet (or a side drawer with `side="left"`). It closes from the
 * scrim, the Android back key, or by dragging its grip away.
 */
export function Sheet({
  open,
  onClose,
  label,
  side = "bottom",
  dim = true,
  className = "",
  children,
}) {
  const controls = useDragControls();
  useBack(open, onClose);
  const vertical = side === "bottom";
  const hidden = vertical ? { y: "100%" } : { x: "-100%" };
  const shown = vertical ? { y: 0 } : { x: 0 };
  return (
    <AnimatePresence>
      {open && (
        <div className={"sheet-root sheet-" + side} key="sheet">
          <motion.div
            className={"scrim" + (dim ? "" : " scrim-light")}
            initial={{ opacity: 0 }}
            animate={{ opacity: 1 }}
            exit={{ opacity: 0 }}
            transition={{ duration: 0.22 }}
            onClick={onClose}
          />
          <motion.section
            role="dialog"
            aria-modal="true"
            aria-label={label}
            className={"sheet " + className}
            initial={hidden}
            animate={shown}
            exit={hidden}
            transition={spring}
            drag={vertical ? "y" : "x"}
            dragListener={!vertical}
            dragControls={controls}
            dragDirectionLock
            dragConstraints={vertical ? { top: 0, bottom: 0 } : { left: 0, right: 0 }}
            dragElastic={vertical ? { top: 0.03, bottom: 0.7 } : { left: 0.7, right: 0.03 }}
            onDragEnd={(event, info) => {
              const distance = vertical ? info.offset.y : -info.offset.x;
              const speed = vertical ? info.velocity.y : -info.velocity.x;
              if (distance > 110 || speed > 650) onClose();
            }}
          >
            {vertical && (
              <div
                className="sheet-grip"
                onPointerDown={(event) => controls.start(event)}
              />
            )}
            {children}
          </motion.section>
        </div>
      )}
    </AnimatePresence>
  );
}
