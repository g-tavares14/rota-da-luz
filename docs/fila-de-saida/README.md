# Fila de saída do app

O que o app precisa mandar para a associação e não pode esperar o sinal
(carimbos e posições) entra numa fila guardada no celular e sai sozinho
quando a rede volta. Esta especificação segue as decisões
[0007](../decisoes/0007-offline-primeiro.md) (o app funciona sem internet),
[0013](../decisoes/0013-sem-internet-nao-derruba-a-sessao.md) (falta de
internet nunca tira o peregrino da conta) e
[0024](../decisoes/0024-escala-e-fila-de-saida.md) (meta de 100 mil
simultâneos e contrato da fila). Os diagramas estão em
[diagramas.md](diagramas.md).

A [posição periódica](../posicao/README.md) é a exceção de privacidade:
uma única pendência **em memória**, somente em rota oficial, com autorização
por caminhada e em primeiro plano. Usa o mesmo envelope e as políticas de
repetição e reconexão, mas não entra na tabela persistente dos carimbos.
Os prazos de 30 dias e o reenvio após novo login não se aplicam a posições.

## Resumo das decisões

| Assunto           | Decisão                                                                                      |
| ----------------- | -------------------------------------------------------------------------------------------- |
| O que vai na fila | Carimbos e posições. SOS e cadastro não.                                                     |
| Onde fica         | Carimbos no SQLite do app. Posição em memória, sem histórico.                                |
| Chave             | UUID v7 gerado no celular quando o item entra; é também a chave de idempotência na API.      |
| Como sai          | Em lotes de até 200 itens por pedido, carimbos antes de posições, os mais novos primeiro.    |
| Quando sai        | Na hora, se há sinal; na volta do sinal, depois de uma espera aleatória de 0 a 120 s.        |
| Repetição         | Exponencial com jitter total, até 15 min; com `Retry-After`, a espera da API + até 10%.      |
| Disjuntor         | 3 falhas passageiras seguidas: posições param 5 min; carimbos continuam.                     |
| Conta             | Cada item é da conta que o criou e só sai com ela dentro. Ao sair, preservar só carimbos.    |
| Limpeza           | Carimbos: 30 dias. Posição: 10 min ou ao parar, o que vier antes.                            |
| API               | `POST /v1/outbox`, resultado item a item: `accepted`, `duplicate` ou `rejected`.             |

## 1. O que vai pela fila

| Tipo    | `type` na API | Prioridade | Quem cria                                              |
| ------- | ------------- | ---------- | ------------------------------------------------------ |
| Carimbo | `stamp`       | 1          | Leitura do QR ou chegada na cerca do ponto de carimbo. |
| Posição | `position`    | 2          | Registro periódico da posição durante a caminhada.     |

- O conteúdo (`data`) de cada tipo é definido na especificação daquele tipo
  (carimbos, posição). A fila só guarda e envia; não olha dentro.
- **O SOS não entra na fila.** Ele sai na hora por rota própria, fora do
  corte de sobrecarga da API (decisão 0024) e com o plano de ligação da
  [decisão 0009](../decisoes/0009-sos-sempre-disponivel.md).
- **O cadastro não entra na fila.** Salvar o perfil continua sendo um pedido
  feito na hora, com a pessoa olhando a tela.

## 2. No celular

Tabela `outbox` no SQLite do app para carimbos. O tipo `position` existe no
formato da fila, mas a caminhada não o grava nesta tabela. Nomes em inglês,
como na `api/`.

| Coluna        | Tipo    | O que é                                                             |
| ------------- | ------- | ------------------------------------------------------------------- |
| `id`          | TEXT    | UUID v7 do item. Chave primária e chave de idempotência na API.     |
| `account_id`  | TEXT    | Conta que criou o item (`account.id` das credenciais).              |
| `type`        | TEXT    | `stamp` ou `position`.                                              |
| `priority`    | INTEGER | 1 para carimbo, 2 para posição. Menor sai antes.                    |
| `data`        | TEXT    | O `data` do item, em JSON.                                          |
| `recorded_at` | INTEGER | Quando aconteceu, em milissegundos UTC pelo relógio do celular.     |
| `attempts`    | INTEGER | Quantas vezes o item foi num lote que falhou.                       |
| `next_try_at` | INTEGER | Não sai antes deste instante (milissegundos UTC). 0 = pode sair já. |
| `state`       | TEXT    | `pending` (esperando) ou `rejected` (a API recusou; não sai mais).  |
| `error`       | TEXT    | Código de erro da API quando `rejected`.                            |

