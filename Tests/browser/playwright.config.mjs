import { fileURLToPath } from "node:url";
import { defineConfig } from "@playwright/test";

const baseURL = "http://127.0.0.1:4173/site/";
const executablePath = process.env.NCRB_CHROMIUM_PATH;

export default defineConfig({
  testDir: ".",
  timeout: 150_000,
  expect: { timeout: 12_000 },
  use: {
    baseURL,
    browserName: "chromium",
    launchOptions: executablePath ? { executablePath } : {},
  },
  webServer: {
    cwd: fileURLToPath(new URL("../../", import.meta.url)),
    command: "python3 -m http.server 4173 --bind 127.0.0.1 --directory Result",
    url: baseURL,
  },
});
