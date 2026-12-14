import { useEffect, useRef, useState } from "react";
import { mensagem, pedir, useDados } from "../../api";
import { CabecalhoDaPagina } from "../../componentes/CabecalhoDaPagina";
import { Icone } from "../../componentes/Icone";
import { etapasNoResumo } from "./etapas";
import { tiposDeAviso, type TipoDeAviso } from "./tipos";
import { comFuso, prazoValido, prazos, useRelogio, validade } from "./validade";
import comum from "../Previa.module.css";
import css from "./TelaAvisos.module.css";

type Etapa = { number: number; start_town: string; end_town: string };
type Conteudo = {
  kind: TipoDeAviso;
  title: string;
  message: string;
  stages: number[];
  expires_at: string;
};
type Pedido = Conteudo & { id: string; route_version: number };
type Aviso = Conteudo & { id: string; published_at: string };
type Lista = { route_version: number; stages: Etapa[]; notices: Aviso[] };
type Rascunho = {
  tipo?: TipoDeAviso;
  titulo: string;
  texto: string;
  etapas: number[];
  data: string;
  versao?: number;
};
const vazio: Rascunho = {
  tipo: undefined,
  titulo: "",
  texto: "",
  etapas: [],
  data: "",
  versao: undefined,
};

function Cartao({ aviso, total }: { aviso: Conteudo; total: number }) {
  const tipo = tiposDeAviso.find((t) => t.id === aviso.kind)!;
  return (
    <div className={css.previa}>
      <span className={css.iconeDaPrevia + (tipo.risco ? " " + css.risco : "")}>
        <Icone nome={tipo.icone} tamanho={22} />
      </span>
      <div className={css.textoDaPrevia}>
        <span className={css.assinatura}>
          {tipo.rotulo} · {etapasNoResumo(aviso.stages, total)}
        </span>
        <strong>{aviso.title}</strong>
        <span className={css.texto}>{aviso.message}</span>
        <span className={css.assinatura}>
          Até {validade(aviso.expires_at)} (Brasília)
        </span>
      </div>
    </div>
  );
}

function Ativos({
  lista,
  agora,
  ocupado,
  encerrar,
}: {
  lista: Lista;
  agora: number;
  ocupado: boolean;
  encerrar: (id: string) => void;
}) {
  const [confirmacao, escolher] = useState("");
  const ativos = lista.notices.filter((a) => Date.parse(a.expires_at) > agora);
  return (
    <section aria-labelledby="ativos" className={comum.cartao}>
      <h2 id="ativos">Ativos agora · {ativos.length}</h2>
      {ativos.length === 0 && (
        <p className={comum.apoio}>Nenhum aviso ativo.</p>
      )}
      <ul className={css.ativos}>
        {ativos.map((a) => (
          <li key={a.id}>
            <Cartao aviso={a} total={lista.stages.length} />
            {confirmacao === a.id ? (
              <>
                <p className={comum.apoio}>
                  Encerrar este aviso? Quem estiver sem internet ainda poderá
                  vê-lo até o vencimento.
                </p>
                <div className={comum.acoes}>
                  <button
                    className="botao botao-primario"
                    disabled={ocupado}
                    onClick={() => encerrar(a.id)}
                  >
                    Confirmar encerramento
                  </button>
                  <button
                    className="botao"
                    disabled={ocupado}
                    onClick={() => escolher("")}
                  >
                    Cancelar
                  </button>
                </div>
              </>
            ) : (
              <button
                className="botao"
                disabled={ocupado}
                aria-label={"Encerrar " + a.title}
                onClick={() => escolher(a.id)}
              >
                Encerrar
              </button>
            )}
          </li>
        ))}
      </ul>
    </section>
  );
}

type Edicao = {
  lista: Lista;
  agora: number;
  rascunho: Rascunho;
  editar: (parte: Partial<Rascunho>) => void;
  ocupado: boolean;
  tentativa?: Pedido;
  publicar: (pedido: Pedido) => void;
};

