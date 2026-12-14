import { useEffect, useState } from "react";
import { Navigate, Route, Routes } from "react-router";
import { expirou, mensagem, pedir, type Usuario } from "./api";
import { CascaDoPainel } from "./componentes/CascaDoPainel";
import { FilasDeRevisao } from "./telas/certificados/FilasDeRevisao";
import { Avisos } from "./telas/avisos/Avisos";
import { Plantao, AlertaDePlantao } from "./telas/ocorrencia/Plantao";
import { Ocorrencias } from "./telas/ocorrencia/Ocorrencias";
import { Rotas } from "./navegacao";
import { rotasDoPainel } from "./rotasDoPainel";
import { TelaEntrar } from "./telas/entrar/TelaEntrar";
import { Resumo, Pontos, Peregrinos, Revisoes } from "./telas/Equipe";

// A opção de ensaio não concede acesso: a API autoriza cada consulta e decisão.
function Certificados() {
  if (import.meta.env.DEV && import.meta.env.VITE_CERTIFICATES === "true") {
    return <FilasDeRevisao />;
  }
  return <Revisoes />;
}

const paginas = rotasDoPainel({
  [Rotas.visaoGeral]: <Resumo />,
  [Rotas.pontos]: <Pontos />,
  [Rotas.peregrinos]: <Peregrinos />,
  [Rotas.certificados]: <Certificados />,
  [Rotas.avisos]: <Avisos />,
  [Rotas.ocorrencia]: <Ocorrencias />,
});

export function App() {
  const [usuario, definir] = useState<Usuario | null>();
  const [erro, avisar] = useState("");
  useEffect(() => {
    const controle = new AbortController();
    function esquecer() {
      definir(null);
      avisar("");
    }
    window.addEventListener(expirou, esquecer);
    pedir<{ user: Usuario }>("me", undefined, "GET", controle.signal)
      .then(({ user }) => {
        if (!controle.signal.aborted) definir(user);
      })
      .catch((e) => {
        if (!controle.signal.aborted && e.status !== 401) avisar(mensagem(e));
      });
    return () => {
      controle.abort();
      window.removeEventListener(expirou, esquecer);
    };
  }, []);
  async function sair() {
    try {
      await pedir("logout", {});
      definir(null);
      avisar("");
    } catch (e) {
      if (!(e instanceof Error && "status" in e && e.status === 401))
        avisar(mensagem(e));
    }
  }
  if (usuario === undefined)
    return (
      <main className="espera">
        {erro ? (
          <>
            <p role="alert">{erro}</p>
            <button onClick={() => window.location.reload()}>
              Tentar de novo
            </button>
          </>
        ) : (
          "Verificando acesso…"
        )}
      </main>
    );
  if (!usuario)
    return (
      <Routes>
        <Route
          path={Rotas.entrar}
          element={<TelaEntrar aoEntrar={definir} />}
        />
        <Route path="*" element={<Navigate to={Rotas.entrar} replace />} />
      </Routes>
    );
  const plantonista = {
    nome: usuario.name,
    iniciais: usuario.name
      .split(/\s+/)
      .slice(0, 2)
      .map((n) => n.charAt(0))
      .join("")
      .toUpperCase(),
    papel: "Equipe da associação",
  };
  return (
    <>
      {erro && <p role="alert">{erro}</p>}
      <Routes>
        <Route
          element={
            <Plantao key={usuario.id}>
              <CascaDoPainel
                plantonista={plantonista}
                sair={sair}
                alerta={<AlertaDePlantao />}
              />
            </Plantao>
          }
        >
          {paginas}
          <Route
            path="*"
            element={<Navigate to={Rotas.visaoGeral} replace />}
          />
        </Route>
      </Routes>
    </>
  );
}
