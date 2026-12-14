// Nos testes das demais rotas, a consulta de fundo não consome a fila de respostas da tela.
export function semOcorrencias(api: typeof fetch): typeof fetch {
  return (url, opcoes) =>
    url === "/v1/panel/incidents?active=true"
      ? Promise.resolve(Response.json([]))
      : api(url, opcoes);
}
