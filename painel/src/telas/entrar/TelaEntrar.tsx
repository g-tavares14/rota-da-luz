import { useState, type FormEvent } from "react";
import { useNavigate } from "react-router";
import { Icone, type NomeDoIcone } from "../../componentes/Icone";
import { Marca } from "../../componentes/Marca";
import { Rotas } from "../../navegacao";
import { rota } from "../../dados/exemplo";
import estilos from "./TelaEntrar.module.css";

const destaques: { icone: NomeDoIcone; titulo: string; texto: string }[] = [
  {
    icone: "alerta",
    titulo: "SOS e alertas primeiro",
    texto: "Uma ocorrência aberta aparece no topo de todas as telas.",
  },
  {
    icone: "escudo",
    titulo: "Uma pessoa decide",
    texto: "Caso suspeito vem para revisão. Nada é recusado automaticamente.",
  },
  {
    icone: "megafone",
    titulo: "Avisos que chegam offline",
    texto: "Clima e trechos fechados ficam salvos no celular do peregrino.",
  },
];

/**
 * Entrar no painel. Só visual por enquanto: "Entrar" leva direto para a
 * visão geral. A senha e o código por SMS entram com a API.
 */
export function TelaEntrar() {
  const navegar = useNavigate();
  const [senhaVisivel, setSenhaVisivel] = useState(false);

  function entrar(evento: FormEvent) {
    evento.preventDefault();
    navegar(Rotas.visaoGeral);
  }

  return (
    <div className={estilos.tela}>
      <section aria-label="Rota da Luz" className={estilos.capa}>
        <div className={estilos.marca}>
          <Marca variante="capa" tamanho={56} rotulo="Marca Rota da Luz" />
          <span className={estilos.sobretitulo}>Painel da associação</span>
        </div>
        <div className={estilos.apresentacao}>
          <p className={estilos.nome}>Rota da Luz</p>
          <p className={estilos.chamada}>
            Veja quem está na rota, responda a um SOS e libere certificados.
          </p>
        </div>
        <ul className={estilos.destaques}>
          {destaques.map((d) => (
            <li key={d.titulo}>
              <span className={estilos.iconeDestaque}>
                <Icone nome={d.icone} />
              </span>
              <span className={estilos.textoDestaque}>
                <strong>{d.titulo}</strong>
                <span>{d.texto}</span>
              </span>
            </li>
          ))}
        </ul>
        <div className={estilos.rota}>
          <span className={estilos.resumoRota}>
            {rota.km} km · {rota.cidades.length} cidades
          </span>
          <div aria-hidden="true" className={estilos.linhaDaRota}>
            <span className={estilos.trilho} />
            {rota.cidades.map((cidade, i) => (
              <span
                key={cidade}
                className={
                  i === rota.cidades.length - 1
                    ? `${estilos.parada} ${estilos.chegada}`
                    : estilos.parada
                }
              />
            ))}
          </div>
          <div className={estilos.pontas}>
            <span>{rota.cidades[0]}</span>
            <span>{rota.cidades[rota.cidades.length - 1]}</span>
          </div>
        </div>
      </section>

      <section aria-label="Entrar" className={estilos.lado}>
        <form className={estilos.formulario} onSubmit={entrar}>
          <div className={estilos.titulos}>
            <h1>Entrar no painel</h1>
            <p>Acesso só para a equipe da associação.</p>
          </div>
          <div className={estilos.campo}>
            <label htmlFor="email">E-mail</label>
            <input id="email" type="email" autoComplete="username" />
          </div>
          <div className={estilos.campo}>
            <div className={estilos.rotuloComLink}>
              <label htmlFor="senha">Senha</label>
              <a href="#esqueci">Esqueci a senha</a>
            </div>
            <div className={estilos.senha}>
              <input
                id="senha"
                type={senhaVisivel ? "text" : "password"}
                autoComplete="current-password"
              />
              <button
                type="button"
                aria-label="Mostrar senha"
                aria-pressed={senhaVisivel}
                className={estilos.olho}
                onClick={() => setSenhaVisivel((v) => !v)}
              >
                <Icone nome={senhaVisivel ? "olhoFechado" : "olho"} />
              </button>
            </div>
          </div>
          <button type="submit" className={estilos.entrar}>
            Entrar
          </button>
          <p className={estilos.nota}>
            <Icone nome="celular" />
            Depois da senha, enviamos um código para o seu celular.
          </p>
          <div className={estilos.aviso}>
            <Icone nome="cadeado" />
            <p>
              Cada acesso fica registrado. Documento e dados de saúde do
              peregrino só aparecem durante uma ocorrência.
            </p>
          </div>
        </form>
      </section>
    </div>
  );
}
