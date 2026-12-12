import { useState, type FormEvent, type ReactNode } from "react";
import { Link } from "react-router";
import { mensagem, pedir, useDados } from "../api";
import { CabecalhoDaPagina } from "../componentes/CabecalhoDaPagina";
import { Rotas } from "../navegacao";
import { baixarCsv } from "./peregrinos/exportar";
import css from "./Equipe.module.css";

type Totais = {
  pilgrims: number;
  points: number;
  pending: number;
  approved: number;
  rejected: number;
  official: number;
  tests: number;
};
type Ponto = {
  id: string;
  name: string;
  town: string;
  version: number;
  lat: number;
  lon: number;
  radius: number;
  provisional: boolean;
};
type Registro = {
  id: string;
  name: string;
  mode: string;
  official: number;
  tests: number;
  created_at: string;
};
type Revisao = {
  id: string;
  name: string | null;
  town: string;
  recorded_at: string;
  method: string;
  manual_code: string | null;
  accuracy_m: number | null;
  distance_m: number | null;
  radius_m: number;
  provisional: boolean;
  previous: string | null;
  previous_at: string | null;
  delta: number | null;
  mode: string;
};

function data(valor: string) {
  return new Date(valor).toLocaleString("pt-BR", {
    timeZone: "America/Sao_Paulo",
    dateStyle: "short",
    timeStyle: "short",
  });
}
function modalidade(modo: string) {
  return modo === "bike" ? "Bicicleta" : "A pé";
}

function Pagina({
  titulo,
  resumo,
  estado,
  children,
}: {
  titulo: string;
  resumo: string;
  estado: { dados?: unknown; erro?: string; recarregar: () => void };
  children: ReactNode;
}) {
  return (
    <section className={css.pagina}>
      <CabecalhoDaPagina
        titulo={titulo}
        resumo={resumo}
        tipoDeResumo="texto"
        acao={<button onClick={estado.recarregar}>Atualizar</button>}
      />
      {estado.erro && <p role="alert">{estado.erro}</p>}
      {!estado.erro && !estado.dados && <p role="status">Carregando…</p>}
      {children}
    </section>
  );
}

export function Resumo() {
  const estado = useDados<Totais>("overview");
  const t = estado.dados;
  return (
    <Pagina
      titulo="Visão geral"
      resumo="Registros da associação desde o início da rota"
      estado={estado}
    >
      {t && (
        <>
          <div className={css.destaque}>
            <div>
              <strong>{t.pending} para revisar</strong>
              <p>Pedidos manuais e passagens com sinais de inconsistência.</p>
            </div>
            <Link to={Rotas.certificados}>Abrir fila →</Link>
          </div>
          <div className={css.grade}>
            {[
              ["Peregrinos cadastrados", t.pilgrims, Rotas.peregrinos],
              ["Pontos de carimbo", t.points, Rotas.pontos],
              ["Carimbos oficiais", t.official, Rotas.certificados],
              ["Registros de teste", t.tests, Rotas.pontos],
              ["Revisões aprovadas", t.approved, Rotas.certificados],
              ["Revisões recusadas", t.rejected, Rotas.certificados],
            ].map(([nome, total, rota]) => (
              <Link key={nome} to={String(rota)} className={css.indicador}>
                {nome}
                <strong>{total}</strong>
              </Link>
            ))}
          </div>
          <p>
            Os registros de teste ficam separados dos carimbos oficiais, mesmo
            após aprovação.
          </p>
        </>
      )}
    </Pagina>
  );
}

