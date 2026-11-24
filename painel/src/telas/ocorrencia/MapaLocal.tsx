import estilos from "./TelaOcorrencia.module.css";

const contorno = {
  paintOrder: "stroke",
  stroke: "#F4F2EC",
  strokeWidth: 5,
  strokeLinejoin: "round",
} as const;

const trilha =
  "M0 262 C80 250 140 268 200 240 C260 212 300 176 360 168 C420 160 470 120 520 92 C550 76 580 70 600 66";

/** Mapa local esquemático em volta da última posição. Desenho de exemplo. */
export function MapaLocal() {
  return (
    <svg
      viewBox="0 0 600 340"
      width="100%"
      role="img"
      aria-label="Mapa local: Ana está parada na rota da etapa 4, numa estrada de terra. Abrigo com água 0,6 km à frente. Acesso de carro 250 m atrás."
      className={estilos.mapa}
    >
      <rect width="600" height="340" rx="12" fill="#F4F2EC" />
      <path
        d="M600 340 L600 228 C566 234 546 258 508 268 C470 278 446 300 436 340 Z"
        fill="#A9CDEB"
        stroke="#5C8DB8"
        strokeWidth="2"
      />
      <path
        d="M168 0 C176 70 186 150 200 240"
        fill="none"
        stroke="#8C877C"
        strokeWidth="5"
        strokeLinecap="round"
      />
      <path
        d={trilha}
        fill="none"
        stroke="#111111"
        strokeWidth="13"
        strokeLinecap="round"
      />
      <path
        d={trilha}
        fill="none"
        stroke="#0047BB"
        strokeWidth="7"
        strokeLinecap="round"
      />
      <path
        d="M0 262 C80 250 140 268 200 240 C236 223 265 204 295 189"
        fill="none"
        stroke="#111111"
        strokeWidth="7"
        strokeLinecap="round"
      />
      <rect
        x="501"
        y="73"
        width="38"
        height="38"
        rx="10"
        fill="#111111"
        stroke="#FFFFFF"
        strokeWidth="3"
      />
      <path
        d="M520 82 s6 6.5 6 11 a6 6 0 0 1 -12 0 c0 -4.5 6 -11 6 -11z"
        fill="none"
        stroke="#FFFFFF"
        strokeWidth="2.5"
        strokeLinejoin="round"
      />
      <circle
        cx="295"
        cy="189"
        r="25"
        fill="none"
        stroke="#C8102E"
        strokeWidth="3"
      />
      <circle
        cx="295"
        cy="189"
        r="15"
        fill="#C8102E"
        stroke="#FFFFFF"
        strokeWidth="3"
      />
      <path
        d="M295 181v8M295 195.5v.01"
        fill="none"
        stroke="#FFFFFF"
        strokeWidth="3.5"
        strokeLinecap="round"
      />
      <g fontSize="16" fontWeight="800">
        <text x="326" y="226" fill="#C8102E" {...contorno}>
          Ana · 14:38
        </text>
        <text x="498" y="66" textAnchor="end" fill="#111111" {...contorno}>
          Abrigo com água · 0,6 km
        </text>
      </g>
      <g fontSize="15" fontWeight="700" fill="#111111">
        <text x="184" y="36" {...contorno}>
          acesso de carro
        </text>
        <text
          x="90"
          y="294"
          textAnchor="middle"
          fontStyle="italic"
          fill="#3D3D3D"
          {...contorno}
        >
          estrada de terra
        </text>
        <text x="566" y="320" textAnchor="end">
          Represa
        </text>
        <path
          d="M24 312v8h80v-8"
          fill="none"
          stroke="#111111"
          strokeWidth="3"
        />
        <text x="114" y="322" {...contorno}>
          200 m
        </text>
      </g>
    </svg>
  );
}