function NovoAviso({
  lista,
  agora,
  rascunho,
  editar,
  ocupado,
  tentativa,
  publicar,
}: Edicao) {
  const { tipo, titulo, texto, data } = rascunho;
  // Mesmo número em outra versão pode identificar outro trecho.
  const etapas = rascunho.versao === lista.route_version ? rascunho.etapas : [];
  const todas = etapas.length === lista.stages.length;
  const escolher = (numeros: number[]) =>
    editar({ etapas: numeros, versao: lista.route_version });
  const { hoje, amanha, maximo } = prazos(agora);
  const fim = comFuso(data);
  const tamanhoTitulo = [...titulo.trim()].length;
  const tamanhoTexto = [...texto.trim()].length;
  const conteudo =
    tipo && etapas.length && tamanhoTitulo && tamanhoTexto && fim
      ? {
          kind: tipo,
          title: titulo.trim(),
          message: texto.trim(),
          stages: etapas,
          expires_at: fim,
        }
      : undefined;
  const permitido =
    conteudo &&
    tamanhoTitulo <= 80 &&
    tamanhoTexto <= 160 &&
    prazoValido(fim, agora);

  return (
    <form
      className={css.formulario}
      aria-labelledby="novo"
      noValidate
      onSubmit={(evento) => {
        evento.preventDefault();
        if (ocupado) return;
        if (tentativa) publicar(tentativa);
        else if (permitido)
          publicar({
            ...conteudo,
            id: crypto.randomUUID(),
            route_version: lista.route_version,
          });
      }}
    >
      <h2 id="novo">Novo aviso</h2>
      <p className={comum.apoio}>
        O texto é público. Não inclua dados pessoais.
      </p>
      <fieldset className={comum.grupo} disabled={ocupado}>
        <legend>Tipo</legend>
        <div className={css.tipos}>
          {tiposDeAviso.map((t) => (
            <button
              key={t.id}
              type="button"
              className={css.tipo}
              aria-pressed={tipo === t.id}
              onClick={() => editar({ tipo: t.id })}
            >
              <Icone nome={t.icone} tamanho={18} />
              {t.rotulo}
            </button>
          ))}
        </div>
      </fieldset>
      <fieldset className={comum.grupo} disabled={ocupado}>
        <legend>Etapas da rota</legend>
        <div className={css.trechos}>
          <label className={css.etapa}>
            <input
              type="checkbox"
              checked={todas}
              onChange={() =>
                escolher(todas ? [] : lista.stages.map((e) => e.number))
              }
            />
            Todas
          </label>
          {lista.stages.map((e) => {
            const n = e.number;
            const marcada = etapas.includes(n);
            return (
              <label key={n} className={css.trecho}>
                <input
                  type="checkbox"
                  checked={marcada}
                  onChange={() =>
                    escolher(
                      marcada
                        ? etapas.filter((x) => x !== n)
                        : [...etapas, n].sort((a, b) => a - b),
                    )
                  }
                />
                {n}. {e.start_town} → {e.end_town}
              </label>
            );
          })}
        </div>
      </fieldset>
      <div className={comum.campo}>
        <div className={css.rotuloComContador}>
          <label htmlFor="titulo">Título</label>
          <span id="conta-titulo">{tamanhoTitulo} de 80</span>
        </div>
        <input
          className={css.titulo}
          id="titulo"
          value={titulo}
          disabled={ocupado}
          onChange={(e) => editar({ titulo: e.target.value })}
          aria-describedby="conta-titulo"
          aria-invalid={tamanhoTitulo > 80}
        />
      </div>
      <div className={comum.campo}>
        <div className={css.rotuloComContador}>
          <label htmlFor="mensagem">Mensagem</label>
          <span id="conta-mensagem">{tamanhoTexto} de 160</span>
        </div>
        <textarea
          className={css.mensagem}
          id="mensagem"
          rows={3}
          value={texto}
          disabled={ocupado}
          onChange={(e) => editar({ texto: e.target.value })}
          aria-describedby="conta-mensagem"
          aria-invalid={tamanhoTexto > 160}
        />
      </div>
      <div className={comum.campo}>
        <label htmlFor="validade">Vale até (horário de Brasília)</label>
        <div className={comum.opcoes}>
          {hoje && (
            <button
              type="button"
              className="botao"
              disabled={ocupado}
              onClick={() => editar({ data: hoje })}
            >
              Hoje às 20h
            </button>
          )}
          <button
            type="button"
            className="botao"
            disabled={ocupado}
            onClick={() => editar({ data: amanha })}
          >
            Amanhã às 8h
          </button>
        </div>
        <input
          className={css.titulo}
          id="validade"
          type="datetime-local"
          max={maximo}
          value={data}
          disabled={ocupado}
          onChange={(e) => editar({ data: e.target.value })}
          aria-describedby="prazo"
          aria-invalid={!!data && !prazoValido(fim, agora)}
        />
        <span id="prazo" className={comum.apoio}>
          Escolha uma data e hora futuras, no máximo daqui a sete dias.
        </span>
      </div>
      {conteudo && (
        <section aria-labelledby="previa" className={css.fundoDaPrevia}>
          <h3 id="previa" className={css.chamada}>
            Prévia
          </h3>
          <Cartao aviso={conteudo} total={lista.stages.length} />
        </section>
      )}
      <button
        type="submit"
        className="botao botao-primario"
        disabled={ocupado || (!permitido && !tentativa)}
      >
        {tentativa ? "Tentar publicar de novo" : "Publicar aviso"}
      </button>
    </form>
  );
}