function Editor({ ponto: p, feito }: { ponto: Ponto; feito: () => void }) {
  const [erro, avisar] = useState("");
  const [salvando, salvar] = useState(false);
  async function enviar(e: FormEvent<HTMLFormElement>) {
    e.preventDefault();
    salvar(true);
    avisar("");
    const campos = new FormData(e.currentTarget);
    try {
      await pedir(
        "points/" + p.id,
        {
          version: p.version,
          lat: Number(campos.get("lat")),
          lon: Number(campos.get("lon")),
          radius: Number(campos.get("radius")),
        },
        "PUT",
      );
      feito();
    } catch (falha) {
      avisar(mensagem(falha));
    } finally {
      salvar(false);
    }
  }
  return (
    <form className={css.cartao} onSubmit={enviar} aria-label={p.town}>
      <div>
        <h2>{p.town}</h2>
        {p.name} · {p.provisional ? "Teste" : "Oficial"} · Pacote v{p.version}
      </div>
      <div className={css.linha}>
        <label>
          Latitude
          <input
            name="lat"
            type="number"
            required
            min="-90"
            max="90"
            step="any"
            defaultValue={p.lat}
          />
        </label>
        <label>
          Longitude
          <input
            name="lon"
            type="number"
            required
            min="-180"
            max="180"
            step="any"
            defaultValue={p.lon}
          />
        </label>
        <label>
          Raio (m)
          <input
            name="radius"
            type="number"
            required
            min="30"
            max="1000"
            defaultValue={p.radius}
          />
        </label>
        <button type="submit" disabled={salvando}>
          Salvar ponto
        </button>
      </div>
      {erro && <p role="alert">{erro}</p>}
    </form>
  );
}

export function Pontos() {
  const estado = useDados<Ponto[]>("points");
  const [salvo, avisar] = useState("");
  return (
    <Pagina
      titulo="Pontos de carimbo"
      resumo="Raio de 30 a 1.000 m. O ponto deve ficar a até 500 m do traçado. Salve um ponto por vez para publicar uma nova versão do pacote."
      estado={estado}
    >
      {salvo && <p role="status">{salvo}</p>}
      {estado.dados?.length === 0 && <p>Nenhum ponto cadastrado.</p>}
      {estado.dados?.map((p) => (
        <Editor
          key={p.id}
          ponto={p}
          feito={() => {
            avisar(p.town + " · Ponto atualizado no pacote.");
            estado.recarregar();
          }}
        />
      ))}
    </Pagina>
  );
}

function paginaDaLista(busca: string, inicio: number) {
  return (
    "pilgrims?" + new URLSearchParams({ q: busca, offset: String(inicio) })
  );
}

function linhaCsv(p: Registro) {
  const nome = /^\s*[=+@-]/.test(p.name) ? "'" + p.name : p.name;
  return [
    '"' + nome.replaceAll('"', '""') + '"',
    modalidade(p.mode),
    data(p.created_at),
    p.official,
    p.tests,
  ].join(";");
}

