import { expect, test } from "@playwright/test";
import { compose, LocalServer } from "./localServer";

const server = new LocalServer();

test.describe.configure({ mode: "serial" });

test.beforeAll(async () => {
  await compose(["up", "-d", "postgres"]);
  await server.start();
});

test.afterAll(async () => {
  await server.stop();
  await compose(["start", "postgres"]);
});

test("test_base_language_is_asked_remembered_and_changeable", async ({ page }) => {
  await page.goto("/");
  await expect(page.getByRole("heading", { name: "Phrase Match" })).toBeVisible();
  await expect(page.getByText("Language of explanations", { exact: true })).toBeVisible();
  await expect(page.getByLabel("Base language")).toHaveValue("");

  await page.getByLabel("Base language").selectOption("de");
  await expect(page.getByLabel("Base language")).toHaveValue("de");
  await expect(page.getByText("Phrase lookup is coming next.", { exact: true })).toBeVisible();
  await page.reload();
  await expect(page.getByLabel("Base language")).toHaveValue("de");
  await expect(page.getByText("Language of explanations", { exact: true })).toHaveCount(0);

  await page.getByLabel("Base language").selectOption("ru");
  await page.reload();
  await expect(page.getByLabel("Base language")).toHaveValue("ru");

  await page.evaluate(() => {
    localStorage.setItem("phrase-match.base-language", "fr");
  });
  await page.reload();
  await expect(page.getByLabel("Base language")).toHaveValue("");
  await expect(page.getByText("Language of explanations", { exact: true })).toBeVisible();
  await expect(page.locator("input, textarea, button, select[disabled]")).toHaveCount(0);
});

test("test_page_fits_phone_width", async ({ page }) => {
  await page.setViewportSize({ width: 360, height: 740 });
  await page.goto("/");

  const checkLayout = async (): Promise<void> => {
    const dimensions = await page.evaluate(() => ({
      clientWidth: document.documentElement.clientWidth,
      scrollWidth: document.documentElement.scrollWidth,
    }));
    expect(dimensions.scrollWidth).toBeLessThanOrEqual(dimensions.clientWidth);
    const control = page.getByLabel("Base language");
    const box = await control.boundingBox();
    expect(box).not.toBeNull();
    expect(box?.height).toBeGreaterThanOrEqual(44);
  };

  await checkLayout();
  await page.getByLabel("Base language").selectOption("en");
  await checkLayout();
});

test("test_page_reports_server_and_database_down", async ({ page }) => {
  await page.goto("/");
  await page.getByLabel("Base language").selectOption("de");
  await expect(page.locator("#status")).toHaveText("");

  await compose(["stop", "postgres"]);
  await expect(page.getByText("The database is not running.", { exact: true })).toBeVisible();
  await compose(["start", "postgres"]);
  await expect(page.locator("#status")).toHaveText("");
  await expect(page.getByLabel("Base language")).toHaveValue("de");

  await server.stop();
  await expect(page.getByText("The server is not running.", { exact: true })).toBeVisible();
  await server.start();
  await expect(page.locator("#status")).toHaveText("");
  await expect(page.getByLabel("Base language")).toHaveValue("de");

  await compose(["stop", "postgres"]);
  await page.reload();
  await expect(page.getByText("The database is not running.", { exact: true })).toBeVisible();
  await expect(page.getByLabel("Base language")).toHaveValue("de");
});
