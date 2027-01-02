import "./styles.css";
import { getHealthState, type HealthState } from "./health";
import {
  clearLanguage,
  isLanguageCode,
  loadLanguage,
  saveLanguage,
  type LanguageCode,
  type LanguageStorage,
} from "./language";

const appContainer = document.querySelector<HTMLDivElement>("#app");
if (appContainer === null) {
  throw new Error("Phrase Match could not find its page container.");
}
const app: HTMLDivElement = appContainer;

function browserStorage(): LanguageStorage | null {
  try {
    return window.localStorage;
  } catch {
    return null;
  }
}

const storage = browserStorage();
let language: LanguageCode | null = loadLanguage(storage);
let healthState: HealthState = "up";

const languageOptions = [
  { value: "en", label: "English" },
  { value: "de", label: "Deutsch" },
  { value: "ru", label: "Русский" },
] as const;

function statusText(state: HealthState): string {
  switch (state) {
    case "database_down":
      return "The database is not running.";
    case "server_down":
      return "The server is not running.";
    case "up":
      return "";
  }
}

function render(): void {
  const question = language === null
    ? "Language of explanations"
    : "Base language";
  const explanation = language === null
    ? "Choose the language of explanations."
    : "Phrase lookup is coming next.";
  const options = languageOptions
    .map(
      ({ value, label }) =>
        `<option value="${value}">${label}</option>`,
    )
    .join("");

  app.innerHTML = `
    <main class="app">
      <h1>Phrase Match</h1>
      <p id="status" class="status" role="status" aria-live="polite">${statusText(healthState)}</p>
      <section class="language-panel">
        <h2 id="language-title">${question}</h2>
        <p>${explanation}</p>
        <label for="base-language">Base language</label>
        <select id="base-language" name="base-language">
          <option value="">Choose a language</option>
          ${options}
        </select>
      </section>
    </main>
  `;

  const selector = document.querySelector<HTMLSelectElement>("#base-language");
  if (selector === null) {
    throw new Error("Phrase Match could not find the language selector.");
  }
  selector.value = language ?? "";
  selector.addEventListener("change", () => {
    if (isLanguageCode(selector.value)) {
      language = selector.value;
      saveLanguage(storage, language);
    } else {
      language = null;
      clearLanguage(storage);
    }
    render();
  });
}

function updateHealth(state: HealthState): void {
  healthState = state;
  const status = document.querySelector<HTMLParagraphElement>("#status");
  if (status !== null) {
    status.textContent = statusText(state);
  }
}

async function pollHealth(): Promise<void> {
  const controller = new AbortController();
  const timeout = window.setTimeout(() => controller.abort(), 2_000);
  const nextState = await getHealthState(controller.signal);
  window.clearTimeout(timeout);
  updateHealth(nextState);
  window.setTimeout(() => void pollHealth(), 1_000);
}

render();
void pollHealth();