async function enviar(pedido: Pedido | string, signal: AbortSignal) {
  if (typeof pedido === "string") {
    await pedir("notices/" + pedido + "/close", {}, "POST", signal);
    return "Aviso encerrado.";
  }
  const resposta = await pedir<{ id: string; active: boolean }>(
    "notices",
    pedido,
    "POST",
    signal,
  );
  if (resposta.id !== pedido.id || typeof resposta.active !== "boolean")
    throw new TypeError();
  return resposta.active ? "Aviso publicado." : "O aviso já não está ativo.";
}

// O retorno fica acima das duas colunas, até em telas estreitas.
function focarRetorno(elemento: HTMLParagraphElement | null) {
  elemento?.focus();
}

export function Avisos() {
  const { dados, erro, recarregar } = useDados<Lista>("notices");
  const agora = useRelogio(dados?.notices);
  const [rascunho, definir] = useState(vazio);
  const [tentativa, guardar] = useState<Pedido>();
  const [ocupado, aguardar] = useState(false);
  const [falha, avisar] = useState("");
  const [situacao, confirmar] = useState("");
  const controle = useRef<AbortController | null>(null);
  useEffect(() => () => controle.current?.abort(), []);

  function editar(parte: Partial<Rascunho>) {
    definir({ ...rascunho, ...parte });
    guardar(undefined);
    avisar("");
    confirmar("");
  }

  function falhou(e: unknown, pedido: Pedido | string) {
    const codigo = e instanceof Error && "status" in e ? Number(e.status) : 0;
    if (codigo === 409) {
      editar({ etapas: [] });
      avisar(
        "A rota ou o pedido mudou. Confira as etapas novamente antes de publicar.",
      );
      recarregar();
    } else if (typeof pedido !== "string" && (!codigo || codigo >= 500)) {
      // A resposta pode ter se perdido depois da gravação.
      guardar(pedido);
      avisar(
        "Não foi possível confirmar a publicação. Tente de novo com os mesmos dados ou atualize a lista. Editar cria outro pedido.",
      );
    } else
      avisar(
        codigo
          ? mensagem(e)
          : "Não foi possível confirmar o encerramento. Tente de novo.",
      );
  }

  async function gravar(pedido: Pedido | string) {
    if (controle.current) return;
    if (
      typeof pedido !== "string" &&
      !tentativa &&
      !prazoValido(pedido.expires_at, Date.now())
    ) {
      avisar("Confira a validade antes de publicar.");
      return;
    }
    const atual = new AbortController();
    controle.current = atual;
    aguardar(true);
    avisar("");
    confirmar("");
    try {
      const resultado = await enviar(
        pedido,
        AbortSignal.any([atual.signal, AbortSignal.timeout(15_000)]),
      );
      if (atual.signal.aborted) return;
      if (typeof pedido !== "string") editar(vazio);
      confirmar(resultado);
      recarregar();
    } catch (e) {
      if (!atual.signal.aborted) falhou(e, pedido);
    } finally {
      controle.current = null;
      aguardar(false);
    }
  }

  return (
    <>
      <CabecalhoDaPagina
        titulo="Avisos"
        tipoDeResumo="texto"
        resumo="O app consulta os avisos quando há conexão. Para corrigir um aviso, encerre-o e publique outro."
        acao={
          <button className="botao" disabled={ocupado} onClick={recarregar}>
            Atualizar
          </button>
        }
      />
      {erro && <p role="alert">{erro}</p>}
      {falha && (
        <p role="alert" className={css.erro} tabIndex={-1} ref={focarRetorno}>
          {falha}
        </p>
      )}
      {situacao && (
        <p role="status" tabIndex={-1} ref={focarRetorno}>
          {situacao}
        </p>
      )}
      {!dados && !erro && <p role="status">Consultando avisos…</p>}
      {dados && (
        <div className={comum.colunas}>
          <NovoAviso
            lista={dados}
            agora={agora}
            rascunho={rascunho}
            editar={editar}
            ocupado={ocupado}
            tentativa={tentativa}
            publicar={gravar}
          />
          <div className={comum.lateral}>
            <Ativos
              lista={dados}
              agora={agora}
              ocupado={ocupado}
              encerrar={gravar}
            />
          </div>
        </div>
      )}
    </>
  );
}
