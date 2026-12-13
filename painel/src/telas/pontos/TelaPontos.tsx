import { useState } from "react";
import { CabecalhoDaPagina } from "../../componentes/CabecalhoDaPagina";
import { FaixaSos } from "../../componentes/FaixaSos";
import { Icone } from "../../componentes/Icone";
import { Selo } from "../../componentes/Selo";
import { areasSugeridas, pontos } from "../../dados/pontos";
import comum from "../Previa.module.css";
import estilos from "./TelaPontos.module.css";

/** Raio do círculo no desenho (px) para cada metro de área. */
const PX_POR_METRO = 72 / 200;

/**
 * Pontos de carimbo. Só visual: escolher o ponto e a área muda o painel
 * da direita; salvar, gerar QR e baixar ainda não fazem nada de verdade.
 */
export function TelaPontos() {
  const [numero, setNumero] = useState(5);
  const ponto = pontos.find((p) => p.numero === numero)!;
  const [area, setArea] = useState(ponto.area);
  const [salvo, setSalvo] = useState(false);

  function escolherPonto(n: number) {
    setNumero(n);
    setArea(pontos.find((p) => p.numero === n)!.area);
    setSalvo(false);
  }

  const raio = Math.min(area * PX_POR_METRO, 96);

  return (
    <>
      <FaixaSos />
      <CabecalhoDaPagina
        titulo="Pontos de carimbo"
        tipoDeResumo="texto"
        resumo={`${pontos.length} painéis com QR e NFC. O carimbo automático vale para quem passa dentro da área em volta de cada painel.`}
      />

      <div className={comum.colunas}>
        <section
          aria-label="Lista de pontos de carimbo"
          className={estilos.lista}
        >
          <div className={estilos.rolagem}>
            <table className={estilos.tabela}>
              <thead>
                <tr>
                  <th scope="col">Cidade e painel</th>
                  <th scope="col">Área</th>
                  <th scope="col">Carimbos hoje</th>
                  <th scope="col">Situação</th>
                </tr>
              </thead>
              <tbody>
                {pontos.map((p) => {
                  const escolhido = p.numero === numero;
                  return (
                    <tr
                      key={p.numero}
                      className={escolhido ? estilos.escolhido : undefined}
                      aria-current={escolhido ? "true" : undefined}
                    >
                      <td>
                        <button
                          type="button"
                          className={estilos.nomeDoPonto}
                          onClick={() => escolherPonto(p.numero)}
                        >
                          <strong>
                            {p.numero} · {p.cidade}
                          </strong>
                          <span>{p.painel}</span>
                        </button>
                      </td>
                      <td className={estilos.area}>{p.area} m</td>
                      <td>
                        <strong>{p.carimbosHoje}</strong>
                        <span className={estilos.apoio}>
                          {" "}
                          · {p.porQr} por QR
                        </span>
                      </td>
                      <td>
                        <Selo tom={p.situacao.tom}>{p.situacao.texto}</Selo>
                      </td>
                    </tr>
                  );
                })}
              </tbody>
            </table>
          </div>
          <p className={estilos.nota}>
            Muitos carimbos por QR num ponto indicam área pequena ou painel com
            problema.
          </p>
        </section>

        <section aria-labelledby="ponto-titulo" className={estilos.detalhe}>
          <div className={estilos.titulos}>
            <span className={estilos.sobretitulo}>Ponto {ponto.numero}</span>
            <h2 id="ponto-titulo">{ponto.cidade}</h2>
            <span className={estilos.apoio}>
              {ponto.painel} ·{" "}
              <span className={`mono ${estilos.coordenadas}`}>
                {ponto.coordenadas}
              </span>
            </span>
          </div>

          <svg
            viewBox="0 0 320 200"
            width="100%"
            role="img"
            aria-label={`Área do carimbo automático: círculo de ${area} m em volta do painel, que fica na rota.`}
            className={comum.mapa}
          >
            <rect width="320" height="200" rx="12" fill="#F4F2EC" />
            <path
              d="M0 160 C60 150 110 122 160 100 C210 78 262 56 320 44"
              fill="none"
              stroke="#111111"
              strokeWidth="11"
              strokeLinecap="round"
            />
            <path
              d="M0 160 C60 150 110 122 160 100 C210 78 262 56 320 44"
              fill="none"
              stroke="#0047BB"
              strokeWidth="6"
              strokeLinecap="round"
            />
            <circle
              cx="160"
              cy="100"
              r={raio}
              fill="#FFD000"
              fillOpacity="0.45"
              stroke="#111111"
              strokeWidth="2.5"
              strokeDasharray="7 5"
            />
            <path
              d={`M160 100H${160 + raio}`}
              fill="none"
              stroke="#111111"
              strokeWidth="2.5"
            />
            <text
              x={160 + Math.max(raio / 2, 36)}
              y="124"
              textAnchor="middle"
              fontSize="15"
              fontWeight="800"
              fill="#111111"
              paintOrder="stroke"
              stroke="#F4F2EC"
              strokeWidth="5"
              strokeLinejoin="round"
            >
              {area} m
            </text>
            <rect
              x="146"
              y="86"
              width="28"
              height="28"
              rx="7"
              fill="#111111"
              stroke="#FFFFFF"
              strokeWidth="2.5"
            />
            <path
              d="M152 92h6v6h-6zM162 92h6v6h-6zM152 102h6v6h-6zM163 103h4v4h-4z"
              fill="#FFFFFF"
            />
          </svg>

          <fieldset className={estilos.grupo}>
            <legend>Área do carimbo automático</legend>
            <div className={estilos.areas}>
              {areasSugeridas.map((m) => (
                <button
                  key={m}
                  type="button"
                  aria-pressed={area === m}
                  className={estilos.opcaoDeArea}
                  onClick={() => {
                    setArea(m);
                    setSalvo(false);
                  }}
                >
                  {m} m
                </button>
              ))}
            </div>
            <p className={estilos.apoio}>
              Quem passar a até {area} m do painel ganha o carimbo sozinho.
            </p>
          </fieldset>

          <div className={estilos.bloco}>
            <div className={estilos.linhaQr}>
              <strong>QR do painel</strong>
              <Selo tom={ponto.qr.tom}>{ponto.qr.texto}</Selo>
            </div>
            <p className={estilos.texto}>{ponto.qr.detalhe}</p>
            <div className={comum.opcoes}>
              <button type="button" className={`botao ${estilos.botaoMenor}`}>
                <Icone nome="qr" tamanho={20} />
                Gerar novo QR
              </button>
              <button type="button" className={`botao ${estilos.botaoMenor}`}>
                Baixar para imprimir
              </button>
            </div>
            <p className={estilos.apoio}>O QR antigo deixa de valer na hora.</p>
          </div>

          <div className={`${estilos.bloco} ${estilos.salvar}`}>
            <button
              type="button"
              className={`botao botao-primario ${estilos.botaoSalvar}`}
              onClick={() => setSalvo(true)}
            >
              Salvar alterações
            </button>
            <button
              type="button"
              className={estilos.cancelar}
              onClick={() => {
                setArea(ponto.area);
                setSalvo(false);
              }}
            >
              Cancelar
            </button>
            <span role="status" className={estilos.apoio}>
              {salvo ? "Salvo só nesta página até a API chegar." : ""}
            </span>
          </div>
        </section>
      </div>
    </>
  );
}
