// Tira uma captura de cada tela do painel a 1280 px de largura (2x),
// o mesmo tamanho das páginas do canvas de design, para comparar lado a lado.
//
// Uso: npm run build && npm run capturas
// Precisa do Playwright com o Chromium (npx playwright install chromium).
// As imagens vão para painel/capturas/ (fora do git).
import { spawn } from "node:child_process";
import { mkdir } from "node:fs/promises";
import { createRequire } from "node:module";
import { fileURLToPath } from "node:url";

const require = createRequire(import.meta.url);
const { chromium } = require("playwright");

const telas = {
  AdminLogin: "/entrar",
  AdminPainel: "/",
  AdminSOS: "/ocorrencias",
  AdminPeregrinos: "/peregrinos",
  AdminCertificados: "/certificados",
  AdminAvisos: "/avisos",
  AdminPontos: "/pontos",
};

const porta = 4319;
// Caminho fixo do Vite do projeto, em vez de procurar "npx" no PATH.
const vite = fileURLToPath(
  new URL("../node_modules/vite/bin/vite.js", import.meta.url),
);
const servidor = spawn(
  process.execPath,
  [vite, "preview", "--port", String(porta), "--strictPort"],
  { stdio: "ignore" },
);

try {
  await esperarServidor(`http://localhost:${porta}/`);
  await mkdir("capturas", { recursive: true });
  const navegador = await chromium.launch();
  const pagina = await navegador.newPage({
    viewport: { width: 1280, height: 820 },
    deviceScaleFactor: 2,
  });
  for (const [nome, caminho] of Object.entries(telas)) {
    await pagina.goto(`http://localhost:${porta}${caminho}`);
    await pagina.evaluate(() => document.fonts.ready);
    await pagina.screenshot({ path: `capturas/${nome}.png`, fullPage: true });
    console.log(`capturas/${nome}.png`);
  }
  await navegador.close();
} finally {
  servidor.kill();
}

async function esperarServidor(url) {
  for (let i = 0; i < 50; i++) {
    try {
      await fetch(url);
      return;
    } catch {
      await new Promise((r) => setTimeout(r, 200));
    }
  }
  throw new Error(`O servidor não respondeu em ${url}`);
}
