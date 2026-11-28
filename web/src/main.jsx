import "@fontsource-variable/inter/wght.css";
import "@fontsource/jetbrains-mono/latin-500.css";
import "./styles/app.css";
import { createRoot } from "react-dom/client";
import App from "./app.jsx";
import { setupI18n } from "./i18n.js";

setupI18n().then(() => {
  createRoot(document.getElementById("root")).render(<App />);
});
