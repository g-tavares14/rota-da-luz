# 0022. Orçamento de SMS para a API inteira

- **Estado:** aceita
- **Data:** 2026-11-30
- **Vale para:** api/
- **Origem:** achado A3 da revisão de segurança de 2026-11-30;
  `docs/verificacao-por-codigo/README.md`, seção 3.8

## Contexto

Os limites de envio da [decisão 0010](0010-verificacao-por-codigo.md) são por
destino (5 por hora, 10 por dia) e por IP ou rede /64 (20 por hora). Nada
limita a API inteira. Com muitos IPs (um bloco IPv6 /48 tem 65.536 redes /64,
e uma botnet tem milhares de endereços), quem quiser gastar a conta do
provedor dispara 20 SMS por hora de cada rede para celulares brasileiros
válidos, e cada um é cobrado. É a fraude conhecida como SMS pumping. Aceitar
só celular do Brasil já barra os números internacionais caros, mas não o
volume. Isso precisa estar resolvido antes de ligar um provedor de verdade
(Zenvia ou Twilio, [decisão 0011](0011-envio-de-codigos.md)).

## Decisão

- **Orçamento de SMS da API inteira:** no máximo **200 SMS por hora e 1.000
  por dia**, em janelas que andam (a última hora e as últimas 24 horas),
  contados no PostgreSQL. Contam todos os SMS pedidos, inclusive os que o
  provedor recusou. O e-mail não entra no orçamento.
- **Orçamento esgotado:** o pedido de código por SMS responde
  `503 send_failed`, com a mensagem que já existe ("Não conseguimos enviar o
  código agora. Tente de novo ou use o e-mail."). Nada é gravado, e o pedido
  não conta nos limites por destino nem por IP.
- **Alertas no log**, que viram alerta quando o log for para um painel (M5):
  um aviso a cada SMS com o uso em 80% ou mais de uma janela, e um erro no
  que usa o último lugar.
- **Alerta de conversão:** de hora em hora, a API olha os celulares que
  receberam SMS entre 70 e 10 minutos atrás. Se foram pelo menos 20 e menos
  de 30% confirmaram um código, ela escreve um aviso no log. Muito código
  enviado e pouco confirmado é o sinal clássico de SMS pumping.
- Sem trava global: dois pedidos ao mesmo tempo podem passar juntos do
  último lugar do orçamento. O orçamento passa, no máximo, pelo número de
  pedidos de SMS simultâneos, o que não muda a conta.
- Os números ficam no código (`verification.DefaultLimits`) e mudam por PR,
  como os outros limites. Antes de ligar o provedor, a associação confere se
  200 por hora e 1.000 por dia cabem no movimento esperado e no dinheiro.

## Consequências

- A conta de SMS tem teto: no pior caso, 1.000 SMS por dia.
- Um ataque que esgota o orçamento derruba o login por SMS para todo mundo
  até a janela andar. Quem tem e-mail continua entrando; quem já está dentro
  não sai, porque a sessão vale até 90 dias sem uso
  ([decisão 0013](0013-sem-internet-nao-derruba-a-sessao.md)). Trocar gasto
  sem fim por SMS fora do ar por algumas horas é a escolha desta decisão.
- O limite por rede /48 do IPv6 e o IP certo atrás do balanceador ficam para
  a decisão que substituir a 0010, porque mexem nos mesmos limites por IP.

## Como conferir

- SMS enviado sem passar pelo orçamento contraria esta decisão.
- Orçamento guardado só na memória da API (um contador em Go, que zera a
  cada reinício e não vale para duas instâncias) contraria esta decisão.
- Ligar um provedor de SMS de verdade sem estes limites, ou com o orçamento
  desligado, contraria esta decisão.
