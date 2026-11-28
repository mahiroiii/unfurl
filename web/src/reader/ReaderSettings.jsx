import { AArrowDown, AArrowUp, Plus, Sun, SunDim, X } from "lucide-react";
import { useRef } from "react";
import { useTranslation } from "react-i18next";
import { linearToLevel } from "../brightness.js";
import { isNative, system } from "../native.js";
import {
  fontChoices,
  readerThemes,
  setSettings,
  useSettings,
} from "../settings.js";
import { Field, Range, Segmented, SliderRow, Switch } from "../ui/controls.jsx";
import { Sheet } from "../ui/Sheet.jsx";

const curlAvailable = !isNative || system.curlSupported();

/** Reading appearance; every change previews live on the page behind it. */
export default function ReaderSettings({
  open,
  onClose,
  fonts,
  onAddFont,
  onRemoveFont,
}) {
  const { t } = useTranslation();
  const settings = useSettings();
  const picker = useRef(null);
  const automatic = settings.brightnessLevel < 0;
  // While following the system the slider sits where the screen already is,
  // so taking it over does not make the screen jump.
  const systemLight = automatic ? system.systemBrightness() : -1;
  const systemLevel = systemLight >= 0 ? linearToLevel(systemLight) : 0.5;
  return (
    <Sheet
      open={open}
      onClose={onClose}
      dim={false}
      label={t("Reading settings")}
      className="reader-sheet"
    >
      <div className="sheet-body">
        <div className="themes" role="radiogroup" aria-label={t("Theme")}>
          {readerThemes.map((theme) => (
            <button
              key={theme.id}
              type="button"
              role="radio"
              aria-checked={settings.theme === theme.id}
              className="swatch"
              style={{ "--sw-bg": theme.bg, "--sw-fg": theme.fg }}
              onClick={() =>
                setSettings({
                  theme: theme.id,
                  [theme.dark ? "nightTheme" : "dayTheme"]: theme.id,
                })
              }
            >
              <span className="swatch-chip">Aa</span>
              <span className="swatch-name">{t(theme.name)}</span>
            </button>
          ))}
        </div>

        {isNative && (
          <div className="row row-brightness">
            <SunDim size={18} aria-hidden="true" />
            <Range
              label={t("Brightness")}
              min={0}
              max={1}
              step={0.01}
              value={automatic ? systemLevel : settings.brightnessLevel}
              onChange={(brightnessLevel) => setSettings({ brightnessLevel })}
            />
            <Sun size={20} aria-hidden="true" />
            <button
              type="button"
              className={"chip" + (automatic ? " on" : "")}
              aria-pressed={automatic}
              onClick={() =>
                setSettings({ brightnessLevel: automatic ? systemLevel : -1 })
              }
            >
              {t("Follow system brightness")}
            </button>
          </div>
        )}

        <div className="row row-font-size">
          <span className="row-label">{t("Font size")}</span>
          <div className="stepper">
            <button
              type="button"
              aria-label={t("Font size") + " −"}
              onClick={() =>
                setSettings({ fontSize: Math.max(12, settings.fontSize - 1) })
              }
            >
              <AArrowDown size={20} />
            </button>
            <output>{settings.fontSize}</output>
            <button
              type="button"
              aria-label={t("Font size") + " +"}
              onClick={() =>
                setSettings({ fontSize: Math.min(36, settings.fontSize + 1) })
              }
            >
              <AArrowUp size={20} />
            </button>
          </div>
        </div>

        <Field label={t("Typeface")}>
          <div className="chips">
            {fontChoices.map((font) => (
              <button
                key={font.id}
                type="button"
                className={"chip" + (settings.fontFamily === font.id ? " on" : "")}
                style={{ fontFamily: font.stack || undefined }}
                onClick={() => setSettings({ fontFamily: font.id })}
              >
                {t(font.label)}
              </button>
            ))}
            {fonts.map((font) => {
              const id = "custom:" + font.name;
              const selected = settings.fontFamily === id;
              return (
                <span key={id} className={"chip chip-custom" + (selected ? " on" : "")}>
                  <button
                    type="button"
                    style={{ fontFamily: `"${font.name}"` }}
                    onClick={() => setSettings({ fontFamily: id })}
                  >
                    {font.name}
                  </button>
                  {selected && (
                    <button
                      type="button"
                      className="chip-x"
                      aria-label={t("Remove font")}
                      onClick={() => onRemoveFont(font.name)}
                    >
                      <X size={14} />
                    </button>
                  )}
                </span>
              );
            })}
            <button
              type="button"
              className="chip chip-add"
              onClick={() => picker.current?.click()}
            >
              <Plus size={15} />
              {t("Add font")}
            </button>
            <input
              ref={picker}
              type="file"
              hidden
              accept=".ttf,.otf,.woff,.woff2"
              onChange={(event) => {
                const file = event.target.files?.[0];
                event.target.value = "";
                if (file) onAddFont(file);
              }}
            />
          </div>
        </Field>

        <Field label={t("Spacing")}>
          <SliderRow
            label={t("Line height")}
            min={1.2}
            max={2.6}
            step={0.05}
            value={settings.lineHeight}
            format={(value) => value.toFixed(2)}
            onChange={(lineHeight) => setSettings({ lineHeight })}
          />
          <SliderRow
            label={t("Paragraph spacing")}
            min={0}
            max={30}
            step={1}
            value={settings.paraSpacing}
            onChange={(paraSpacing) => setSettings({ paraSpacing })}
          />
          <SliderRow
            label={t("Letter spacing")}
            min={0}
            max={4}
            step={0.5}
            value={settings.letterSpacing}
            onChange={(letterSpacing) => setSettings({ letterSpacing })}
          />
          <SliderRow
            label={t("Margin")}
            min={8}
            max={64}
            step={2}
            value={settings.margin}
            onChange={(margin) => setSettings({ margin })}
          />
        </Field>

        <Field label={t("Page")}>
          <Switch
            label={t("First-line indent")}
            checked={settings.indent}
            onChange={(indent) => setSettings({ indent })}
          />
          <Switch
            label={t("Justify")}
            checked={settings.justify}
            onChange={(justify) => setSettings({ justify })}
          />
          <Switch
            label={t("Bold")}
            checked={settings.bold}
            onChange={(bold) => setSettings({ bold })}
          />
        </Field>

        <Field label={t("Page turning animation")}>
          <Segmented
            label={t("Page turning animation")}
            value={settings.animation}
            onChange={(animation) => setSettings({ animation })}
            options={[
              { value: "none", label: t("None") },
              { value: "sliding", label: t("Smooth") },
              { value: "overlay", label: t("Overlay") },
              { value: "mimical", label: t("Curl"), disabled: !curlAvailable },
            ]}
          />
          {!curlAvailable && (
            <p className="field-hint">{t("Requires Android 10 or later")}</p>
          )}
        </Field>

        <Field label={t("Reading mode")}>
          <Segmented
            label={t("Reading mode")}
            value={settings.readerMode}
            onChange={(readerMode) => setSettings({ readerMode })}
            options={[
              { value: "paged", label: t("Paged") },
              { value: "scroll", label: t("Scrolling") },
            ]}
          />
        </Field>

        {isNative && (
          <Field label={t("Reading")}>
            <Switch
              label={t("Volume keys turn pages")}
              checked={settings.volumeKeys}
              onChange={(volumeKeys) => setSettings({ volumeKeys })}
            />
            <Switch
              label={t("Keep screen on")}
              checked={settings.keepAwake}
              onChange={(keepAwake) => setSettings({ keepAwake })}
            />
            <Switch
              label={t("Hide status bar")}
              checked={settings.immersive}
              onChange={(immersive) => setSettings({ immersive })}
            />
          </Field>
        )}
      </div>
    </Sheet>
  );
}
