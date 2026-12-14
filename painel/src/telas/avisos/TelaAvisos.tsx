import { useState, type FormEvent } from "react";
import { CabecalhoDaPagina } from "../../componentes/CabecalhoDaPagina";
import { FaixaSos } from "../../componentes/FaixaSos";
import { Icone } from "../../componentes/Icone";
import {
  avisosAtivos,
  LIMITE_DO_SMS,
  rascunhoInicial,
  validades,
  type AvisoAtivo,
} from "../../dados/avisos";
import { tiposDeAviso } from "./tipos";
import { etapas } from "../../dados/visaoGeral";
import { descreverEtapas, etapasNoResumo } from "./etapas";
import comum from "../Previa.module.css";
import estilos from "./TelaAvisos.module.css";

const numerosDasEtapas = etapas.map((e) => e.numero);

/**
 * Avisos. Só visual: publicar e encerrar mexem na lista desta página;
 * nada vai para o app nem por SMS ainda.
 */
export function TelaAvisos() {
  const [tipo, setTipo] = useState(rascunhoInicial.tipo);
  const [escolhidas, setEscolhidas] = useState(rascunhoInicial.etapas);
  const [titulo, setTitulo] = useState(rascunhoInicial.titulo);
  const [mensagem, setMensagem] = useState(rascunhoInicial.mensagem);
  const [validade, setValidade] = useState(rascunhoInicial.validade);
  const [sms, setSms] = useState(rascunhoInicial.sms);
  const [ativos, setAtivos] = useState<AvisoAtivo[]>(avisosAtivos);
  const [erro, setErro] = useState("");
  const [situacao, setSituacao] = useState("");

  const todas = escolhidas.length === numerosDasEtapas.length;
  const pessoas = etapas
    .filter((e) => escolhidas.includes(e.numero))
    .reduce((soma, e) => soma + e.peregrinos, 0);
  const ondeEstao = descreverEtapas(escolhidas, numerosDasEtapas.length);
  const tipoEscolhido = tiposDeAviso.find((t) => t.id === tipo)!;

  function alternarEtapa(n: number) {
    setEscolhidas((atual) =>
      atual.includes(n)
        ? atual.filter((x) => x !== n)
        : [...atual, n].sort((a, b) => a - b),
    );
  }

  function publicar(evento: FormEvent) {
    evento.preventDefault();
    if (escolhidas.length === 0)
      return setErro("Escolha pelo menos uma etapa.");
    if (!titulo.trim()) return setErro("Escreva um título.");
    if (!mensagem.trim()) return setErro("Escreva a mensagem.");
    setErro("");
    const prazo =
      validades.find((v) => v.id === validade)?.curto || "até a data escolhida";
    const onde = etapasNoResumo(escolhidas, numerosDasEtapas.length);
    setAtivos((lista) => [
      {
        id: `novo-${Date.now()}`,
        titulo: titulo.trim(),
        detalhe: `${onde} · ${prazo}`,
      },
      ...lista,
    ]);
    setSituacao(
      `Aviso publicado nesta página${sms ? " (o SMS ainda não sai de verdade)" : ""}.`,
    );
  }

  return (
    <>
      <FaixaSos />
      <CabecalhoDaPagina
        titulo="Avisos"
        tipoDeResumo="texto"
        resumo="Chegam no app quando há sinal e ficam salvos no celular. SMS só para o que é urgente."
      />

      <div className={comum.colunas}>
        <form
          aria-labelledby="novo-titulo"
          className={estilos.formulario}
          onSubmit={publicar}
          noValidate
        >
          <h2 id="novo-titulo">Novo aviso</h2>

          <fieldset className={comum.grupo}>
            <legend>Tipo</legend>
            <div className={comum.opcoes}>
              {tiposDeAviso.map((t) => (
                <button
                  key={t.id}
                  type="button"
                  aria-pressed={tipo === t.id}
                  className={estilos.tipo}
                  onClick={() => setTipo(t.id)}
                >
                  {tipo === t.id && <Icone nome={t.icone} tamanho={18} />}
                  {t.rotulo}
                </button>
              ))}
            </div>
          </fieldset>

          <fieldset className={comum.grupo}>
            <legend>Para quem está nas etapas</legend>
            <div className={comum.opcoes}>
              {numerosDasEtapas.map((n) => (
                <label key={n} className={estilos.etapa}>
                  <input
                    type="checkbox"
                    checked={escolhidas.includes(n)}
                    onChange={() => alternarEtapa(n)}
                  />
                  {n}
                </label>
              ))}
              <label className={estilos.etapa}>
                <input
                  type="checkbox"
                  checked={todas}
                  onChange={() =>
                    setEscolhidas(todas ? [] : [...numerosDasEtapas])
                  }
                />
                Todas
              </label>
            </div>
            <p className={estilos.contagem}>
              {escolhidas.length === 0
                ? "Nenhuma etapa escolhida"
                : `${pessoas} peregrinos ${ondeEstao} agora`}
            </p>
          </fieldset>

          <div className={comum.campo}>
            <label htmlFor="titulo">Título</label>
            <input
              id="titulo"
              className={estilos.titulo}
              value={titulo}
              onChange={(e) => setTitulo(e.target.value)}
            />
          </div>

          <div className={comum.campo}>
            <div className={estilos.rotuloComContador}>
              <label htmlFor="mensagem">Mensagem</label>
              <span aria-live="polite">
                {mensagem.length} de {LIMITE_DO_SMS}
              </span>
            </div>
            <textarea
              id="mensagem"
              rows={3}
              maxLength={LIMITE_DO_SMS}
              aria-describedby="mensagem-dica"
              className={estilos.mensagem}
              value={mensagem}
              onChange={(e) => setMensagem(e.target.value)}
            />
            <span id="mensagem-dica" className={estilos.apoio}>
              Até {LIMITE_DO_SMS} caracteres, para caber num SMS.
            </span>
          </div>

          <div className={`${comum.campo} ${estilos.validade}`}>
            <label htmlFor="validade">Vale até</label>
            <select
              id="validade"
              value={validade}
              onChange={(e) => setValidade(e.target.value)}
            >
              {validades.map((v) => (
                <option key={v.id} value={v.id}>
                  {v.rotulo}
                </option>
              ))}
            </select>
          </div>

          <label className={estilos.sms}>
            <input
              type="checkbox"
              checked={sms}
              onChange={(e) => setSms(e.target.checked)}
            />
            <span>
              <strong>Também mandar por SMS</strong>
              <span>
                Chega mesmo sem internet. São {pessoas} SMS para quem está{" "}
                {ondeEstao}.
              </span>
            </span>
          </label>

          {erro && (
            <p role="alert" className={estilos.erro}>
              <Icone nome="alerta" tamanho={20} />
              {erro}
            </p>
          )}

          <div className={estilos.acoes}>
            <button
              type="submit"
              className={`botao botao-primario ${estilos.grande}`}
            >
              Publicar aviso
            </button>
            <button
              type="button"
              className={`botao ${estilos.grande}`}
              onClick={() =>
                setSituacao(
                  "Rascunho guardado só nesta página até a API chegar.",
                )
              }
            >
              Salvar rascunho
            </button>
          </div>
          <p role="status" className={estilos.apoio}>
            {situacao}
          </p>
        </form>

        <div className={comum.lateral}>
          <section aria-labelledby="previa-titulo" className={comum.cartao}>
            <h2 id="previa-titulo">Como aparece no app</h2>
            <div className={estilos.fundoDaPrevia}>
              <div className={estilos.previa}>
                <span
                  className={`${estilos.iconeDaPrevia} ${tipoEscolhido.risco ? estilos.risco : ""}`}
                >
                  <Icone nome={tipoEscolhido.icone} tamanho={22} />
                </span>
                <div className={estilos.textoDaPrevia}>
                  <strong>{titulo || "Título do aviso"}</strong>
                  <span>{mensagem || "A mensagem aparece aqui."}</span>
                  <span className={estilos.assinatura}>Associação · agora</span>
                </div>
              </div>
            </div>
          </section>

          <section aria-labelledby="ativos-titulo" className={comum.cartao}>
            <h2 id="ativos-titulo">Ativos agora · {ativos.length}</h2>
            <ul className={estilos.ativos}>
              {ativos.map((a) => (
                <li key={a.id}>
                  <span className={estilos.ativo}>
                    <strong>{a.titulo}</strong>
                    <span>{a.detalhe}</span>
                  </span>
                  <button
                    type="button"
                    className={`botao ${estilos.encerrar}`}
                    aria-label={`Encerrar ${a.titulo}`}
                    onClick={() =>
                      setAtivos((lista) => lista.filter((x) => x.id !== a.id))
                    }
                  >
                    Encerrar
                  </button>
                </li>
              ))}
            </ul>
            {ativos.length === 0 && (
              <p className={estilos.apoio}>Nenhum aviso ativo.</p>
            )}
            <p className={`${estilos.apoio} ${estilos.rodape}`}>
              Rodovia à frente, anoitecer e saída da rota o app avisa sozinho.
              Não precisa criar aviso para isso.
            </p>
          </section>
        </div>
      </div>
    </>
  );
}
