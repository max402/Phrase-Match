import { describe, expect, it } from "vitest";
import {
  clearLanguage,
  isLanguageCode,
  LANGUAGE_STORAGE_KEY,
  loadLanguage,
  saveLanguage,
  type LanguageStorage,
} from "../src/language";

function storageWith(initial: string | null = null): LanguageStorage & { value: string | null } {
  return {
    value: initial,
    getItem(key: string): string | null {
      return key === LANGUAGE_STORAGE_KEY ? this.value : null;
    },
    setItem(key: string, value: string): void {
      if (key === LANGUAGE_STORAGE_KEY) {
        this.value = value;
      }
    },
    removeItem(key: string): void {
      if (key === LANGUAGE_STORAGE_KEY) {
        this.value = null;
      }
    },
  };
}

describe("base language storage", () => {
  it("accepts only the contract language codes", () => {
    expect(isLanguageCode("en")).toBe(true);
    expect(isLanguageCode("de")).toBe(true);
    expect(isLanguageCode("ru")).toBe(true);
    expect(isLanguageCode("fr")).toBe(false);
    expect(isLanguageCode(null)).toBe(false);
  });

  it("loads, changes, and clears a saved language", () => {
    const storage = storageWith();
    saveLanguage(storage, "de");
    expect(loadLanguage(storage)).toBe("de");
    saveLanguage(storage, "ru");
    expect(loadLanguage(storage)).toBe("ru");
    clearLanguage(storage);
    expect(loadLanguage(storage)).toBeNull();
  });

  it("ignores an invalid stored value", () => {
    expect(loadLanguage(storageWith("fr"))).toBeNull();
  });

  it("keeps working when browser storage throws", () => {
    const storage: LanguageStorage = {
      getItem: () => {
        throw new DOMException("Storage is blocked", "SecurityError");
      },
      setItem: () => {
        throw new DOMException("Storage is blocked", "SecurityError");
      },
      removeItem: () => {
        throw new DOMException("Storage is blocked", "SecurityError");
      },
    };
    expect(loadLanguage(storage)).toBeNull();
    expect(() => saveLanguage(storage, "de")).not.toThrow();
    expect(() => clearLanguage(storage)).not.toThrow();
  });
});