Índice: `(state, account_id, priority, next_try_at)`. A busca do próximo
lote lê só os itens prontos, sem varrer a tabela.

- **UUID v7** porque começa pelo instante em que foi criado: os ids ficam
  em ordem de criação, o que ajuda o índice do PostgreSQL na API.
- O item é gravado **antes** de qualquer tentativa de envio. Se o app fechar
  no meio do envio, o item continua lá e vai de novo com o mesmo id; a API
  responde `duplicate` e nada se repete.
- O relógio do celular pode estar errado. A API guarda também a hora em que
  recebeu cada item.

## 3. Quando enviar

1. **Item novo com sinal:** o app tenta enviar logo depois de gravar.
2. **Volta do sinal:** o app espera um tempo aleatório entre 0 e 120 s e
   então envia. Sem essa espera, milhares de celulares que voltam juntos
   (a operadora cai e volta, um grupo chega na mesma cidade) mandariam tudo
   no mesmo segundo.
3. **App aberto ou trazido para a frente:** igual à volta do sinal.

Só um envio da fila persistente roda por vez no aparelho. Um pedido de
envio enquanto outro está rodando espera o que está em andamento.

A fila da caminhada não envia em segundo plano. A API aceita lotes
mistos, mas o app envia a posição separadamente para não bloquear carimbos.

## 4. Como enviar

1. Só com sessão aberta e para a conta que está dentro: itens de outra
   conta ficam esperando.
2. Busca até **200 itens** prontos (`pending` e `next_try_at` já passou),
   em ordem de `priority` e, dentro dela, do mais novo para o mais antigo:
   a posição mais recente é a que a associação usa para a segurança.
3. Manda o lote em `POST /v1/outbox` com o token de acesso. Se o token
   venceu (comum depois de horas sem sinal), a renovação acontece uma vez
   antes do pedido, como em toda rota protegida (`ClienteDaSessao`).
4. Trata o resultado de cada item (seção 5) e, se ainda há itens prontos,
   manda o próximo lote. Para quando a fila esvazia, quando uma falha
   passageira acontece ou quando a sessão acaba.

## 5. Resultado e repetição

| Resposta                                 | O que a fila faz                                                                               |
| ---------------------------------------- | ---------------------------------------------------------------------------------------------- |
| `200`, item `accepted` ou `duplicate`    | Apaga o item: chegou.                                                                          |
| `200`, item `rejected`                   | Marca `rejected` com o `error`. Não manda de novo.                                             |
| `200` sem resultado para um item enviado | O item fica como estava e vai no próximo lote.                                                 |
| Sem rede ou tempo esgotado               | Repete o lote com espera exponencial.                                                          |
| `5xx` sem `Retry-After`                  | Repete o lote com espera exponencial.                                                          |
| `503` ou `429` com `Retry-After`         | Espera o tempo do `Retry-After` mais um aleatório de até 10% dele.                             |
| `401` no pedido                          | Renova uma vez e repete (`ClienteDaSessao`). Se a renovação diz que a sessão acabou, para.     |
| `400 invalid_batch`                      | Erro do app, não do item. Repete com espera exponencial e registra no log para corrigir o app. |
| `413`                                    | Manda de novo com metade dos itens. Um item sozinho que ainda passa do limite fica `rejected`. |
| Outro `4xx`                              | Repete com espera exponencial. Nenhum item é apagado por um erro do lote inteiro.              |

**Espera exponencial com jitter total:** depois da tentativa número _n_ do
item (contando de 1), o próximo envio fica para um instante aleatório entre
0 e `min(15 min, 2 s × 2^n)`. O aleatório espalha os celulares que falharam
juntos.

**Disjuntor:** depois de 3 lotes seguidos com falha passageira, as posições
ficam fora dos lotes por 5 min; os carimbos continuam. O primeiro lote que
chega zera a contagem.

## 6. Sessão, conta e limpeza

- A fila nunca apaga um carimbo por falta de sinal nem por falha da API
  (decisão 0013).
