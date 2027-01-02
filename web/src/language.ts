import type { components } from "./generated/api";

export type LanguageCode = components["schemas"]["LanguageCode"];

export const LANGUAGE_STORAGE_KEY = "phrase-match.base-language";

const languageCodes: readonly LanguageCode[] = ["en", "de", "ru"];

export interface LanguageStorage {
  getItem(key: string): string | null;
  setItem(key: string, value: string): void;
  removeItem(key: string): void;
}

export function isLanguageCode(value: unknown): value is LanguageCode {
  return typeof value === "string" && languageCodes.includes(value as LanguageCode);
}

export function loadLanguage(storage: LanguageStorage | null): LanguageCode | null {
  if (storage === null) {
    return null;
  }
  try {
    const value = storage.getItem(LANGUAGE_STORAGE_KEY);
    return isLanguageCode(value) ? value : null;
  } catch {
    return null;
  }
}

export function saveLanguage(
  storage: LanguageStorage | null,
  language: LanguageCode,
): void {
  if (storage === null) {
    return;
  }
  try {
    storage.setItem(LANGUAGE_STORAGE_KEY, language);
  } catch {
    // The in-memory selection remains usable when storage is blocked.
  }
}

export function clearLanguage(storage: LanguageStorage | null): void {
  if (storage === null) {
    return;
  }
  try {
    storage.removeItem(LANGUAGE_STORAGE_KEY);
  } catch {
    // The in-memory selection remains usable when storage is blocked.
  }
}
