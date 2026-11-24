import { describe, expect, it } from "vitest";
import { contraste, cores } from "./cores";

describe("paleta Sol", () => {
  // Pares de texto e fundo que aparecem nas telas do painel.
  const paresAAA: [string, string, string][] = [
    ["tinta no branco", cores.tinta, cores.branco],
    ["tinta no papel", cores.tinta, cores.papel],
    ["grafite no branco", cores.grafite, cores.branco],
    ["grafite no papel", cores.grafite, cores.papel],
    ["tinta no amarelo", cores.tinta, cores.amareloLuz],
    ["tinta no laranja", cores.tinta, cores.laranja],
    ["azul no branco", cores.azulRota, cores.branco],
    ["branco na tinta", cores.branco, cores.tinta],
    ["cinza do menu na tinta", cores.cinzaMenu, cores.tinta],
  ];

  it.each(paresAAA)("%s passa no AAA (7:1)", (_, texto, fundo) => {
    expect(contraste(texto, fundo)).toBeGreaterThanOrEqual(7);
  });

  it("branco no vermelho do SOS passa no AA para texto grande e negrito", () => {
    expect(contraste(cores.branco, cores.vermelhoSos)).toBeGreaterThanOrEqual(
      4.5,
    );
  });

  it("calcula o contraste máximo entre preto e branco", () => {
    expect(contraste("#000000", "#FFFFFF")).toBeCloseTo(21, 5);
  });
});
