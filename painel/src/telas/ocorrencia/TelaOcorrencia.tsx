import { useState } from "react";
import { Link } from "react-router";
import { Icone } from "../../componentes/Icone";
import { emergencias, ocorrencia as oc } from "../../dados/ocorrencia";
import { Rotas } from "../../navegacao";
import { MapaLocal } from "./MapaLocal";
import comum from "../Previa.module.css";
import estilos from "./TelaOcorrencia.module.css";

/**
 * Ocorrência SOS aberta. Só visual: copiar as coordenadas funciona;
 * salvar a anotação e encerrar ainda não gravam nada.
 */
export function TelaOcorrencia() {
  const [copiado, setCopiado] = useState(false);
  const [anotacao, setAnotacao] = useState(oc.anotacao);
  const [salva, setSalva] = useState(false);

  async function copiarCoordenadas() {
    try {
      await navigator.clipboard.writeText(oc.ultimaPosicao.coordenadas);
      setCopiado(true);
    } catch {
      setCopiado(false);
    }
  }

  return (
    <>
      <Link to={Rotas.visaoGeral} className={estilos.voltar}>
        <Icone nome="voltar" tamanho={18} espessura={3} />
        Visão geral
      </Link>

      <header className={estilos.topo}>
        <div className={estilos.linhaTopo}>
          <div className={estilos.titulos}>
            <span className={estilos.sobretitulo}>
              SOS ativo · {oc.haQuantoTempo}
            </span>
            <h1>{oc.peregrina}</h1>
            <span className={estilos.ondeApertou}>
              Apertou SOS às {oc.apertouAs} · {oc.onde} · {oc.trecho}
            </span>
          </div>
          <span className={estilos.responsavel}>
            Com {oc.responsavel.nome} desde {oc.responsavel.desde}
          </span>
        </div>
        <div className={comum.acoes}>
          <a href={`tel:${oc.celular.tel}`} className={estilos.ligarPeregrina}>
            <Icone nome="telefone" tamanho={22} />
            Ligar para {oc.primeiroNome}
          </a>
          {emergencias.map((e) => (
            <a
              key={e.numero}
              href={`tel:${e.numero}`}
              className={estilos.ligarEmergencia}
            >
              <span className="mono">{e.numero}</span> {e.nome}
            </a>
          ))}
        </div>
      </header>

      <div className={comum.colunas}>
        <div className={estilos.principal}>
          <section aria-labelledby="onde-titulo" className={comum.cartao}>
            <div className={estilos.titulos}>
              <h2 id="onde-titulo">Onde ela está</h2>
              <span className={estilos.apoio}>
                Última posição às {oc.ultimaPosicao.hora},{" "}
                {oc.ultimaPosicao.meio} · precisão de{" "}
                {oc.ultimaPosicao.precisao}
              </span>
            </div>
            <MapaLocal />
            <div className={estilos.coordenadas}>
              <div className={estilos.titulos}>
                <span className={estilos.apoio} id="coordenadas-rotulo">
                  Coordenadas para o resgate
                </span>
                <span
                  className={`mono ${estilos.numeros}`}
                  aria-labelledby="coordenadas-rotulo"
                >
                  {oc.ultimaPosicao.coordenadas}
                </span>
              </div>
              <button
                type="button"
                className={`botao ${estilos.copiar}`}
                onClick={copiarCoordenadas}
              >
                <Icone nome={copiado ? "check" : "copiar"} tamanho={20} />
                {copiado ? "Copiado" : "Copiar"}
              </button>
            </div>
            <ul className={estilos.sinais} aria-label="Situação do celular">
              {oc.sinais.map((s) => (
                <li key={s.texto}>
                  {s.icone && <Icone nome={s.icone} tamanho={20} />}
                  {s.texto}
                </li>
              ))}
            </ul>
          </section>

          <section aria-labelledby="tempo-titulo" className={comum.cartao}>
            <h2 id="tempo-titulo">Linha do tempo</h2>
            <ol className={estilos.tempo}>
              {oc.linhaDoTempo.map((p, i) => (
                <li key={i}>
                  <span className={`mono ${estilos.hora}`}>{p.hora}</span>
                  <span aria-hidden="true" className={estilos.trilho}>
                    <span
                      className={
                        p.tipo === "sos"
                          ? `${estilos.ponto} ${estilos.pontoSos}`
                          : estilos.ponto
                      }
                    />
                    <span className={estilos.linha} />
                  </span>
                  <span className={estilos.passo}>
                    <strong>{p.titulo}</strong>
                    <span>{p.detalhe}</span>
                  </span>
                </li>
              ))}
              <li>
                <span className={`${estilos.hora} ${estilos.agora}`}>
                  Agora
                </span>
                <span aria-hidden="true" className={estilos.trilho}>
                  <span className={`${estilos.ponto} ${estilos.pontoAgora}`} />
                </span>
                <span className={`${estilos.passo} ${estilos.ultimoPasso}`}>
                  <strong>{oc.proximoPasso.titulo}</strong>
                  <span>{oc.proximoPasso.detalhe}</span>
                </span>
              </li>
            </ol>
            <div className={estilos.encerrar}>
              <button type="button" className="botao">
                Encerrar ocorrência
              </button>
              <span>
                Pede o motivo: resgatada, resolvido por telefone ou alarme
                falso.
              </span>
            </div>
          </section>
        </div>

        <div className={comum.lateral}>
          <section
            aria-labelledby="peregrina-titulo"
            className={estilos.peregrina}
          >
            <div className={estilos.quem}>
              <span aria-hidden="true" className={estilos.avatar}>
                {oc.iniciais}
              </span>
              <div className={estilos.titulos}>
                <h2 id="peregrina-titulo">Peregrina</h2>
                <span className={estilos.apoio}>
                  {oc.modo} · {oc.saida}
                </span>
              </div>
            </div>
            <dl className={estilos.dados}>
              <dt>Celular</dt>
              <dd>{oc.celular.exibido}</dd>
              <dt>Documento</dt>
              <dd>
                <span className="mono">{oc.documentoMascarado}</span>
              </dd>
              <dt>Carimbos</dt>
              <dd>{oc.carimbos}</dd>
            </dl>
            <div className={estilos.contato}>
              <span className={estilos.sobretituloEscuro}>
                Contato de emergência
              </span>
              <strong>{oc.contato.nome}</strong>
              <span className={estilos.telefoneContato}>
                {oc.contato.exibido}
              </span>
              <span className={estilos.recebeu}>
                <Icone nome="check" tamanho={18} espessura={3} />
                Recebeu o SMS às {oc.contato.recebeuSmsAs}
              </span>
              <a
                href={`tel:${oc.contato.tel}`}
                className={`botao ${estilos.ligarContato}`}
              >
                <Icone nome="telefone" tamanho={20} />
                Ligar para o {oc.contato.primeiroNome}
              </a>
            </div>
          </section>

          <section aria-labelledby="saude-titulo" className={comum.cartao}>
            <div className={estilos.tituloComIcone}>
              <Icone nome="cadeado" tamanho={22} />
              <h2 id="saude-titulo">Saúde</h2>
            </div>
            <dl className={estilos.dados}>
              {oc.saude.map((s) => (
                <div key={s.rotulo} className={estilos.parDeDados}>
                  <dt>{s.rotulo}</dt>
                  <dd>{s.valor}</dd>
                </div>
              ))}
            </dl>
            <p className={estilos.apoio}>
              Aparece só durante a ocorrência. Seu acesso fica registrado.
            </p>
          </section>

          <section className={comum.cartao}>
            <label htmlFor="anotacao" className={estilos.rotuloGrande}>
              Anotações do plantão
            </label>
            <textarea
              id="anotacao"
              rows={3}
              className={comum.anotacao}
              value={anotacao}
              onChange={(e) => {
                setAnotacao(e.target.value);
                setSalva(false);
              }}
            />
            <div className={estilos.salvar}>
              <button
                type="button"
                className="botao botao-primario"
                onClick={() => setSalva(true)}
              >
                Salvar anotação
              </button>
              <span role="status" className={estilos.apoio}>
                {salva ? "Salva só nesta página até a API chegar." : ""}
              </span>
            </div>
          </section>
        </div>
      </div>
    </>
  );
}
