import { Link } from "react-router";
import { CabecalhoDaPagina } from "../../componentes/CabecalhoDaPagina";
import { Icone } from "../../componentes/Icone";
import { sosAtivo } from "../../dados/exemplo";
import {
  etapas,
  indicadores,
  resumoDoDia,
  ultimosEventos,
  type TipoDeEvento,
} from "../../dados/visaoGeral";
import { Rotas } from "../../navegacao";
import { MapaDaRota } from "./MapaDaRota";
import estilos from "./TelaVisaoGeral.module.css";

const destinoDoEvento: Record<TipoDeEvento, string> = {
  sos: Rotas.ocorrencia,
  alerta: Rotas.peregrinos,
  revisao: Rotas.certificados,
  chegada: Rotas.peregrinos,
};

const marcador: Record<TipoDeEvento, string> = {
  sos: estilos.marcadorSos,
  alerta: estilos.marcadorAlerta,
  revisao: estilos.marcadorRevisao,
  chegada: estilos.marcadorChegada,
};

export function TelaVisaoGeral() {
  const totalNaRota = etapas.reduce((soma, e) => soma + e.peregrinos, 0);
  const maisCheia = etapas.reduce(
    (a, b) => (b.peregrinos > a.peregrinos ? b : a),
    etapas[0],
  );

  return (
    <>
      <CabecalhoDaPagina
        titulo="Visão geral"
        resumo={`${resumoDoDia.data} · atualizado às ${resumoDoDia.atualizadoAs}`}
        acao={
          <Link to={Rotas.avisos} className="botao">
            <Icone nome="megafone" tamanho={22} />
            Novo aviso
          </Link>
        }
      />

      <section role="alert" aria-label="SOS ativo" className={estilos.sos}>
        <span className={estilos.seloSos}>SOS</span>
        <div className={estilos.textoSos}>
          <strong>
            {sosAtivo.peregrina} apertou SOS {sosAtivo.haQuantoTempo}
          </strong>
          <span>
            {sosAtivo.hora} · {sosAtivo.onde} · {sosAtivo.comoChegou}
          </span>
        </div>
        <Link to={Rotas.ocorrencia} className={estilos.abrirSos}>
          Abrir ocorrência
          <Icone nome="seta" tamanho={20} espessura={3} />
        </Link>
      </section>

      <div className={estilos.indicadores}>
        {indicadores.map((ind) => {
          const conteudo = (
            <>
              <span className={estilos.tituloIndicador}>{ind.titulo}</span>
              <span className={estilos.valor}>{ind.valor}</span>
              <span className={estilos.detalhe}>{ind.detalhe}</span>
            </>
          );
          return ind.destaque ? (
            <Link
              key={ind.titulo}
              to={Rotas.certificados}
              className={`${estilos.indicador} ${estilos.destaque}`}
            >
              {conteudo}
            </Link>
          ) : (
            <div key={ind.titulo} className={estilos.indicador}>
              {conteudo}
            </div>
          );
        })}
      </div>

      <div className={estilos.meio}>
        <section aria-labelledby="mapa-titulo" className={estilos.cartaoMapa}>
          <div className={estilos.topoCartao}>
            <h2 id="mapa-titulo">Mapa da rota agora</h2>
            <span>Último ponto de cada peregrino</span>
          </div>
          <MapaDaRota />
        </section>

        <section
          aria-labelledby="eventos-titulo"
          className={estilos.cartaoEventos}
        >
          <h2 id="eventos-titulo">Últimos eventos</h2>
          <ol className={estilos.eventos}>
            {ultimosEventos.map((ev) => (
              <li key={`${ev.hora}-${ev.quem}`}>
                <Link to={destinoDoEvento[ev.tipo]} className={estilos.evento}>
                  <span className={`mono ${estilos.hora}`}>{ev.hora}</span>
                  <span className={estilos.corpoEvento}>
                    <span className={estilos.tipoEvento}>
                      <span
                        aria-hidden="true"
                        className={`${estilos.marcador} ${marcador[ev.tipo]}`}
                      />
                      {ev.titulo}
                    </span>
                    <strong>{ev.quem}</strong>
                    <span className={estilos.detalheEvento}>{ev.detalhe}</span>
                  </span>
                </Link>
              </li>
            ))}
          </ol>
          <Link to={Rotas.peregrinos} className={estilos.verTodos}>
            Ver todos os peregrinos
          </Link>
        </section>
      </div>

      <section aria-labelledby="etapas-titulo" className={estilos.cartaoEtapas}>
        <div className={estilos.topoCartao}>
          <h2 id="etapas-titulo">Peregrinos por etapa agora</h2>
          <span>
            {totalNaRota} na rota · a etapa {maisCheia.numero} tem mais gente
          </span>
        </div>
        <ul className={estilos.etapas}>
          {etapas.map((etapa) => (
            <li
              key={etapa.numero}
              title={`Etapa ${etapa.numero}, ${etapa.de} → ${etapa.ate}: ${etapa.peregrinos} peregrinos${etapa.sos ? `, ${etapa.sos} SOS ativo` : ""}`}
            >
              <span className={estilos.nomeEtapa}>
                {etapa.numero} · {etapa.rotulo}
              </span>
              <span className={estilos.linhaBarra}>
                <span
                  className={estilos.barra}
                  style={{
                    width: `calc((100% - 96px) * ${etapa.peregrinos / maisCheia.peregrinos})`,
                  }}
                />
                <span className={estilos.quantos}>{etapa.peregrinos}</span>
                {etapa.sos ? (
                  <span className={estilos.sosNaEtapa}>{etapa.sos} SOS</span>
                ) : null}
              </span>
            </li>
          ))}
        </ul>
      </section>
    </>
  );
}
