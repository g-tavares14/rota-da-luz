# Pacote offline

Como a API entrega ao app tudo o que ele precisa para a caminhada sem
internet: a rota, as etapas, os pontos de carimbo e os apoios (F2.4), os
números de emergência e os primeiros socorros (F2.5). O mapa (F2.6) desce
à parte, num arquivo próprio ([mapa offline](../mapa-offline/README.md)); o
pacote diz qual é o atual.

Segue as decisões [0007](../decisoes/0007-offline-primeiro.md) (o app
funciona sem internet), [0009](../decisoes/0009-sos-sempre-disponivel.md)
(o SOS e os números 193, 192 e 190 sempre à mão) e
[0027](../decisoes/0027-rota-provisoria.md) (rota provisória até os dados
oficiais). O conteúdo da parte da rota está em
[docs/rota, seção 6](../rota/README.md#6-o-que-vai-para-o-pacote-offline);
aqui ficam o envelope, a versão, o `ETag`, a compressão e o cache. Os
diagramas estão em [diagramas.md](diagramas.md).

## Resumo das decisões

| Assunto      | Decisão                                                                                            |
| ------------ | -------------------------------------------------------------------------------------------------- |
| Endereço     | `GET /v1/route/package`, da rota `rota-da-luz`.                                                    |
| Login        | Não precisa: os dados são públicos (docs/rota, seção 8) e o pacote é o mesmo para todo mundo.      |
| Versão       | `ETag` fraco com a versão da rota e o resumo do JSON: `W/"rota-da-luz-v12-3f9a1c2b7d4e"`.          |
| Sem mudança  | O app manda `If-None-Match`; se o `ETag` bate, `304` sem corpo.                                    |
| Compressão   | `gzip` quando o app aceita (`Accept-Encoding`), que é o normal no Dart; JSON puro se não aceita.   |
| Cache na API | Cada instância monta o pacote uma vez por versão e guarda na memória, já comprimido.               |
| Emergência   | Os números 193, 192 e 190 e os primeiros socorros vêm no pacote, de um arquivo da API (seção 3.2). |
| Tamanho      | Rota provisória: 49 KB de JSON, 22 KB com gzip (seção 6).                                          |

## 1. Pedido

```http
GET /v1/route/package
Accept-Encoding: gzip
If-None-Match: W/"rota-da-luz-v11-0b5e2d7c41aa"
```

- Sem `Authorization`: a rota é pública. O app baixa o pacote no passo 3 do
  cadastro, já com a sessão aberta, mas não precisa dela; sem conferir
  sessão, o pedido não vai ao banco das sessões e o pacote pode passar por
  um CDN no futuro sem mudar nada no app.
- `If-None-Match` é o `ETag` do pacote que o app já tem. Na primeira vez,
  vai sem ele.
- Só existe uma rota (`rota-da-luz`). Quando a associação tiver outra, o
  endereço ganha o slug (`/v1/routes/{slug}/package`) e este continua
  servindo a Rota da Luz.

## 2. Respostas

| Status | Quando                                             | Corpo                                                    |
| ------ | -------------------------------------------------- | -------------------------------------------------------- |
| `200`  | Primeira vez ou versão nova.                       | O pacote (seção 3).                                      |
| `304`  | O `If-None-Match` bate com o `ETag` de agora.      | Nenhum.                                                  |
| `404`  | O banco não tem a rota (`import-route` não rodou). | `{"error":"route_not_found","message":"…"}`              |
| `500`  | Falha ao ler o banco.                              | `{"error":"internal_error","message":"…"}`               |
| `503`  | Instância cheia (mesmo limite das rotas rápidas).  | `{"error":"overloaded","message":"…"}`, `Retry-After: 5` |

Mensagem do `404`: "O pacote da rota ainda não está disponível. Tente de
novo mais tarde." O app mostra a mensagem e mantém o pacote que já tem.

Cabeçalhos do `200` e do `304`:

| Cabeçalho          | Valor                                      | Por quê                                                       |
| ------------------ | ------------------------------------------ | ------------------------------------------------------------- |
| `ETag`             | `W/"rota-da-luz-v12-3f9a1c2b7d4e"`         | Seção 4.                                                      |
| `Cache-Control`    | `public, no-cache`                         | Pode ser guardado, mas sempre confere a versão antes de usar. |
| `Vary`             | `Accept-Encoding`                          | O mesmo endereço sai com e sem gzip.                          |
| `Content-Type`     | `application/json; charset=utf-8` (só 200) |                                                               |
| `Content-Encoding` | `gzip` (só 200, quando o app aceita)       |                                                               |
| `Content-Length`   | tamanho do corpo enviado (só 200)          | O app mostra o progresso do download.                         |

`HEAD` responde os mesmos cabeçalhos sem corpo.

## 3. Corpo

```json
{
  "format": 3,
  "route": { "slug": "rota-da-luz", "version": 12, "…": "…" },
  "stages": [],
  "stamp_points": [],
  "pois": [],
  "emergency_numbers": [],
  "first_aid": [],
  "map": { "url": "/v1/route/map", "bytes": 9669029, "…": "…" }
}
```

- **`format`:** o número do formato do pacote (seção 4). Foi 1 no F2.4 e
  2 no F2.5, que acrescentou `emergency_numbers` e `first_aid`, e é 3
  desde o F2.6, que acrescentou `map`.
- **`route`, `stages`, `stamp_points`, `pois`:** como na
  [seção 6 de docs/rota](../rota/README.md#6-o-que-vai-para-o-pacote-offline),
  com estas regras:
  - `stages` em ordem de `number`; `stamp_points` em ordem de `route_m` e
    depois `slug`; `pois` em ordem de `route_m` e depois `id`. A mesma
    versão sempre sai na mesma ordem.
  - `lat` e `lon` com no máximo 6 casas (~0,1 m), arredondadas.
  - `elevations_m`: a altitude de cada ponto da linha, arredondada para o
    metro.
  - Campos sem valor (`seal_label`, `note`, `description`, `phone`) vão
    como `null`, nunca somem: o app não precisa adivinhar.
- **`emergency_numbers`, `first_aid`:** seção 3.2.
- **`map`:** o arquivo do mapa offline, ou `null` se a API está sem ele
  ([mapa offline, seção 5](../mapa-offline/README.md#5-no-pacote)).

### 3.1 A linha (`line`)

_Encoded polyline_ com 6 casas decimais: o algoritmo do Google, com fator
1e6 em vez de 1e5, o mesmo que o OSRM e o Valhalla chamam de `polyline6`.

1. Para cada ponto da linha, em ordem, arredonda latitude e longitude ×
   1 000 000 para o inteiro mais perto.
2. Escreve a diferença para o ponto anterior (o primeiro, a diferença para
   zero), latitude antes da longitude.
3. Cada diferença: desloca 1 bit para a esquerda; se era negativa, inverte
   todos os bits. Quebra em grupos de 5 bits, do menos significativo para o
   mais; cada grupo, menos o último, ganha 0x20; soma 63 e vira um
   caractere ASCII.

O app decodifica com o caminho inverso, dividindo por 1e6. O erro de
arredondamento é de no máximo 0,06 m na latitude e na longitude.

### 3.2 Emergência e primeiros socorros (F2.5)

```json
{
  "emergency_numbers": [
    { "number": "193", "name": "Bombeiros" },
    { "number": "192", "name": "SAMU" },
    { "number": "190", "name": "Polícia" }
  ],
  "first_aid": [
    {
      "id": "heatstroke",
      "icon": "sun",
      "title": "Insolação e desidratação",
      "steps": [
        "Leve para a sombra e afrouxe a roupa.",
        "Molhe a pele e abane. Pano úmido na nuca e nas axilas.",
        "Está consciente? Dê água aos poucos."
      ],
      "when_to_get_help": "Confusão, vômito ou desmaio: ligue 192.",
      "call": "192"
    }
  ]
}
```

O conteúdo não é da rota e não fica no banco: é um arquivo JSON dentro da
API (`api/internal/emergency/content.json`), embutido no binário. Mudar um
texto é um PR nesse arquivo, revisado como código; a API nova manda o
pacote novo sozinha, porque o `ETag` muda com o JSON (seção 4).

- **`emergency_numbers`:** exatamente 193 (Bombeiros), 192 (SAMU) e 190
  (Polícia), nessa ordem, como na [decisão 0009](../decisoes/0009-sos-sempre-disponivel.md).
  A API não sobe com outro número ou outra ordem, e o teste falha antes.
- **`first_aid`:** os assuntos na ordem em que o app mostra. Hoje são os 4
  da tela Primeiros socorros: insolação e desidratação, bolhas nos pés,
  torção ou entorse, picada de cobra ou escorpião.
  - `id`: nome estável do assunto (`heatstroke`, `blisters`, `sprain`,
    `venomous-bite`), único na lista.
  - `icon`: um de `sun`, `bandage`, `walk`, `bite` ou `alert`. O app
    traduz para o ícone dele; um valor que ele não conhece vira `alert`.
  - `title` até 60 caracteres; de 1 a 5 `steps`, cada um até 140; e
    `when_to_get_help` até 160, o último passo, em negrito no app.
  - `call`: `null` ou um dos números de `emergency_numbers`. Com número, o
    último passo aparece em vermelho com o botão de ligar.
- Os textos são os da tela de hoje do app. **Antes de produção**, um
  profissional de saúde (ou a associação) revisa todos, como já diz o
  comentário no app.
- No app (fase 3), a lista fixa de primeiros socorros sai e a tela lê do
  pacote. Os três números continuam também no código do app: a decisão
  0009 pede que eles apareçam até antes do primeiro pacote, sem internet.
  O app usa os do pacote quando tem.

## 4. Versão e `ETag`

O `ETag` é `W/"<slug>-v<versão>-<resumo>"`, como
`W/"rota-da-luz-v12-3f9a1c2b7d4e"`.

- **Versão** é `routes.version`, que soma 1 a cada mudança na rota, nas
  etapas, nos pontos de carimbo ou nos apoios
  ([docs/rota, seção 5.2](../rota/README.md#52-versão)). Está ali para quem
  lê o log; quem decide é o resumo.
- **Resumo** são os 12 primeiros caracteres hexadecimais do SHA-256 do JSON
  do pacote. Muda sempre que um byte do pacote muda, venha do banco ou do
  código: um texto dos primeiros socorros, um campo novo, uma regra de
  arredondamento. Sem isso, o app com o pacote da versão 12 receberia
  `304` depois de uma API nova e nunca veria o conteúdo novo.
- No F2.4 o `ETag` levava o número do formato (`-f1`) no lugar do resumo,
  e quem mudasse o conteúdo pelo código tinha de lembrar de somar 1 nele.
  O resumo faz isso sozinho. O `format` continua no corpo, para o app
  saber o que esperar dos campos.
- A mesma versão com o mesmo código sai sempre com os mesmos bytes (ordem
  fixa, seção 3), então todas as instâncias dão o mesmo `ETag`. Durante a
  troca de uma API por outra com conteúdo diferente, o `ETag` alterna e o
  app pode baixar duas vezes; é o preço de nunca ficar com pacote velho.
- **Fraco (`W/`)** porque o mesmo pacote sai em dois jeitos (com e sem
  gzip), com bytes diferentes. Um `ETag` forte teria de mudar entre eles
  (RFC 9110, seção 8.8.1). O `If-None-Match` compara do jeito fraco, então
  `W/"…"` e `"…"` com o mesmo texto batem.
- O `If-None-Match` pode trazer vários `ETag`s separados por vírgula ou `*`;
  basta um bater. `*` bate sempre que a rota existe.
- O app guarda o `ETag` junto com o pacote e trata o valor como opaco: não
  tira a versão dele. A versão está no corpo (`route.version`).

Compatibilidade: o app ignora campos que não conhece. Antes de o app sair
para as lojas (fase 3), o formato pode mudar à vontade; depois, campo que
some ou muda de sentido precisa de endereço novo (`/v2/…`).

## 5. Cache na API

Montar o pacote lê ~3,6 mil pontos da linha e 80 linhas das outras
tabelas, codifica a linha e comprime. É pouco para um pedido, mas a volta do
sinal pode trazer milhares de apps ao mesmo tempo
([decisão 0024](../decisoes/0024-escala-e-fila-de-saida.md)).

1. Em todo pedido, a API lê só a versão: `SELECT version FROM routes WHERE
slug = 'rota-da-luz'`.
2. Se a instância já tem o pacote dessa versão na memória, usa ele: `304`
   se o `If-None-Match` bate, senão os bytes guardados (gzip ou JSON puro).
3. Se não tem, monta: lê rota, etapas, pontos e apoios numa transação só
   de leitura (`REPEATABLE READ`), para não misturar duas versões, gera o
   JSON e o gzip (nível máximo, uma vez só) e guarda no lugar do anterior.
4. Uma montagem por vez por instância: quem chega enquanto ela roda espera
   e usa o resultado.

- O pacote guardado é o da versão que a leitura do passo 3 encontrou, que
  pode ser mais nova que a do passo 1 (um `import-route` no meio). O pedido
  seguinte vê a versão nova e usa o mesmo pacote, sem montar de novo.
- Versão diferente da guardada, para cima ou para baixo, monta de novo: um
  banco recriado volta à versão 1 e não pode servir o pacote velho.
- Nada é guardado em disco nem dividido entre instâncias. Cada uma monta na
  primeira vez que alguém pede uma versão.

## 6. Tamanho

Medido em 2026-12-04 com a rota provisória (`api/data/rota-provisoria`,
versão 1: 194 km, 3.583 pontos na linha depois da simplificação, 7 etapas,
9 pontos de carimbo e 64 apoios) e o conteúdo de emergência do F2.5:

| Parte                            | Bytes no JSON |
| -------------------------------- | ------------- |
| `line` (polyline6)               | 15.361        |
| `elevations_m`                   | 14.348        |
| Etapas, pontos, apoios e o resto | 17.941        |
| Emergência e primeiros socorros  | 1.497         |
| **Pacote inteiro**               | **49.147**    |
| **Pacote inteiro com gzip**      | **~21.600**   |

Cerca de 4 bytes por ponto na linha e 4 na altitude. O gzip tira mais da
metade: o que mais se repete são os nomes dos campos dos apoios. O gzip
varia alguns bytes de um banco para outro, porque os `id`s mudam.

O teste `TestPackageProvisionalRoute` (em `api/internal/postgres`) monta o
pacote da rota provisória e registra os tamanhos no log do teste
(`go test -v`), e a API registra `json_bytes` e `gzip_bytes` toda vez que
monta um pacote. O tamanho sobe quando a associação mandar o traçado
oficial: um GPX de trilha tem mais curvas que as ruas do provisório.

## 7. No app (fase 3)

1. Ao abrir com internet, e no passo 3 do cadastro, o app pede o pacote com
   o `ETag` que tem.
2. `304`: nada muda.
3. `200`: grava o pacote e o `ETag` no banco local numa transação só (F3.1)
   e passa a usar a versão nova. Se o download cai no meio, fica com o
   pacote anterior.
4. Qualquer erro: fica com o pacote que tem. Sem pacote nenhum, a tela
   Pacote offline mostra a mensagem e o botão de tentar de novo.

## 8. Testes que a implementação precisa ter

- A linha decodificada do `line` tem o mesmo número de pontos que
  `elevations_m`, e cada ponto decodificado fica a menos de 0,2 m do
  original (docs/rota, seção 9).
- O `polyline6` de exemplo do OSRM/Google (com fator 1e6) sai igual.
- `GET` sem `If-None-Match`: `200`, `ETag`, `Cache-Control`, `Vary` e o
  corpo com `format`, rota, etapas, pontos e apoios.
- Com `Accept-Encoding: gzip`: `Content-Encoding: gzip` e o corpo
  descomprimido igual ao JSON puro.
- `If-None-Match` igual (com e sem `W/`, numa lista, ou `*`): `304` sem
  corpo. Diferente: `200`.
- Versão nova no banco: o `ETag` muda e o pacote é montado de novo; mesma
  versão: não monta de novo.
- Sem a rota no banco: `404 route_not_found`. Erro do banco: `500`.
- Pedidos ao mesmo tempo com o pacote vazio montam uma vez só.
- No banco, com a rota provisória importada: 7 etapas, 9 pontos de carimbo
  em ordem de cidade, 64 apoios, tudo `provisional`.
- Emergência (F2.5): o pacote traz 193, 192 e 190 nessa ordem e os 4
  assuntos de primeiros socorros; o arquivo embutido passa nas regras da
  seção 3.2. Conteúdo com outro número, ordem trocada, `id` repetido,
  ícone desconhecido, texto longo demais, assunto sem passos ou `call`
  desconhecido é recusado.
- `ETag` (F2.5): muda quando só o conteúdo de emergência muda, com a mesma
  versão da rota.

## 9. Fora deste escopo

- Editar os primeiros socorros pelo painel: por enquanto só por PR no
  arquivo da API.
- Tiles do mapa offline: grandes demais para ir no JSON; descem à parte
  ([mapa offline](../mapa-offline/README.md), F2.6).
- Avisos do dia por etapa (F6.8): mudam várias vezes por dia e não podem
  invalidar o pacote inteiro.
- Download por partes (`Range`) e diferença entre versões: com ~21 KB,
  baixar tudo de novo custa menos que manter os dois.
