import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { readFile, writeFile } from "node:fs/promises";
import { join } from "node:path";
import { fileURLToPath } from "node:url";

// Test only. Reserved domain, never a public destination.
function fixture({ initiation = "", amount = "", type = "01" } = {}) {
  const field = (tag, value) =>
    tag + String(Buffer.byteLength(value)).padStart(2, "0") + value;
  const account =
    field("00", "br.gov.bcb.pix") + field(type, "teste@orbit.invalid");
  const body =
    "000201" +
    initiation +
    field("26", account) +
    "520400005303986" +
    amount +
    "5802BR" +
    field("59", "ORBIT TESTE") +
    field("60", "FORTALEZA") +
    "62070503***6304";
  let crc = 65535;
  for (const byte of Buffer.from(body)) {
    crc ^= byte << 8;
    for (let i = 0; i < 8; ++i)
      crc = ((crc << 1) ^ (crc & 32768 ? 4129 : 0)) & 65535;
  }
  return body + crc.toString(16).padStart(4, "0").toUpperCase();
}

export async function pixTests(p, root, app) {
  const bundled = JSON.parse(
    await readFile(join(app, "Contents/Resources/Pix.json"), "utf8"),
  );
  const configured = (
    await readFile(new URL("../macos/Pix.txt", import.meta.url), "utf8")
  ).trim();
  assert(
    (bundled?.code ?? "") === configured,
    "Pix do pacote diverge de Pix.txt",
  );
  const site = await p.evaluate(() => window.aihubOffer);
  assert(
    site?.code === bundled?.code && site?.png === bundled?.png,
    "Pix do site diverge do pacote",
  );
  const tool = join(root, "generate-pix");
  const input = join(root, "test.txt");
  const json = join(root, "test.json");
  execFileSync("swiftc", [
    fileURLToPath(new URL("../macos/Tools/PixAssets.swift", import.meta.url)),
    "-o",
    tool,
  ]);
  async function generate(code) {
    await writeFile(input, code + "\n");
    execFileSync(tool, [input, json], { stdio: "pipe" });
    return JSON.parse(await readFile(json, "utf8"));
  }
  assert.equal(await generate(""), null);
  for (const invalid of [
    "https://example.org",
    fixture().slice(0, -1),
    fixture().replace("TESTE", "FALSO"),
    fixture({ initiation: "010212" }),
    fixture({ amount: "540510.00" }),
    fixture({ amount: "54010" }),
    fixture({ type: "25" }),
  ])
    await assert.rejects(generate(invalid), /Pix inválido/);
  const code = fixture({ initiation: "010211" });
  assert.equal((await generate(fixture())).code, fixture());
  const pix = await generate(code);
  assert.equal(pix.code, code);
  // Decode the generated pixels independently and compare with Copia e Cola.
  await writeFile(
    join(root, "scan.swift"),
    [
      "import CoreImage",
      "let image = CIImage(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1]))!",
      "let reader = CIDetector(ofType: CIDetectorTypeQRCode, context: nil, options: [CIDetectorAccuracy: CIDetectorAccuracyHigh])!",
      "let qr = reader.features(in: image).first as? CIQRCodeFeature",
      'print(qr?.messageString ?? "")',
    ].join("\n"),
  );
  const scan = join(root, "scan");
  execFileSync("swiftc", [join(root, "scan.swift"), "-o", scan]);
  function assertReadable(png, expected = code) {
    assert(
      execFileSync(scan, [png]).toString().trim() === expected,
      "Leitura do QR diverge do Pix Copia e Cola",
    );
  }
  const png = join(root, "pix.png");
  await writeFile(png, Buffer.from(pix.png, "base64"));
  assertReadable(png);

  if (configured) {
    await p.locator("#pix-qr").waitFor();
    for (const width of [1440, 390]) {
      await p.setViewportSize({ width, height: 844 });
      await p.locator("#appearance").click();
      await p.locator("#apoio").screenshot({ path: png });
      assertReadable(png, configured);
    }
    await p.evaluate(() =>
      Object.defineProperty(navigator, "clipboard", {
        value: {
          writeText: async (value) => {
            window.copied = value;
          },
        },
      }),
    );
    await p.locator("#copy-pix").click();
    assert(
      (await p.evaluate(() => window.copied)) === configured,
      "Cópia do Pix incorreta",
    );
  }

  // Replace the public asset only inside this browser. Never touch the user's clipboard.
  for (const offer of [
    null,
    { url: "https://example.org" },
    { code, png: "invalid" },
    pix,
  ]) {
    await p.route("**/assets/offer.js", (route) =>
      route.fulfill({
        body: "window.aihubOffer = " + JSON.stringify(offer),
        contentType: "application/javascript",
      }),
    );
    await p.reload();
    assert.equal(await p.locator("#pix").isVisible(), offer === pix);
    assert.equal(await p.locator("#support-status").isVisible(), offer !== pix);
    assert(await p.locator("#downloadMac").isVisible());
    await p.unroute("**/assets/offer.js");
  }
  for (const width of [1440, 390, 320]) {
    await p.setViewportSize({ width, height: 844 });
    await p.locator("#appearance").click();
    assert(
      await p.evaluate(
        () => document.documentElement.scrollWidth <= innerWidth,
      ),
    );
    assert(
      await p.locator("#pix-qr").evaluate((img) => img.naturalWidth > 200),
    );
    const screenshot = join(root, "pix-" + width + ".png");
    await p.locator("#apoio").screenshot({ path: screenshot });
    assertReadable(screenshot);
  }
  await p.evaluate(() =>
    Object.defineProperty(navigator, "clipboard", {
      configurable: true,
      value: {
        writeText: async (value) => {
          window.copied = value;
        },
      },
    }),
  );
  await p.locator("#copy-pix").click();
  assert.equal(await p.evaluate(() => window.copied), code);
  assert.match(await p.locator("#copy-pix").innerText(), /Código copiado/);
  await p.evaluate(() =>
    Object.defineProperty(navigator, "clipboard", { value: undefined }),
  );
  await p.locator("#copy-pix").click();
  assert.equal(await p.locator("#pix-code").inputValue(), code);
  assert(await p.locator("#pix-code").isVisible());
}
