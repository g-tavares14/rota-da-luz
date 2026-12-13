import { expect, it } from "vitest";
import { rota } from "./exemplo";
import { pontos } from "./pontos";
import { etapas, mapa } from "./visaoGeral";

it("mantém os mesmos nove carimbos no mapa e na lista, na ordem do percurso", () => {
  expect(mapa.cidades.map((c) => c.nome)).toEqual(rota.cidades);
  expect(pontos.map((p) => p.cidade)).toEqual(rota.cidades);
  expect(pontos.map((p) => p.numero)).toEqual([1, 2, 3, 4, 5, 6, 7, 8, 9]);
  expect(
    pontos.filter((p) => p.situacao.tom !== "ok").map((p) => p.cidade),
  ).toEqual(["Redenção da Serra", "Roseira"]);
});

it("Roseira tem carimbo sem criar uma oitava etapa nem alterar os destinatários dos avisos", () => {
  expect(etapas.map((e) => [e.de, e.ate, e.peregrinos, e.sos ?? 0])).toEqual([
    ["Mogi das Cruzes", "Guararema", 22, 0],
    ["Guararema", "Santa Branca", 18, 0],
    ["Santa Branca", "Paraibuna", 25, 0],
    ["Paraibuna", "Redenção da Serra", 21, 1],
    ["Redenção da Serra", "Taubaté", 17, 0],
    ["Taubaté", "Pindamonhangaba", 14, 0],
    ["Pindamonhangaba", "Aparecida", 11, 0],
  ]);
});
