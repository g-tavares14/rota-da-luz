import { Route, Routes } from "react-router";
import { CascaDoPainel } from "./componentes/CascaDoPainel";
import { Rotas } from "./navegacao";
import { EmBreve } from "./telas/EmBreve";
import { TelaEntrar } from "./telas/entrar/TelaEntrar";

/** Rotas do painel. Sem login de verdade ainda: qualquer endereço abre direto. */
export function App() {
  return (
    <Routes>
      <Route path={Rotas.entrar} element={<TelaEntrar />} />
      <Route element={<CascaDoPainel />}>
        <Route
          path={Rotas.visaoGeral}
          element={<EmBreve titulo="Visão geral" />}
        />
        <Route
          path={Rotas.ocorrencia}
          element={<EmBreve titulo="Ocorrência" />}
        />
        <Route
          path={Rotas.peregrinos}
          element={<EmBreve titulo="Peregrinos" />}
        />
        <Route
          path={Rotas.certificados}
          element={<EmBreve titulo="Certificados" />}
        />
        <Route path={Rotas.avisos} element={<EmBreve titulo="Avisos" />} />
        <Route
          path={Rotas.pontos}
          element={<EmBreve titulo="Pontos de carimbo" />}
        />
        <Route path="*" element={<EmBreve titulo="Página não encontrada" />} />
      </Route>
    </Routes>
  );
}
