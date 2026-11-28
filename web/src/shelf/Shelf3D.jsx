import { animate, useMotionValue, useMotionValueEvent } from "motion/react";
import { useCallback, useLayoutEffect, useMemo, useRef, useState } from "react";
import { thicknessFactor } from "../covers.js";
import { system, useInsets } from "../native.js";
import BookModel from "./BookModel.jsx";

const PERSPECTIVE = 1300;
const ANGLE = 32; // the pulled-out book stays turned this far from the viewer
const RANGE = 9; // books kept in the DOM on each side of the focused one
const GAP = 3;
// The row bends onto a circle whose centre lies straight ahead of the viewer,
// each book facing that centre. Centred exactly on the viewer every spine
// would face the camera and the curve would vanish, so it sits a little in
// front: the books toward the edges turn slightly inward.
const ARC_RADIUS = PERSPECTIVE * 0.5;
export const HEADER_HEIGHT = 78;
export const PANEL_HEIGHT = 222;

const clamp = (value, min, max) => Math.min(max, Math.max(min, value));
const lerp = (from, to, amount) => from + (to - from) * amount;
const smooth = (t) => t * t * (3 - 2 * t);
const easeInOut = (t) =>
  t < 0.5 ? 4 * t * t * t : 1 - Math.pow(-2 * t + 2, 3) / 2;
const radians = (degrees) => (degrees * Math.PI) / 180;
const degrees = (angle) => (angle * 180) / Math.PI;
const rubber = (distance) => 0.55 * (1 - Math.exp(-distance / 0.55));

/** The band between the header and the info panel where the books stand. */
function shelfBand(size, insets) {
  const landscape = size.w > size.h * 1.1;
  return {
    top: insets.top + HEADER_HEIGHT,
    bottom: landscape
      ? size.h - insets.bottom - 12
      : size.h - insets.bottom - PANEL_HEIGHT,
    left: insets.left,
    right: landscape
      ? size.w - Math.min(380, size.w * 0.42)
      : size.w - insets.right,
  };
}

function geometry(size, band, books) {
  const bandWidth = band.right - band.left;
  const bandHeight = Math.max(120, band.bottom - band.top);
  const baseH = clamp(
    Math.min(bandHeight * 0.8, (bandWidth * 0.54) / 0.69),
    150,
    560
  );
  const baseT = baseH * 0.125;
  const pullZ = baseH * 0.24;
  const pullScale = PERSPECTIVE / (PERSPECTIVE - pullZ);
  const cos = Math.cos(radians(ANGLE));
  const sin = Math.sin(radians(ANGLE));
  const dims = books.map((book) => {
    const h = baseH;
    const w = h * clamp(book.coverAspect || 0.69, 0.6, 0.78);
    const t = baseT * thicknessFactor(book);
    // Depth at which the first page covers the whole screen when opened.
    const fill = Math.max(size.h / (h - 6), size.w / (w - 3)) * 1.04;
    return {
      w,
      h,
      t,
      slot: (w * cos + t * sin) * pullScale + baseT * 0.9,
      zFill: PERSPECTIVE * (1 - 1 / fill),
    };
  });
  const floor = band.top + bandHeight / 2 + baseH / 2;
  return {
    size,
    dims,
    baseH,
    pullZ,
    floor,
    originX: band.left + bandWidth / 2,
    vanishY: floor - baseH * 1.24,
    unit: (baseT + GAP) * 1.5,
    zMid: PERSPECTIVE * (1 - 1 / 1.3),
  };
}

/**
 * Where the screen falls on a book's first page once the book has opened
 * (the end of the opening branch in `render`), as the transform of a
 * screen-sized layer inside the page.
 */
function screenFrame(geo, d) {
  const { size } = geo;
  const bookScale = PERSPECTIVE / (PERSPECTIVE - d.zFill);
  const x = (size.w / 2 - geo.originX) / bookScale;
  const y = geo.vanishY + (size.h / 2 - geo.vanishY) / bookScale;
  // The page lies just inside the front cover (see .face-page).
  const scale = PERSPECTIVE / (PERSPECTIVE - (d.zFill + d.t / 2 - 1.5));
  return {
    left: -geo.originX / scale - x + (d.w - 3) / 2,
    top: -geo.vanishY / scale - y + geo.vanishY + (d.h - 6) / 2,
    scale: 1 / scale,
  };
}

