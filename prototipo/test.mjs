import { chromium } from "playwright";
import assert from "node:assert/strict";
const browser = await chromium.launch();
const p = await browser.newPage({ viewport: { width: 1280, height: 860 } });
const errors = [];
p.on("pageerror", (e) => errors.push(e));
p.setDefaultTimeout(2400);
const click = (t) => p.getByText(t, { exact: true }).first().click();
const exists = (t) => p.getByText(t, { exact: true }).first().waitFor();
const esc = () => p.keyboard.press("Escape");
const snap = (n) => p.screenshot({ path: "/tmp/" + n + ".png" });
try {
  await p.goto(new URL("dist/index.html", import.meta.url).href);
  await click("Ver decisão");
  await click("Retomar em Codex");
  await exists("Sessão simulada");
  await esc();
  await click("Marcar como tratada");
  await exists("2 decisões pendentes");
  await p.reload();
  await exists("2 decisões pendentes");
  await click("Adiar");
  await click("Em uma hora");
  await exists("1 decisão pendente");
  await p.locator("nav button").nth(1).click();
  await click("Adiadas (1)");
  await click("Aprovar nova estrutura de permissões");
  await click("Reativar");
  await click("Tratadas (1)");
  await click("Definir regra de reembolso parcial");
  await click("Reabrir");
  await click("Pendentes (3)");
  await click("Definir regra de reembolso parcial");
  await click("Separar pedidos");
  await click("Pendentes (4)");
  await click("Desfazer");
  await exists("Pendentes (3)");
  await p.locator("nav button").nth(2).click();
  await snap("proj");
  await click("Conversas");
  await click("Escrever cenários de teste");
  await p.getByLabel("Editar objetivo").click();
  await p.locator("dialog input").fill("Objetivo novo");
  await click("Salvar");
  await exists("Objetivo novo");
  await esc();
  await p.locator("nav button").nth(3).click();
  await snap("rep");
  await click("Revisar e copiar");
  await exists("Copiar Markdown");
  await esc();
  await p.getByLabel("Data", { exact: true }).selectOption("2026-12-16");
  await exists("Autenticação por link");
  await p.keyboard.press("Control+k");
  await p.locator("dialog input").fill("parcelas");
  await click("Validar parcelas no checkout");
  await exists("1 teste falhou");
  await esc();
  await esc();
  await click("Demonstração");
  await click("Simular primeiro acesso");
  await p.locator("dialog input").first().uncheck();
  await click("Continuar");
  await click("Importar exemplos");
  await exists("Dados parciais");
  await click("Dados parciais");
  await click("Reconectar");
  await esc();
  await exists("3 decisões pendentes");
  for (const width of [1440, 1200, 1024, 900, 768, 390, 360]) {
    await p.setViewportSize({ width, height: 800 });
    for (let i = 0; i < 4; i++) {
      if (width <= 900) await p.getByLabel("Alternar navegação").click();
      await p.locator("nav button").nth(i).click();
      assert(
        await p.evaluate(
          () => document.documentElement.scrollWidth <= innerWidth,
        ),
        width + "/" + i,
      );
    }
  }
  assert.deepEqual(errors, []);
  console.log("ok");
} finally {
  await browser.close();
}
