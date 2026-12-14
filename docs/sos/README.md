# SOS na Rota da Luz

Proposta para revisão da associação · F6.2 · [#65](https://github.com/g-tavares14/rota-da-luz/issues/65)

A API (#66) e o app (#67) implementam o pedido de ajuda. O painel (#68)
mostra alertas e permite assumir e encerrar ocorrências. A associação é um
canal de apoio. Em risco imediato, orientar a ligar para o serviço público
adequado. Nunca prometer resgate ou atendimento em determinado prazo.

### Configuração e teste do app

No diretório `app/`, use `flutter run --dart-define=SOS_ASSOCIACAO="$NUMERO_CONFIRMADO"`
com o celular oficial em formato internacional brasileiro (+55, DDD e nove
dígitos começando com 9). O número fica no aplicativo compilado. Sem ele,
o canal de SMS da associação fica indisponível. Ainda é possível copiar o texto
ou abrir a mensagem para o contato cadastrado da conta atual.

Para testar sem acionar o plantão, use apenas uma API de desenvolvimento
e números de teste sob seu controle. Em Android e iOS, obtenha uma leitura
de GPS, ative o modo avião, segure por 3 segundos e confira o destinatário,
o horário, a precisão e o link. Cancele o envio e abra o segundo SMS pelo
botão do contato. Confira que não há outro destinatário. Pare as tentativas
antes de reconectar. Repita sem permissão de localização e confira o espaço
para uma referência. Os testes automatizados em `test/alerta_sos_test.dart`
simulam a rede e o editor. Eles não exercitam o aplicativo de SMS do aparelho.

## 1. Pedir ajuda

O acesso ao SOS deve seguir a [decisão 0009](../decisoes/0009-sos-sempre-disponivel.md).
Mesmo antes do primeiro login, com o cadastro incompleto ou durante uma
renovação de sessão, manter visíveis os seguintes recursos.

- **193 · Bombeiros**, **192 · SAMU** e **190 · Polícia**. Um toque abre o
  discador. A pessoa confirma a chamada no telefone. Sem discador, mostrar
  o número para discagem manual.
- Primeiros socorros embutidos e posição disponível com horário e precisão.
- Botão para pedir ajuda à associação, com explicação dos destinatários e dos
  dados compartilhados. Exibir o horário de plantão em horário de Brasília
  quando confirmado. Se desconhecido, informar “Plantão não confirmado”.

Segurar por **3 segundos** mostra o progresso. Soltar antes, sair da tela
ou interromper o gesto cancela a contagem. Com leitor de tela, oferecer
confirmação acessível equivalente. Disparar uma única vez por ação.
Preservar o discador e os primeiros socorros durante todas as tentativas.

| Situação ao confirmar | O que o app faz | O que pode afirmar |
| --- | --- | --- |
| Internet e sessão válida | Envia imediatamente à API, mesmo sem perfil completo | “Alerta registrado na associação” só com resposta válida e identificador |
| API sem resposta em 5 s, indisponível ou rede ausente | Oferece SMS e nova tentativa com o mesmo identificador | “Não foi possível confirmar o registro” |
| Sem sessão ou resposta 401 | Abre a alternativa por SMS, sem exigir login ou esperar renovação | “Confirme o envio no aplicativo de mensagens” |
| Sem internet e sem rede celular | Permite preparar a mensagem, copiar o texto e consultar os números | “Sem confirmação de envio. A ligação e o SMS dependem de cobertura.” |
| GPS indisponível ou permissão negada | Segue pelo canal disponível sem coordenadas e permite informar um ponto de referência | “Posição indisponível” |
| Equipe assumiu a ocorrência no painel | Ao consultar a ocorrência, exibe o horário de aceite | “A equipe assumiu o atendimento” |

O prazo de 5 s é uma proposta para limitar a espera pela API. A solicitação
pode ter chegado mesmo após o tempo limite. Manter o identificador ao
alternar de canal. Sem confirmação, nunca navegar para uma tela de sucesso.

## 2. Posição e canais alternativos

Usar a leitura mais recente da sessão atual, sem bloquear o envio para
obter uma nova. Proposta para o piloto: até 30 s é posição recente. Entre
30 s e 5 min, identificar como **última posição conhecida**, com horário
e precisão. Omitir posição mais antiga, futura ou inválida. Nunca usar
ponto de carimbo, centro da etapa ou coordenadas de outra conta como GPS.
Se o GPS voltar, atualizar a ocorrência aberta. Não exigir modo caminhada.

### SMS sem internet ou sem sessão

Disponibilizar o número oficial da associação no app antes do primeiro
download. Usar apenas um número confirmado pela associação. Não inventar
destinos, nem usar o telefone de um ponto provisório. Se faltar o número,
informar que o canal está indisponível e manter os demais caminhos.

Preparar mensagens **separadas** para a associação e para o contato de
emergência do [perfil local](../cadastro/README.md#3-contato-de-emergência)
da conta atual, sem expor um destinatário ao outro. Sem perfil ou após
logout, omitir o contato salvo. Não abrir dois compositores de uma vez.
Oferecer o segundo envio quando a pessoa voltar ao app.

Exemplo de texto, com campos a preencher apenas quando disponíveis:

```text
SOS Rota da Luz. Preciso de ajuda. Ref. {id}.
Última posição às {hora} (Brasília), precisão de {metros} m.
{latitude}, {longitude}
https://maps.google.com/?q={latitude},{longitude}
```

Usar ponto decimal no link, codificar o corpo uma vez e incluir coordenadas
legíveis sem abrir o mapa. Sem GPS, substituir as linhas de posição por
“Posição indisponível. Referência: ” para permitir completar a mensagem.
Se não houver aplicativo de SMS, mostrar o texto copiável e os destinatários
disponíveis. O usuário toca em **Enviar** no sistema, inclusive no iOS.
Abrir ou fechar o compositor não comprova envio, entrega ou leitura.

O plantão precisa acompanhar também o telefone oficial. Um SMS comum chega
ao telefone e não aparece sozinho no painel. Sem integração de entrada,
conferir a referência antes de registrar manualmente o atendimento no
procedimento do plantão. Não prometer o prazo do painel para esse canal.

### Aviso ao contato com internet

Após persistir o SOS, a API tenta avisar o contato cadastrado por SMS,
uma vez por ocorrência e destinatário, sem condicionar o registro ao
provedor. Se falhar ou não houver provedor, oferecer o envio manual.
Distinguir “pendente”, “aceito pelo provedor”, “entregue” (somente mediante
recibo), “falhou” e “sem contato”. O Mailpit é restrito a desenvolvimento.
Nenhum SMS deve conter CPF, ficha de saúde, senha ou token.

## 3. Contrato proposto para a API

Usar JSON sobre HTTPS e o token de acesso do app. A identidade vem da
sessão. Proteger as rotas do painel com a sessão da equipe e verificação de
origem nas escritas, conforme a [especificação de sessão](../sessao/README.md).
O fluxo sem sessão usa os canais do aparelho, sem criar incidentes anônimos
na API.

`POST /v1/sos` recebe o UUID v7 gerado pelo aparelho, o instante do pedido
em UTC, a bateria em porcentagem e, se disponível, a posição.

```json
{
  "id": "019372a4-1f0e-7c3a-9b1d-2f6e8a4c5d10",
  "recorded_at": "2026-12-12T12:00:00Z",
  "battery_pct": 38,
  "position": null
}
```

- `walk_id` é um UUID v7 opcional enviado somente no pedido inicial e
  nas suas repetições, se a pessoa já compartilha a [posição da caminhada](../posicao/README.md).
  A API não exige vínculo para o SOS e não permite acrescentá-lo depois.
  Só quem assumiu o atendimento ativo pode ver a última leitura vigente
  da mesma conta e adesão, separada do GPS do SOS. Não enviar a chave no SMS.
- `position` aceita também um objeto com `lat` de −90 a 90, `lon` de −180 a
  180, `accuracy_m` positiva e `recorded_at` em UTC. Bateria desconhecida
  é nula. Fora de 0 a 100, omitir a medida. Uma medida inválida não deve
  impedir o registro de um pedido válido.
- Gravar em `incidents` a conta, os horários do aparelho e do servidor,
  o estado, a última leitura e a situação do aviso. Responder `201` após
  o commit com `id`, `status`, `received_at` e `contact_status`. Uma repetição
  da mesma conta e identificador devolve `200` com o estado atual, sem
  repetir avisos, inclusive se o incidente já estiver encerrado.
- `GET /v1/sos/{id}` consulta o estado. `PUT /v1/sos/{id}/position` recebe
  a nova leitura e a bateria. Atualizar só se mais recente, sem reabrir
  atendimentos. Responder `204` para leitura aplicada ou repetida e `409`
  se encerrado. Em ambas as rotas, retornar `404` para incidente de outra
  conta ou inexistente. Sessão inválida retorna `401`.
- Proposta de atualização a cada 30 s com a tela de SOS ativa e permissão
  concedida. Parar no encerramento, na troca de conta ou ao perder permissão.
  Indicar a idade do último sinal. Não presumir execução em segundo plano.
  A posição periódica da caminhada (#69) é outra função, com adesão própria.

**Prioridade e reconexão.** A [decisão 0007](../decisoes/0007-offline-primeiro.md)
prevê nova tentativa local. A [fila em lote](../fila-de-saida/README.md) exclui
SOS. A proposta é manter uma pendência separada no armazenamento privado,
restrita à conta que iniciou o pedido. Tentar imediatamente pela rota
prioritária, fora do lote, da espera aleatória e do limite de concorrência
das operações comuns. Falha ao gravar localmente não bloqueia o envio direto.
Repetir ao reconectar por até 5 min, enquanto não houver confirmação,
cancelamento ou troca de conta. Expirado esse prazo, oferecer nova confirmação
em vez de disparar um alerta antigo. Descartar a pendência ao concluir,
cancelar, expirar ou sair da conta. Parar uma tentativa local não encerra
uma ocorrência já recebida pela associação.

## 4. Plantão e painel

O painel consulta `GET /v1/panel/incidents?active=true` ao entrar, ao voltar à
aba e a cada 10 s enquanto o painel estiver aberto. Meta de #68: menos
de 15 s entre o registro na API e a faixa visível no painel conectado.
Mostrar em todas as páginas autenticadas o total de ocorrências abertas,
a mais antiga sem atendimento e uma ação para a lista. Cor vermelha,
ícone e texto. Em falha de consulta, manter os alertas conhecidos com
horário da última atualização e indicar “Monitoramento interrompido”.
Não indicar ausência de incidentes se a consulta falhar.

| Estado | Ação da equipe | Resultado |
| --- | --- | --- |
| `open` | Assumir | `acknowledged`, com responsável e horário do servidor |
| `acknowledged` | Encerrar com motivo | `closed`, com autor e horário do servidor |
| `closed` | Receber repetição ou posição atrasada | Manter encerrado |

Ao abrir o detalhe, o painel consulta `GET /v1/panel/incidents/{id}` enquanto
ele estiver visível. A API retorna `404` se a ocorrência não estiver mais
ativa. Consultas automáticas não renovam o prazo de inatividade da sessão.
As ações exigem a mesma origem e corpo JSON: `POST` no sufixo
`/acknowledge` com `{}` ou em `/close` com `{"reason":"Atendimento concluído"}`
(motivo obrigatório de até 500 caracteres, sem incluir dados pessoais).
Ambas retornam `204` em caso de sucesso. A mudança é atômica: se outro
plantonista assumiu antes, o servidor retorna `409` e o painel recarrega.
Não há encerramento automático por perda de rede, bateria ou silêncio.

Na lista, mostrar referência, hora, estado e responsável. Somente no detalhe
ativo, mostrar nome e telefone se disponíveis, modalidade, última posição
com origem, precisão e horário, nível de bateria, contato de emergência e
situação real do aviso. Identificar a rota provisória. Se for necessário
distinguir homônimos, usar apenas [CPF mascarado](../decisoes/0021-cpf-so-entra.md).
Não exibir dados de saúde de exemplo, localização estimada como fato ou
acesso de veículos sem fonte verificada.

### Privacidade e retenção propostas

Seguir a [decisão 0016](../decisoes/0016-dados-pessoais-lgpd.md). Consultar
o perfil no atendimento, sem duplicá-lo no incidente. Respostas privadas
com `Cache-Control: no-store`. Registrar somente identificador, ação e
hora nos logs operacionais, sem texto de mensagens ou posição. Limpar
a tela e o cache do painel ao sair. Os SMS já enviados ficam sob controle
do aplicativo de mensagens e do destinatário.

Na rotina horária, remover coordenadas, precisão e bateria em até 24 h
após o encerramento e apagar a ocorrência e o histórico de ações após
30 dias do encerramento. Rever diariamente ocorrências ainda abertas.
A exclusão da conta remove os dados vinculados. A limpeza das posições
de caminhada após a chegada (#72) é independente. Prazos sujeitos à
validação da associação antes do piloto.

## 5. Critérios de revisão e validação

Usar números e contas de teste, canal de telefonia simulado e provedor
local. Não completar ligações de emergência nos testes.

- [ ] Conferir SOS no primeiro uso, sem pacote, após logout e em tela cheia.
- [ ] Soltar antes de 3 s não envia. Segurar envia uma vez. Conferir também
      a confirmação acessível e os três atalhos do discador.
- [ ] Repetir após timeout com resposta perdida e conferir um único
      incidente e um único aviso ao contato pelo servidor.
- [ ] Simular 401, falta de sinal, GPS negado, leitura antiga, bateria
      desconhecida, cancelamento do SMS e dispositivo sem telefonia.
- [ ] Conferir no Android e no iOS os dois textos e destinatários, o link
      do mapa e a ausência de dados da conta anterior.
- [ ] Verificar duas ocorrências simultâneas, perda de conexão do painel,
      concorrência entre atendentes e posição após encerramento.
- [ ] Medir a latência do painel e testar os prazos com relógio controlado.

**Antes do piloto**, a associação precisa confirmar telefone e horário
de plantão, cobertura fora do horário, procedimento para SMS recebido,
provedor de saída, prazos de retenção e intervalos propostos. Até lá,
não anunciar atendimento contínuo. A aprovação desta proposta precede
a implementação do contrato em #66.
