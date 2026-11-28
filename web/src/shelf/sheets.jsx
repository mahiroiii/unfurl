import { BookOpen, Check, Pencil, Trash2 } from "lucide-react";
import { AnimatePresence, motion } from "motion/react";
import { useEffect, useState } from "react";
import { useTranslation } from "react-i18next";
import { bookTitle, originalTitle } from "../covers.js";
import { formatDate, formatPercent, formatSize } from "../format.js";
import { useBack } from "../native.js";
import { setSettings, useSettings } from "../settings.js";
import { Field, Segmented } from "../ui/controls.jsx";
import { Sheet } from "../ui/Sheet.jsx";
import { CoverArt } from "./CoverArt.jsx";

export function LibrarySheet({ open, onClose }) {
  const { t } = useTranslation();
  const settings = useSettings();
  return (
    <Sheet open={open} onClose={onClose} label={t("Settings")}>
      <div className="sheet-body">
        <h2 className="sheet-title">{t("Settings")}</h2>
        <Field label={t("Appearance")}>
          <Segmented
            label={t("Appearance")}
            value={settings.appearance}
            onChange={(appearance) => setSettings({ appearance })}
            options={[
              { value: "system", label: t("Follow system") },
              { value: "light", label: t("Light appearance") },
              { value: "dark", label: t("Dark appearance") },
            ]}
          />
        </Field>
        <Field label={t("Shelf style")}>
          <Segmented
            label={t("Shelf style")}
            value={settings.shelfStyle}
            onChange={(shelfStyle) => setSettings({ shelfStyle })}
            options={[
              { value: "shelf", label: t("3D shelf") },
              { value: "grid", label: t("Grid") },
            ]}
          />
        </Field>
        <Field label={t("Spine style")}>
          <Segmented
            label={t("Spine style")}
            value={settings.spineStyle}
            onChange={(spineStyle) => setSettings({ spineStyle })}
            options={[
              { value: "paper", label: t("Minimal") },
              { value: "tint", label: t("Cover colors") },
            ]}
          />
        </Field>
        <Field label={t("Sort")}>
          <Segmented
            label={t("Sort")}
            value={settings.sort}
            onChange={(sort) => setSettings({ sort })}
            options={[
              { value: "recent", label: t("Recently read") },
              { value: "added", label: t("Recently added") },
              { value: "title", label: t("Title") },
            ]}
          />
        </Field>
        <p className="sheet-foot">
          {t("Unfurl")} · {t("Version")} 2.0
          <br />
          {t("Reading engine from Koodo Reader, licensed under AGPL-3.0")}
        </p>
      </div>
    </Sheet>
  );
}

