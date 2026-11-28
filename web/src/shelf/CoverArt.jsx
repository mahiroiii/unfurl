import { bookTitle, designFor } from "../covers.js";

/**
 * The front cover: the book's own image when it has one, otherwise the
 * generated catalogue design (number, ink panel with title, serial code).
 * Sizes are in container units, so it scales from thumbnails to the shelf.
 */
export function CoverArt({ book, cover, catalog }) {
  if (cover) {
    return (
      <img className="cover-img" src={cover} alt="" draggable={false} />
    );
  }
  const design = designFor(book, catalog);
  return (
    <div className="cover-frame">
      <div
        className="cover-design"
        style={{ "--ink": design.ink, "--paper": design.paper }}
      >
        <div className="cd-top">
          <span>{design.code}</span>
          <span>{book.format}</span>
        </div>
        <div className="cd-panel">
          <strong className="cd-title">{bookTitle(book)}</strong>
          {book.author && <span className="cd-author">{book.author}</span>}
        </div>
        <div className="cd-bottom">
          <span>{design.serial}</span>
          <i aria-hidden="true" />
        </div>
      </div>
    </div>
  );
}

/** The first page revealed when a book opens; also the reader's placeholder. */
export function TitlePage({ title, author, style }) {
  return (
    <div className="cover-frame" style={style}>
      <div className="title-page">
        <span className="tp-rule" aria-hidden="true" />
        <strong className="tp-title">{title}</strong>
        {author && <span className="tp-author">{author}</span>}
      </div>
    </div>
  );
}