export function Peregrinos() {
  const [busca, buscar] = useState("");
  const [inicio, mudar] = useState(0);
  const [erro, avisar] = useState("");
  const [ocupado, ocupar] = useState(false);
  const estado = useDados<Registro[]>(paginaDaLista(busca, inicio));
  const registros = estado.dados;
  async function exportar() {
    ocupar(true);
    avisar("");
    try {
      const linhas = [
        "Peregrino;Modalidade;Cadastro;Carimbos oficiais;Registros de teste",
      ];
      for (let i = 0; ; i += 100) {
        const lote = await pedir<Registro[]>(paginaDaLista(busca, i));
        linhas.push(...lote.slice(0, 100).map(linhaCsv));
        if (lote.length <= 100) break;
      }
      baixarCsv("peregrinos.csv", linhas.join("\r\n"));
    } catch (e) {
      avisar(mensagem(e));
    } finally {
      ocupar(false);
    }
  }
  return (
    <Pagina
      titulo="Peregrinos"
      resumo="Busca por nome. A exportação inclui todas as páginas do resultado, sem documentos nem contatos."
      estado={estado}
    >
      <form
        className={css.linha}
        onSubmit={(e) => {
          e.preventDefault();
          mudar(0);
          buscar(String(new FormData(e.currentTarget).get("nome")).trim());
        }}
      >
        <label>
          Nome do peregrino
          <input name="nome" type="search" maxLength={100} />
        </label>
        <button type="submit" disabled={ocupado}>
          Buscar
        </button>
        <button
          type="button"
          disabled={ocupado || !registros?.length}
          onClick={exportar}
        >
          {ocupado ? "Exportando…" : "Exportar CSV"}
        </button>
      </form>
      {erro && <p role="alert">{erro}</p>}
      {registros?.length === 0 && <p>Nenhum peregrino encontrado.</p>}
      {registros && registros.length > 0 && (
        <div className={css.tabela}>
          <table>
            <thead>
              <tr>
                {[
                  "Peregrino",
                  "Modalidade",
                  "Cadastro (Brasília)",
                  "Oficiais",
                  "Teste",
                ].map((t) => (
                  <th key={t}>{t}</th>
                ))}
              </tr>
            </thead>
            <tbody>
              {registros.slice(0, 100).map((p) => (
                <tr key={p.id}>
                  <th scope="row">{p.name}</th>
                  <td>{modalidade(p.mode)}</td>
                  <td>{data(p.created_at)}</td>
                  <td>{p.official}</td>
                  <td>{p.tests}</td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      )}
      <div className={css.linha}>
        <button disabled={!inicio} onClick={() => mudar(inicio - 100)}>
          Anterior
        </button>
        <span>Página {inicio / 100 + 1}</span>
        <button
          disabled={!registros || registros.length <= 100}
          onClick={() => mudar(inicio + 100)}
        >
          Próxima
        </button>
      </div>
    </Pagina>
  );
}

function Caso({ item: r, feito }: { item: Revisao; feito: () => void }) {
  const [motivo, alterar] = useState("");
  const [erro, avisar] = useState("");
  const [ocupado, ocupar] = useState(false);
  async function decidir(decision: string) {
    ocupar(true);
    try {
      await pedir("reviews/" + r.id, { decision, reason: motivo.trim() });
      feito();
    } catch (e) {
      avisar(mensagem(e));
    } finally {
      ocupar(false);
    }
  }
  return (
    <article className={css.cartao}>
      <h2>
        {r.name ?? "Sem perfil"} · {r.town}
      </h2>
      <p>
        {r.provisional ? "Teste" : "Oficial"} · {data(r.recorded_at)} ·{" "}
        {modalidade(r.mode)}
      </p>
      {r.method === "manual" ? (
        <p>
          Código digitado · <strong>{r.manual_code}</strong>
        </p>
      ) : (
        <p>
          {r.method === "gps" ? "GPS" : "QR assinado"} · Raio de {r.radius_m} m
        </p>
      )}
      {r.accuracy_m !== null && (
        <p>
          Precisão de {r.accuracy_m.toFixed(1)} m · Distância do ponto de{" "}
          {r.distance_m?.toFixed(1)} m
        </p>
      )}
      {r.previous_at && (
        <p>
          Passagem anterior em {r.previous} · {data(r.previous_at)} ·
          Deslocamento na rota de {r.delta} m
        </p>
      )}
      <label>
        Motivo da decisão
        <textarea
          value={motivo}
          maxLength={500}
          onChange={(e) => alterar(e.target.value)}
        />
      </label>
      <div className={css.linha}>
        <button
          disabled={ocupado || !motivo.trim()}
          onClick={() => decidir("approved")}
        >
          Aprovar
        </button>
        <button
          className={css.recusa}
          disabled={ocupado || !motivo.trim()}
          onClick={() => decidir("rejected")}
        >
          Recusar
        </button>
      </div>
      {erro && <p role="alert">{erro}</p>}
    </article>
  );
}

export function Revisoes() {
  const estado = useDados<Revisao[]>("reviews");
  const [aviso, avisar] = useState("");
  return (
    <Pagina
      titulo="Certificados"
      resumo="Revise os carimbos antes da emissão. A fila mostra os 100 pedidos mais antigos, em horário de Brasília."
      estado={estado}
    >
      {aviso && <p role="status">{aviso}</p>}
      {estado.dados?.length === 0 && <p>Não há carimbos para revisar.</p>}
      {estado.dados?.map((r) => (
        <Caso
          key={r.id}
          item={r}
          feito={() => {
            avisar("Decisão registrada para " + r.town + ".");
            estado.recarregar();
          }}
        />
      ))}
    </Pagina>
  );
}
