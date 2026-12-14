# Certificado de peregrinação

**F7.1 · [#73](https://github.com/g-tavares14/rota-da-luz/issues/73) · Proposta para revisão.**
[Diagramas do pedido, da emissão e da conferência](diagramas.md).
[Ensaio de ponta a ponta, separado da emissão oficial](ensaio.md).

O peregrino pode pedir o certificado ao chegar a Aparecida, mesmo sem
sinal. **Guardar o pedido, receber o pedido e emitir o certificado são
três confirmações diferentes.** Só a API pode emitir. As telas de exemplo
não comprovam chegada, distância percorrida, aprovação ou emissão.

## 1. Quando liberar

A API cruza a conta da sessão com os [pontos da rota](../rota/README.md)
e as [passagens registradas](../carimbos/README.md). Conta cada cidade
uma vez. São nove, da largada em Mogi das Cruzes à chegada em Aparecida.
O carimbo oficial de `aparecida` comprova a chegada e integra os nove;
não há décimo carimbo. A posição no mapa, a abertura da tela e um
contador enviado pelo app não substituem essa passagem.

| Evidência no servidor | Resultado do pedido |
| --- | --- |
| As nove cidades oficiais, inclusive a chegada, sem pendência nem suspeita combinada | Liberar automaticamente. |
| Falta uma cidade, inclusive Aparecida, ou há passagem pendente ou recusada | Encaminhar para revisão, indicando o que falta. Não recusar automaticamente. |
| Sinais combinados de suspeita | Encaminhar para revisão da associação com os motivos, mesmo com nove cidades. |
| Rota, ponto ou carimbo de teste | Não contar para a emissão oficial, mesmo após aprovação do carimbo. Identificar o teste na interface. |

Não usar a contagem bruta de linhas: a revisão humana de cada carimbo
prevalece sobre a triagem. Código digitado aguarda conferência. Um sinal
isolado não basta para suspeita; usar as regras dos carimbos, sem exigir
trilha contínua, passos ou GPS quando a passagem foi validada por QR.
Aprovar uma passagem **não** significa aprovar o certificado.
Ver [revisão manual](../decisoes/0017-antifraude-revisao-manual.md)
e [rota provisória](../decisoes/0027-rota-provisoria.md).

Se o pedido chegar antes dos carimbos, reavaliar as pendências quando
os lotes e as decisões chegarem. Não presumir fraude por atraso. Se o
único impedimento era a sincronização, repetir a avaliação normal;
não sobrescrever decisão humana nem ignorar suspeita em revisão.
Sem evidências suficientes, a equipe pode pedir conferência dos carimbos.
Não pressupor dispensa da regra das nove cidades.

## 2. Pedido e andamento

Contrato proposto para [#74](https://github.com/g-tavares14/rota-da-luz/issues/74).
Ao pedir em Chegada, gravar o estado local e o evento na mesma transação
SQLite. Usar a [fila de saída](../fila-de-saida/README.md) da conta ativa.
O novo tipo abaixo é uma extensão proposta, não um tipo aceito pela API
atual. Manter o envio dos carimbos prioritário e o SOS fora da fila.

`POST /v1/outbox` com o token do app:

```json
{
  "items": [
    {
      "id": "019372a4-1f0e-7c3a-9b1d-2f6e8a4c5d10",
      "type": "certificate_request",
      "recorded_at": "2026-12-12T12:00:00Z",
      "data": { "route": "rota-da-luz", "version": 1 }
    }
  ]
}
```

- O UUID v7 identifica o pedido, não o certificado público. Repetir com
  o mesmo id após queda de rede. A conta vem da sessão, nunca do JSON.
  O app não informa nome, modalidade, decisão nem a lista que teria direito
  a receber. A versão ajuda a identificar divergências; não oficializa testes.
- `accepted` ou `duplicate` confirma o recebimento, não a liberação. Registrar
  isso e remover da fila na mesma transação local. `rejected` indica erro
  do item, não recusa da associação. Para falha passageira, repetição,
  expiração, lotes mistos e troca de conta, vale o contrato da fila.
- No banco, serializar a avaliação com a atualização dos carimbos da
  mesma conta. Garantir idempotência também sob concorrência: dois toques,
  dois aparelhos ou perda da resposta não podem emitir duas vezes para
  a mesma peregrinação. Não inferir uma nova peregrinação de outro UUID
  ou de uma atualização do pacote. Usar o [relógio do banco](../decisoes/0015-banco-como-fonte-da-verdade.md).
- `GET /v1/certificates/{id}` consulta o pedido da própria conta pelo
  id do evento. Proposta de estados: `received`, `in_review`, `approved`
  (PDF ainda não pronto), `issued` e `rejected` (decisão humana). Para
  outra conta ou id desconhecido, `404`; sem sessão válida, `401`.
  Exibir o último estado conhecido se a conexão cair, sem simular sucesso.

## 3. Revisão pela associação

Para [#78](https://github.com/g-tavares14/rota-da-luz/issues/78), a tela
Certificados lista os pedidos recebidos, inclusive os em revisão. Proposta:
`GET /v1/panel/certificates` e `POST /v1/panel/certificates/{id}/decision`.
Usar a [sessão do painel e a verificação de origem](../sessao/README.md).
O painel mostra nome, modalidade, cidades com situação de cada passagem
e motivos de revisão. Não expor contatos, saúde, CPF, posições nem histórico
de SOS. Distinguir o pedido do certificado da fila de revisão de carimbos.

Para decisão manual, exigir autorização da equipe, `decision` (`approved`
ou `rejected`) e `reason`. Guardar autor, motivo e horário no servidor.
Revalidar as evidências dentro da transação. A primeira decisão vale;
se o estado mudou, responder `409` e recarregar antes de decidir.
Nunca transformar um registro de teste em prova oficial.

## 4. PDF, uso offline e consulta pública

| Canal | Dados e comportamento propostos |
| --- | --- |
| PDF privado, [#75](https://github.com/g-tavares14/rota-da-luz/issues/75) | Nome completo com a grafia do [cadastro](../cadastro/README.md), modalidade, origem e destino, período pelos carimbos validados, data de emissão, emissor, código e QR. Se informar distância, usar a extensão oficial da rota, não uma medição pessoal. |
| App, [#77](https://github.com/g-tavares14/rota-da-luz/issues/77) | `GET /v1/certificates/{id}/pdf` exige a conta titular e emissão concluída. Baixar em arquivo temporário, validar e substituir a cópia privada só no sucesso. Abrir em modo avião. Compartilhar apenas por ação explícita do titular. |
| Consulta pública, [#76](https://github.com/g-tavares14/rota-da-luz/issues/76) | `GET /v/{code}` sem login. Para código emitido, `200` com confirmação de emissão, emissor e data, sem PDF nem identificação pessoal. Para código falso, malformado ou indisponível, `404` com “Certificado não encontrado”. |

Gerar o PDF na API com `go-pdf/fpdf`, incorporando fonte com acentos.
O código é aleatório, único, não sequencial e independente de conta e
pedido. O QR contém só a URL HTTPS pública com o mesmo código impresso.
Uma repetição de geração não troca o código. Se gerar ou persistir o PDF
falhar, manter o pedido aprovado para nova tentativa, sem confirmar emissão
nem publicar o código prematuramente. A consulta confirma a emissão do
código, não a identidade de quem apresenta o PDF.

Não incluir CPF, mesmo mascarado, no certificado ou no QR. Não registrar
nome, código, URL completa de verificação ou posições em logs. Não indexar
a página pública, não carregar recursos de terceiros e não expor listagem.
Remover cópias privadas do aparelho ao sair da conta; não confundir logout
com perda de conexão. A fila pendente continua isolada por conta.

### Ensaio local do PDF, sem emissão

Na pasta `api/` do repositório, rode:

```sh
go run ./cmd/preview-certificate -pdf > amostra.pdf
```

Abra o arquivo e confira a folha A4 em paisagem, os acentos e os dois avisos
**AMOSTRA SEM VALIDADE** (marca d’água e faixa amarela). O comando incorpora
as [fontes do app](../../app/assets/fontes/) e só usa dados fictícios fixos.
Não aceita nomes nem cenários de carimbo junto com `-pdf`. Não consulta a
API ou o banco, não emite nem registra certificados e não gera código,
QR ou endereço público. A amostra não define o emissor nem o domínio.

## 5. Pontos a confirmar antes da implementação

- A associação precisa confirmar o emissor, o domínio da verificação e os
  campos do PDF e da consulta pública. Não usar nomes, endereços ou números
  dos exemplos como dados oficiais.
- Definir quem pode decidir no painel, como tratar recurso, correção,
  reemissão e nova peregrinação. Hoje a unicidade dos carimbos é por
  conta, ponto e marca de teste, não por viagem.
- Definir prazo de verificação e retenção de pedido, revisão, PDF e código
  após exclusão da conta. O cadastro prevê remoção por inatividade de dois
  anos; não inferir daí prazo do certificado nem retenção indefinida.
  Antes de migrar os dados, documentar a limpeza e sua execução conforme
  [0016](../decisoes/0016-dados-pessoais-lgpd.md) e
  [0021](../decisoes/0021-cpf-so-entra.md).

## 6. Como conferir

1. Pedir offline, reiniciar, sincronizar fora de ordem e repetir o lote.
   Esperar um pedido no painel, isolado da outra conta, sem duplicar emissão.
2. Comparar nove cidades oficiais (a pé e de bicicleta), oito mais um teste,
   falta de chegada, código manual pendente e suspeita combinada. Só o
   conjunto completo sem pendência ou suspeita libera automaticamente.
3. Aplicar decisões concorrentes. Conferir autoria, motivo, primeira decisão
   preservada e ausência de liberação por aprovação de carimbo isolado.
4. Abrir o PDF com nome acentuado, ler o QR e digitar o código. Conferir
   que a resposta pública não identifica a pessoa e que um código falso
   retorna `404`. Falha de geração não deve ativar o código.
5. Interromper o download, recuperar, reabrir sem rede, compartilhar pelo
   sistema e trocar de conta. Conferir que o PDF não aparece na outra conta.
