import i18n from "i18next";
import { initReactI18next } from "react-i18next";

export async function setupI18n() {
  const resources = await (await fetch("/languages.json")).json();
  const language = navigator.language || "en";
  await i18n.use(initReactI18next).init({
    resources,
    lng: /^zh\b/i.test(language)
      ? /TW|HK|Hant|MO/i.test(language)
        ? "zh-TW"
        : "zh-CN"
      : language,
    fallbackLng: "en",
    interpolation: { escapeValue: false },
  });
  document.documentElement.lang = i18n.resolvedLanguage || "en";
  return i18n;
}

export default i18n;
