import comum from "../Previa.module.css";
import { mapa } from "../../dados/visaoGeral";
import estilos from "./TelaVisaoGeral.module.css";

const contorno = {
  paintOrder: "stroke",
  stroke: "#F4F2EC",
  strokeWidth: 5,
  strokeLinejoin: "round",
} as const;

/** Mapa esquemático com o último ponto de cada peregrino. */
export function MapaDaRota() {
  const total = mapa.peregrinos.length + mapa.semSinal.length + 1;
  return (
    <>
      <svg
        viewBox="0 0 600 400"
        width="100%"
        role="img"
        aria-label={`Mapa da rota de Mogi das Cruzes a Aparecida com ${total} peregrinos: 1 SOS ativo na etapa 4 e ${mapa.semSinal.length} sem sinal há mais de 2 horas`}
        className={comum.mapa}
      >
        <rect width="600" height="400" rx="12" fill="#F4F2EC" />
        <path
          d={mapa.trilha}
          fill="none"
          stroke="#FFFFFF"
          strokeWidth="12"
          strokeLinecap="round"
          strokeLinejoin="round"
        />
        <path
          d={mapa.trilha}
          fill="none"
          stroke="#0047BB"
          strokeWidth="5"
          strokeLinecap="round"
          strokeLinejoin="round"
        />
        {mapa.peregrinos.map(([x, y], i) => (
          <circle
            key={i}
            cx={x}
            cy={y}
            r="4.5"
            fill="#0047BB"
            stroke="#FFFFFF"
            strokeWidth="2"
          />
        ))}
        {mapa.semSinal.map(([x, y], i) => (
          <circle
            key={i}
            cx={x}
            cy={y}
            r="7"
            fill="#FFFFFF"
            stroke="#3D3D3D"
            strokeWidth="2.5"
            strokeDasharray="3 2.5"
          />
        ))}
        {mapa.cidades.map((c) => (
          <circle
            key={c.nome}
            cx={c.x}
            cy={c.y}
            r="7"
            fill="#FFFFFF"
            stroke="#111111"
            strokeWidth="3.5"
          />
        ))}
        <circle
          cx={mapa.sos.x}
          cy={mapa.sos.y}
          r="19"
          fill="none"
          stroke="#C8102E"
          strokeWidth="3"
        />
        <circle
          cx={mapa.sos.x}
          cy={mapa.sos.y}
          r="12"
          fill="#C8102E"
          stroke="#FFFFFF"
          strokeWidth="2.5"
        />
        <path
          d={`M${mapa.sos.x} ${mapa.sos.y - 6}v6.5M${mapa.sos.x} ${mapa.sos.y + 4.5}v.01`}
          stroke="#FFFFFF"
          strokeWidth="3"
          strokeLinecap="round"
        />
        <g fontSize="16" fontWeight="800" fill="#111111">
          {mapa.cidades.map((c) => (
            <text
              key={c.nome}
              x={c.rotulo.x}
              y={c.rotulo.y}
              textAnchor={c.rotulo.ancora}
              {...contorno}
            >
              {c.nome}
            </text>
          ))}
          <text x="369" y="282" fill="#C8102E" {...contorno}>
            {mapa.sos.rotulo}
          </text>
        </g>
      </svg>
      <ul className={estilos.legenda}>
        <li>
          <svg width="18" height="18" viewBox="0 0 18 18" aria-hidden="true">
            <circle
              cx="9"
              cy="9"
              r="6"
              fill="#0047BB"
              stroke="#FFFFFF"
              strokeWidth="2"
            />
          </svg>
          Peregrino
        </li>
        <li>
          <svg width="18" height="18" viewBox="0 0 18 18" aria-hidden="true">
            <circle cx="9" cy="9" r="7" fill="#C8102E" />
          </svg>
          SOS ativo · 1
        </li>
        <li>
          <svg width="18" height="18" viewBox="0 0 18 18" aria-hidden="true">
            <circle
              cx="9"
              cy="9"
              r="6.5"
              fill="#FFFFFF"
              stroke="#3D3D3D"
              strokeWidth="2.5"
              strokeDasharray="3 2.5"
            />
          </svg>
          Sem sinal há +2 h · {mapa.semSinal.length}
        </li>
        <li>
          <svg width="18" height="18" viewBox="0 0 18 18" aria-hidden="true">
            <circle
              cx="9"
              cy="9"
              r="6"
              fill="#FFFFFF"
              stroke="#111111"
              strokeWidth="3"
            />
          </svg>
          Cidade com carimbo
        </li>
      </ul>
    </>
  );
}
