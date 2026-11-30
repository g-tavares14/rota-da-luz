# 0023. Limites dos códigos por IP real, finalidade e erros

- **Estado:** aceita
- **Data:** 2026-11-30
- **Vale para:** api/, app/
- **Origem:** achados A1, A2 e M2 da revisão de segurança de 2026-11-30;
  substitui a [0010](0010-verificacao-por-codigo.md)

## Contexto

A [decisão 0010](0010-verificacao-por-codigo.md) definiu o código e seus
limites: 5 por destino por hora e 10 por dia, 20 por IP por hora. A revisão
de segurança achou três problemas nesses limites:

- **IP errado (A1):** a API usa só o endereço da conexão. Atrás de um
  balanceador, todo pedido chega com o IP dele; numa operadora com CGNAT,
  milhares de celulares saem pelo mesmo IPv4. Os 20 por hora valem para todo
  mundo junto, e a trava por IP faz esses pedidos esperarem em fila.
- **Finalidade ignorada (A2):** os limites contam o destino sem olhar a
  finalidade. Pedidos de `panel_login` gastavam o limite do `app_login` do
  mesmo celular, e vice-versa. A rota pública já recusa `panel_login`
  (PR #99), mas o painel vai criar essas verificações depois da senha.
- **Palpites demais (M2):** com 10 códigos por dia e 5 tentativas cada, são
  50 palpites por dia em 1 milhão por conta. Espalhado por muitas contas,
  dá para tomar uma de vez em quando.

## Decisão

O que não muda da 0010:

- Código de **6 números** gerado com `crypto/rand`, válido por **10 minutos**
  pelo relógio do PostgreSQL, **5 tentativas**, reenvio depois de **60 s**
  gera um código novo e anula o anterior.
- Por destino: **5 códigos por hora e 10 por dia**.
- O banco guarda só o **HMAC-SHA256** do código (chave `CODE_SECRET`), nunca
  o código.
- Celular só do Brasil, em E.164, com DDD da lista da Anatel. E-mail em
  minúsculas.
- A rota só aceita `Content-Type: application/json`.

O que muda:

- **IP real atrás de proxy:** a variável `TRUSTED_PROXIES` lista os
  endereços e redes dos proxies da frente (o balanceador). Só quando a
  conexão vem de um deles, a API lê o `X-Forwarded-For` da direita para a
  esquerda e usa o primeiro endereço que não é de proxy. Sem a variável, ou
  com a conexão vindo de fora da lista, vale o endereço da conexão, como
  hoje. O cabeçalho de quem não é proxy nunca é lido.
- **Limites por IP, por hora:** **100 por IPv4** (um endereço pode ser de
  milhares de celulares no CGNAT), **20 por rede /64 do IPv6** (é de um
  cliente só) e **100 por rede /48 do IPv6** (para quem tem um bloco
  inteiro não trocar de /64 a cada pedido).
- **Sem trava por IP:** a transação trava só o destino. Pedidos simultâneos
  do mesmo IP podem passar juntos do limite por IP, no máximo pelo número de
  pedidos ao mesmo tempo. O limite por destino continua exato.
- **Limites por destino e finalidade:** os 5 por hora, os 10 por dia e a
  espera de 60 s contam só os pedidos da mesma finalidade.
- **Orçamento de erros:** com **10 códigos errados em 24 horas** no mesmo
  destino e finalidade, a API não manda código novo para ele até os erros
  mais velhos saírem da janela. A resposta é o `429 too_many_codes` de
  sempre, com a hora em que dá para tentar de novo.
- Os detalhes estão em `docs/verificacao-por-codigo/README.md`, seção 3.4.

## Consequências

- Atrás de um balanceador, cada pessoa conta pelo próprio IP. Configurar
  `TRUSTED_PROXIES` errado (uma rede larga demais) deixa qualquer um
  inventar o IP pelo cabeçalho; a lista tem que ter só os proxies.
- Os palpites por conta caem de 50 para cerca de 10 por dia (os 10 erros,
  mais o que sobrar do último código).
- Quem errar o código 10 vezes num dia espera até o dia seguinte para pedir
  outro pelo mesmo destino; pode entrar pelo outro canal. Quem pede um
  código para o celular de outra pessoa e erra de propósito tranca o login
  dela do mesmo jeito que pedir 10 códigos já trancava.
- Fica para depois: a prova de app legítimo (Play Integrity e App Attest),
  que pede integração nos dois sistemas, e um limite de confirmações erradas
  por IP, que pede uma tabela nova. O orçamento de SMS
  ([decisão 0022](0022-orcamento-de-sms.md)) e o orçamento de erros já
  seguram o ataque espalhado por muitas contas.

## Como conferir

- `math/rand` para gerar o código, ou `bcrypt`/SHA-256 puro para guardá-lo,
  contraria esta decisão.
- Código ou token em texto no banco ou no log contraria esta decisão.
- `X-Forwarded-For` (ou outro cabeçalho de IP) lido sem a conexão vir de um
  proxy de `TRUSTED_PROXIES` contraria esta decisão.
- Limite por destino que conta outra finalidade, ou prazo e limite
  diferentes dos acima sem mudar a especificação, contraria esta decisão.
