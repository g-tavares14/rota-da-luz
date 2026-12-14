import { useEffect, useState } from "react";
import { mensagem, pedir } from "../../api";
import { CabecalhoDaPagina } from "../../componentes/CabecalhoDaPagina";
import {
  horario,
  useConsultaDePlantao,
  usePlantao,
  type Alerta,
} from "./Plantao";
import css from "../Equipe.module.css";

const avisos = {
  no_contact: "Sem contato no momento do pedido",
  pending: "Pendente",
  failed: "Falhou",
  simulated: "Simulação, sem envio real",
  accepted: "Aceito pelo provedor, sem confirmação de entrega",
  delivered: "Entrega confirmada",
};

type Posicao = {
  recorded_at: string;
  lat: number;
  lon: number;
  accuracy_m: number;
  age_s: number;
};

type Detalhe = Alerta & {
  walk_position?: Posicao | null;
  recorded_at: string;
  acknowledged_at: string | null;
  name: string | null;
  phone: string | null;
  mode: "bike" | "walk" | null;
  emergency_name: string | null;
  emergency_phone: string | null;
  contact_status: keyof typeof avisos;
  battery_pct: number | null;
  position_at: string | null;
  accuracy_m: number | null;
  lat: number | null;
  lon: number | null;
  provisional: boolean | null;
};

// Descontar também a espera pela API. Ocultar entre consultas se a leitura
// expirar ou se a aba perder visibilidade; só uma resposta nova a reinstala.
function Caminhada({ ponto, inicio }: { ponto: Posicao; inicio: number }) {
  const [prazo] = useState(
    () => (600 - ponto.age_s) * 1000 - Math.max(0, Date.now() - inicio),
  );
  const [oculta, ocultar] = useState(() => document.hidden || !(prazo > 0));
  useEffect(() => {
    const esconder = () => ocultar(true);
    const limite = window.setTimeout(esconder, Math.min(10_000, prazo));
    document.addEventListener("visibilitychange", esconder);
    return () => {
      window.clearTimeout(limite);
      document.removeEventListener("visibilitychange", esconder);
    };
  }, [prazo]);
  if (oculta) return null;
  return (
    <div>
      <h2>Última posição compartilhada na caminhada</h2>
      <p>
        {ponto.lat}, {ponto.lon} · Precisão de {ponto.accuracy_m} m ·{" "}
        {horario(ponto.recorded_at)}
      </p>
      <p>
        Idade na consulta:{" "}
        {ponto.age_s < 60
          ? "menos de 1 min"
          : Math.floor(ponto.age_s / 60) + " min"}
        . Não é uma posição em tempo real.
      </p>
    </div>
  );
}

function Dados({ item, inicio }: { item: Detalhe; inicio?: number }) {
  const modos = { bike: "Bicicleta", walk: "A pé" };
  return (
    <>
      <div className={css.grade}>
        <div>
          <h2>{item.name ?? "Nome não informado"}</h2>
          <p>{item.mode ? modos[item.mode] : "Modalidade não informada"}</p>
          {item.phone ? (
            <a href={"tel:" + item.phone}>
              Ligar para o peregrino: {item.phone}
            </a>
          ) : (
            <p>Telefone indisponível</p>
          )}
        </div>
        <div>
          <h2>Contato de emergência</h2>
          <p>{item.emergency_name ?? "Sem contato cadastrado"}</p>
          {item.emergency_phone && (
            <a href={"tel:" + item.emergency_phone}>
              Ligar para o contato: {item.emergency_phone}
            </a>
          )}
          <p>Aviso no momento do pedido: {avisos[item.contact_status]}</p>
        </div>
      </div>
      <div>
        <h2>Última posição enviada pelo SOS</h2>
        {item.position_at ? (
          <p>
            {item.lat}, {item.lon} · Precisão de {item.accuracy_m} m ·{" "}
            {horario(item.position_at)}
          </p>
        ) : (
          <p>Posição indisponível</p>
        )}
        <p>
          Pedido: {horario(item.recorded_at)} · Bateria:{" "}
          {item.battery_pct === null ? "desconhecida" : item.battery_pct + "%"}
        </p>
        {item.provisional && (
          <p>
            <strong>Rota provisória.</strong> Confirme a localização com o
            peregrino.
          </p>
        )}
      </div>
      {item.status === "acknowledged" &&
        item.walk_position &&
        inicio !== undefined && (
          <Caminhada key={inicio} ponto={item.walk_position} inicio={inicio} />
        )}
      {item.acknowledged_at && (
        <p>
          Assumida por {item.owner} em {horario(item.acknowledged_at)}.
        </p>
      )}
    </>
  );
}

