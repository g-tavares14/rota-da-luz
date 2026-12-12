import { render } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { MemoryRouter } from "react-router";
import { App } from "./Previa";

/** Abre o painel inteiro num endereço, como o navegador faria. */
export function abrirEm(endereco: string) {
  const usuario = userEvent.setup();
  const tela = render(
    <MemoryRouter initialEntries={[endereco]}>
      <App />
    </MemoryRouter>,
  );
  return { usuario, ...tela };
}
