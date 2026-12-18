import { chromium } from "playwright";
const browser = await chromium.launch();
const p = await browser.newPage({ viewport: { width: 1440, height: 980 } });
p.on("pageerror", console.log);
p.on("console", (m) => console.log(m.text().slice(0, 150)));
await p.goto(new URL("dist/index.html", import.meta.url).href);
await p.waitForTimeout(300);
const snap = async (name) =>
  await p.screenshot({ path: "/tmp/" + name + ".png" });
await snap("home");
await p.getByText("Ver decisão", { exact: true }).click({ timeout: 2000 });
await snap("dec");
await p.keyboard.press("Escape");
await p.setViewportSize({ width: 390, height: 850 });
await snap("mob");
await browser.close();
