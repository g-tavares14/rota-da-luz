# “Tudo bem?” durante a caminhada

**F6.7 · [#70](https://github.com/g-tavares14/rota-da-luz/issues/70) · Opção A aprovada em 2026-12-14.**
A [pergunta real](../../app/lib/telas/sos/tela_tudo_bem.dart) aparece nas
abas da caminhada. O link direto abre só uma prévia. Os prazos não são
garantia de segurança: qualquer emergência deve usar o SOS manual.
O recurso fica desligado até a adesão nesta caminhada. Veja os [fluxos](diagramas.md).

## O que fazer sem resposta

**A. Avisar só no aparelho (aprovado).** Exibir uma vez “Você não
respondeu. Este aviso ficou no celular. Ninguém foi avisado pelo app.”
Manter as respostas e o [SOS manual](../sos/README.md) disponíveis. Funciona
offline, sem criar ocorrência, abrir o editor de SMS ou enviar dados. Evita
mobilizar o plantão por um descanso ou por um telefone deixado de lado.
**O alerta a terceiros de #70 não foi aprovado e não faz parte desta implementação.**

**B. Avisar também o plantão (não aprovado).** Exigiria adesão adicional por caminhada,
sessão válida, internet e confirmação da API de que há equipe autenticada
disponível naquele momento. Seria um pedido de verificação identificado como
**inatividade**, não um SOS confirmado. Sem posição, vínculo com a posição
periódica, SMS ao contato ou ligação automática. Sem condições, ficar em A;
não disparar ao reconectar. Sem recibo, dizer “Registro não confirmado”,
nunca “Ninguém foi avisado”. Antes de implementar B, aprovar em outro contrato
os dados mínimos, o sinal de disponibilidade, a idempotência, quem acessa,
os prazos de exclusão e como o plantão trata falsos alarmes. A existência de
uma sessão no painel não comprova que alguém está de plantão.

## Como reconhecer uma parada

1. Em **Caminho**, oferecer **Perguntar se estou bem nesta caminhada**,
   desligado por padrão. Exigir caminhada ativa, conta com cadastro completo,
   [rota oficial](../rota/README.md), GPS autorizado e app em primeiro plano.
   Explicar que a tela bloqueada interrompe a verificação. A escolha independe
   do [compartilhamento de posição](../posicao/README.md) e não o ativa.
2. Usar o GPS do mapa. O filtro atual de 5 m pode silenciar o aparelho parado.
   Durante a adesão, buscar uma leitura por minuto na mesma fonte, sem exigir
   deslocamento para o detector nem mudar os critérios do mapa, carimbos, SOS
   ou compartilhamento. Nunca contar ausência de GPS, internet ou envio à API
   como parada. Sem rede, continuar a verificação local se o GPS permitir.
3. Aceitar apenas coordenadas válidas, posteriores à ativação ou retomada,
   com idade de **0 a 30 s**, precisão positiva de até **20 m** e no máximo
   metade de `off_route_m`. Descartar repetições e leituras fora de ordem
   sem renovar a validade. Leitura inválida ou intervalo **maior que 90 s**
   entre medições ou entre recebimentos quebra a sequência. Sem nova leitura
   por mais de 90 s, indicar “Verificação pausada: aguardando GPS”.
4. Comparar distâncias em linha reta, não o avanço projetado na rota. Exigir
   distância menos a precisão **maior que 150 m** de cada apoio oficial
   (`support`, `lodging`, `food`, `water` ou `health`). Não contar carimbos,
   perigos nem exemplos provisórios como apoio. Sem nenhum apoio oficial no
   pacote, informar que a verificação está indisponível.
5. Fixar a primeira leitura elegível como referência. Enquanto a distância
   até ela **mais as duas precisões** for de até **50 m**, manter a referência.
   Sair desse limite começa outra sequência na nova leitura elegível. Não
   deslocar a referência ponto a ponto: uma caminhada lenta não é uma parada.
   Ao completar **2 h contínuas**, a primeira nova leitura que confirmar a
   parada abre uma única pergunta. Medir durações com relógio monotônico.

## Pergunta e interrupções

Iniciar os **15 min** para responder só com a pergunta visível. Informar a
consequência aprovada, sem nome fictício nem promessa de SMS. Manter botões
acessíveis e a [saída para o SOS](../decisoes/0009-sos-sempre-disponivel.md).
Um link direto para `/tudo-bem` não inicia uma contagem real.

- **Estou bem** ou voltar: fechar e exigir nova sequência de 2 h.
- **Estou descansando**: perguntar de novo após **1 h** da resposta, somente
  se a mesma parada continuar comprovada.
- **Preciso de ajuda**: cancelar a contagem e abrir o SOS sem enviá-lo.
  Manter a confirmação de 3 s ou equivalente acessível, inclusive offline.
- **Sem resposta**: ao zerar, aguardar uma leitura válida feita a partir do
  vencimento que ainda confirme a parada. Só então aplicar a opção aprovada.
  O relógio sozinho nunca dispara o alerta. Responder ou cancelar tem prioridade.

Perder foco, pausar, mudar de pacote, aproximar-se de apoio, romper a sequência
ou abrir o SOS cancela a pergunta e a contagem, inclusive durante o descanso.
Ao retomar, revalidar as condições e recomeçar do zero. Não cobrir o SOS.
Desligar o recurso, encerrar a caminhada, perder permissão ou sessão, trocar
de conta ou reiniciar o app também cancela a adesão. Ignorar retornos tardios.
Manter só a referência, a última leitura e os tempos em memória; descartá-los
ao interromper. Sem trilha em disco, logs, telemetria ou fila de envio.

## Matriz de aceitação da opção A

Usar relógio controlado, pacote sintético marcado como oficial e GPS simulado.
Em todos os cenários, conferir que o detector não gera tráfego, SMS nem SOS.

| Cenário | Resultado esperado |
| --- | --- |
| Sem adesão, rota provisória ou sem apoio oficial | Não monitorar. SOS acessível. |
| Leituras a cada minuto, mesma referência, modo avião | Às 1 h 59 min nada; às 2 h uma pergunta. |
| Idade de 30 s, precisão de 20 m, intervalo de 90 s | Aceitar nos limites; acima de qualquer um, quebrar a sequência. |
| Distância ao apoio menos precisão de 150 m; distância à referência com precisões de 50 m | No primeiro caso não contar; no segundo manter, se longe dos apoios. |
| Movimento lento, GPS filtrado por distância, leitura repetida ou relógio adiantado | Nenhum desses casos comprova 2 h parado. |
| Descanso, resposta ou abertura do SOS | Repetir após 1 h de parada, reiniciar ou abrir SOS, respectivamente. |
| Zero sem nova leitura; confirmação válida após 15 min | Aguardar; depois mostrar um único alerta local. |
| Bloqueio, GPS perdido, troca de conta ou resposta no vencimento | Não alertar nem reaproveitar a contagem após retomar. |

Antes do piloto, [medir em Android e iOS](../app-offline/README.md#ensaio-de-campo)
com o aparelho parado e em movimento. Conferir frequência real, bateria,
falsas paradas e comportamento com tela bloqueada. Se a fonte não entregar
leituras suficientes, sinalizar a limitação; não afrouxar os critérios em silêncio.
