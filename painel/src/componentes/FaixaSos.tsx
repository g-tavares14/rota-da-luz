import { Link } from "react-router";
import { Icone } from "./Icone";
import { Rotas } from "../navegacao";
import { sosAtivo } from "../dados/exemplo";
import estilos from "./FaixaSos.module.css";

/** Faixa vermelha no topo das páginas enquanto houver um SOS aberto. */
export function FaixaSos() {
  return (
    <Link to={Rotas.ocorrencia} className={estilos.faixa}>
      <span className={estilos.selo}>SOS</span>
      <strong className={estilos.texto}>
        {sosAtivo.peregrina} · {sosAtivo.onde} · {sosAtivo.haQuantoTempo}
      </strong>
      <span className={estilos.abrir}>
        Abrir ocorrência
        <Icone nome="seta" tamanho={18} espessura={3} />
      </span>
    </Link>
  );
}