function Atendimento({ id, voltar }: { id: string; voltar: () => void }) {
  const lista = usePlantao();
  const rota = "incidents/" + id;
  const { dados, erro, atualizar, inicio } =
    useConsultaDePlantao<Detalhe>(rota);
  const [motivo, escrever] = useState("");
  const [ocupado, aguardar] = useState(false);
  const [falha, avisar] = useState("");
  const aberta = dados?.status === "open";

  async function registrar() {
    aguardar(true);
    avisar("");
    try {
      if (aberta) await pedir(rota + "/acknowledge", {});
      else {
        await pedir(rota + "/close", { reason: motivo.trim() });
        voltar();
      }
    } catch (e) {
      avisar(mensagem(e));
    } finally {
      aguardar(false);
      atualizar();
      lista.atualizar();
    }
  }

  if (erro)
    return (
      <p role="alert">
        {erro} <button onClick={atualizar}>Recarregar atendimento</button>
      </p>
    );
  if (!dados) return <p role="status">Consultando atendimento…</p>;
  return (
    <>
      <Dados item={dados} inicio={inicio} />
      {falha && <p role="alert">{falha}</p>}
      {!aberta && (
        <label>
          Motivo do encerramento
          <textarea
            placeholder="Não inclua dados pessoais."
            maxLength={500}
            value={motivo}
            onChange={(e) => escrever(e.target.value)}
            required
          />
        </label>
      )}
      <button
        disabled={ocupado || (!aberta && !motivo.trim())}
        onClick={registrar}
      >
        {aberta ? "Assumir ocorrência" : "Encerrar ocorrência"}
      </button>
    </>
  );
}

export function Ocorrencias() {
  const { dados, erro, atualizar } = usePlantao();
  const [selecionada, escolher] = useState("");
  return (
    <section className={css.pagina}>
      <CabecalhoDaPagina
        titulo="Ocorrências"
        resumo="Pedidos de SOS ativos, do mais antigo ao mais recente. Horários de Brasília."
        tipoDeResumo="texto"
        acao={<button onClick={atualizar}>Atualizar</button>}
      />
      {!erro && !dados && <p role="status">Consultando ocorrências…</p>}
      {!erro && dados?.length === 0 && <p>Nenhuma ocorrência ativa.</p>}
      {dados?.map((item) => {
        const ativa = selecionada === item.id;
        return (
          <article key={item.id} className={css.cartao}>
            <div className={css.linha}>
              <strong>
                {item.status === "open"
                  ? "Sem atendimento"
                  : "Em atendimento · " + item.owner}
              </strong>
              <span>Recebido em {horario(item.received_at)}</span>
            </div>
            <p>Referência: {item.id}</p>
            <button
              className={css.recusa}
              aria-expanded={ativa}
              onClick={() => escolher(ativa ? "" : item.id)}
            >
              {ativa ? "Ocultar detalhes" : "Ver detalhes"}
            </button>
            {ativa && (
              <Atendimento
                id={item.id}
                voltar={() =>
                  escolher((atual) => (atual === item.id ? "" : atual))
                }
              />
            )}
          </article>
        );
      })}
    </section>
  );
}
