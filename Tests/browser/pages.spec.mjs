import { readFile } from "node:fs/promises";
import { expect, test } from "@playwright/test";

test("the exported report and dashboard work under a Pages-style path", async ({ page }) => {
  await page.goto("./");
  await expect(page.getByRole("heading", { name: "Reported cases & victim profiles" })).toBeVisible();
  await expect(page.locator(".metric-card strong")).toHaveText(["31,516", "31,982", "1,017", "3.18%"]);

  await page.goto("app/");
  let dashboard;
  await expect.poll(async () => {
    // ShinyLive hosts the dashboard in a frame after WebR initializes.
    for (const frame of page.frames()) {
      const heading = frame.getByRole("heading", { name: "Reported cases & victim profiles" });
      if (await heading.isVisible()) {
        dashboard = frame;
        return true;
      }
    }
    return false;
  }, { timeout: 100_000, message: "ShinyLive should start the dashboard" }).toBe(true);

  const totals = dashboard.locator("#metrics dd");
  await expect(totals).toHaveText(["31,516", "31,982", "1,017", "3.18%"]);
  const chart = dashboard.locator("#ranking img");
  await expect(chart).toBeVisible();
  await expect.poll(() => chart.evaluate((image) => image.naturalWidth)).toBeGreaterThan(0);

  await dashboard.getByRole("tab", { name: "Age profile" }).click();
  const ages = dashboard.getByRole("table", { name: "Victim counts and shares by age group" });
  await expect(ages.getByRole("rowheader")).toHaveCount(8);
  const ageBand = ages.getByRole("row").filter({ hasText: "18-<30" }).getByRole("cell");
  await expect(ageBand).toHaveText(["21,063", "65.86%"]);

  await dashboard.getByLabel("Jurisdiction type").selectOption("Union territories");
  await expect(dashboard.locator("#selection_note")).toContainText("Showing 8 of 36 jurisdictions");
  await expect(totals.first()).toHaveText("1,616");
  await expect(ageBand).toHaveText(["1,138", "70.42%"]);

  const [download] = await Promise.all([
    page.waitForEvent("download", { timeout: 12_000 }),
    dashboard.getByRole("button", { name: "Download selected data" }).click({ timeout: 12_000 }),
  ]);
  expect(download.suggestedFilename()).toBe("ncrb-2022-selected-jurisdictions.csv");
  const csv = await readFile(await download.path(), "utf8");
  const rows = csv.replace(/^\uFEFF/, "").trimEnd().split(/\r?\n/);
  expect(rows).toHaveLength(9);
  expect(rows[0]).toMatch(/^state_ut,cases_reported,total_victims,/);
  expect(rows.some((row) => row.startsWith("Delhi,"))).toBe(true);
  expect(rows.some((row) => row.startsWith("Rajasthan,"))).toBe(false);
});
