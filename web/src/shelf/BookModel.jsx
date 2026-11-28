import { memo } from "react";
import { bookTitle, designFor, spineTint } from "../covers.js";
import { PageShot } from "../reader/PageShot.jsx";
import { CoverArt, TitlePage } from "./CoverArt.jsx";

/** Reading progress drawn as the small circle at the foot of the spine. */
function ProgressRing({ value }) {
  const radius = 5;
  const length = 2 * Math.PI * radius;
  const done = value >= 0.995;
  return (
    <svg className="spine-ring" viewBox="0 0 14 14" aria-hidden="true">
      <circle className="ring-track" cx="7" cy="7" r={radius} />
      {value > 0.002 && !done && (
        <circle
          className="ring-fill"
          cx="7"
          cy="7"
          r={radius}
          strokeDasharray={`${(length * value).toFixed(2)} ${length.toFixed(2)}`}
          transform="rotate(-90 7 7)"
        />
      )}
      {done && <circle className="ring-done" cx="7" cy="7" r="2.6" />}
    </svg>
  );
}

/**
 * One book as a CSS 3D cuboid. Its pose (position, rotation, cover hinge,
 * fade) is written straight to the element by the shelf on every frame, so
 * this component only renders when the book itself changes. With a cached
 * `page`, the first page shows where reading stopped instead of the title.
 */
const BookModel = memo(function BookModel({
  book,
  index,
  dims,
  cover,
  catalog,
  spineStyle,
  page,
  pageFrame,
}) {
  const title = bookTitle(book);
  const design = designFor(book, catalog);
  const tint = spineStyle === "tint" ? spineTint(book.tint) : null;
  const style = {
    "--w": dims.w.toFixed(1) + "px",
    "--h": dims.h.toFixed(1) + "px",
    "--t": dims.t.toFixed(1) + "px",
    "--spine-font": Math.min(17, dims.t * 0.36).toFixed(1) + "px",
  };
  if (tint) {
    style["--spine-paper"] = tint.paper;
    style["--spine-ink"] = tint.text;
    style["--spine-muted"] = tint.muted;
  }
  return (
    <div className="book" data-index={index} data-id={book.id} style={style}>
      <div className="book-shadow" />
      <div className="face face-back" />
      <div className="face face-top" />
      <div className="face face-edge" />
      <div className="face face-page">
        {page && pageFrame ? (
          <PageShot book={book} page={page} frame={pageFrame} />
        ) : (
          <TitlePage title={title} author={book.author} />
        )}
      </div>
      <div className="face face-spine">
        <span className="spine-no">N{design.number}</span>
        <span className="spine-rule" />
        <span className="spine-title">{title}</span>
        {book.author && <span className="spine-author">{book.author}</span>}
        <ProgressRing value={book.progress || 0} />
      </div>
      <div className="book-cover">
        <div className="face face-front">
          <CoverArt book={book} cover={cover} catalog={catalog} />
          <i className="gloss" />
        </div>
        <div className="face face-inside" />
      </div>
    </div>
  );
});

export default BookModel;
