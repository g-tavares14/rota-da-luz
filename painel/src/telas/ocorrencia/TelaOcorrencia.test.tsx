import { screen, within } from "@testing-library/react";
import { describe, expect, it, vi } from "vitest";
import { abrirEm } from "../../testes/renderizar";

describe("ocorrência SOS", () => {
  it("mostra quem apertou, onde e quem está cuidando", () => {
    abrirEm("/ocorrencias");
    expect(
      screen.getByRole("heading", { level: 1, name: "Ana Paula Ribeiro" }),
    ).toBeInTheDocument();
    expect(screen.getByText("SOS ativo · há 8 min")).toBeInTheDocument();
    expect(
      screen.getByText("Com Carla Mendes desde 14:35"),
    ).toBeInTheDocument();
  });

  it("tem os botões de ligar com os números certos", () => {
    abrirEm("/ocorrencias");
    const tel = (nome: RegExp) =>
      screen.getByRole("link", { name: nome }).getAttribute("href");
    expect(tel(/Ligar para Ana/)).toBe("tel:+5512991234567");
    expect(tel(/193 Bombeiros/)).toBe("tel:193");
    expect(tel(/192 SAMU/)).toBe("tel:192");
    expect(tel(/190 Polícia/)).toBe("tel:190");
    expect(tel(/Ligar para o Marcos/)).toBe("tel:+5512998765432");
  });

  it("copia as coordenadas para o resgate", async () => {
    const { usuario } = abrirEm("/ocorrencias");
    const escrever = vi
      .spyOn(navigator.clipboard, "writeText")
      .mockResolvedValue();
    await usuario.click(screen.getByRole("button", { name: "Copiar" }));
    expect(escrever).toHaveBeenCalledWith("-23.3861, -45.6625");
    expect(screen.getByRole("button", { name: "Copiado" })).toBeInTheDocument();
  });

  it("se o navegador não deixa copiar, o botão não diz que copiou", async () => {
    const { usuario } = abrirEm("/ocorrencias");
    vi.spyOn(navigator.clipboard, "writeText").mockRejectedValue(
      new Error("sem permissão"),
    );
    await usuario.click(screen.getByRole("button", { name: "Copiar" }));
    expect(screen.getByRole("button", { name: "Copiar" })).toBeInTheDocument();
    expect(
      screen.queryByRole("button", { name: "Copiado" }),
    ).not.toBeInTheDocument();
  });

  it("mostra o documento mascarado e os dados de saúde", () => {
    abrirEm("/ocorrencias");
    expect(screen.getByText("•••.456.789-••")).toBeInTheDocument();
    const saude = screen.getByRole("region", { name: "Saúde" });
    expect(within(saude).getByText("O+")).toBeInTheDocument();
    expect(within(saude).getByText("Dipirona")).toBeInTheDocument();
    expect(
      within(saude).getByText(/Seu acesso fica registrado/),
    ).toBeInTheDocument();
  });

  it("lista a linha do tempo terminando no próximo passo", () => {
    abrirEm("/ocorrencias");
    const tempo = screen.getByRole("region", { name: "Linha do tempo" });
    const passos = within(tempo).getAllByRole("listitem");
    expect(passos).toHaveLength(5);
    expect(passos[4]).toHaveTextContent("AgoraLigar de novo para a Ana");
  });

  it("deixa editar e salvar a anotação do plantão", async () => {
    const { usuario } = abrirEm("/ocorrencias");
    const campo = screen.getByLabelText("Anotações do plantão");
    await usuario.clear(campo);
    await usuario.type(campo, "14:41 Ana atendeu, está bem.");
    await usuario.click(
      screen.getByRole("button", { name: "Salvar anotação" }),
    );
    expect(campo).toHaveValue("14:41 Ana atendeu, está bem.");
    expect(screen.getByRole("status")).toHaveTextContent(
      "Salva só nesta página",
    );
  });

  it("volta para a visão geral", async () => {
    const { usuario } = abrirEm("/ocorrencias");
    await usuario.click(
      within(screen.getByRole("main")).getByRole("link", {
        name: "Visão geral",
      }),
    );
    expect(
      screen.getByRole("heading", { level: 1, name: "Visão geral" }),
    ).toBeInTheDocument();
  });
});
