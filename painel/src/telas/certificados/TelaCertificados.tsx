import { useState } from "react";
import { CabecalhoDaPagina } from "../../componentes/CabecalhoDaPagina";
import { FaixaSos } from "../../componentes/FaixaSos";
import { Icone } from "../../componentes/Icone";
import {
  casos as casosIniciais,
  kmPorEtapa,
  totaisIniciais,
  type Caso,
  type ResultadoDoSinal,
} from "../../dados/certificados";
import comum from "../Previa.module.css";
import estilos from "./TelaCertificados.module.css";

type Aba = "revisar" | "liberados" | "recusados";

function Resultado({ resultado }: { resultado: ResultadoDoSinal }) {
  if (resultado === "naoSeAplica")
    return <span className={estilos.naoSeAplica}>Não se aplica</span>;
  const ok = resultado === "ok";
  return (
    <span className={ok ? estilos.ok : `${estilos.ok} ${estilos.atencao}`}>
      {ok ? (
        <Icone nome="check" tamanho={16} espessura={3.5} />
      ) : (
        <svg
          width="16"
          height="16"
          viewBox="0 0 24 24"
          fill="none"
          stroke="currentColor"
          strokeWidth="3.5"
          strokeLinecap="round"
          aria-hidden="true"
        >
          <path d="M12 6v8M12 18.5v.01" />
        </svg>
      )}
      {ok ? "OK" : "Atenção"}
    </span>
  );
}

function TrilhaPorEtapa({ caso }: { caso: Caso }) {
  return (
    <div className={estilos.bloco}>
      <h3>Trilha GPS por etapa</h3>
      <div
        role="img"
        aria-label={caso.descricaoDaTrilha}
        className={estilos.trilha}
      >
        {caso.trilha.map((t, i) => (
          <span
            key={i}
            style={{ flex: `${t.km} 1 0` }}
            className={t.registrado ? estilos.registrado : estilos.buraco}
          />
        ))}
      </div>
      <div aria-hidden="true" className={estilos.numerosDasEtapas}>
        {kmPorEtapa.map((km, i) => (
          <span key={i} style={{ flex: `${km} 1 0` }}>
            {i + 1}
          </span>
        ))}
      </div>
      <div className={estilos.legenda}>
        <span>
          <span className={`${estilos.amostra} ${estilos.registrado}`} />
          Trilha registrada
        </span>
        {caso.semTrilha && (
          <span>
            <span className={`${estilos.amostra} ${estilos.buraco}`} />
            {caso.semTrilha}
          </span>
        )}
      </div>
    </div>
  );
}

/**
 * Certificados em revisão. Só visual: aprovar, pedir explicação e recusar
 * mexem só nesta página; nada vai para o peregrino ainda.
 */
