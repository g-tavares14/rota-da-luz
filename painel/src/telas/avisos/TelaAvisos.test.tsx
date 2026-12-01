import { screen, within } from "@testing-library/react";
import { describe, expect, it } from "vitest";
import { abrirEm } from "../../testes/renderizar";
import { descreverEtapas, etapasNoResumo, juntar } from "./etapas";

function previa() {
  return screen.getByRole("region", { name: "Como aparece no app" });
}

function ativos() {
  return screen.getByRole("region", { name: /Ativos agora/ });
}

describe("avisos", () => {
  it("abre com o rascunho do design: clima nas etapas 5 e 6", () => {
    abrirEm("/avisos");
    expect(screen.getByRole("button", { name: "Clima" })).toHaveAttribute(
      "aria-pressed",
      "true",
    );
    expect(screen.getByRole("checkbox", { name: "5" })).toBeChecked();
    expect(screen.getByRole("checkbox", { name: "6" })).toBeChecked();
    expect(
      screen.getByText("31 peregrinos nas etapas 5 e 6 agora"),
    ).toBeInTheDocument();
    expect(screen.getByText("95 de 160")).toBeInTheDocument();
    expect(
      screen.getByText(/São 31 SMS para quem está nas etapas 5 e 6/),
    ).toBeInTheDocument();
  });

  it("recalcula quem recebe ao mudar as etapas", async () => {
    const { usuario } = abrirEm("/avisos");
    await usuario.click(screen.getByRole("checkbox", { name: "6" }));
    expect(
      screen.getByText("17 peregrinos na etapa 5 agora"),
    ).toBeInTheDocument();
    await usuario.click(screen.getByRole("checkbox", { name: "Todas" }));
    expect(
      screen.getByText("128 peregrinos na rota agora"),
    ).toBeInTheDocument();
    await usuario.click(screen.getByRole("checkbox", { name: "Todas" }));
    expect(screen.getByText("Nenhuma etapa escolhida")).toBeInTheDocument();
  });

  it("a prévia acompanha o que se escreve", async () => {
    const { usuario } = abrirEm("/avisos");
    const titulo = screen.getByLabelText("Título");
    await usuario.clear(titulo);
    await usuario.type(titulo, "Ponte fechada");
    expect(within(previa()).getByText("Ponte fechada")).toBeInTheDocument();
  });

  it("conta os caracteres e para em 160", async () => {
    const { usuario } = abrirEm("/avisos");
    const mensagem = screen.getByLabelText("Mensagem");
    await usuario.clear(mensagem);
    await usuario.type(mensagem, "x".repeat(170));
    expect(mensagem).toHaveValue("x".repeat(160));
    expect(screen.getByText("160 de 160")).toBeInTheDocument();
  });

  it("publicar põe o aviso entre os ativos, e encerrar tira", async () => {
    const { usuario } = abrirEm("/avisos");
    await usuario.click(screen.getByRole("button", { name: "Publicar aviso" }));
    expect(
      within(ativos()).getByRole("heading", { name: "Ativos agora · 3" }),
    ).toBeInTheDocument();
    expect(
      within(ativos()).getByText("Tempestade à tarde"),
    ).toBeInTheDocument();
    expect(
      within(ativos()).getByText("Etapas 5 e 6 · até 20:00"),
    ).toBeInTheDocument();
    expect(screen.getByRole("status")).toHaveTextContent(
      "o SMS ainda não sai de verdade",
    );

    await usuario.click(
      within(ativos()).getByRole("button", {
        name: "Encerrar Calor forte: até 34 °C",
      }),
    );
    expect(
      within(ativos()).getByRole("heading", { name: "Ativos agora · 2" }),
    ).toBeInTheDocument();
  });

  it("não publica sem etapa", async () => {
    const { usuario } = abrirEm("/avisos");
    await usuario.click(screen.getByRole("checkbox", { name: "5" }));
    await usuario.click(screen.getByRole("checkbox", { name: "6" }));
    await usuario.click(screen.getByRole("button", { name: "Publicar aviso" }));
    expect(screen.getByRole("alert")).toHaveTextContent(
      "Escolha pelo menos uma etapa.",
    );
    expect(
      within(ativos()).getByRole("heading", { name: "Ativos agora · 2" }),
    ).toBeInTheDocument();
  });
});

