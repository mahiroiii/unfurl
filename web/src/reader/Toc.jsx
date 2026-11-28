import { useEffect, useRef } from "react";
import { useTranslation } from "react-i18next";
import { formatPercent } from "../format.js";
import { CoverArt } from "../shelf/CoverArt.jsx";
import { Sheet } from "../ui/Sheet.jsx";

/** Table of contents drawer with the current chapter scrolled into view. */
export default function Toc({
  open,
  onClose,
  book,
  cover,
  catalog,
  title,
  chapters,
  current,
  percentage,
  onJump,
}) {
  const { t, i18n } = useTranslation();
  const list = useRef(null);
  useEffect(() => {
    if (!open) return undefined;
    const id = requestAnimationFrame(() => {
      list.current
        ?.querySelector('[aria-current="true"]')
        ?.scrollIntoView({ block: "center" });
    });
    return () => cancelAnimationFrame(id);
  }, [open]);
  return (
    <Sheet open={open} onClose={onClose} side="left" label={t("Content")} className="toc">
      <header className="toc-head">
        <span className="toc-cover">
          <CoverArt book={book} cover={cover} catalog={catalog} />
        </span>
        <div className="toc-titles">
          <h2>{title}</h2>
          {book.author && <p>{book.author}</p>}
          <span className="toc-progress">
            {formatPercent(percentage, i18n.language, 1)}
          </span>
        </div>
      </header>
      <ol className="toc-list" ref={list}>
        {chapters.map((chapter, index) => (
          <li key={index}>
            <button
              type="button"
              aria-current={index === current}
              style={{
                paddingInlineStart: 22 + Math.min(chapter.level || 0, 4) * 14,
              }}
              onClick={() => onJump(index)}
            >
              {chapter.label || String(index + 1)}
            </button>
          </li>
        ))}
      </ol>
    </Sheet>
  );
}
