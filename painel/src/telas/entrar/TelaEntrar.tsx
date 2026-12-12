import { useEffect, useState, type FormEvent } from "react";
import { useNavigate } from "react-router";
import { Icone, type NomeDoIcone } from "../../componentes/Icone";
import { Marca } from "../../componentes/Marca";
import { Rotas } from "../../navegacao";
import { pedir, mensagem, type Usuario } from "../../api";
import { rota } from "../../dados/exemplo";
import estilos from "./TelaEntrar.module.css";

const destaques: { icone: NomeDoIcone; titulo: string; texto: string }[] = [
  {
    icone: "alerta",
    titulo: "Pontos de carimbo",
    texto: "Confira a localização e o raio de cada ponto.",
  },
  {
    icone: "escudo",
    titulo: "Uma pessoa decide",
    texto: "Caso suspeito vem para revisão. Nada é recusado automaticamente.",
  },
  {
    icone: "megafone",
    titulo: "Passaporte offline",
    texto: "Carimbos guardados sem sinal chegam quando a rede volta.",
  },
];

type Desafio = {
  verification_id: string;
  masked_destination: string;
  resend_at: string;
};

export function TelaEntrar({
  aoEntrar,
}: {
  aoEntrar?: (usuario: Usuario) => void;
}) {
  const navegar = useNavigate();
  const [senhaVisivel, setSenhaVisivel] = useState(false);
  const [email, setEmail] = useState("");
  const [senha, setSenha] = useState("");
  const [codigo, setCodigo] = useState("");
  const [desafio, setDesafio] = useState<Desafio>();
  const [erro, setErro] = useState("");
  const [ocupado, setOcupado] = useState(false);
  const [liberado, liberar] = useState(false);
  useEffect(() => {
    if (!desafio) return;
    const tempo = setTimeout(
      () => liberar(true),
      Math.max(0, Date.parse(desafio.resend_at) - Date.now()),
    );
    return () => clearTimeout(tempo);
  }, [desafio]);
  async function entrar(evento: FormEvent, reenviar = false) {
    evento.preventDefault();
    setOcupado(true);
    setErro("");
    try {
      if (!desafio || reenviar) {
        const proximo = await pedir<Desafio>("login", {
          email,
          password: senha,
        });
        setCodigo("");
        liberar(false);
        setDesafio(proximo);
        setSenhaVisivel(false);
      } else {
        const resposta = await pedir<{ user: Usuario }>("login/confirmation", {
          verification_id: desafio.verification_id,
          code: codigo,
        });
        setSenha("");
        setCodigo("");
        aoEntrar?.(resposta.user);
        navegar(Rotas.visaoGeral, { replace: true });
      }
    } catch (e) {
      setErro(mensagem(e));
    } finally {
      setOcupado(false);
    }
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
            Acompanhe os peregrinos, os pontos da rota e os carimbos.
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
          {erro && <p role="alert">{erro}</p>}
          {desafio ? (
            <>
              <div className={estilos.campo}>
                <label htmlFor="codigo">
                  Código enviado para {desafio.masked_destination}
                </label>
                <input
                  key={desafio.verification_id}
                  id="codigo"
                  required
                  inputMode="numeric"
                  autoComplete="one-time-code"
                  pattern="[0-9]{6}"
                  maxLength={6}
                  value={codigo}
                  onChange={(e) => setCodigo(e.target.value)}
                />
              </div>
              <button
                className={estilos.entrar}
                disabled={ocupado}
                type="submit"
              >
                Confirmar código
              </button>
              <button
                type="button"
                disabled={!liberado || ocupado}
                onClick={(e) => entrar(e, true)}
              >
                Reenviar código
              </button>
              <button
                type="button"
                disabled={ocupado}
                onClick={() => {
                  setSenha("");
                  setCodigo("");
                  setErro("");
                  setDesafio(undefined);
                }}
              >
                Voltar
              </button>
            </>
          ) : (
            <>
              <div className={estilos.campo}>
                <label htmlFor="email">E-mail</label>
                <input
                  required
                  value={email}
                  onChange={(e) => setEmail(e.target.value)}
                  id="email"
                  type="email"
                  autoComplete="username"
                />
              </div>
              <div className={estilos.campo}>
                <div className={estilos.rotuloComLink}>
                  <label htmlFor="senha">Senha</label>
                  <a
                    href="#esqueci"
                    onClick={(e) => {
                      e.preventDefault();
                      setErro(
                        "Para trocar a senha, procure quem administra o painel.",
                      );
                    }}
                  >
                    Esqueci a senha
                  </a>
                </div>
                <div className={estilos.senha}>
                  <input
                    id="senha"
                    required
                    value={senha}
                    onChange={(e) => setSenha(e.target.value)}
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
              <button
                disabled={ocupado}
                type="submit"
                className={estilos.entrar}
              >
                Entrar
              </button>
              <p className={estilos.nota}>
                <Icone nome="celular" />
                Depois da senha, enviamos um código para o seu celular.
              </p>
            </>
          )}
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