/**
 * A row of 3D books seen spine-on. One motion value (`offset`, in books)
 * drives the scroll: the book nearest to it is pulled out and turned to show
 * its cover, and `openProgress` plays the open/close transition. `shot` is
 * the cached page ({ id, page }) to show inside the book it belongs to.
 */
export default function Shelf3D({
  books,
  covers,
  catalog,
  spineStyle,
  focusId,
  onFocus,
  onOpen,
  openProgress,
  openingId,
  disabled,
  shot,
}) {
  const insets = useInsets();
  const stageRef = useRef(null);
  const rowRef = useRef(null);
  const floorRef = useRef(null);
  const [size, setSize] = useState(null);

  useLayoutEffect(() => {
    const stage = stageRef.current;
    const update = () =>
      setSize((previous) =>
        previous &&
        previous.w === stage.clientWidth &&
        previous.h === stage.clientHeight
          ? previous
          : { w: stage.clientWidth, h: stage.clientHeight }
      );
    update();
    const observer = new ResizeObserver(update);
    observer.observe(stage);
    return () => observer.disconnect();
  }, []);

  const geo = useMemo(
    () => (size ? geometry(size, shelfBand(size, insets), books) : null),
    [size, insets, books]
  );

  const startIndex = Math.max(
    0,
    books.findIndex((book) => book.id === focusId)
  );
  const offset = useMotionValue(startIndex);
  const [center, setCenter] = useState(startIndex);
  const centerRef = useRef(startIndex);
  const motionRef = useRef(null);
  const dragRef = useRef(null);
  const live = useRef(null);
  live.current = { books, geo, onFocus, onOpen, openingId, disabled };

  const render = useCallback(() => {
    const { books, geo, openingId } = live.current;
    const row = rowRef.current;
    const count = books.length;
    if (!row || !geo || !count) return;
    const o = offset.get();
    const q = openProgress.get();

    const nearest = clamp(Math.round(o), 0, count - 1);
    if (nearest !== centerRef.current) {
      centerRef.current = nearest;
      setCenter(nearest);
      live.current.onFocus(books[nearest].id);
      if (dragRef.current || motionRef.current) system.haptic();
    }

    // Each book takes a slot along the row; slots widen as a book comes into
    // focus. Positions are measured from book `k` and the camera sits between
    // `k` and `k + 1`, so motion stays continuous while slots change size.
    const { dims, size } = geo;
    const k = count > 1 ? clamp(Math.floor(o), 0, count - 2) : 0;
    const first = Math.max(0, Math.min(k, nearest - RANGE));
    const last = Math.min(count - 1, Math.max(k + 1, nearest + RANGE));
    const focus = (i) => smooth(clamp(1 - Math.abs(i - o), 0, 1));
    const slot = (i) => lerp(dims[i].t + GAP, dims[i].slot, focus(i));
    const rel = new Map([[k, 0]]);
    for (let i = k + 1; i <= last; i++)
      rel.set(i, rel.get(i - 1) + slot(i - 1) / 2 + slot(i) / 2);
    for (let i = k - 1; i >= first; i--)
      rel.set(i, rel.get(i + 1) - slot(i + 1) / 2 - slot(i) / 2);
    const camera = count > 1 ? (o - k) * rel.get(k + 1) : o * geo.unit;

    const opening =
      openingId && q > 0
        ? books.findIndex((book) => book.id === openingId)
        : -1;
    const e1 = smooth(clamp(q / 0.45, 0, 1)); // turn to face the reader
    const e2 = easeInOut(clamp((q - 0.3) / 0.7, 0, 1)); // open and zoom in
    if (floorRef.current) floorRef.current.style.opacity = String(1 - e1);

    for (const element of row.children) {
      const i = Number(element.dataset.index);
      const d = dims[i];
      if (!d || !rel.has(i)) {
        element.style.visibility = "hidden";
        continue;
      }
      element.style.visibility = "";
      const f = focus(i);
      // Lay the row out straight: `along` runs down the shelf, `depth` comes
      // toward the viewer and `facing` turns the cover toward them.
      const along = rel.get(i) - camera;
      const depth = lerp(-d.w / 2, geo.pullZ, f);
      const facing = lerp(90, ANGLE, f);
      // Then bend it onto the arc; each book turns with its place on it.
      const phi = along / ARC_RADIUS;
      const radius = ARC_RADIUS - depth;
      let x = radius * Math.sin(phi);
      let z = ARC_RADIUS - radius * Math.cos(phi);
      let turn = facing - degrees(phi);
      // Seen from above, nearer books would sink below the others: lift each
      // one until its nearest bottom corner meets the same floor line.
      const angle = radians(turn);
      const nearest =
        z +
        (d.w / 2) * Math.abs(Math.sin(angle)) +
        (d.t / 2) * Math.abs(Math.cos(angle));
      let y =
        geo.floor -
        d.h / 2 -
        ((geo.floor - geo.vanishY) * nearest) / PERSPECTIVE;
      let fade = 1;
      let shadow = 1;
      let hinge = 0;
      if (opening >= 0) {
        if (i === opening) {
          // Bring the book to the middle of the screen, facing the reader,
          // then swing the cover open and zoom until the first page fills
          // the screen.
          const target = lerp(z, geo.zMid, e1) + (d.zFill - geo.zMid) * e2;
          const scale = PERSPECTIVE / (PERSPECTIVE - target);
          x = lerp(x, (size.w / 2 - geo.originX) / scale, e1);
          y = lerp(y, geo.vanishY + (size.h / 2 - geo.vanishY) / scale, e1);
          z = target;
          turn = lerp(turn, 0, e1);
          shadow = 1 - e1;
          hinge = -165 * e2;
        } else {
          fade = 1 - e1;
          x += (i < opening ? -1 : 1) * e1 * size.w * 0.4;
        }
      }
      element.style.transform = `translate3d(${(geo.originX + x).toFixed(2)}px,${y.toFixed(2)}px,${z.toFixed(2)}px) rotateY(${turn.toFixed(3)}deg)`;
      // Light follows the turn relative to the arc, so both sides match.
      element.style.setProperty(
        "--k",
        (clamp(turn + degrees(phi), 0, 90) / 90).toFixed(3)
      );
      element.style.setProperty("--fade", fade.toFixed(3));
      element.style.setProperty("--sh", (fade * shadow).toFixed(3));
      element.style.setProperty("--open", hinge.toFixed(2) + "deg");
    }
  }, [offset, openProgress]);

  useMotionValueEvent(offset, "change", render);
  useMotionValueEvent(openProgress, "change", render);

  const scrollTo = useCallback(
    (index, velocity = 0) => {
      motionRef.current?.stop();
      const controls = animate(offset, index, {
        type: "spring",
        stiffness: 200,
        damping: 30,
        velocity,
        restDelta: 0.0005,
        restSpeed: 0.002,
      });
      motionRef.current = controls;
      controls.then(() => {
        if (motionRef.current === controls) motionRef.current = null;
      });
    },
    [offset]
  );

  // Follow focus changes from outside (imports, deletes, search, sorting).
  const idsKey = books.map((book) => book.id).join("|");
  const idsRef = useRef(idsKey);
  useLayoutEffect(() => {
    const count = books.length;
    if (!count) return;
    let index = books.findIndex((book) => book.id === focusId);
    if (idsRef.current !== idsKey) {
      idsRef.current = idsKey;
      if (index < 0) index = clamp(centerRef.current, 0, count - 1);
      motionRef.current?.stop();
      motionRef.current = null;
      centerRef.current = index;
      setCenter(index);
      offset.set(index);
      if (books[index].id !== focusId) onFocus(books[index].id);
      return;
    }
    if (index >= 0 && index !== centerRef.current && !dragRef.current)
      scrollTo(index);
  }, [idsKey, focusId]); // eslint-disable-line react-hooks/exhaustive-deps

  useLayoutEffect(render);

  const settle = () =>
    scrollTo(clamp(Math.round(offset.get()), 0, live.current.books.length - 1));

  /** The book under a pointer. Chromium's 3D hit testing misses spines at
   * some angles, so fall back to the projected boxes of their faces. */
  function bookAt(event) {
    const hit = event.target.closest?.(".book");
    if (hit) return Number(hit.dataset.index);
    const o = offset.get();
    let found = -1;
    for (const element of rowRef.current?.children || []) {
      if (element.style.visibility === "hidden") continue;
      const index = Number(element.dataset.index);
      if (found >= 0 && Math.abs(found - o) <= Math.abs(index - o)) continue;
      for (const face of element.querySelectorAll(".face-spine, .face-front")) {
        const box = face.getBoundingClientRect();
        if (
          event.clientX >= box.left &&
          event.clientX <= box.right &&
          event.clientY >= box.top &&
          event.clientY <= box.bottom
        ) {
          found = index;
          break;
        }
      }
    }
    return found;
  }

  function onPointerDown(event) {
    if (live.current.disabled || !event.isPrimary || event.button > 0) return;
    const moving =
      !!motionRef.current && Math.abs(offset.getVelocity()) > 0.4;
    motionRef.current?.stop();
    motionRef.current = null;
    dragRef.current = {
      id: event.pointerId,
      x: event.clientX,
      y: event.clientY,
      start: offset.get(),
      moved: false,
      moving,
      index: bookAt(event),
    };
    event.currentTarget.setPointerCapture?.(event.pointerId);
  }

  function onPointerMove(event) {
    const drag = dragRef.current;
    if (!drag || drag.id !== event.pointerId) return;
    if (!drag.moved) {
      const dx = event.clientX - drag.x;
      if (Math.hypot(dx, event.clientY - drag.y) < 8) return;
      drag.moved = true;
      // Start from the edge of the slop circle so the shelf does not jump.
      drag.x += Math.sign(dx) * Math.min(8, Math.abs(dx));
    }
    const { books, geo } = live.current;
    const max = books.length - 1;
    let next = drag.start - (event.clientX - drag.x) / geo.unit;
    if (next < 0) next = -rubber(-next);
    else if (next > max) next = max + rubber(next - max);
    offset.set(next);
  }

  function onPointerUp(event) {
    const drag = dragRef.current;
    if (!drag || drag.id !== event.pointerId) return;
    dragRef.current = null;
    const { books, onOpen } = live.current;
    const max = books.length - 1;
    if (!drag.moved) {
      const index = drag.index;
      if (event.type === "pointercancel" || drag.moving || index < 0) {
        settle();
      } else if (index === Math.round(offset.get())) {
        onOpen(books[index]);
      } else {
        scrollTo(index);
      }
      return;
    }
    // Motion skips animations whose keyframes match, so give the inertia the
    // snap target it is going to settle on.
    const from = offset.get();
    const velocity = clamp(offset.getVelocity(), -40, 40);
    const snap = (target) => clamp(Math.round(target), 0, max);
    const target = snap(from + velocity * 0.5);
    if (Math.abs(target - from) < 0.0005) {
      offset.set(target);
      return;
    }
    const controls = animate(offset, [from, target], {
      type: "inertia",
      velocity,
      power: 0.5,
      timeConstant: 260,
      modifyTarget: snap,
      min: 0,
      max,
      bounceStiffness: 300,
      bounceDamping: 32,
      restDelta: 0.0005,
    });
    motionRef.current = controls;
    controls.then(() => {
      if (motionRef.current === controls) motionRef.current = null;
    });
  }

  const first = Math.max(0, center - RANGE);
  const last = Math.min(books.length - 1, center + RANGE);
  const indices = [];
  if (geo) for (let i = first; i <= last; i++) indices.push(i);
  const shotIndex = shot ? books.findIndex((book) => book.id === shot.id) : -1;
  const shotFrame = useMemo(
    () => (geo && shotIndex >= 0 ? screenFrame(geo, geo.dims[shotIndex]) : null),
    [geo, shotIndex]
  );

  return (
    <div
      className="shelf-stage"
      ref={stageRef}
      style={
        geo
          ? {
              perspective: PERSPECTIVE + "px",
              perspectiveOrigin: `${geo.originX}px ${geo.vanishY}px`,
            }
          : undefined
      }
      onPointerDown={onPointerDown}
      onPointerMove={onPointerMove}
      onPointerUp={onPointerUp}
      onPointerCancel={onPointerUp}
    >
      {geo && (
        <div
          ref={floorRef}
          className="shelf-floor"
          style={{
            left: geo.originX,
            top: geo.floor,
            height: geo.baseH * 0.42,
          }}
        />
      )}
      <div className="shelf-row" ref={rowRef}>
        {indices.map((i) => (
          <BookModel
            key={books[i].id}
            book={books[i]}
            index={i}
            dims={geo.dims[i]}
            cover={covers[books[i].id]}
            catalog={catalog.get(books[i].id) ?? i}
            spineStyle={spineStyle}
            page={i === shotIndex ? shot.page : null}
            pageFrame={i === shotIndex ? shotFrame : null}
          />
        ))}
      </div>
    </div>
  );
}
