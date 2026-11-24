import { screen, within } from "@testing-library/react";
import { describe, expect, it } from "vitest";
import { abrirEm } from "../../testes/renderizar";

describe("visão geral", () => {
  it("abre na raiz do painel com a data e o botão de novo aviso", () => {
    abrirEm("/");
    expect(
      screen.getByRole("heading", { level: 1, name: "Visão geral" }),
    ).toBeInTheDocument();
    expect(
      screen.getByText("Quinta, 19 de novembro · atualizado às 14:40"),
    ).toBeInTheDocument();
    expect(screen.getByRole("link", { name: "Novo aviso" })).toHaveAttribute(
      "href",
      "/avisos",
    );
  });

  it("põe o SOS em destaque, com link para a ocorrência", () => {
    abrirEm("/");
    const sos = screen.getByRole("alert", { name: "SOS ativo" });
    expect(
      within(sos).getByText("Ana Paula Ribeiro apertou SOS há 8 min"),
    ).toBeInTheDocument();
    expect(
      within(sos).getByRole("link", { name: "Abrir ocorrência" }),
    ).toHaveAttribute("href", "/ocorrencias");
  });

  it("mostra os quatro números do dia", () => {
    abrirEm("/");
    for (const [titulo, valor] of [
      ["Na rota agora", "128"],
      ["Sem sinal", "6"],
      ["Alertas hoje", "14"],
      ["Certificados para revisar", "3"],
    ]) {
      const cartao = screen.getByText(titulo).parentElement!;
      expect(within(cartao).getByText(valor)).toBeInTheDocument();
    }
    expect(
      screen.getByRole("link", { name: /Certificados para revisar/ }),
    ).toHaveAttribute("href", "/certificados");
  });

  it("descreve o mapa em texto para leitor de tela", () => {
    abrirEm("/");
    expect(
      screen.getByRole("img", {
        name: /128 peregrinos: 1 SOS ativo na etapa 4 e 6 sem sinal/,
      }),
    ).toBeInTheDocument();
  });

  it("lista os últimos eventos levando cada um à página certa", () => {
    abrirEm("/");
    const eventos = screen.getByRole("region", { name: "Últimos eventos" });
    const links = within(eventos).getAllByRole("link");
    expect(links.map((l) => l.getAttribute("href"))).toEqual([
      "/ocorrencias",
      "/peregrinos",
      "/peregrinos",
      "/certificados",
      "/peregrinos",
      "/peregrinos",
    ]);
    expect(links[0]).toHaveTextContent("14:32SOSAna Paula Ribeiro");
  });

  it("conta os peregrinos por etapa e aponta a mais cheia", () => {
    abrirEm("/");
    const etapas = screen.getByRole("region", {
      name: "Peregrinos por etapa agora",
    });
    expect(
      within(etapas).getByText("128 na rota · a etapa 3 tem mais gente"),
    ).toBeInTheDocument();
    expect(within(etapas).getAllByRole("listitem")).toHaveLength(7);
    expect(within(etapas).getByText("1 SOS")).toBeInTheDocument();
  });

  it("não repete a faixa do SOS, que já está em destaque", () => {
    abrirEm("/");
    expect(
      screen.queryByRole("link", {
        name: /Ana Paula Ribeiro · Etapa 4, km 14,6 · há 8 min/,
      }),
    ).not.toBeInTheDocument();
  });
});