describe("avisos: o resto do formulário", () => {
  it("troca o tipo do aviso, um de cada vez", async () => {
    const { usuario } = abrirEm("/avisos");
    await usuario.click(screen.getByRole("button", { name: "Desvio" }));
    expect(screen.getByRole("button", { name: "Desvio" })).toHaveAttribute(
      "aria-pressed",
      "true",
    );
    expect(screen.getByRole("button", { name: "Clima" })).toHaveAttribute(
      "aria-pressed",
      "false",
    );
  });

  it("a validade escolhida vai para o aviso publicado", async () => {
    const { usuario } = abrirEm("/avisos");
    await usuario.selectOptions(
      screen.getByLabelText("Vale até"),
      "Amanhã, 08:00",
    );
    await usuario.click(screen.getByRole("button", { name: "Publicar aviso" }));
    expect(
      within(ativos()).getByText("Etapas 5 e 6 · até amanhã, 08:00"),
    ).toBeInTheDocument();
  });

  it("com data e hora a escolher, o aviso diz isso", async () => {
    const { usuario } = abrirEm("/avisos");
    await usuario.selectOptions(
      screen.getByLabelText("Vale até"),
      "Escolher data e hora",
    );
    await usuario.click(screen.getByRole("button", { name: "Publicar aviso" }));
    expect(
      within(ativos()).getByText("Etapas 5 e 6 · até a data escolhida"),
    ).toBeInTheDocument();
  });

  it("sem SMS, a confirmação não fala de SMS", async () => {
    const { usuario } = abrirEm("/avisos");
    await usuario.click(
      screen.getByRole("checkbox", { name: /Também mandar por SMS/ }),
    );
    await usuario.click(screen.getByRole("button", { name: "Publicar aviso" }));
    expect(screen.getByRole("status")).toHaveTextContent(
      "Aviso publicado nesta página.",
    );
    expect(screen.getByRole("status")).not.toHaveTextContent("SMS");
  });

  it("não publica sem título nem sem mensagem", async () => {
    const { usuario } = abrirEm("/avisos");
    await usuario.clear(screen.getByLabelText("Título"));
    expect(within(previa()).getByText("Título do aviso")).toBeInTheDocument();
    await usuario.click(screen.getByRole("button", { name: "Publicar aviso" }));
    expect(screen.getByRole("alert")).toHaveTextContent("Escreva um título.");

    await usuario.type(screen.getByLabelText("Título"), "Ponte fechada");
    await usuario.clear(screen.getByLabelText("Mensagem"));
    expect(
      within(previa()).getByText("A mensagem aparece aqui."),
    ).toBeInTheDocument();
    await usuario.click(screen.getByRole("button", { name: "Publicar aviso" }));
    expect(screen.getByRole("alert")).toHaveTextContent("Escreva a mensagem.");
    expect(
      within(ativos()).getByRole("heading", { name: "Ativos agora · 2" }),
    ).toBeInTheDocument();
  });

  it("salvar rascunho avisa que fica só nesta página", async () => {
    const { usuario } = abrirEm("/avisos");
    await usuario.click(
      screen.getByRole("button", { name: "Salvar rascunho" }),
    );
    expect(screen.getByRole("status")).toHaveTextContent(
      "Rascunho guardado só nesta página até a API chegar.",
    );
  });

  it("encerrar todos deixa a lista vazia com uma frase", async () => {
    const { usuario } = abrirEm("/avisos");
    for (const nome of ["Calor forte: até 34 °C", "Desvio na etapa 6"]) {
      await usuario.click(
        within(ativos()).getByRole("button", { name: `Encerrar ${nome}` }),
      );
    }
    expect(
      within(ativos()).getByText("Nenhum aviso ativo."),
    ).toBeInTheDocument();
  });
});

describe("textos das etapas", () => {
  it("junta números como se fala", () => {
    expect(juntar([6, 5])).toBe("5 e 6");
    expect(juntar([1, 2, 3])).toBe("1, 2 e 3");
    expect(juntar([4])).toBe("4");
  });

  it("descreve onde estão as pessoas", () => {
    expect(descreverEtapas([2], 7)).toBe("na etapa 2");
    expect(descreverEtapas([5, 6], 7)).toBe("nas etapas 5 e 6");
    expect(descreverEtapas([1, 2, 3, 4, 5, 6, 7], 7)).toBe("na rota");
    expect(etapasNoResumo([1, 2, 3, 4, 5, 6, 7], 7)).toBe("Todas as etapas");
    expect(etapasNoResumo([6], 7)).toBe("Etapa 6");
  });
});
