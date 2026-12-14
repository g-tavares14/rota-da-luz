import {
  createContext,
  useContext,
  useEffect,
  useRef,
  useState,
  type ReactNode,
} from "react";
import { Link } from "react-router";
import { pedir, mensagem } from "../../api";
import { Icone } from "../../componentes/Icone";
import { Rotas } from "../../navegacao";
import faixa from "../../componentes/FaixaSos.module.css";
import css from "../Equipe.module.css";

export type Alerta = {
  id: string;
  received_at: string;
  status: "open" | "acknowledged";
  owner: string | null;
};

type Leitura<T> = { dados?: T; hora?: Date; inicio?: number; erro?: string };

export function horario(valor: Date | string) {
  return new Date(valor).toLocaleString("pt-BR", {
    timeZone: "America/Sao_Paulo",
    dateStyle: "short",
    timeStyle: "medium",
  });
}

// Consulta somente durante a sessão autenticada. Ao retomar a aba, o
// navegador pode ter suspendido o intervalo ou uma resposta pode ter atrasado.
export function useConsultaDePlantao<T>(rota: string, manterAlertas = false) {
  const [leitura, salvar] = useState<Leitura<T>>({});
  const recarregar = useRef<(() => void) | null>(null);
  useEffect(() => {
    let controle: AbortController | undefined;
    let limite: number;
    function cancelar() {
      controle?.abort();
      window.clearTimeout(limite);
    }
    function falhar(erro: string) {
      // O detalhe pessoal não pode permanecer na memória quando a API
      // não confirma mais que a ocorrência está ativa.
      salvar((anterior) => (manterAlertas ? { ...anterior, erro } : { erro }));
    }
    async function consultar() {
      cancelar();
      const pedido = new AbortController();
      controle = pedido;
      limite = window.setTimeout(() => {
        pedido.abort();
        falhar("A consulta demorou demais.");
      }, 8000);
      try {
        const inicio = Date.now();
        const dados = await pedir<T>(rota, undefined, "GET", pedido.signal);
        if (!pedido.signal.aborted) salvar({ dados, hora: new Date(), inicio });
      } catch (erro) {
        if (!pedido.signal.aborted) falhar(mensagem(erro));
      } finally {
        if (controle === pedido) window.clearTimeout(limite);
      }
    }
    function retomar() {
      if (!document.hidden) void consultar();
    }
    recarregar.current = consultar;
    void consultar();
    const intervalo = window.setInterval(consultar, 10_000);
    document.addEventListener("visibilitychange", retomar);
    window.addEventListener("focus", retomar);
    return () => {
      recarregar.current = null;
      cancelar();
      window.clearInterval(intervalo);
      document.removeEventListener("visibilitychange", retomar);
      window.removeEventListener("focus", retomar);
    };
  }, [rota, manterAlertas]);

  return { ...leitura, atualizar: () => recarregar.current?.() };
}

const Contexto = createContext<ReturnType<
  typeof useConsultaDePlantao<Alerta[]>
> | null>(null);

export function Plantao({ children }: { children: ReactNode }) {
  const consulta = useConsultaDePlantao<Alerta[]>(
    "incidents?active=true",
    true,
  );
  return <Contexto.Provider value={consulta}>{children}</Contexto.Provider>;
}

export function usePlantao() {
  const consulta = useContext(Contexto);
  if (!consulta) throw new Error("O plantão exige sessão da equipe.");
  return consulta;
}

export function AlertaDePlantao() {
  const { dados, erro, hora, atualizar } = usePlantao();
  const primeiro = dados?.find((item) => item.status === "open");
  if (!erro && !dados?.length) return null;
  return (
    <div className={faixa.plantao}>
      {erro && (
        <div className={css.pagina}>
          <div className={css.destaque} role="alert">
            <p>
              Monitoramento interrompido.{" "}
              {hora && "Última atualização: " + horario(hora) + " (Brasília)."}
            </p>
            <button onClick={atualizar}>Tentar de novo</button>
          </div>
        </div>
      )}
      {dados && dados.length > 0 && (
        <div role="alert">
          <Link to={Rotas.ocorrencia} className={faixa.faixa}>
            <Icone nome="alerta" />
            <span className={faixa.selo}>SOS</span>
            <strong className={faixa.texto}>
              {dados.length}{" "}
              {dados.length === 1 ? "ocorrência ativa" : "ocorrências ativas"}
              {primeiro
                ? " · Sem atendimento desde " +
                  horario(primeiro.received_at) +
                  " (Brasília)"
                : " · Em atendimento"}
            </strong>
            <span className={faixa.abrir}>
              Ver ocorrências <Icone nome="seta" tamanho={18} espessura={3} />
            </span>
          </Link>
        </div>
      )}
    </div>
  );
}
