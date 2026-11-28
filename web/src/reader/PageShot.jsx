// The page a book was left on, as a picture Android takes while reading.
// When the book opens again the picture stands in for the page until the
// engine has laid the real one out, so opening skips the loading state.
import { useEffect, useState } from "react";
import { useTranslation } from "react-i18next";
import { bookTitle } from "../covers.js";
import { formatPercent, formatTime } from "../format.js";
import { isNative } from "../native.js";
import { themeById, useSettings } from "../settings.js";
import { TitlePage } from "../shelf/CoverArt.jsx";

/** Room above and below the page for the chapter and page lines. */
export function readerPads(insets) {
  return {
    top: Math.round(insets.top) + 34,
    bottom: Math.round(insets.bottom) + 34,
  };
}

/** Everything that changes how a page is drawn; a picture taken under a
 * different look or screen size is not reused. */
export function pageLook(settings, insets) {
  const theme = themeById(settings.theme);
  const pads = readerPads(insets);
  return JSON.stringify([
    theme.bg,
    theme.fg,
    settings.fontSize,
    settings.lineHeight,
    settings.letterSpacing,
    settings.paraSpacing,
    settings.fontFamily,
    settings.justify,
    settings.indent,
    settings.bold,
    settings.margin,
    settings.readerMode,
    pads.top,
    pads.bottom,
    innerWidth,
    innerHeight,
    devicePixelRatio,
  ]);
}

export function savedPosition(id) {
  try {
    return JSON.parse(localStorage.getItem("position/" + id)) || null;
  } catch {
    return null;
  }
}

/** A reading position without the time it was saved. */
export const positionKey = (position) =>
  position ? JSON.stringify({ ...position, timestamp: undefined }) : "";

/** The book's cached page, if it still shows where the book will open. */
export function cachedPage(book, look) {
  const page = book?.page;
  if (!page?.v || page.look !== look) return null;
  return page.at === positionKey(savedPosition(book.id)) ? page : null;
}

/** The current time, updated as each minute turns. */
function useClock(language) {
  const [now, setNow] = useState(() => Date.now());
  useEffect(() => {
    let timer = 0;
    const schedule = () => {
      timer = setTimeout(() => {
        setNow(Date.now());
        schedule();
      }, 60050 - (Date.now() % 60000));
    };
    schedule();
    return () => clearTimeout(timer);
  }, []);
  return formatTime(now, language);
}

/** The chapter line above the page and the page line below it. */
export function Strips({ chapter, page, total, percentage }) {
  const { i18n } = useTranslation();
  const settings = useSettings();
  const clock = useClock(i18n.language);
  return (
    <>
      <div className="rd-strip rd-strip-top" aria-hidden="true">
        <span className="rd-strip-text">{chapter}</span>
        {isNative && settings.immersive && <span>{clock}</span>}
      </div>
      <div className="rd-strip rd-strip-bottom" aria-hidden="true">
        <span>{total > 1 ? `${page} / ${total}` : ""}</span>
        <span>{formatPercent(percentage, i18n.language, 1)}</span>
      </div>
    </>
  );
}

/**
 * The cached page laid out as the reader shows it: the picture between the
 * chapter and page lines. `frame` places this screen-sized layer on a book's
 * first page in the 3D shelf.
 */
export function PageShot({ book, page, frame, sync }) {
  const settings = useSettings();
  const [failed, setFailed] = useState(null);
  // The system may have cleared the picture from its cache.
  if (failed === page.v)
    return <TitlePage title={bookTitle(book)} author={book.author} />;
  const theme = themeById(settings.theme);
  return (
    <div
      className="page-shot"
      style={{
        width: page.w,
        height: page.h,
        transform:
          frame &&
          `translate(${frame.left}px, ${frame.top}px) scale(${frame.scale})`,
        "--paper": theme.bg,
        "--ink": theme.fg,
        "--sub": theme.sub,
        "--pad-x": settings.margin + "px",
      }}
    >
      <img
        src={`/page-cache/${encodeURIComponent(book.id)}.jpg?v=${page.v}`}
        alt=""
        draggable={false}
        decoding={sync ? "sync" : "async"}
        style={{ top: page.top, height: page.h - page.top - page.bottom }}
        onError={() => setFailed(page.v)}
      />
      <Strips
        chapter={page.chapter || bookTitle(book)}
        page={page.page}
        total={page.total}
        percentage={page.percentage}
      />
    </div>
  );
}
