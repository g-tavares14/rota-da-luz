# Posição durante a caminhada

**Proposta para revisão · F6.6 (#69).** Este documento não ativa a coleta.
O [mapa](../app-offline/README.md) continua local. O [SOS](../sos/README.md)
tem autorização, prazo e canal próprios. **Permitir localização para navegar
não autoriza enviar a posição à associação.**

A [fila](../fila-de-saida/README.md) já reserva o tipo `position`, mas não
define seu conteúdo. Hoje a API aceita carimbos e não grava posições de
caminhada. Os [diagramas](diagramas.md) mostram a extensão proposta para a
fila, não o comportamento da versão publicada.

## O que o peregrino controla

1. Em Caminho, mostrar a opção **Compartilhar minha posição nesta caminhada**,
   desligada por padrão. Antes de confirmar, explicar que a associação recebe
   coordenadas, precisão e horário para segurança durante a caminhada,
   inclusive com atraso quando a rede voltar. Informar quem poderá consultar,
   por quanto tempo e como interromper. Não prometer atendimento ao vivo.
2. Exigir sessão da própria conta, cadastro concluído, caminhada ativa,
   autorização específica e GPS permitido. Negar ou fechar o aviso não
   autoriza. Permitir mapa, etapas, carimbos e SOS sem adesão.
3. Enquanto ativo, indicar o compartilhamento e oferecer **Parar de
   compartilhar** sem exigir internet. Diferenciar dado aguardando envio de
   dado recebido. A troca de aba não equivale à chegada nem ao fim da etapa.
4. Não iniciar novas coletas nem novos envios de posição ao sair do modo
   caminhada, parar de compartilhar, revogar a permissão ou trocar de conta.
   Não reativar automaticamente na próxima caminhada ou após novo login.
   Um pedido já transmitido pode ter sido recebido; não prometer desfazê-lo
   localmente. Encerrar o compartilhamento não encerra um SOS.
5. Em segundo plano, interromper a coleta como no mapa. Não pedir acesso
   permanente nem iniciar outra fonte de GPS. Ao retornar, revalidar conta,
   modo, permissão e consentimento antes de usar uma leitura nova. Não
   transformar falta de sinal, ausência de atualização ou posição antiga em
   pedido de socorro: a verificação de parada (#70) é outra entrega.

## Amostra, fila e contrato proposto

Reaproveitar a leitura do GPS em primeiro plano. Respeitar a precisão do
[pacote](../pacote-offline/README.md): não usar uma leitura pior que metade
do limite de desvio. Não usar um temporizador para reenviar a mesma leitura
com horário novo. Aplicar o intervalo aprovado entre amostras válidas sem
diminuir a frequência da navegação, dos carimbos ou do SOS.

Usar somente `POST /v1/outbox`, com sessão do app e a conta obtida do token.
Não criar um pedido a cada ponto do traçado. Exemplo sintético do formato:

```json
{
  "items": [
    {
      "id": "019372a4-1f0e-7c3a-9b1d-2f6e8a4c5d10",
      "type": "position",
      "recorded_at": "2026-12-14T11:00:00Z",
      "data": { "lat": 0.005, "lon": 0.015, "accuracy_m": 8 }
    }
  ]
}
```

- `recorded_at` é o instante UTC da leitura, não da tentativa. `lat` e `lon`
  são números finitos em graus WGS84, entre −90 e 90 e entre −180 e 180,
  respectivamente. `accuracy_m` é um número finito positivo em metros.
  Rejeitar ausências e valores inválidos; zero é uma coordenada válida.
  Não receber conta, telefone, bateria, nome, trilha ou mensagem neste objeto.
- Gravar antes de tentar enviar; UUID v7 estável nas repetições, fila por
  conta e carimbos primeiro. Preservar lotes mistos de até 200 itens e
  256 KiB, ordem das respostas, espera aleatória na reconexão, repetição
  progressiva e disjuntor de posições. Não permitir que uma falha de posição
  impeça o envio de carimbos. Conferir a conta e a autorização também após
  renovar o token e antes de repetir um lote.
- Um pedido autenticado grava os itens válidos numa transação em lote.
  Repetir a mesma chave na mesma conta não altera a primeira leitura nem
  gera nova posição. Não revelar itens de outra conta. Preservar as respostas
  por item `accepted`, `duplicate` e `rejected` da [fila](../fila-de-saida/README.md);
  `invalid_item` para dados inválidos e `invalid_recorded_at` para horário
  fora da janela. Erro do banco não confirma parte do lote.
- O relógio do [PostgreSQL](../decisoes/0015-banco-como-fonte-da-verdade.md)
  determina o recebimento e os prazos. O teto geral da fila (30 dias de
  atraso e 10 minutos de adiantamento) **não** é política de retenção nem
  uma autorização para enviar posições antigas. Aplicar também o prazo
  específico aprovado para posição. Uma leitura atrasada nunca substitui
  uma mais recente como última localização conhecida.
- Separar do passaporte, de `incidents` e da exportação de peregrinos.
  Não usar como prova de percurso ou para conceder certificado.
  Sem coordenadas nos logs, URLs, erros ou telemetria. Não criar consulta
  pública. A exclusão de conta deve remover as posições associadas.

## Pontos que precisam de decisão antes de implementar

| Pergunta | Por que importa |
| --- | --- |
| O que inicia e encerra uma caminhada? Qual evento confirma a chegada, inclusive offline e em rota de teste? | O GPS do mapa já pode estar ativo sem compartilhamento. A chegada deve delimitar o expurgo (#72) e impedir que um lote atrasado recrie dados eliminados. |
| Qual intervalo entre amostras e qual idade máxima da leitura e da pendência? | Definir o que é útil para segurança, o custo de bateria e quando descartar a amostra. A cadência do SOS não se aplica. |
| Ao encerrar, revogar, sair ou reiniciar, o que acontece com as posições ainda na fila? | A fila geral preserva itens ao sair. É preciso definir o descarte ou a suspensão das posições e como reconhecer a caminhada encerrada. Não descartar carimbos nem reenviar posições por uma nova adesão sem regra aprovada. |
| É necessária uma única última leitura ou histórico? Quem pode consultar e em quais circunstâncias? | Minimizar a coleta e o acesso da associação. A tela de ocorrência não dá permissão automática para consultar posições de caminhada. |
| Quando apagar dados no servidor, inclusive se não houver chegada registrada, e como tratar repetição após o expurgo? | A [decisão 0016](../decisoes/0016-dados-pessoais-lgpd.md) proíbe criar tabela de dado pessoal sem prazo. Planejar a limpeza horária com #72 e o bloqueio de reenvios antes de ativar a gravação. |

A aprovação pode mudar o formato acima, por exemplo para vincular uma
amostra ao identificador da caminhada. Registrar o contrato definitivo e
os critérios de retenção antes de criar a migração ou habilitar o envio.

## Como validar a implementação futura

Usar contas e posições sintéticas, relógio controlado e banco descartável.

- [ ] Navegar, consultar uma etapa e pedir ajuda sem aderir: nenhum item
      `position`. Ao aderir, só a primeira leitura válida e as próximas no
      intervalo aprovado entram na fila. A mesma leitura não é amostrada de novo.
- [ ] Simular precisão ruim, ausência de sinal, pausa, retorno ao app, GPS
      revogado, interrupção offline e troca de conta durante renovação. Nem
      coleta nem novo envio fora do modo; nenhuma posição passa para outra conta.
- [ ] Testar lote misto, erro de um item, resposta perdida, UUID repetido,
      envio fora de ordem, disputa simultânea e relógio fora da janela.
      Conferir idempotência no banco, não só o HTTP.
- [ ] Verificar que o disjuntor suspende posições sem atrasar carimbos e
      que uma falha de rede não encerra a sessão.
- [ ] Testar chegada, lote atrasado após a limpeza, ausência de chegada e
      exclusão de conta. Confirmar que nenhum dado reaparece após o prazo.
- [ ] Medir consumo e perda de sinal em Android e iOS conforme o
      [ensaio de campo](../app-offline/README.md#ensaio-de-campo).
