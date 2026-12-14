# Avisos por etapa: roteiro de aceitação

Validar a [especificação](README.md) em banco descartável com PostGIS,
relógio controlado no app, nenhuma conta real e nenhum provedor de SMS.
Estes são critérios para os PRs de implementação, não resultados já medidos.

## Percurso do painel ao app

1. Importar a rota provisória. Anotar a versão efetiva e o `ETag` do pacote.
   Entrar no painel como equipe de teste. Confirmar que não há números de
   destinatários ou mensagens da prévia. Abrir o app com uma cópia do pacote.
2. Publicar o exemplo do contrato para as etapas 5 e 6, adaptando a versão,
   a data e o UUID ao ensaio. Simular perda da primeira resposta e repetir
   o pedido. Esperar um único aviso ativo. Conferir que a versão da rota,
   a nota de cada etapa e o `ETag` do pacote permanecem iguais.
3. Em um aparelho sem permissão de localização, sincronizar uma vez. Conferir
   título, texto, tipo e validade nas etapas 5 e 6; nada nas etapas 4 ou 7.
   Simular avanço do GPS de 4 para 5 e conferir Caminho sem nova consulta.
4. Reiniciar offline antes do vencimento. Conferir que o aviso continua
   legível, com horário da última atualização. Encerrar no painel. O aparelho
   desconectado não deve afirmar que recebeu o encerramento. Reconectar e
   verificar que a resposta vazia remove o aviso, inclusive após reiniciar.
5. Publicar outro aviso, desconectar e manter a tela aberta até o prazo.
   Verificar que o aviso some no vencimento sem precisar de um evento do GPS.
   Verificar também tela em segundo plano e retorno depois desse prazo.

## Contratos e regressões

| Cenário | Resultado a conferir |
| --- | --- |
| Cookie ausente, token do app, origem errada, corpo não JSON | Recusa de escrita; nenhum registro inserido ou encerrado. |
| Título vazio, 81 caracteres, mensagem com 161, lista vazia, etapa repetida ou inexistente, tipo desconhecido | `422`. Aceitar limites exatos e acentos; texto não vira HTML. |
| Vencimento igual ao relógio do banco, no limite máximo ou um segundo depois dele | Recusar o primeiro e o último, aceitar o limite exato. |
| Duas publicações idênticas simultâneas | Uma única criação e o mesmo UUID nas duas respostas. |
| Mesmo UUID, mensagem diferente | `409`; preservar o conteúdo anterior. |
| Duas tentativas de encerrar e uma repetição da criação | Encerramento idempotente e `active: false`; nada reaparece. |
| Rota alterada entre a seleção e a confirmação | `409`; pedir nova conferência das etapas. |
| Troca de apoio ou raio de carimbo versus renumeração de etapa | Só a mudança da identidade de uma etapa selecionada encerra o aviso. |
| GET público, sem sessão | Não expor autoria, telefones, endereço eletrônico, CPF ou posição; nunca enviar o GPS na consulta. |
| Resposta inválida, queda de rede ou falha na gravação local | Manter cópia válida e sessão; indicar desatualização. Sem cópia, diferenciar falha de lista vazia. |
| Temas Sol e Noite, fonte ampliada e leitor de tela | Texto e ícone identificam o aviso. Não encobrir o SOS nem confundir com o alerta local de afastamento. |
| Remoção periódica | Respeitar o período de retenção e não apagar avisos ainda válidos. |

Na integração, rodar as [checagens das três partes](../../CLAUDE.md#checagens)
com o banco de teste configurado. A aprovação de CI não substitui o ensaio
do percurso acima.
