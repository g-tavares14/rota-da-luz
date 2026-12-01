import { screen, within } from "@testing-library/react";
import { describe, expect, it } from "vitest";
import { abrirEm } from "../../testes/renderizar";

function detalhe() {
  return screen.getByRole("region", {
    name: /Rafael Nunes|Juliana Prates|Grupo Jovens de Jacareí/,
  });
}

describe("certificados", () => {
  it("abre em 'Para revisar' com o caso do Rafael", () => {
    abrirEm("/certificados");
    expect(
      screen.getByRole("tab", { name: "Para revisar · 3" }),
    ).toHaveAttribute("aria-selected", "true");
    const casos = within(
      screen.getByRole("list", { name: "Casos para revisar" }),
    ).getAllByRole("button");
    expect(casos).toHaveLength(3);
    expect(casos[0]).toHaveAttribute("aria-current", "true");
    expect(
      within(detalhe()).getByRole("heading", {
        level: 2,
        name: "Rafael Nunes",
      }),
    ).toBeInTheDocument();
  });

  it("descreve a trilha em texto e mostra os sinais com palavra", () => {
    abrirEm("/certificados");
    expect(
      screen.getByRole("img", { name: /faltam 28 km de trilha/ }),
    ).toBeInTheDocument();
    const sinais = within(
      screen.getByRole("table", { name: "Sinais antifraude" }),
    ).getAllByRole("row");
    expect(sinais).toHaveLength(8);
    expect(sinais[5]).toHaveTextContent("Trilha GPS contínuaAtenção");
    expect(sinais[4]).toHaveTextContent("Não se aplica");
    expect(
      screen.getByText(/Nada é recusado automaticamente/),
    ).toBeInTheDocument();
  });

  it("escolher outro caso mostra os sinais dele", async () => {
    const { usuario } = abrirEm("/certificados");
    await usuario.click(screen.getByRole("button", { name: /Juliana Prates/ }));
    expect(
      within(detalhe()).getByText(
        "QR de Redenção da Serra lido a 3 km do painel",
      ),
    ).toBeInTheDocument();
    expect(
      screen.getByRole("img", { name: "Trilha registrada em toda a rota." }),
    ).toBeInTheDocument();
  });

  it("aprovar tira o caso da fila e conta nos liberados", async () => {
    const { usuario } = abrirEm("/certificados");
    await usuario.click(
      screen.getByRole("button", { name: "Aprovar e liberar" }),
    );
    expect(
      screen.getByRole("tab", { name: "Para revisar · 2" }),
    ).toBeInTheDocument();
    expect(
      screen.getByRole("tab", { name: "Liberados · 48" }),
    ).toBeInTheDocument();
    expect(screen.getByRole("status")).toHaveTextContent(
      "Certificado de Rafael Nunes liberado",
    );
    expect(
      within(detalhe()).getByRole("heading", {
        level: 2,
        name: "Juliana Prates",
      }),
    ).toBeInTheDocument();
  });

  it("recusar pede um motivo antes", async () => {
    const { usuario } = abrirEm("/certificados");
    await usuario.click(screen.getByRole("button", { name: "Recusar" }));
    await usuario.click(screen.getByRole("button", { name: "Enviar recusa" }));
    const motivo = screen.getByLabelText("Motivo da recusa");
    expect(motivo).toHaveAttribute("aria-invalid", "true");
    expect(
      screen.getByText("Escreva o motivo antes de recusar."),
    ).toBeInTheDocument();

    await usuario.type(motivo, "Sem trilha e velocidade de carro na etapa 3.");
    await usuario.click(screen.getByRole("button", { name: "Enviar recusa" }));
    expect(
      screen.getByRole("tab", { name: "Recusados · 2" }),
    ).toBeInTheDocument();
    expect(
      screen.getByRole("tab", { name: "Para revisar · 2" }),
    ).toBeInTheDocument();
  });

  it("pedir explicação avisa que ainda não chega ao peregrino", async () => {
    const { usuario } = abrirEm("/certificados");
    await usuario.click(
      screen.getByRole("button", { name: "Pedir explicação" }),
    );
    expect(screen.getByRole("status")).toHaveTextContent(
      "Pedido de explicação para Rafael Nunes registrado nesta página. Ainda não chega ao peregrino.",
    );
    expect(
      screen.getByRole("tab", { name: "Para revisar · 3" }),
    ).toBeInTheDocument();
  });

  it("voltar fecha a recusa sem recusar", async () => {
    const { usuario } = abrirEm("/certificados");
    await usuario.click(screen.getByRole("button", { name: "Recusar" }));
    expect(screen.getByRole("button", { name: "Recusar" })).toHaveAttribute(
      "aria-expanded",
      "true",
    );
    await usuario.click(screen.getByRole("button", { name: "Voltar" }));
    expect(screen.queryByLabelText("Motivo da recusa")).not.toBeInTheDocument();
    expect(
      screen.getByRole("tab", { name: "Para revisar · 3" }),
    ).toBeInTheDocument();
  });

  it("depois de decidir tudo, a fila fica vazia", async () => {
    const { usuario } = abrirEm("/certificados");
    for (let i = 0; i < 3; i++) {
      await usuario.click(
        screen.getByRole("button", { name: "Aprovar e liberar" }),
      );
    }
    expect(screen.getByText("Nada para revisar agora.")).toBeInTheDocument();
  });

  it("as outras abas dizem que a lista chega com a API", async () => {
    const { usuario } = abrirEm("/certificados");
    await usuario.click(screen.getByRole("tab", { name: "Liberados · 47" }));
    expect(screen.getByRole("tabpanel")).toHaveTextContent(
      "A lista de liberados chega junto com a API.",
    );
  });
});
