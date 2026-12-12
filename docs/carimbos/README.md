# Carimbos do passaporte

Proposta F4.1 para revisão da associação. Ver [diagramas](diagramas.md),
[contrato da fila](../fila-de-saida/README.md) e
[revisão manual](../decisoes/0017-antifraude-revisao-manual.md).

## Passagem em uma cidade

Usar `stamp_points` na ordem do pacote, com `seal_label` ou `town` no selo.
Cada conta ganha no máximo um carimbo por ponto. Identificar claramente
os carimbos de teste quando a rota ou o ponto tiver `provisional`. Separar
o piloto de teste dos registros que contam para o certificado oficial.

Registrar as regiões nativas só para a conta ativa, depois da autorização
de localização apropriada. Reconciliar as regiões ao instalar um pacote,
reabrir o app ou trocar de conta. Remover regiões no logout. A recusa de
localização não impede a leitura do passaporte ou o uso do QR.

Na entrada da região, confirmar a posição com uma leitura de até 30 segundos
e precisão horizontal positiva de até metade de `radius_m`. Verificar em
metros a distância ao ponto, usando o raio do pacote. Fazer a mesma
verificação ao iniciar a caminhada dentro da área. Afastamento da linha
do caminho e distância ao ponto são medidas independentes. Se a leitura
for ruim, aguardar nova posição ou oferecer a alternativa por QR.

## QR e código digitado

A associação emite um QR por ponto. A proposta é assinar com Ed25519 um
conteúdo versionado com identificador da chave, rota e ponto. A chave
privada permanece fora do app. O app leva as chaves públicas confiáveis
para verificar a assinatura offline e confere a rota e o ponto no pacote.
A API repete a verificação. Uma chave desconhecida exige atualização.
Um QR adulterado ou de outra rota não gera carimbo. Não abrir URLs lidas
pela câmera. O QR estático comprova a origem do código, mas pode ser copiado.

Se a câmera falhar, permitir digitar o código impresso pela associação.
Como um código curto não comprova a assinatura por si só, guardar o pedido
como pendente de validação pela associação. Evitar exibir um selo confirmado
antes dessa validação. NFC fica fora da primeira entrega enquanto não houver
confirmação de etiquetas nos pontos.

## Gravação e sincronização

Salvar o carimbo local e o item da fila na mesma transação no banco privado
do aparelho. Usar UUID v7, conta, ponto, horário UTC, versão da rota,
método e indicação de teste. Para GPS, guardar a distância ao ponto e a
precisão. Para QR, incluir o conteúdo assinado. Não gravar a trilha completa.
Exibir a confirmação somente depois do commit local. Uma segunda entrada
no mesmo ponto não repete o aviso.

A tarefa #51 cita `POST /v1/stamps`. Para manter o contrato que o app já
implementa, a proposta é receber o lote em `POST /v1/outbox`, com
`type: stamp`, e reutilizar o processamento de carimbos se uma rota
dedicada for necessária. Resolver esse detalhe na revisão antes da migração.
A conta vem da sessão. A tabela `stamps` deve garantir unicidade por conta
e evento e por conta e ponto, inclusive sob concorrência.

Com `accepted` ou `duplicate`, marcar como enviado e remover o item da
fila na mesma transação local. Falha passageira conserva o estado
“Guardado no celular”. Em `rejected`, exibir o motivo e manter o registro
para orientação. Uma falha de contrato ou assinatura é distinta de uma
suspeita sobre a caminhada.

## Revisão e testes

A API considera a ordem por horário de ocorrência, a distância entre os
pontos, o ritmo compatível com a modalidade, a precisão e o método.
Reavaliar o conjunto quando chegam eventos atrasados. Sinais combinados
encaminham o certificado para revisão manual, sem recusa automática por
suspeita. A associação registra a decisão e o motivo.

Testar limites do raio e precisão, abertura dentro da região, retorno à
mesma cidade, QR falso, código digitado pendente, troca de conta, reinício
offline, repetição de lote, concorrência e chegada fora de ordem. Verificar
que carimbos de teste não liberam certificado oficial.

## Contrato da primeira entrega

Os dois endereços protegidos, `POST /v1/outbox` e `POST /v1/stamps`, aceitam o
mesmo envelope de [lote](../fila-de-saida/README.md) e usam o mesmo armazenamento.
Nesta fase só há itens `stamp`. O app envia pelo primeiro endereço.

```json
{"items":[{"id":"019372a4-1f0e-7c3a-9b1d-2f6e8a4c5d10","type":"stamp","recorded_at":"2026-12-12T12:00:00Z","data":{"point":"guararema","version":1,"provisional":true,"method":"gps","distance_m":23.5,"accuracy_m":8}}]}
```

O ponto é o slug na Rota da Luz. Para QR, substituir as medidas por `qr`.
O valor é `v1.1.rota-da-luz.<slug>.<ambiente>.<assinatura>`. O segundo campo
identifica a chave 1. O ambiente é `test` ou `official`. Assinar os cinco
primeiros campos separados por pontos em UTF-8 com Ed25519. Codificar a
assinatura em base64url sem padding. Configurar a mesma chave pública de
32 bytes em base64 padrão em `STAMP_PUBLIC_KEY` na API e por
`--dart-define=STAMP_PUBLIC_KEY=...` no Flutter. Sem chave, a verificação
fica indisponível. Nunca colocar a chave privada no aplicativo ou no servidor.
Para digitação, usar `method: manual` e `code` com 6 a 12 dígitos.
A validação de um pedido manual cabe à associação, mesmo após sincronizar.

A API calcula o indicador de teste com os dados do banco e os do evento.
Um evento de versão divergente também fica restrito a teste. Não misturar
testes com registros oficiais na deduplicação ou na revisão. Os registros
pertencem à conta e saem junto dela. Não armazenar coordenadas do peregrino.

Para a revisão por sinais combinados, comparar cidades sucessivas em ordem
de ocorrência. Usar como sinais a inversão da ordem, velocidade acima de
12 km/h a pé ou 60 km/h de bicicleta e precisão pior que metade do raio.
Somente a combinação de dois sinais aciona a revisão automática do conjunto.
Esses limiares iniciais precisam de calibração no piloto. Um pedido manual
fica pendente por definição. NFC adiado até confirmação de etiquetas.