export function TelaCertificados() {
  const [aba, setAba] = useState<Aba>("revisar");
  const [casos, setCasos] = useState(casosIniciais);
  const [escolhido, setEscolhido] = useState(casosIniciais[0].id);
  const [totais, setTotais] = useState(totaisIniciais);
  const [recusando, setRecusando] = useState(false);
  const [motivo, setMotivo] = useState("");
  const [erroMotivo, setErroMotivo] = useState(false);
  const [aviso, setAviso] = useState("");

  const caso = casos.find((c) => c.id === escolhido) ?? casos[0];

  function escolher(id: string) {
    setEscolhido(id);
    setRecusando(false);
    setMotivo("");
    setErroMotivo(false);
    setAviso("");
  }

  function decidir(destino: "liberados" | "recusados") {
    const restantes = casos.filter((c) => c.id !== caso.id);
    setCasos(restantes);
    setTotais((t) => ({ ...t, [destino]: t[destino] + 1 }));
    setRecusando(false);
    setMotivo("");
    setErroMotivo(false);
    setAviso(
      destino === "liberados"
        ? `Certificado de ${caso.nome} liberado nesta página.`
        : `Certificado de ${caso.nome} recusado nesta página. O motivo ainda não vai para o peregrino.`,
    );
    if (restantes[0]) setEscolhido(restantes[0].id);
  }

  const abas: { id: Aba; rotulo: string }[] = [
    { id: "revisar", rotulo: `Para revisar · ${casos.length}` },
    { id: "liberados", rotulo: `Liberados · ${totais.liberados}` },
    { id: "recusados", rotulo: `Recusados · ${totais.recusados}` },
  ];

  return (
    <>
      <FaixaSos />
      <CabecalhoDaPagina
        titulo="Certificados"
        tipoDeResumo="texto"
        resumo="A validação automática libera a maioria. O que parece estranho vem para cá, e uma pessoa decide."
      />

      <div
        role="tablist"
        aria-label="Situação dos certificados"
        className={comum.opcoes}
      >
        {abas.map((a) => (
          <button
            key={a.id}
            id={`aba-${a.id}`}
            type="button"
            role="tab"
            aria-selected={aba === a.id}
            aria-controls={`painel-${a.id}`}
            className={estilos.aba}
            onClick={() => setAba(a.id)}
          >
            {a.rotulo}
          </button>
        ))}
      </div>

      <p role="status" className={estilos.aviso}>
        {aviso}
      </p>

      {aba !== "revisar" ? (
        <section
          id={`painel-${aba}`}
          role="tabpanel"
          aria-labelledby={`aba-${aba}`}
          className={estilos.vazio}
        >
          A lista de {aba === "liberados" ? "liberados" : "recusados"} chega
          junto com a API.
        </section>
      ) : casos.length === 0 ? (
        <section
          id="painel-revisar"
          role="tabpanel"
          aria-labelledby="aba-revisar"
          className={estilos.vazio}
        >
          Nada para revisar agora.
        </section>
      ) : (
        <div
          id="painel-revisar"
          role="tabpanel"
          aria-labelledby="aba-revisar"
          className={comum.colunas}
        >
          <ul aria-label="Casos para revisar" className={estilos.casos}>
            {casos.map((c) => (
              <li key={c.id}>
                <button
                  type="button"
                  aria-current={c.id === caso.id ? "true" : undefined}
                  className={estilos.caso}
                  onClick={() => escolher(c.id)}
                >
                  <strong>{c.nome}</strong>
                  <span className={estilos.chegada}>{c.chegada}</span>
                  <span className={estilos.alerta}>
                    <span aria-hidden="true" className={estilos.marcador} />
                    {c.alerta}
                  </span>
                </button>
              </li>
            ))}
          </ul>

          <section aria-labelledby="caso-titulo" className={estilos.detalhe}>
            <div className={estilos.topo}>
              <div className={estilos.titulos}>
                <h2 id="caso-titulo">{caso.nome}</h2>
                <span>{caso.resumo}</span>
              </div>
              <span className={estilos.emRevisao}>
                Em revisão desde {caso.emRevisaoDesde}
              </span>
            </div>

            <TrilhaPorEtapa caso={caso} />

            <div className={estilos.bloco}>
              <h3 id="sinais-titulo">Sinais antifraude</h3>
              <div className={estilos.rolagem}>
                <table
                  aria-labelledby="sinais-titulo"
                  className={estilos.tabela}
                >
                  <thead>
                    <tr>
                      <th scope="col">Sinal</th>
                      <th scope="col">Resultado</th>
                      <th scope="col">O que vimos</th>
                    </tr>
                  </thead>
                  <tbody>
                    {caso.sinais.map((s) => (
                      <tr key={s.sinal}>
                        <td className={estilos.nomeDoSinal}>{s.sinal}</td>
                        <td>
                          <Resultado resultado={s.resultado} />
                        </td>
                        <td className={estilos.oQueVimos}>{s.oQueVimos}</td>
                      </tr>
                    ))}
                  </tbody>
                </table>
              </div>
            </div>

            <div className={estilos.explicacao}>
              <strong>O que pode explicar</strong>
              <p>{caso.explicacao}</p>
            </div>

            <div className={estilos.decisao}>
              <div className={comum.acoes}>
                <button
                  type="button"
                  className={`botao botao-primario ${estilos.grande}`}
                  onClick={() => decidir("liberados")}
                >
                  Aprovar e liberar
                </button>
                <button
                  type="button"
                  className={`botao ${estilos.grande}`}
                  onClick={() =>
                    setAviso(
                      `Pedido de explicação para ${caso.nome} registrado nesta página. Ainda não chega ao peregrino.`,
                    )
                  }
                >
                  Pedir explicação
                </button>
                <button
                  type="button"
                  aria-expanded={recusando}
                  className={`botao ${estilos.grande} ${estilos.recusar}`}
                  onClick={() => setRecusando((r) => !r)}
                >
                  Recusar
                </button>
              </div>
              {recusando ? (
                <div className={estilos.motivo}>
                  <label htmlFor="motivo">Motivo da recusa</label>
                  <textarea
                    className={comum.anotacao}
                    id="motivo"
                    rows={3}
                    value={motivo}
                    aria-invalid={erroMotivo}
                    aria-describedby="motivo-dica"
                    onChange={(e) => {
                      setMotivo(e.target.value);
                      setErroMotivo(false);
                    }}
                  />
                  <span id="motivo-dica" className={comum.apoio}>
                    {erroMotivo
                      ? "Escreva o motivo antes de recusar."
                      : "Vai para o peregrino, que pode responder e pedir nova revisão."}
                  </span>
                  <div className={comum.acoes}>
                    <button
                      type="button"
                      className={`botao ${estilos.recusar}`}
                      onClick={() =>
                        motivo.trim()
                          ? decidir("recusados")
                          : setErroMotivo(true)
                      }
                    >
                      Enviar recusa
                    </button>
                    <button
                      type="button"
                      className="botao"
                      onClick={() => setRecusando(false)}
                    >
                      Voltar
                    </button>
                  </div>
                </div>
              ) : (
                <p className={comum.apoio}>
                  Recusar pede um motivo, que vai para o peregrino. Ele pode
                  responder e pedir nova revisão.
                </p>
              )}
            </div>

            <p className={estilos.principio}>
              <Icone nome="escudo" tamanho={22} />
              Fraude zero não existe: o objetivo é dar trabalho. Nada é recusado
              automaticamente.
            </p>
          </section>
        </div>
      )}
    </>
  );
}
