// Usage: node shoot.mjs <spec.json>   spec: [{ "url", "file", "login"?: {user, pass}, "after"?, "full"?: bool, "delay"?: ms }]
// Each page gets a fresh browser context and one retry; a failed page is reported and the rest still run.
import { chromium } from "playwright";
import { readFileSync } from "node:fs";

const specs = JSON.parse(readFileSync(process.argv[2], "utf8"));
const browser = await chromium.launch();
let failed = 0;

async function shoot(s) {
  const ctx = await browser.newContext({ viewport: { width: 1600, height: 1000 } });
  try {
    const page = await ctx.newPage();
    await page.goto(s.url, { waitUntil: "domcontentloaded", timeout: 90000 });
    if (s.login) {
      // Local Artifactory UI: the admin password was generated in this run and lives in .local/ (gitignored).
      await page.waitForSelector("input[name=username]", { state: "attached", timeout: 180000 });
      await page.waitForTimeout(5000);
      await page.locator("input[name=username]").first().fill(s.login.user);
      await page.locator("input[name=password]").first().fill(s.login.pass);
      await page.keyboard.press("Enter");
      await page.waitForTimeout(8000);
      if (s.after) await page.goto(s.after, { waitUntil: "domcontentloaded", timeout: 90000 });
    }
    await page.waitForTimeout(s.delay ?? 4000);
    await page.screenshot({ path: s.file, fullPage: !!s.full });
    console.log("saved", s.file);
  } finally {
    await ctx.close();
  }
}

for (const s of specs) {
  try { await shoot(s); }
  catch (e) {
    console.log("retry", s.file, e.message.split("\n")[0]);
    try { await shoot(s); } catch (e2) { failed++; console.log("FAILED", s.file, e2.message.split("\n")[0]); }
  }
}
await browser.close();
process.exit(failed ? 1 : 0);
