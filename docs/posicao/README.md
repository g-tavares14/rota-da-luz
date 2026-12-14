# Posição durante a caminhada

**F6.6 (#69) e limpeza de posições (#72).** Compartilhamento opcional.
O [mapa](../app-offline/README.md) continua local. O [SOS](../sos/README.md)
tem autorização, prazo e canal próprios. **Permitir localização para navegar
não autoriza enviar a posição à associação.**

O envio só vale em rota oficial, sem histórico de percurso. Os
[diagramas](diagramas.md) separam coleta, fila, acesso e exclusão. Não há
envio de posição de caminhada em uma rota provisória.

## O que o peregrino controla

1. Em Caminho, **Iniciar caminhada** não envia nada. Mostrar a opção
   **Compartilhar minha posição nesta caminhada**, desligada por padrão.
   Antes de confirmar, explicar que a associação recebe
   coordenadas, precisão e horário para segurança durante a caminhada,
   inclusive com atraso quando a rede voltar. Informar quem poderá consultar,
   por quanto tempo e como interromper. Não prometer atendimento ao vivo.
2. Exigir sessão da própria conta, cadastro concluído, caminhada ativa,
   autorização específica e GPS permitido. Negar ou fechar o aviso não
   autoriza. Permitir mapa, etapas, carimbos e SOS sem adesão.
3. Enquanto ativo, indicar o compartilhamento e oferecer **Parar de
   compartilhar** sem exigir internet. Diferenciar dado aguardando envio de
   dado recebido. **Cheguei ou quero encerrar a caminhada** confirma o fim
   manualmente, inclusive offline. Não inferir chegada por aba, GPS ou selo.
4. Não iniciar novas coletas nem novos envios de posição ao sair do modo
   caminhada, parar de compartilhar, revogar a permissão ou trocar de conta.
   Não reativar automaticamente na próxima caminhada ou após novo login.
   Um pedido já transmitido pode ter sido recebido; não prometer desfazê-lo
   localmente. Encerrar o compartilhamento não encerra um SOS.
5. Ao perder o foco, pausar a coleta e o envio de posição. Não pedir acesso
   permanente nem iniciar outra fonte de GPS. Ao retornar, revalidar conta,
   modo, permissão e consentimento antes de usar uma leitura nova. Não
   transformar falta de sinal, ausência de atualização ou posição antiga em
   pedido de socorro: a [verificação de parada (#70)](../inatividade/README.md)
   é outra entrega.

## Amostra, fila e contrato

Reaproveitar o GPS do mapa em primeiro plano. Só aceitar uma leitura nova,
posterior à adesão ou retomada, com no máximo **30 segundos** de idade.
Não aceitar leitura futura ou precisão pior que metade do limite de desvio
do [pacote](../pacote-offline/README.md). Após a primeira amostra, esperar
pelo menos **5 minutos** para a próxima. Não atualizar a hora de uma leitura
antiga nem alterar a frequência do mapa, dos carimbos ou do SOS.

Cada confirmação gera um novo `walk_id` (UUID v7), mesmo ao voltar a
compartilhar na mesma caminhada. Guardar na [fila](../fila-de-saida/README.md)
**só a última pendência**, em memória por conta e adesão, sem gravar
coordenadas em disco. A nova substitui a anterior. Descartar a pendência
aos **10 minutos desde a leitura**, na recusa, ao parar ou encerrar, ao
perder a permissão ou sessão e ao sair, trocar de conta ou reiniciar o app.
Não apagar ou atrasar carimbos. Sem rede, tentar novamente enquanto a
pendência for válida; conferir GPS, conta, foco e adesão antes do pedido.
A autorização do sistema é consultada sem exibir uma nova solicitação.

Usar somente `POST /v1/outbox`, com sessão do app e a conta obtida do token.
Não criar um pedido a cada ponto do traçado. Exemplo sintético do formato:

```json
{
  "items": [
    {
      "id": "019372a4-1f0e-7c3a-9b1d-2f6e8a4c5d10",
      "type": "position",
      "recorded_at": "2026-12-14T11:00:00Z",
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

- `recorded_at` é o instante UTC da leitura, não da tentativa. `lat` e `lon`
  são números finitos em graus WGS84, entre −90 e 90 e entre −180 e 180,
  respectivamente. `accuracy_m` é um número finito positivo em metros.
  Rejeitar ausências e valores inválidos; zero é uma coordenada válida.
  Não receber conta, telefone, bateria, nome, trilha ou mensagem neste objeto.
- Gerar o `id` UUID v7 da leitura uma vez e mantê-lo nas repetições.
  A API aceita lotes mistos de até 200 itens e 256 KiB e preserva a ordem
  das respostas. O app usa espera aleatória na reconexão,
  repetição progressiva e disjuntor de posições. Uma falha de posição
  não impede o envio de carimbos. Conferir a conta e a autorização também após
  renovar o token e antes de repetir um lote.
- Um pedido autenticado grava os itens válidos numa transação em lote.
  Repetir a mesma chave na mesma conta não altera a primeira leitura nem
  gera nova posição. Não revelar itens de outra conta. Preservar as respostas
  por item `accepted`, `duplicate` e `rejected` da [fila](../fila-de-saida/README.md);
  `invalid_item` para dados inválidos e `invalid_recorded_at` para horário
  fora da janela, anterior à última leitura ou com intervalo menor que
  cinco minutos na mesma adesão; `walk_closed` após o encerramento. Num lote
  com várias posições válidas, guardar apenas a mais recente e recusar
  anteriores com `invalid_recorded_at`. Erro do banco não confirma parte do lote.
- O relógio do [PostgreSQL](../decisoes/0015-banco-como-fonte-da-verdade.md)
  determina o recebimento e os prazos. O teto geral da fila (30 dias de
  atraso e 10 minutos de adiantamento) **não** é política de retenção nem
  uma autorização para enviar posições antigas. Recusar leitura futura ou
  com dez minutos ou mais. Exigir perfil completo e rota oficial.
  O endereço exclusivo de carimbos (`/v1/stamps`) não aceita posição.
- Separar do passaporte, de `incidents` e da exportação de peregrinos.
  Não usar como prova de percurso ou para conceder certificado.
  Sem coordenadas nos logs, URLs, erros ou telemetria. Não criar consulta
  pública. A exclusão de conta deve remover as posições associadas.

## Acesso durante uma ocorrência

A conta vem do token. O servidor mantém **uma posição por conta** em
`walk_positions`, sem trilha. Somente na abertura de um SOS durante a adesão,
o app envia `walk_id` no nível superior de `POST /v1/sos`. O campo é opcional:
ausente ou inválido, registrar a emergência sem vínculo. Não enviar a chave
por SMS. Repetir o SOS ou atualizar sua posição não cria nem altera o
vínculo. Uma nova adesão não vale para um SOS anterior.

Somente o detalhe de uma ocorrência **ativa e assumida**, consultado pelo
**responsável que a assumiu**, pode retornar `walk_position` com `lat`, `lon`,
`accuracy_m`, `recorded_at` e idade `age_s` em segundos. Exigir a mesma conta
e o mesmo `walk_id`. Sem essas condições ou após o fim da autorização, o
campo é nulo. Não copiar a leitura para o SOS, a lista, os relatórios ou o
CSV. O painel distingue as fontes, não armazena em cache e oculta a seção
da caminhada ao expirar ou perder a confirmação da API. Uma tela já aberta
depende da próxima consulta (a cada 10 s) para perceber a interrupção.

## Encerramento e limpeza

Parar localmente primeiro. Com a mesma sessão e em primeiro plano, tentar
`POST /v1/walks/{id}/end`, com o UUID v7 da adesão e JSON `{}`, sem posição.
Resposta `204` idempotente mesmo sem leitura anterior. A API autentica a
conta e serializa o encerramento e os lotes sob a mesma trava. Após o fim,
não aceitar novas posições da adesão nem expor a última. O recibo de
um item anterior pode voltar como `duplicate`, sem gravá-lo novamente.

**Sem confirmação do fim**, inclusive quando o aparelho fica offline, o
servidor oculta a posição aos dez minutos desde a leitura, independentemente
de chegada. Não prometer exclusão remota imediata. A [limpeza horária](../decisoes/0016-dados-pessoais-lgpd.md)
apaga leituras encerradas ou vencidas; após expirar, a remoção física pode
aguardar o próximo ciclo. O vínculo sai no fechamento do SOS ou na limpeza
após o fim da adesão ou ausência de leitura vigente por dez minutos desde
a abertura. Chaves sem coordenadas (`walk_receipts` e `walk_ends`) impedem
repetição e entrega fora de ordem; são removidas na limpeza após dez
minutos do recebimento ou encerramento. Depois disso, o próprio prazo da
amostra impede que o lote antigo recrie os dados. Apagar a conta remove
os registros vinculados por cascata.

## Como validar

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
