import { chromium } from "playwright";
import assert from "node:assert/strict";
const b = await chromium.launch();
const p = await b.newPage({ viewport: { width: 1440, height: 960 } });
p.setDefaultTimeout(3000);
const snap = async (n) => {
  await p.evaluate(() => document.fonts.ready);
  await p.screenshot({ path: "/tmp/" + n + ".png" });
};
try {
  await p.goto(new URL("dist/index.html", import.meta.url).href);
  for (const name of ["light", "dark"]) {
    if (name === "dark") await p.getByLabel("Ativar modo escuro").click();
    await p.mouse.move(0, 0);
    await p.waitForTimeout(200);
    await snap(name);
    const ratios = await p.evaluate(() => {
      const lum = (c) =>
        c
          .match(/[0-9]+/g)
          .slice(0, 3)
          .map((n) => n / 255)
          .map((n) => (n < 0.04045 ? n / 12.92 : ((n + 0.055) / 1.055) ** 2.4))
          .reduce((sum, n, i) => sum + n * [0.2126, 0.7152, 0.0722][i], 0);
      return [
        ".primary",
        ".nav.active",
        ".link",
        ".tag.good",
        ".tag.bad",
        ".tag.warn",
        "h1",
        ".event small",
      ].map((sel) => {
        let el = document.querySelector(sel);
        const a = lum(getComputedStyle(el).color);
        while (getComputedStyle(el).backgroundColor === "rgba(0, 0, 0, 0)")
          el = el.parentElement;
        const b = lum(getComputedStyle(el).backgroundColor);
        return (Math.max(a, b) + 0.05) / (Math.min(a, b) + 0.05);
      });
    });
    console.log(name, Math.min(...ratios));
    assert(ratios.every((x) => x >= 4.5));
    await p.reload();
    assert.equal(
      await p.evaluate(() => document.documentElement.dataset.mode),
      name,
    );
    await p.getByText("Ver decisão", { exact: true }).click();
    await snap("panel" + name);
    await p.keyboard.press("Escape");
    for (const width of [1440, 1280, 1100, 930, 768, 390, 360]) {
      await p.setViewportSize({ width, height: 850 });
      for (let i = 0; i < 4; i++) {
        if (width <= 900) await p.getByLabel("Alternar navegação").click();
        await p.locator("nav button").nth(i).click();
        assert(
          await p.evaluate(
            () => document.documentElement.scrollWidth <= innerWidth,
          ),
          name + " overflow " + width + "/" + i,
        );
      }
    }
    await p.setViewportSize({ width: 1440, height: 960 });
    await p.locator("nav button").first().click();
  }
} finally {
  await b.close();
}
