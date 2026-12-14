# Avisos por etapa

Proposta para revisão · F6.8 · [#71](https://github.com/g-tavares14/rota-da-luz/issues/71)

A equipe da associação publica um aviso com prazo de validade para uma ou mais
etapas. O app baixa os avisos da rota inteira e, **sem enviar posição nem etapa
do peregrino**, escolhe quais mostrar. O conteúdo fica disponível mesmo se
o sinal cair. Não há entrega garantida: um aviso encerrado pode continuar
visível em um celular desconectado até a próxima sincronização ou o vencimento.

Este documento especifica o comportamento antes da implementação, conforme a
[decisão 0005](../decisoes/0005-especificacao-antes-de-codar.md). Ver
[diagramas](diagramas.md) e [contratos e testes](testes.md). Não muda o
comportamento do app nem habilita o painel por si só.

## Publicar e encerrar

Em **Avisos**, a equipe vê as etapas da rota vigente, com origem e destino,
e os avisos ativos. O formulário começa vazio. Não usar as mensagens, as
contagens de peregrinos ou os horários fictícios da prévia. Não há SMS, push,
confirmação de leitura, contagem de destinatários nem integração com o SOS.

1. Escolher o tipo (clima, trecho fechado, desvio ou geral), ao menos uma
   etapa, título, mensagem e prazo. “Todas” seleciona as etapas disponíveis
   naquele momento, não etapas futuras. Mostrar uma prévia e avisar que o
   texto é público e não deve conter dados pessoais.
2. Oferecer “Hoje às 20h” se ainda for possível, “Amanhã às 8h” e data e
   hora à escolha, em horário de Brasília (`America/Sao_Paulo`). Mostrar
   o dia e a hora antes de publicar. O servidor valida a validade.
3. Desabilitar a ação enquanto o pedido estiver em curso. Só anunciar
   “Aviso publicado” após confirmação da API, nunca “entregue”. Se a
   resposta se perder, repetir com o mesmo identificador e os mesmos dados
   ou recarregar a lista. Editar o conteúdo cria um novo pedido.
4. Exibir os ativos do mais recente ao mais antigo, com etapas, mensagem e
   vencimento. Para corrigir um aviso, encerrá-lo e publicar outro. Confirmar
   antes de encerrar e retirar da lista apenas após resposta de sucesso.
   Ao perder a sessão, limpar os dados da tela e voltar ao login.

Alertas de clima ou trecho fechado usam ícone, texto e a cor de alerta do
[tema](../decisoes/0008-visual-para-sol-forte.md). Vermelho continua reservado
a emergências. O aviso de desvio da equipe não altera o cálculo de afastamento
da rota, os carimbos, nem os atalhos de SOS.

## Contrato HTTP proposto

| Método e caminho | Resultado |
| --- | --- |
| `GET /v1/panel/notices` | Sessão da equipe. Devolve etapas disponíveis e avisos ativos. |
| `POST /v1/panel/notices` | Publica um aviso. `201` na criação, `200` ao repetir o mesmo pedido. |
| `POST /v1/panel/notices/{id}/close` | Corpo `{}`. Encerra o aviso pelo UUID; `204` inclusive se já encerrado ou vencido; `404` se inexistente. |
| `GET /v1/route/notices` | Leitura pública de todas as etapas e avisos ativos, sem cookie nem token. Mesma projeção dos campos públicos da leitura do painel. |

As rotas de equipe exigem o [login do painel](../decisoes/0014-login-do-painel.md)
e usam `Cache-Control: no-store`. As escritas exigem origem autorizada e
`application/json`. Não aceitar tokens do app no lugar do cookie.
O pedido público deve consultar os avisos separadamente do
[pacote offline](../pacote-offline/README.md), sem alterar seu `ETag`, a versão
da rota ou a [nota permanente da etapa](../rota/README.md#32-stages).
A resposta HTTP pública usa `Cache-Control: no-store`; a persistência offline
é explícita no app, não uma reutilização pelo cache HTTP.

### Escrita

Exemplo ilustrativo. O UUID é gerado no painel para uma única publicação;
as datas da API são RFC 3339 com fuso explícito.

```json
{
  "id": "7ba28fd9-5602-4d03-9362-a9ac490639da",
  "route_version": 12,
  "stages": [5, 6],
  "kind": "weather",
  "title": "Chuva forte à tarde",
  "message": "Procure abrigo antes de sair do trecho urbano.",
  "expires_at": "2026-12-14T20:00:00-03:00"
}
```

- Aceitar somente campos previstos. Tipos: `weather`, `closure`, `detour`,
  `general`. Título e mensagem são texto simples, sem HTML interpretado,
  de 1 a 80 e de 1 a 160 caracteres Unicode, respectivamente, após aparar
  espaços externos. Validar também na API; o limite de mensagem segue a
  prévia, não implica envio de SMS.
- Conferir no banco a versão da rota e os números das etapas. Recusar lista
  vazia, números repetidos ou inexistentes, validade passada, igual à hora
  atual ou além de sete dias. Os sete dias são uma proposta para avisos
  temporários, não uma regra já vigente.
- Na criação, guardar aviso e etapas em uma transação com a rota protegida
  contra alterações concorrentes. Validar prazos com o [relógio do
  PostgreSQL](../decisoes/0015-banco-como-fonte-da-verdade.md) depois das
  travas. Não armazenar usuários do app, localização ou destinatários.
- O UUID identifica o pedido. Na repetição, comparar os dados normalizados
  (inclusive ordem canônica de etapas e instante de vencimento) antes de
  aplicar as validações de versão e prazo para uma nova publicação. Mesmo
  conteúdo devolve o mesmo `id` sem reabrir um aviso encerrado ou vencido.
  Conteúdo diferente com o mesmo UUID gera conflito. As respostas `201` e
  `200` contêm apenas `id` e `active`; se `active` for falso, recarregar sem
  afirmar que o aviso está ativo.
- Erros: `400` JSON inválido ou campo desconhecido, `401` sem sessão de equipe,
  `403` origem inválida, `415` tipo de corpo incorreto, `422` dados inválidos,
  `409` versão divergente ou UUID reutilizado com conteúdo diferente.
  `5xx` não encerra a sessão. Mensagens em português sem repetir o conteúdo.

### Leitura e troca de rota

Exemplo com as etapas da rota provisória. O contrato não fixa a quantidade:

```json
{
  "route_version": 12,
  "stages": [
    {"number": 1, "start_town": "Mogi das Cruzes", "end_town": "Guararema"},
    {"number": 2, "start_town": "Guararema", "end_town": "Santa Branca"},
    {"number": 3, "start_town": "Santa Branca", "end_town": "Paraibuna"},
    {"number": 4, "start_town": "Paraibuna", "end_town": "Redenção da Serra"},
    {"number": 5, "start_town": "Redenção da Serra", "end_town": "Taubaté"},
    {"number": 6, "start_town": "Taubaté", "end_town": "Pindamonhangaba"},
    {"number": 7, "start_town": "Pindamonhangaba", "end_town": "Aparecida"}
  ],
  "notices": [
    {
      "id": "7ba28fd9-5602-4d03-9362-a9ac490639da",
      "stages": [5, 6],
      "kind": "weather",
      "title": "Chuva forte à tarde",
      "message": "Procure abrigo antes de sair do trecho urbano.",
      "published_at": "2026-12-14T15:00:00Z",
      "expires_at": "2026-12-14T23:00:00Z"
    }
  ]
}
```

Responder `200` com `notices: []` quando não há avisos ativos; `404` quando
a rota ainda não está publicada. A leitura usa uma única visão do banco e
nunca retorna dados da equipe. Ordenar etapas pelo número e ordenar avisos
por publicação decrescente e UUID para desempate.

Um aviso está ativo se não foi encerrado e a hora corrente é anterior ao
vencimento. Guardar a identidade das etapas escolhidas (número, origem e
destino) na publicação. Se uma reimportação substituir ou renumerar uma
dessas etapas, retirar o aviso inteiro de circulação na mesma transação.
Uma alteração de raio de carimbo ou de um apoio não o invalida. A tabela
de avisos é independente das linhas que o importador recria. Proposta de
limpeza: remover registros encerrados ou vencidos depois de sete dias;
não registrar texto de avisos nos logs.

## Leitura no celular

- Mostrar os avisos em **Caminho**, para a etapa atual calculada no aparelho,
  e no detalhe de cada etapa, inclusive na consulta manual sem GPS. Sem
  posição, não afirmar que a pessoa está na primeira etapa. Exibir um link
  para consultar todas as etapas com avisos.
- Sincronizar ao abrir com pacote, ao concluir o primeiro download, ao
  retomar, ao recuperar a conexão e manualmente. Enquanto o app estiver em
  primeiro plano, propor nova consulta a cada cinco minutos, com pequena
  variação entre aparelhos. Não consultar a cada amostra do GPS. Evitar
  pedidos em paralelo e interromper a repetição ao ir para o fundo.
- Validar a resposta inteira antes de substituir o último conjunto no SQLite.
  Persistir em uma transação a versão, o instante da consulta e os avisos,
  inclusive lista vazia. Não salvar HTML executável, nem dados de sessão.
  Nunca apresentar um aviso na etapa errada: só associar a uma etapa do
  pacote local se número, origem e destino coincidirem. Em caso de
  divergência, sinalizar a necessidade de atualizar o pacote.
- Na abertura, na retomada e no instante de expiração, ocultar itens vencidos
  mesmo sem GPS nem internet. Exibir validade em horário de Brasília e a
  hora da última consulta bem-sucedida. Se falhar a atualização, manter
  avisos válidos e indicar que podem estar desatualizados; sem cópia válida,
  dizer “Não foi possível consultar os avisos”, não “Nenhum aviso”.
- Falha de rede, resposta inválida, gravação incompleta ou indisponibilidade
  da API não deve bloquear a caminhada, invalidar o pacote nem derrubar a
  [sessão](../decisoes/0013-sem-internet-nao-derruba-a-sessao.md).

## Revisão antes de implementar

Confirmar a leitura pública sem identificação, os prazos propostos (validade
máxima de sete dias e remoção sete dias após o término) e a periodicidade
de consulta. Após aprovação, separar as entregas de API, painel e app e
validar o fluxo integrado antes de encerrar a issue.
