type Props = {
  /** "menu": quadrado amarelo, para o fundo escuro do menu. "capa": quadrado preto, para o fundo amarelo. */
  variante: "menu" | "capa";
  tamanho?: number;
  /** Sem rótulo, a marca é decorativa (o nome já aparece ao lado). */
  rotulo?: string;
};

/** Marca da Rota da Luz: sol nascendo sobre a linha do caminho. */
export function Marca({ variante, tamanho = 40, rotulo }: Props) {
  const fundo = variante === "menu" ? "#FFD000" : "#111111";
  const sol = variante === "menu" ? "#111111" : "#FFD000";
  const chao = variante === "menu" ? "#111111" : "#FFFFFF";
  return (
    <svg
      width={tamanho}
      height={tamanho}
      viewBox="0 0 56 56"
      style={{ flex: "none" }}
      {...(rotulo
        ? { role: "img", "aria-label": rotulo }
        : { "aria-hidden": true })}
    >
      <rect width="56" height="56" rx="14" fill={fundo} />
      <circle cx="28" cy="31" r="9" fill={sol} />
      <path
        d="M28 9v6M13 16l4 4M43 16l-4 4M8 31h6M42 31h6"
        fill="none"
        stroke={sol}
        strokeWidth="3.5"
        strokeLinecap="round"
      />
      <path
        d="M13 45h30"
        fill="none"
        stroke={chao}
        strokeWidth="3.5"
        strokeLinecap="round"
      />
    </svg>
  );
}
