import { useEffect, useRef, useState } from "react";
import { Link, useSearchParams } from "react-router";
import { pedir, useDados } from "../../api";
import { CabecalhoDaPagina } from "../../componentes/CabecalhoDaPagina";
import { Rotas } from "../../navegacao";
import { Revisoes } from "../Equipe";
import equipe from "../Equipe.module.css";
import comum from "../Previa.module.css";
import css from "./FilasDeRevisao.module.css";

const cidades = {
  "mogi-das-cruzes": "Mogi das Cruzes",
  guararema: "Guararema",
  "santa-branca": "Santa Branca",
  paraibuna: "Paraibuna",
  "redencao-da-serra": "Redenção da Serra",
  taubate: "Taubaté",
  pindamonhangaba: "Pindamonhangaba",
  roseira: "Roseira",
  aparecida: "Aparecida",
};
const situacao = {
  received: "Recebido",
  in_review: "Em revisão",
  approved: "Aprovado · PDF pendente",
  issued: "Emitido para teste",
  rejected: "Recusado",
};
const passagem = {
  approved: "Validada",
  missing: "Sem carimbo",
  rejected: "Recusada",
  pending: "Pendente",
};
type Pedido = {
  id: string;
  name: string;
  mode: "walk" | "bike";
  status: keyof typeof situacao;
  cities: { city: keyof typeof cidades; status: keyof typeof passagem }[];
  reasons: string[];
  can_approve: boolean;
};
type Decisao = "approved" | "rejected";
type Envio = {
  ocupado: boolean;
  enviar: (id: string, decisao: Decisao, motivo: string) => void;
};

function focar(elemento: HTMLElement | null) {
  elemento?.focus();
}

function Decidir({ pedido, ocupado, enviar }: Envio & { pedido: Pedido }) {
  const [decisao, escolher] = useState<Decisao>();
  const [texto, escrever] = useState("");
  const motivo = texto.trim();
  const excedeu = [...motivo].length > 500;
  const podeAprovar =
    pedido.can_approve &&
    pedido.cities.length === Object.keys(cidades).length &&
    Object.keys(cidades).every((slug) =>
      pedido.cities.some((c) => c.city === slug && c.status === "approved"),
    );
  if (!decisao)
    return (
      <>
        {!podeAprovar && (
          <p>Para aprovar, é preciso validar as nove cidades nos carimbos.</p>
        )}
        <div className={comum.acoes}>
          <button
            disabled={ocupado || !podeAprovar}
            onClick={() => escolher("approved")}
          >
            Aprovar pedido
          </button>
          <button
            className={equipe.recusa}
            disabled={ocupado}
            onClick={() => escolher("rejected")}
          >
            Recusar pedido
          </button>
        </div>
      </>
    );
  return (
    <form
      className={css.decisao}
      onSubmit={(e) => {
        e.preventDefault();
        if (!ocupado && motivo && !excedeu) enviar(pedido.id, decisao, motivo);
      }}
    >
      <label>
        Motivo da decisão
        <textarea
          ref={focar}
          required
          rows={3}
          autoComplete="off"
          disabled={ocupado}
          aria-describedby={"dica-" + pedido.id}
          aria-invalid={excedeu}
          value={texto}
          onChange={(e) => escrever(e.target.value)}
        />
      </label>
      <p id={"dica-" + pedido.id} className={comum.apoio}>
        Não inclua dados pessoais. Só a primeira decisão fica registrada.{" "}
        {excedeu && <strong role="alert">Use no máximo 500 caracteres.</strong>}
      </p>
      <div className={comum.acoes}>
        <button type="submit" disabled={ocupado || !motivo || excedeu}>
          {decisao === "approved" ? "Confirmar aprovação" : "Confirmar recusa"}
        </button>
        <button
          type="button"
          className={equipe.recusa}
          disabled={ocupado}
          onClick={() => {
            escolher(undefined);
            escrever("");
          }}
        >
          Cancelar
        </button>
      </div>
    </form>
  );
}

function descreverMotivo(motivo: string) {
  const ponto = motivo.split(":", 1)[0] as keyof typeof cidades;
  return Object.hasOwn(cidades, ponto)
    ? cidades[ponto] + motivo.slice(ponto.length)
    : motivo;
}

function Detalhe({ pedido, ...envio }: Envio & { pedido: Pedido }) {
  return (
    <div id={"pedido-" + pedido.id} className={css.detalhe}>
      <ul aria-label="Passagens da rota" className={css.cidades}>
        {pedido.cities.map((c) => (
          <li key={c.city}>
            {cidades[c.city]} <strong>{passagem[c.status]}</strong>
          </li>
        ))}
      </ul>
      {pedido.reasons.length > 0 && (
        <div>
          <h3>Motivos da revisão</h3>
          <ul>
            {pedido.reasons.map((motivo) => (
              <li key={motivo}>{descreverMotivo(motivo)}</li>
            ))}
          </ul>
        </div>
      )}
      {pedido.status === "in_review" && <Decidir pedido={pedido} {...envio} />}
    </div>
  );
}

