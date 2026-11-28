import { motion } from "motion/react";
import { useTranslation } from "react-i18next";
import { bookTitle } from "../covers.js";
import { CoverArt } from "./CoverArt.jsx";
import { progressLabel } from "./BookPanel.jsx";

/** Flat cover grid, the alternative to the 3D shelf for large libraries. */
export default function Grid({ books, covers, catalog, onOpen, onMore, style }) {
  const { t, i18n } = useTranslation();
  return (
    <motion.div className="grid-scroll" style={style}>
      <div className="grid">
        {books.map((book) => (
          <button
            type="button"
            key={book.id}
            className="grid-item"
            onClick={() => onOpen(book)}
            onContextMenu={(event) => {
              event.preventDefault();
              onMore(book);
            }}
          >
            <span className="grid-cover">
              <CoverArt
                book={book}
                cover={covers[book.id]}
                catalog={catalog.get(book.id) ?? 0}
              />
              <i className="gloss" />
            </span>
            <span className="grid-title">{bookTitle(book)}</span>
            <span className="grid-meta">
              {progressLabel(t, i18n.language, book.progress || 0)}
            </span>
          </button>
        ))}
      </div>
    </motion.div>
  );
}
