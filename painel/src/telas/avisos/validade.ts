import { useEffect, useState } from "react";

const fuso = "America/Sao_Paulo";
const calendario = new Intl.DateTimeFormat("en", {
  timeZone: fuso,
  year: "numeric",
  month: "2-digit",
  day: "2-digit",
  hour: "2-digit",
  minute: "2-digit",
  hourCycle: "h23",
  timeZoneName: "longOffset",
});

function emBrasilia(instante: number) {
  const partes = Object.fromEntries(
    calendario.formatToParts(instante).map(({ type, value }) => [type, value]),
  );
  const dia = partes.year + "-" + partes.month + "-" + partes.day;
  return {
    dia,
    local: dia + "T" + partes.hour + ":" + partes.minute,
    fuso: partes.timeZoneName.slice(3),
  };
}

// datetime-local não traz fuso. Usar o de Brasília, nunca o da máquina.
export function comFuso(local: string) {
  if (!/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}$/.test(local)) return "";
  const referencia = Date.parse(local + "Z");
  if (!Number.isFinite(referencia)) return "";
  const data = local + ":00" + emBrasilia(referencia).fuso;
  return emBrasilia(Date.parse(data)).local === local ? data : "";
}

const diaEmMs = 86_400_000;

export function prazos(agora: number) {
  const { dia, local } = emBrasilia(agora);
  const hoje = dia + "T20:00";
  const amanha =
    new Date(Date.parse(dia) + diaEmMs).toISOString().slice(0, 10) + "T08:00";
  return {
    hoje: hoje > local ? hoje : "",
    amanha,
    maximo: emBrasilia(agora + 7 * diaEmMs).local,
  };
}

export function prazoValido(data: string, agora: number) {
  const duracao = Date.parse(data) - agora;
  return duracao > 0 && duracao <= 7 * diaEmMs;
}

export function validade(valor: string) {
  return new Date(valor).toLocaleString("pt-BR", {
    timeZone: fuso,
    dateStyle: "short",
    timeStyle: "short",
  });
}

// Atualiza os atalhos e retira avisos vencidos mesmo com o painel aberto.
export function useRelogio(avisos: { expires_at: string }[] = []) {
  const [agora, definir] = useState(Date.now);
  useEffect(() => {
    function atualizar() {
      definir(Date.now());
    }
    let proximo = agora + 60_000 - (agora % 60_000);
    for (const aviso of avisos) {
      const fim = Date.parse(aviso.expires_at);
      if (fim > agora) proximo = Math.min(proximo, fim);
    }
    const timer = window.setTimeout(
      atualizar,
      Math.max(0, proximo - Date.now()),
    );
    document.addEventListener("visibilitychange", atualizar);
    return () => {
      window.clearTimeout(timer);
      document.removeEventListener("visibilitychange", atualizar);
    };
  }, [agora, avisos]);
  return agora;
}
