import { screen } from "@testing-library/react";
import { describe, expect, it } from "vitest";
import { abrirEm } from "../testes/renderizar";

describe("faixa do SOS", () => {
  it("leva para a ocorrência aberta", async () => {
    const { usuario } = abrirEm("/avisos");
    const faixa = screen.getByRole("link", {
      name: /Ana Paula Ribeiro · Etapa 4, km 14,6 · há 8 min/,
    });
    expect(faixa).toHaveAccessibleName(/Abrir ocorrência/);
    await usuario.click(faixa);
    expect(screen.getByRole("link", { name: /Ocorrências/ })).toHaveAttribute(
      "aria-current",
      "page",
    );
  });
});
