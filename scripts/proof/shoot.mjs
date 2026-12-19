// Usage: node shoot.mjs <spec.json>   spec: [{ "url", "file", "waitFor"?, "login"?: {user, pass}, "full"?: bool, "delay"?: ms }]
import { chromium } from "playwright";
import { readFileSync } from "node:fs";

const specs = JSON.parse(readFileSync(process.argv[2], "utf8"));
const browser = await chromium.launch();
const page = await browser.newPage({ viewport: { width: 1600, height: 1000 } });
for (const s of specs) {
  await page.goto(s.url, { waitUntil: "domcontentloaded", timeout: 90000 });
  if (s.login) {
    // Local Artifactory UI: the admin password was generated in this run and lives in .local/ (gitignored).
    await page.locator("#username, input[name=username]").first().fill(s.login.user);
    await page.locator("#password, input[name=password]").first().fill(s.login.pass);
    await page.keyboard.press("Enter");
    if (s.after) await page.goto(s.after, { waitUntil: "domcontentloaded", timeout: 90000 });
  }
  if (s.waitFor) await page.waitForSelector(s.waitFor, { timeout: 90000 }).catch(() => {});
  await page.waitForTimeout(s.delay ?? 4000);
  await page.screenshot({ path: s.file, fullPage: !!s.full });
  console.log("saved", s.file);
}
await browser.close();