- **A API terminou a sessão** (`401` na renovação): o envio para. Os itens
  esperam a pessoa entrar de novo e só saem se for a mesma conta
  ([sessão, seção 3.4](../sessao/README.md#34-comportamento-sem-internet)).
- **"Sair deste celular"** apaga tokens e perfil, mas não a fila: um carimbo
  ganho continua valendo quando a pessoa entrar de novo.
- **Limpeza:** itens com `recorded_at` de mais de 30 dias saem da fila,
  enviados ou não, inclusive os `rejected`. Uma posição recusada
  é descartada, assim como a pendência ao parar ou expirar.

## 7. API

### `POST /v1/outbox`

Rota protegida do app (`Authorization: Bearer rdl_at_...`).

```json
{
  "items": [
    {
      "id": "019372a4-1f0e-7c3a-9b1d-2f6e8a4c5d10",
      "type": "position",
      "recorded_at": "2026-12-01T13:05:00Z",
      "data": {
        "walk_id": "019372a4-1f0e-7c3a-9b1d-2f6e8a4c5d11",
        "lat": 0.005,
        "lon": 0.015,
        "accuracy_m": 8
      }
    }
  ]
}
```

- De 1 a 200 itens, corpo de até 256 KiB (limite próprio da rota; as outras
  rotas continuam com 4 KiB).
- A rota entra no limitador das rotas rápidas, junto de `GET /v1/me` e da
  renovação, e não no do envio de códigos (decisão 0024).
- A validação é por item. Os itens válidos são gravados numa transação só,
  com um `INSERT` de várias linhas e `ON CONFLICT DO NOTHING`. Falha do
  banco responde `5xx` para o lote inteiro e o app repete tudo; a chave de
  idempotência deixa isso seguro.
- **A chave vale por conta:** um id que já existe em outra conta volta
  `rejected`, nunca `duplicate`, para não revelar que o item existe.
- **O primeiro envio vale.** Um `duplicate` com dados diferentes continua
  `duplicate`. Um carimbo repetido pela chave natural (conta + cidade), com
  id novo, também volta `duplicate`, e o app tira o item da fila.
- A API grava o `recorded_at` do celular e o `received_at` pelo relógio do
  banco ([decisão 0015](../decisoes/0015-banco-como-fonte-da-verdade.md)).
  Um `recorded_at` mais de 10 min no futuro ou com mais de 30 dias volta
  `rejected` com `invalid_recorded_at`. Para posição, recusar também leitura
  futura, com idade de 10 minutos ou mais ou fora do intervalo permitido.
  Uma adesão encerrada recusa novas leituras com `walk_closed`.
- Resposta `200`, um resultado por item, na ordem do pedido:

```json
{
  "results": [
    { "id": "019372a4-1f0e-7c3a-9b1d-2f6e8a4c5d10", "status": "accepted" },
    { "id": "019372a4-2b11-7d0e-8a6f-0c1d2e3f4a5b", "status": "duplicate" },
    {
      "id": "019372a4-3c22-7e1f-9b70-1d2e3f4a5b6c",
      "status": "rejected",
      "error": "invalid_item"
    }
  ]
}
```

| Status | `error`             | Quando                                                        |
| ------ | ------------------- | ------------------------------------------------------------- |
| 400    | `invalid_batch`     | Corpo que não é JSON, sem itens, mais de 200 ou id repetido.  |
| 401    | `unauthorized`      | Token de acesso que não vale.                                 |
| 413    | `payload_too_large` | Corpo maior que 256 KiB.                                      |
| 503    | `overloaded`        | Instância acima do limite. Vem com `Retry-After` em segundos. |

Códigos de `error` de um item `rejected`:

| `error`               | Quando                                                        |
| --------------------- | ------------------------------------------------------------- |
| `invalid_item`        | `type` desconhecido, `data` inválido ou id que não é UUID v7. |
| `invalid_recorded_at` | Fora da janela permitida para o tipo de item.                 |
| `walk_closed`         | Compartilhamento encerrado antes da chegada da posição.        |
| `id_conflict`         | O id já existe em outra conta.                                |

Um item recusado não derruba o lote.

## 8. Fora deste escopo

- O `data` dos carimbos e das posições (especificações próprias).
- A rota do SOS.
- Envio em segundo plano (WorkManager e BGTaskScheduler).
- Trajeto simplificado (Douglas-Peucker) e corpo compactado (gzip) para
  sinal fraco: entram se as medidas com posições reais pedirem.
