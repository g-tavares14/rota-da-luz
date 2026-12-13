import { plantonista, contagensDoMenu } from "../dados/exemplo";
import { Route, Routes } from "react-router";
import { CascaDoPainel } from "../componentes/CascaDoPainel";
import { Rotas } from "../navegacao";
import { rotasDoPainel } from "../rotasDoPainel";
import { EmBreve } from "../telas/EmBreve";
import { TelaAvisos } from "../telas/avisos/TelaAvisos";
import { TelaCertificados } from "../telas/certificados/TelaCertificados";
import { TelaEntrar } from "../telas/entrar/TelaEntrar";
import { TelaOcorrencia } from "../telas/ocorrencia/TelaOcorrencia";
import { TelaPeregrinos } from "../telas/peregrinos/TelaPeregrinos";
import { TelaPontos } from "../telas/pontos/TelaPontos";
import { TelaVisaoGeral } from "../telas/visao-geral/TelaVisaoGeral";

const paginas = rotasDoPainel({
  [Rotas.visaoGeral]: <TelaVisaoGeral />,
  [Rotas.pontos]: <TelaPontos />,
  [Rotas.peregrinos]: <TelaPeregrinos />,
  [Rotas.certificados]: <TelaCertificados />,
  [Rotas.avisos]: <TelaAvisos />,
  [Rotas.ocorrencia]: <TelaOcorrencia />,
});

/** Prévias dos protótipos, só para os testes de layout. */
export function App() {
  return (
    <Routes>
      <Route path={Rotas.entrar} element={<TelaEntrar />} />
      <Route
        element={
          <CascaDoPainel
            plantonista={plantonista}
            contagensDoMenu={contagensDoMenu}
          />
        }
      >
        {paginas}
        <Route path="*" element={<EmBreve titulo="Página não encontrada" />} />
      </Route>
    </Routes>
  );
}
