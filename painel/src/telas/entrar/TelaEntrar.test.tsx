import { screen } from "@testing-library/react";
import { describe, expect, it } from "vitest";
import { abrirEm } from "../../testes/renderizar";

describe("tela de entrar", () => {
  it("tem os campos de e-mail e senha com rótulo", () => {
    abrirEm("/entrar");
    expect(
      screen.getByRole("heading", { level: 1, name: "Entrar no painel" }),
    ).toBeInTheDocument();
    expect(screen.getByLabelText("E-mail")).toHaveAttribute("type", "email");
    expect(screen.getByLabelText("Senha")).toHaveAttribute("type", "password");
    expect(
      screen.getByRole("link", { name: "Esqueci a senha" }),
    ).toBeInTheDocument();
  });

  it("explica o código por SMS e o registro de acesso", () => {
    abrirEm("/entrar");
    expect(
      screen.getByText(
        "Depois da senha, enviamos um código para o seu celular.",
      ),
    ).toBeInTheDocument();
    expect(screen.getByText(/Cada acesso fica registrado/)).toBeInTheDocument();
  });

  it("mostra e esconde a senha", async () => {
    const { usuario } = abrirEm("/entrar");
    const senha = screen.getByLabelText("Senha");
    const olho = screen.getByRole("button", { name: "Mostrar senha" });

    await usuario.click(olho);
    expect(senha).toHaveAttribute("type", "text");
    expect(olho).toHaveAttribute("aria-pressed", "true");

    await usuario.click(olho);
    expect(senha).toHaveAttribute("type", "password");
    expect(olho).toHaveAttribute("aria-pressed", "false");
  });

  it("mostra a rota de Mogi das Cruzes a Aparecida", () => {
    abrirEm("/entrar");
    expect(screen.getByText("201 km · 9 cidades")).toBeInTheDocument();
    expect(screen.getByText("Mogi das Cruzes")).toBeInTheDocument();
    expect(screen.getByText("Aparecida")).toBeInTheDocument();
  });

  it("exige credenciais antes de enviar o pedido", async () => {
    const { usuario } = abrirEm("/entrar");
    await usuario.click(screen.getByRole("button", { name: "Entrar" }));
    expect(screen.getByLabelText("E-mail")).toBeRequired();
    expect(
      screen.queryByRole("link", { name: "Visão geral" }),
    ).not.toBeInTheDocument();
  });
});
