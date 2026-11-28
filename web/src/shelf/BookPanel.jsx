import { BookOpen, Ellipsis } from "lucide-react";
import { AnimatePresence, motion } from "motion/react";
import { useTranslation } from "react-i18next";
import { bookTitle, designFor } from "../covers.js";
import { formatPercent } from "../format.js";

export function progressLabel(t, language, progress) {
  if (progress >= 0.995) return t("Finished");
  if (progress > 0)
    return t("Read {{percent}}", {
      percent: formatPercent(progress, language),
    });
  return t("Not started");
}

/** Title, author and progress of the book that is pulled out of the shelf. */
export default function BookPanel({ book, catalog, onOpen, onMore, style }) {
  const { t, i18n } = useTranslation();
  const progress = book.progress || 0;
  const design = designFor(book, catalog);
  return (
    <motion.section className="lib-panel" style={style}>
      <AnimatePresence mode="popLayout" initial={false}>
        <motion.div
          key={book.id}
          className="panel-body"
          initial={{ opacity: 0, y: 12 }}
          animate={{ opacity: 1, y: 0 }}
          exit={{ opacity: 0, y: -8 }}
          transition={{ duration: 0.24, ease: [0.22, 1, 0.36, 1] }}
        >
          <div className="panel-kicker">
            <span>{design.code}</span>
            <span>{book.format}</span>
          </div>
          <h2 className="panel-title">{bookTitle(book)}</h2>
          <p className="panel-author">{book.author || " "}</p>
          <div className="panel-progress">
            <span className="bar">
              <i style={{ transform: `scaleX(${Math.min(1, progress)})` }} />
            </span>
            <span>{progressLabel(t, i18n.language, progress)}</span>
          </div>
        </motion.div>
      </AnimatePresence>
      <div className="panel-actions">
        <button
          type="button"
          className="btn btn-primary"
          onClick={() => onOpen(book)}
        >
          <BookOpen size={19} strokeWidth={2} />
          {t(progress > 0 ? "Continue reading" : "Start reading")}
        </button>
        <button
          type="button"
          className="btn-round"
          onClick={() => onMore(book)}
          aria-label={t("More")}
        >
          <Ellipsis size={20} />
        </button>
      </div>
    </motion.section>
  );
}