function falha(erro: unknown) {
  const status = erro instanceof Error && "status" in erro ? erro.status : 0;
  switch (status) {
    case 403:
      return "Sua conta não tem permissão para decidir.";
    case 409:
    case 404:
      return "O pedido mudou. Confira a lista atualizada antes de decidir.";
    case 422:
      return "A decisão não foi aceita. Confira o motivo antes de tentar novamente.";
    default:
      return "Não foi possível confirmar a decisão. Confira a situação antes de tentar novamente.";
  }
}

function Pedidos() {
  const { dados, erro, status, recarregar } = useDados<{ items: Pedido[] }>(
    "certificates",
  );
  const [aberto, abrir] = useState<string>();
  const [ocupado, aguardar] = useState(false);
  const [retorno, avisar] = useState<{ texto: string; erro: boolean }>();
  const controle = useRef<AbortController | null>(null);
  useEffect(() => () => controle.current?.abort(), []);

  function atualizar() {
    abrir(undefined);
    recarregar();
  }

  async function enviar(id: string, decision: Decisao, reason: string) {
    if (controle.current) return;
    const atual = new AbortController();
    controle.current = atual;
    aguardar(true);
    avisar(undefined);
    try {
      const resposta = await pedir(
        "certificates/" + encodeURIComponent(id) + "/decision",
        { decision, reason },
        "POST",
        AbortSignal.any([atual.signal, AbortSignal.timeout(15000)]),
      );
      if (resposta !== undefined) throw new TypeError();
      if (!atual.signal.aborted)
        avisar({
          texto:
            decision === "approved"
              ? "Aprovação registrada. A emissão é uma etapa separada."
              : "Recusa registrada.",
          erro: false,
        });
    } catch (e) {
      if (!atual.signal.aborted) avisar({ texto: falha(e), erro: true });
    } finally {
      controle.current = null;
      if (!atual.signal.aborted) {
        aguardar(false);
        atualizar();
      }
    }
  }
  return (
    <section className={equipe.pagina}>
      <CabecalhoDaPagina
        titulo="Pedidos de certificado"
        resumo="Ensaio sem validade. Até 100 pedidos, com prioridade para os que estão em revisão. Aprovar não altera os carimbos nem confirma a emissão."
        tipoDeResumo="texto"
        acao={
          <button
            disabled={ocupado}
            onClick={() => {
              avisar(undefined);
              atualizar();
            }}
          >
            Atualizar
          </button>
        }
      />
      {retorno && (
        <p role={retorno.erro ? "alert" : "status"} tabIndex={-1} ref={focar}>
          {retorno.texto}
        </p>
      )}
      {erro && (
        <p role="alert">
          {status === 403
            ? "Apenas revisores autorizados podem consultar os pedidos."
            : "Não foi possível consultar os pedidos. Tente atualizar."}
        </p>
      )}
      {!dados && !erro && <p role="status">Consultando pedidos…</p>}
      {dados?.items.length === 0 && <p>Nenhum pedido de certificado.</p>}
      {dados?.items.map((pedido) => {
        const visivel = aberto === pedido.id;
        return (
          <article key={pedido.id} className={equipe.cartao}>
            <div className={css.topo}>
              <div>
                <h2>{pedido.name}</h2>
                <p>
                  {pedido.mode === "bike" ? "Bicicleta" : "A pé"} ·{" "}
                  {situacao[pedido.status]}
                </p>
              </div>
              <button
                disabled={ocupado}
                aria-expanded={visivel}
                aria-controls={visivel ? "pedido-" + pedido.id : undefined}
                aria-label={
                  (visivel ? "Fechar pedido de " : "Ver pedido de ") +
                  pedido.name
                }
                onClick={() => {
                  abrir(visivel ? undefined : pedido.id);
                  avisar(undefined);
                }}
              >
                {visivel ? "Fechar pedido" : "Ver pedido"}
              </button>
            </div>
            {visivel && (
              <Detalhe pedido={pedido} ocupado={ocupado} enviar={enviar} />
            )}
          </article>
        );
      })}
    </section>
  );
}

export function FilasDeRevisao() {
  const [busca] = useSearchParams();
  const pedidos = busca.get("fila") === "pedidos";
  return (
    <>
      <nav className={comum.opcoes} aria-label="Filas de revisão">
        <Link
          className={pedidos ? "botao" : "botao botao-primario"}
          aria-current={pedidos ? undefined : "page"}
          to={Rotas.certificados}
        >
          Carimbos
        </Link>
        <Link
          className={pedidos ? "botao botao-primario" : "botao"}
          aria-current={pedidos ? "page" : undefined}
          to="?fila=pedidos"
        >
          Pedidos de certificado
        </Link>
      </nav>
      {pedidos ? <Pedidos /> : <Revisoes />}
    </>
  );
}
