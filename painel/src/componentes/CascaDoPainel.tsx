import type { ReactNode } from "react";
import { NavLink, Outlet, Link } from "react-router";
import { Icone, type NomeDoIcone } from "./Icone";
import { Marca } from "./Marca";
import { Rotas } from "../navegacao";

import estilos from "./CascaDoPainel.module.css";

type ItemDoMenu = {
  para: string;
  rotulo: string;
  icone: NomeDoIcone;
  contador?: { valor: number; descricao: string; tom: "sos" | "luz" };
};

export function CascaDoPainel({
  plantonista,
  contagensDoMenu,
  sair,
  alerta,
}: {
  plantonista: { nome: string; iniciais: string; papel: string };
  contagensDoMenu?: {
    ocorrenciasAbertas: number;
    certificadosParaRevisar: number;
  };
  sair?: () => void;
  alerta?: ReactNode;
}) {
  const itens: ItemDoMenu[] = [
    { para: Rotas.visaoGeral, rotulo: "Visão geral", icone: "visaoGeral" },
    {
      para: Rotas.ocorrencia,
      rotulo: "Ocorrências",
      icone: "alerta",
      contador: contagensDoMenu && {
        valor: contagensDoMenu.ocorrenciasAbertas,
        descricao: `${contagensDoMenu.ocorrenciasAbertas} SOS ativo`,
        tom: "sos",
      },
    },
    { para: Rotas.peregrinos, rotulo: "Peregrinos", icone: "pessoas" },
    {
      para: Rotas.certificados,
      rotulo: "Certificados",
      icone: "escudo",
      contador: contagensDoMenu && {
        valor: contagensDoMenu.certificadosParaRevisar,
        descricao: `${contagensDoMenu.certificadosParaRevisar} para revisar`,
        tom: "luz",
      },
    },
    { para: Rotas.avisos, rotulo: "Avisos", icone: "megafone" },
    { para: Rotas.pontos, rotulo: "Pontos de carimbo", icone: "pino" },
  ];

  /** Menu escuro à esquerda e a página à direita. Em telas estreitas o menu vai para cima. */

  return (
    <div className={estilos.casca}>
      <nav aria-label="Menu do painel" className={estilos.menu}>
        <div className={estilos.marca}>
          <Marca variante="menu" />
          <div className={estilos.nome}>
            <strong>Rota da Luz</strong>
            <span>Painel da associação</span>
          </div>
        </div>
        <ul className={estilos.lista}>
          {itens.map((item) => (
            <li key={item.para}>
              <NavLink
                to={item.para}
                end={item.para === Rotas.visaoGeral}
                className={({ isActive }) =>
                  isActive ? `${estilos.item} ${estilos.ativo}` : estilos.item
                }
              >
                <Icone nome={item.icone} espessura={2.25} />
                <span>{item.rotulo}</span>
                {item.contador && (
                  <span
                    className={`${estilos.contador} ${
                      item.contador.tom === "sos"
                        ? estilos.contadorSos
                        : estilos.contadorLuz
                    }`}
                  >
                    <span aria-hidden="true">{item.contador.valor}</span>
                    <span className="visualmente-oculto">
                      {item.contador.descricao}
                    </span>
                  </span>
                )}
              </NavLink>
            </li>
          ))}
        </ul>
        <div className={estilos.plantonista}>
          <span aria-hidden="true" className={estilos.avatar}>
            {plantonista.iniciais}
          </span>
          <div className={estilos.quem}>
            <strong>{plantonista.nome}</strong>
            <span>{plantonista.papel}</span>
          </div>
          {sair ? (
            <button
              type="button"
              aria-label="Sair do painel"
              className={estilos.sair}
              onClick={sair}
            >
              <Icone nome="sair" tamanho={22} />
            </button>
          ) : (
            <Link
              to={Rotas.entrar}
              aria-label="Sair do painel"
              className={estilos.sair}
            >
              <Icone nome="sair" tamanho={22} />
            </Link>
          )}
        </div>
      </nav>
      <main className={estilos.pagina}>
        {alerta}
        <Outlet />
      </main>
    </div>
  );
}
