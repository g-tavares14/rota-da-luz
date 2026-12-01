import { screen } from "@testing-library/react";
import { describe, expect, it } from "vitest";
import { abrirEm } from "../testes/renderizar";

describe("página não encontrada", () => {
  it("um endereço que não existe abre dentro do painel, com o SOS à mão", () => {
    abrirEm("/nao-existe");
    expect(
      screen.getByRole("heading", { level: 1, name: "Página não encontrada" }),
    ).toBeInTheDocument();
    expect(
      screen.getByText("Esta página chega nas próximas entregas."),
    ).toBeInTheDocument();
    expect(
      screen.getByRole("link", { name: /Abrir ocorrência/ }),
    ).toBeInTheDocument();
  });
});
