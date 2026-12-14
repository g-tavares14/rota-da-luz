# Privacidade e termos: revisão para o piloto

**[F8.3 · #81](https://github.com/g-tavares14/rota-da-luz/issues/81) · Em revisão.**
[Minutas para a associação](minutas.md). Este inventário descreve o código,
não atesta uma implantação nem a aprovação dos documentos. O ensaio usa
dados fictícios. Não cadastre peregrinos reais com base nestas minutas.

## O que o app e a API fazem

A [limpeza da API](../../api/cmd/api/main.go) roda ao iniciar e a cada hora.
Os prazos abaixo são limites para **entrar na limpeza**, não garantias de
remoção instantânea. Não incluem cópias de segurança, logs, CSV ou celulares.

| Fluxo e finalidade | Dados e acesso | Quando deixam a base ativa |
| --- | --- | --- |
| [Entrada por código](../../api/internal/verification/limits.go) | Destino (celular ou e-mail), IP, horários, tentativas, resultado e resumo criptográfico do código. SMS de entrada via Zenvia se configurada; e-mail via SMTP. | Verificações com mais de 24 h. |
| [Sessões](../../api/internal/postgres/sessions.go) e [acessos da equipe](../../api/internal/postgres/panel.go) | Resumos de tokens, IP, identificação do cliente e datas. O painel mantém usuário, contato, senha em forma de hash e histórico das tentativas de entrada. | Sessões vencidas ou revogadas há mais de 30 dias; tentativas do painel com mais de 90 dias. Não há prazo automático identificado para usuários do painel. |
| [Conta](../../api/internal/postgres/accounts.go) e [perfil](../../api/migrations/00004_create_profiles.sql) | Identificar o peregrino e o contato de emergência. Nome, CPF cifrado e versão mascarada, modalidade, nome e telefone do contato. O app só recebe o CPF mascarado. | Conta com mais de dois anos desde a última confirmação de código ou renovação de sessão. A exclusão apaga também perfil, sessões e carimbos por vínculo no banco. |
| [Passaporte](../../app/lib/passaporte/ponto.dart) e [revisão](../../api/internal/postgres/panel_data.go) | Conta, ponto, versão, data, método, marca de teste, distância e precisão se GPS, código se digitado. O QR é validado, não se envia a imagem da câmera. A equipe vê evidências e registra decisão, autor, motivo e horário. | Sem prazo próprio identificado para carimbos e revisões; acompanham a conta. O passaporte local tem ciclo separado. |
| [Pedido de ajuda](../../api/internal/postgres/incidents.go) | Conta, horários, posição e bateria disponíveis, situação do aviso ao contato, responsável e motivo de encerramento. O detalhe ativo no painel inclui também informações de perfil e contato. | **Após o encerramento:** posição e bateria a partir de 24 h; ocorrência a partir de 30 dias. O relógio não começa na abertura. |
| [Posição periódica](../../api/internal/postgres/walks.go) | Opcional por caminhada, em primeiro plano, no máximo uma nova amostra a cada 5 min. Só a última coordenada por conta. [Acesso](../../api/internal/postgres/panel_incidents.go) apenas por quem assumiu o SOS ativo vinculado àquela caminhada. | Consulta bloqueada ao receber o fim ou 10 min após a leitura, o que ocorrer antes. A limpeza remove a posição e os marcadores vencidos. Sem sinal, parar no celular não avisa o servidor de imediato. |
| [Avisos](../../api/internal/postgres/notices.go) | Texto público da equipe por etapa. Não incluir dados pessoais. Não é necessário enviar a posição para consultar os avisos. | Validade de até sete dias; limpeza sete dias após expiração ou encerramento, o que ocorrer antes. |

### Onde existem outras cópias

- **No celular:** o [cofre](../../app/lib/sessao/cofre.dart) guarda credenciais
  e cópia do perfil. Sair apaga essas cópias, não a conta. O pacote de mapa
  e o [passaporte](../../app/lib/fila/banco_da_fila.dart) podem permanecer.
  A [fila](../../app/lib/fila/fila_de_saida.dart) exclui itens confirmados e,
  ao processar, os de mais de 30 dias. Isso não apaga o histórico do passaporte.
  A posição periódica pendente e o [detector de parada](../../app/lib/inatividade/verificacao.dart)
  só usam memória. Com permissão “Sempre”, [carimbos automáticos](../../app/lib/passaporte/regioes.dart)
  podem consultar o GPS em segundo plano, mesmo sem compartilhar a caminhada.
- **Fora do banco:** o [CSV](../../api/internal/httpapi/panel_csv.go)
  contém nome, modalidade, data do cadastro e contagens de carimbos oficiais
  e de teste. Não contém documento, contato ou coordenadas. O [registro HTTP](../../api/internal/httpapi/requestlog.go)
  usa método, padrão de rota, status, duração e prefixo de rede. Erros podem
  incluir identificadores internos. Proxies, logs e backups precisam de
  regras próprias. Em desenvolvimento, [simuladores](../../api/internal/sms/sms.go)
  podem registrar códigos ou guardar mensagens.
- **SOS:** a [API](../../api/internal/httpapi/sos.go) não usa o provedor
  de códigos para avisar automaticamente o contato. Há simulação em
  desenvolvimento. O [SMS manual](../../app/lib/sos/pedido.dart) pode
  incluir coordenadas e link do Google Maps. O celular e o destinatário
  podem manter a mensagem fora do app.
- **Fora do fluxo normal:** o [certificado](../certificado/README.md)
  está em ensaio com dados fictícios e sem validade. Não se incluem a
  identidade do titular nem o PDF na consulta pública de ensaio. Não atribuir ao certificado oficial os prazos
  de sessão, de fila ou de cadastro. A ficha de saúde do perfil ainda não
  está implementada. Não pedir histórico médico em textos livres.

## Decisões e verificações antes de liberar

- [ ] A associação identifica o responsável pelo tratamento, fornece canal
      público, confirma o público do piloto e como atender acesso, correção,
      exclusão e pedidos do contato de emergência. Testar esse canal.
- [ ] Validar finalidade, necessidade e fundamento de cada uso, inclusive CPF,
      contato de terceiro, geolocalização e atuação da equipe. Definir se e
      como registrar uma manifestação de vontade sem confundir login e aceite.
- [ ] Confirmar hospedagem, locais de processamento, SMTP e política de SMS:
      fornecedores, custos, destinatários, registros, compartilhamentos,
      prazos e exclusão. Não prometer que o plantão ou um contato recebeu SMS.
- [ ] Definir acesso, revisão e descarte de exportações, logs, backups, dados
      locais, ocorrências não encerradas e contas da equipe. Conferir os
      resultados dos testes de expurgo na versão candidata.
- [ ] Separar a aprovação das regras de emissão e verificação de certificados
      da autorização do piloto. Rever as minutas se essas funções forem ativadas.
- [ ] Registrar versão, data, aprovadores e endereços definitivos dos dois
      textos. Substituir o aviso na [entrada](../../app/lib/telas/entrada/tela_entrar.dart)
      pelos documentos aprovados, conferir leitura antes do login, navegação
      acessível e retorno ao app em Android e iOS. Só então concluir #81.