/** Details of one book, with reading and removal actions. */
export function BookSheet({
  book,
  cover,
  catalog,
  onClose,
  onOpen,
  onDelete,
  onRename,
}) {
  const { t, i18n } = useTranslation();
  const [shown, setShown] = useState(book);
  const [confirming, setConfirming] = useState(false);
  // The title being edited, or null.
  const [draft, setDraft] = useState(null);
  useEffect(() => {
    if (book) setShown(book);
    setConfirming(false);
    setDraft(null);
  }, [book]);
  useBack(draft !== null, () => setDraft(null));
  const language = i18n.language;
  const editing = draft !== null;
  return (
    <Sheet open={!!book} onClose={onClose} label={t("Details")}>
      {shown && (
        <div className="sheet-body">
          <div className="bs-head">
            <span className="bs-cover">
              <CoverArt book={shown} cover={cover} catalog={catalog} />
              <i className="gloss" />
            </span>
            <div className="bs-titles">
              {editing ? (
                <form
                  id="bs-rename"
                  className="bs-rename"
                  onSubmit={(event) => {
                    event.preventDefault();
                    onRename(shown, draft);
                    setDraft(null);
                  }}
                >
                  <input
                    value={draft}
                    onChange={(event) => setDraft(event.target.value)}
                    placeholder={originalTitle(shown)}
                    aria-label={t("Title")}
                    maxLength={200}
                    enterKeyHint="done"
                    autoFocus
                  />
                  <p className="bs-hint">
                    {t("Leave empty to use the original title")}
                  </p>
                </form>
              ) : (
                <div className="bs-title-row">
                  <h2>{bookTitle(shown)}</h2>
                  <button
                    type="button"
                    className="icon-btn ghost bs-edit"
                    aria-label={t("Edit title")}
                    onClick={() => {
                      setConfirming(false);
                      setDraft(bookTitle(shown));
                    }}
                  >
                    <Pencil size={17} />
                  </button>
                </div>
              )}
              {shown.author && !editing && <p>{shown.author}</p>}
            </div>
          </div>
          {!editing && (
            <dl className="bs-details">
              <div>
                <dt>{t("Format")}</dt>
                <dd>{shown.format}</dd>
              </div>
              <div>
                <dt>{t("Size")}</dt>
                <dd>{formatSize(shown.size, language)}</dd>
              </div>
              {shown.publisher && (
                <div>
                  <dt>{t("Publisher")}</dt>
                  <dd>{shown.publisher}</dd>
                </div>
              )}
              <div>
                <dt>{t("Added on")}</dt>
                <dd>{formatDate(shown.added || Date.now(), language)}</dd>
              </div>
              {shown.lastRead && (
                <div>
                  <dt>{t("Last read")}</dt>
                  <dd>{formatDate(shown.lastRead, language)}</dd>
                </div>
              )}
              <div>
                <dt>{t("Progress")}</dt>
                <dd>{formatPercent(shown.progress || 0, language, 1)}</dd>
              </div>
            </dl>
          )}
          <AnimatePresence mode="wait" initial={false}>
            {editing ? (
              <motion.div
                key="rename"
                className="bs-actions"
                initial={{ opacity: 0, y: 8 }}
                animate={{ opacity: 1, y: 0 }}
                exit={{ opacity: 0, y: -4 }}
                transition={{ duration: 0.18 }}
              >
                <button
                  type="button"
                  className="btn btn-secondary"
                  onClick={() => setDraft(null)}
                >
                  {t("Cancel")}
                </button>
                <button type="submit" form="bs-rename" className="btn btn-primary">
                  <Check size={18} />
                  {t("Save")}
                </button>
              </motion.div>
            ) : confirming ? (
              <motion.div
                key="confirm"
                className="bs-confirm"
                initial={{ opacity: 0, y: 8 }}
                animate={{ opacity: 1, y: 0 }}
                exit={{ opacity: 0, y: -4 }}
                transition={{ duration: 0.18 }}
              >
                <p>
                  {t("Remove this book and its reading progress from this device?")}
                </p>
                <div className="bs-actions">
                  <button
                    type="button"
                    className="btn btn-secondary"
                    onClick={() => setConfirming(false)}
                  >
                    {t("Cancel")}
                  </button>
                  <button
                    type="button"
                    className="btn btn-danger"
                    onClick={() => onDelete(shown)}
                  >
                    <Trash2 size={18} />
                    {t("Delete")}
                  </button>
                </div>
              </motion.div>
            ) : (
              <motion.div
                key="actions"
                className="bs-actions"
                initial={{ opacity: 0, y: 8 }}
                animate={{ opacity: 1, y: 0 }}
                exit={{ opacity: 0, y: -4 }}
                transition={{ duration: 0.18 }}
              >
                <button
                  type="button"
                  className="btn btn-secondary btn-quiet-danger"
                  onClick={() => setConfirming(true)}
                >
                  <Trash2 size={18} />
                  {t("Delete")}
                </button>
                <button
                  type="button"
                  className="btn btn-primary"
                  onClick={() => onOpen(shown)}
                >
                  <BookOpen size={18} />
                  {t((shown.progress || 0) > 0 ? "Continue reading" : "Start reading")}
                </button>
              </motion.div>
            )}
          </AnimatePresence>
        </div>
      )}
    </Sheet>
  );
}
