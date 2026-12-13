import type { ReactElement } from "react";
import { Route } from "react-router";
import { Rotas } from "./navegacao";

type Caminho = (typeof Rotas)[keyof typeof Rotas];
type Telas = Record<Exclude<Caminho, typeof Rotas.entrar>, ReactElement>;

// Entrada, sessão e fallback pertencem a quem monta o painel. As páginas
// internas devem existir nas duas versões sem importar a prévia no app.
export function rotasDoPainel(telas: Telas) {
  return Object.entries(telas).map(([path, element]) => (
    <Route key={path} path={path} element={element} />
  ));
}
