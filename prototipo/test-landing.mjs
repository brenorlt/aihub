import { pixTests } from "./test-pix.mjs";
import { createHash } from "node:crypto";
import { chromium } from "playwright";
import assert from "node:assert/strict";
import { readFile, readlink, mkdir, mkdtemp, rm } from "node:fs/promises";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { execFileSync } from "node:child_process";
const target = process.argv[2] ?? "local";
const sites = {
  local: "landing-page",
  beta: "dist/beta-publica",
  preview: "dist/pre-lancamento",
  release: "dist/lancamento",
};
assert(Object.hasOwn(sites, target));
const index = process.env.ORBIT_TEST_URL
  ? new URL(process.env.ORBIT_TEST_URL)
  : new URL("../" + sites[target] + "/index.html", import.meta.url);
const b = await chromium.launch();
const root = await mkdtemp(join(tmpdir(), "aihub-package-"));
try {
  const p = await b.newPage({ viewport: { width: 1360, height: 920 } });
  p.setDefaultTimeout(5000);
  const errors = [];
  p.on("pageerror", (err) => errors.push(err.message));
  p.on("requestfailed", (req) => {
    // Chromium hands download navigation off to the download manager. We verify its bytes below.
    const reason = req.failure()?.errorText;
    if (
      target !== "preview" &&
      /\.(zip|dmg)$/.test(req.url()) &&
      reason === "net::ERR_ABORTED"
    )
      return;
    errors.push([req.url().split("/").pop(), reason]);
  });
  await p.goto(index.href);
  assert.deepEqual(
    await p.evaluate(() =>
      Array.from(document.links)
        .filter((a) => a.hash && !document.getElementById(a.hash.slice(1)))
        .map((a) => a.hash),
    ),
    [],
  );
  for (const selector of [".intro .platforms", "#download .platforms"]) {
    assert.match(
      await p.locator(selector).innerText(),
      /Windows e Linux em desenvolvimento/,
    );
  }
  await p.locator("footer a[href='#privacidade']").click();
  await p.locator("dialog[open]").waitFor();
  await p.keyboard.press("Escape");
  await p.waitForFunction(
    () => !location.hash && !document.querySelector("dialog").open,
  );
  await p.evaluate(() => document.fonts.ready);
  const initial = await p.locator("html").getAttribute("data-mode");
  await p.locator("#appearance").click();
  const mode = await p.locator("html").getAttribute("data-mode");
  assert.notEqual(mode, initial);
  await p.locator("#screen").evaluate((img) => img.decode());
  await p.reload();
  assert.equal(await p.locator("html").getAttribute("data-mode"), mode);
  assert.equal(
    await p.locator("#screen").getAttribute("src"),
    "assets/aihub-" + mode + ".png",
  );
  await p.locator("#screen").evaluate((img) => img.decode());
  await p.locator("#appearance").click();
  await p.locator("#screen").evaluate((img) => img.decode());
  await p.locator('[data-view="summary"]').click();
  for (const _ of [0, 1]) {
    const theme = await p.locator("html").getAttribute("data-mode");
    const path = "assets/summary-" + theme + ".png";
    assert.equal(await p.locator("#screen").getAttribute("src"), path);
    assert.equal(await p.locator("#preview").getAttribute("href"), path);
    await p.locator("#screen").evaluate((img) => img.decode());
    await p.locator("#appearance").click();
    await p.locator("#screen").evaluate((img) => img.decode());
  }
  await p.locator('[data-view="aihub"]').click();
  await p.locator("#screen").evaluate((img) => img.decode());
  assert(
    (await p.locator(".intro").innerText()).includes("Gratuito para macOS"),
  );
  await p.locator('#nav a[href="#apoio"]').click();
  assert(p.url().endsWith("#apoio"));
  assert((await p.locator("#apoio").innerText()).includes("pagar um café"));
  if (!(await p.evaluate(() => window.aihubOffer))) {
    assert(
      (await p.locator("#support-status").innerText()).includes(
        "ainda não está disponível",
      ),
    );
    assert(!(await p.locator("#pix").isVisible()));
  }
  await p.locator(".actions a[href='#exemplo']").click();
  await p.locator('[data-choice="92"]').click();
  assert((await p.locator("#result").innerText()).includes("R$ 92"));
  await p.locator("#again").click();
  await p.locator('[data-choice="80"]').click();
  assert((await p.locator("#result").innerText()).includes("R$ 80"));
  const app = join(root, "AIHub.app");
  if (target === "preview") {
    assert.equal(await p.locator("[download], a[href$='.zip']").count(), 0);
    assert.match(
      await p.locator("#download").innerText(),
      /preparando o download/,
    );
    assert.equal(
      await p.locator("#pix").isVisible(),
      !!(await p.evaluate(() => window.aihubOffer)),
    );
  } else {
    const [d] = await Promise.all([
      p.waitForEvent("download"),
      p.locator("#downloadMac").click(),
    ]);
    const beta = target !== "release";
    const zip = join(root, beta ? "AIHub.dmg" : "AIHub.zip");
    await d.saveAs(zip);
    const href = await p.locator("#downloadMac").getAttribute("href");
    const data = await readFile(zip);
    const local = new URL("../" + sites[target] + "/", import.meta.url);
    assert(data.equals(await readFile(new URL(href, local))));
    if (beta) {
      assert.match(href, /^assets\/AIHub-.*\.dmg$/);
      assert.match(await p.locator(".intro").innerText(), /Beta pública/);
      assert.match(
        await p.locator("#build-note").innerText(),
        /assinatura local/,
      );
      assert(
        (await p.locator("#feedback a").getAttribute("href")).startsWith(
          "mailto:brenotolentino.dev@gmail.com?",
        ),
      );
      await p.locator("#gatekeeper summary").click();
      assert.match(
        await p.locator("#gatekeeper").innerText(),
        /Abrir Mesmo Assim/,
      );
      await p.locator("#integrity summary").click();
      const sum = createHash("sha256").update(data).digest("hex");
      assert.equal(await p.locator("#sha256").textContent(), sum);
      assert.equal(
        await p.locator("#integrity a").getAttribute("href"),
        href + ".sha256",
      );
      const checksum = await readFile(new URL(href + ".sha256", local), "utf8");
      assert.equal(checksum.trim(), sum + "  " + href.split("/").pop());
      await p.locator("#verify-dmg").setInputFiles(zip);
      await p.waitForFunction(() =>
        document
          .querySelector("#verify-status")
          .textContent.includes("confirmado"),
      );
      await p
        .locator("#verify-dmg")
        .setInputFiles({
          name: "bad.dmg",
          mimeType: "application/octet-stream",
          buffer: Buffer.from("bad"),
        });
      await p.waitForFunction(() =>
        document
          .querySelector("#verify-status")
          .textContent.includes("Não instale"),
      );
      const mount = join(root, "mount");
      await mkdir(mount);
      execFileSync("hdiutil", ["verify", "-quiet", zip]);
      execFileSync("hdiutil", [
        "attach",
        "-quiet",
        "-readonly",
        "-nobrowse",
        "-noautoopen",
        "-mountpoint",
        mount,
        zip,
      ]);
      try {
        assert.equal(
          await readlink(join(mount, "Applications")),
          "/Applications",
        );
        execFileSync("ditto", [join(mount, "AIHub.app"), app]);
      } finally {
        execFileSync("hdiutil", ["detach", "-quiet", mount]);
      }
      assert.equal(
        execFileSync("plutil", [
          "-extract",
          "AIHubChannel",
          "raw",
          "-o",
          "-",
          join(app, "Contents/Info.plist"),
        ])
          .toString()
          .trim(),
        "beta",
      );
    }
    if (target === "release") {
      const checksum = await p.locator("#build-note a").getAttribute("href");
      assert.equal(checksum, href + ".sha256");
      const expected = await readFile(new URL(checksum, index), "utf8");
      assert.equal(
        expected.trim(),
        createHash("sha256").update(data).digest("hex") +
          "  " +
          href.split("/").pop(),
      );
    }
    if (!beta) execFileSync("ditto", ["-x", "-k", zip, root]);
    const version = execFileSync("/usr/libexec/PlistBuddy", [
      "-c",
      "Print :CFBundleShortVersionString",
      join(app, "Contents/Info.plist"),
    ])
      .toString()
      .trim()
      .split(".")
      .slice(0, 2)
      .join(".");
    assert((await p.locator("#downloadMac").innerText()).includes(version));
    execFileSync("codesign", ["--verify", "--strict", app]);
    console.log(
      execFileSync(join(app, "Contents/MacOS/AIHub"), [
        "--self-test",
      ]).toString(),
    );
    if (target === "release")
      execFileSync("syspolicy_check", ["distribution", app]);
  }
  await p.setViewportSize({ width: 390, height: 844 });
  await p.locator("#menu").click();
  await p.keyboard.press("Escape");
  assert.equal(await p.locator("#menu").getAttribute("aria-expanded"), "false");
  await p.locator("#menu").click();
  await p.locator('#nav a[href="#duvidas"]').click();
  assert(p.url().endsWith("#duvidas"));
  assert(!(await p.locator("#nav").isVisible()));
  await p.locator("summary").first().click();
  assert(await p.locator("details p").first().isVisible());
  for (const width of [320, 360, 390, 768, 900, 1440]) {
    await p.setViewportSize({ width, height: 820 });
    assert(
      await p.evaluate(
        () => document.documentElement.scrollWidth <= innerWidth,
      ),
    );
  }
  await p.locator("summary").filter({ hasText: "Windows e Linux" }).click();
  assert(
    await p
      .locator("details[open]")
      .filter({ hasText: "em desenvolvimento" })
      .isVisible(),
  );
  assert.deepEqual(errors, []);
  if (target !== "preview") await pixTests(p, root, app);
  console.log("Landing OK · " + target);
} finally {
  await b.close();
  await rm(root, { recursive: true, force: true });
}
