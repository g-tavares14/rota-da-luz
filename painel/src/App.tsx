import { useEffect, useState } from "react";
import { Navigate, Route, Routes } from "react-router";
import { expirou, mensagem, pedir, type Usuario } from "./api";
import { CascaDoPainel } from "./componentes/CascaDoPainel";
import { CabecalhoDaPagina } from "./componentes/CabecalhoDaPagina";
import { Rotas } from "./navegacao";
import { TelaEntrar } from "./telas/entrar/TelaEntrar";
import { Resumo, Pontos, Peregrinos, Revisoes } from "./telas/Equipe";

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
          element={<CascaDoPainel plantonista={plantonista} sair={sair} />}
        >
          <Route path={Rotas.visaoGeral} element={<Resumo />} />
          <Route path={Rotas.pontos} element={<Pontos />} />
          <Route path={Rotas.peregrinos} element={<Peregrinos />} />
          <Route path={Rotas.certificados} element={<Revisoes />} />
          <Route
            path={Rotas.avisos}
            element={
              <CabecalhoDaPagina
                titulo="Avisos"
                resumo="Publicação de avisos ainda indisponível."
              />
            }
          />
          <Route
            path={Rotas.ocorrencia}
            element={
              <CabecalhoDaPagina
                titulo="Ocorrências"
                resumo="Monitoramento de SOS ainda indisponível."
              />
            }
          />
          <Route
            path="*"
            element={<Navigate to={Rotas.visaoGeral} replace />}
          />
        </Route>
      </Routes>
    </>
  );
}
