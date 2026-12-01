import { useMemo, useState } from "react";
import { Link } from "react-router";
import { CabecalhoDaPagina } from "../../componentes/CabecalhoDaPagina";
import { FaixaSos } from "../../componentes/FaixaSos";
import { Icone } from "../../componentes/Icone";
import { Selo } from "../../componentes/Selo";
import {
  filtros,
  peregrinos,
  resumo,
  type Filtro,
  type Peregrino,
} from "../../dados/peregrinos";
import { etapas } from "../../dados/visaoGeral";
import { baixarCsv, listaEmCsv } from "./exportar";
import estilos from "./TelaPeregrinos.module.css";

const TOTAL_DE_CARIMBOS = 9;

function semAcento(texto: string) {
  return texto
    .normalize("NFD")
    .replace(/\p{Diacritic}/gu, "")
    .toLowerCase();
}

/** Nome sem acento de cada peregrino, calculado uma vez e não a cada tecla. */
const nomesSemAcento = new Map(
  peregrinos.map((p) => [p.id, semAcento(p.nome)]),
);

/**
 * Função que diz se um peregrino combina com a busca. O termo é preparado
 * uma vez por busca, não uma vez por linha.
 */
function buscaPor(busca: string): (p: Peregrino) => boolean {
  const termo = semAcento(busca.trim());
  if (!termo) return () => true;
  const digitos = termo.replace(/\D/g, "");
  const porNumero = digitos.length >= 3;
  return (p) =>
    nomesSemAcento.get(p.id)!.includes(termo) ||
    (porNumero &&
      (p.celular.includes(digitos) || p.documentoFinal.includes(digitos)));
}

/**
 * Peregrinos. Só visual: busca, etapa e situação filtram a página de
 * exemplo, e "Exportar lista" baixa o que está na tela em CSV.
 */
export function TelaPeregrinos() {
  const [busca, setBusca] = useState("");
  const [etapa, setEtapa] = useState("");
  const [filtro, setFiltro] = useState<Filtro>("todos");

  const visiveis = useMemo(() => {
    const combina = buscaPor(busca);
    return peregrinos.filter(
      (p) =>
        (filtro === "todos" || p.filtros.includes(filtro)) &&
        (etapa === "" || p.etapa === Number(etapa)) &&
        combina(p),
    );
  }, [busca, etapa, filtro]);

  const totalDoFiltro = filtros.find((f) => f.id === filtro)!.total;

  return (
    <>
      <FaixaSos />
      <CabecalhoDaPagina
        titulo="Peregrinos"
        resumo={`${resumo.naRota} na rota agora · ${resumo.chegaramNaSemana} chegaram nesta semana`}
        acao={
          <button
            type="button"
            className="botao"
            onClick={() =>
              baixarCsv("peregrinos-rota-da-luz.csv", listaEmCsv(visiveis))
            }
          >
            <Icone nome="baixar" tamanho={20} espessura={2.75} />
            Exportar lista
          </button>
        }
      />

      <div className={estilos.busca}>
        <div className={estilos.campoBusca}>
          <label htmlFor="busca">Buscar por nome, celular ou documento</label>
          <div className={estilos.comLupa}>
            <Icone
              nome="lupa"
              tamanho={22}
              espessura={2.75}
              className={estilos.lupa}
            />
            <input
              id="busca"
              type="search"
              value={busca}
              onChange={(e) => setBusca(e.target.value)}
            />
          </div>
        </div>
        <div className={estilos.campoEtapa}>
          <label htmlFor="etapa">Etapa</label>
          <select
            id="etapa"
            value={etapa}
            onChange={(e) => setEtapa(e.target.value)}
          >
            <option value="">Todas as etapas</option>
            {etapas.map((e) => (
              <option key={e.numero} value={e.numero}>
                {e.numero} · {e.de} → {e.ate}
              </option>
            ))}
          </select>
        </div>
      </div>

      <div
        role="group"
        aria-label="Filtrar por situação"
        className={estilos.filtros}
      >
        {filtros.map((f) => (
          <button
            key={f.id}
            type="button"
            aria-pressed={filtro === f.id}
            className={estilos.filtro}
            onClick={() => setFiltro(f.id)}
          >
            {f.rotulo} · {f.total}
          </button>
        ))}
      </div>

      <section aria-label="Lista de peregrinos" className={estilos.lista}>
        <div className={estilos.rolagem}>
          <table className={estilos.tabela}>
            <thead>
              <tr>
                <th scope="col">Peregrino</th>
                <th scope="col">Onde está</th>
                <th scope="col">Último sinal</th>
                <th scope="col">Carimbos</th>
                <th scope="col">Situação</th>
                <th scope="col">
                  <span className="visualmente-oculto">Ações</span>
                </th>
              </tr>
            </thead>
            <tbody>
              {visiveis.map((p) => (
                <tr key={p.id} id={p.id}>
                  <td>
                    <strong>{p.nome}</strong>
                    <span className={estilos.apoio}>{p.modo}</span>
                  </td>
                  <td>
                    <strong>{p.onde}</strong>
                    <span className={estilos.apoio}>{p.trecho}</span>
                  </td>
                  <td>
                    <span className={`mono ${estilos.hora}`}>
                      {p.ultimoSinal}
                    </span>
                    <span className={estilos.apoio}>{p.meioDoSinal}</span>
                  </td>
                  <td>
                    <span className={estilos.carimbos}>
                      <strong>
                        {p.carimbos}/{TOTAL_DE_CARIMBOS}
                      </strong>
                      <span aria-hidden="true" className={estilos.barra}>
                        <span
                          style={{
                            width: `${Math.round((p.carimbos / TOTAL_DE_CARIMBOS) * 100)}%`,
                          }}
                        />
                      </span>
                    </span>
                  </td>
                  <td>
                    <Selo tom={p.situacao.tom}>{p.situacao.texto}</Selo>
                  </td>
                  <td className={estilos.acao}>
                    {p.acao.para.startsWith("#") ? (
                      <a
                        href={p.acao.para}
                        aria-label={`${p.acao.texto} ${p.nome}`}
                      >
                        {p.acao.texto}
                      </a>
                    ) : (
                      <Link
                        to={p.acao.para}
                        aria-label={`${p.acao.texto} ${p.nome}`}
                      >
                        {p.acao.texto}
                      </Link>
                    )}
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
          {visiveis.length === 0 && (
            <p className={estilos.vazio}>
              Nenhum peregrino encontrado com esses filtros.
            </p>
          )}
        </div>
        <div className={estilos.rodape}>
          <span role="status">
            Mostrando {visiveis.length} de {totalDoFiltro} · quem precisa de
            atenção aparece primeiro
          </span>
          <div className={estilos.paginas}>
            <button type="button" disabled className={estilos.pagina}>
              Anterior
            </button>
            <button type="button" className={estilos.pagina}>
              Próxima
            </button>
          </div>
        </div>
      </section>
    </>
  );
}
