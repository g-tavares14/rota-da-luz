# Caminhada offline no celular

F3.1 a F3.9. Ver [diagramas](diagramas.md), [pacote](../pacote-offline/README.md), [mapa](../mapa-offline/README.md) e [fila](../fila-de-saida/README.md).

O pacote público pertence ao aparelho. Sem pacote, Caminho oferece configuração inclusive para uma conta antiga. O primeiro download é explícito. Na abertura com pacote, consultar atualizações sem bloquear a leitura. Nunca invalidar a sessão por erro do pacote.

Validar formato 3, coordenadas, elevações, etapas e conteúdo antes de gravar. Manter o arquivo parcial por hash. Retomar apenas a partir do byte esperado. Se o servidor devolver o arquivo inteiro, recomeçar. Conferir tamanho e SHA-256 antes de renomear no mesmo diretório. Só então publicar a nova referência no SQLite. Sem mapa anunciado, preservar o mapa anterior e a atribuição. Erros mantêm a versão anterior e permitem repetir.

Pedir localização durante o uso. Recusar mantém a consulta manual. Ao sair do primeiro plano, interromper o GPS. Descartar leituras com precisão pior que metade do limite de desvio. Confirmar desvio após duas leituras consecutivas além do limite mais a incerteza, e limpar ao retornar com margem. A posição fica em memória. A distância representa a projeção na linha e não comprova a caminhada.

Os apoios provisórios são fictícios. O app deve identificá-los. Os telefones de emergência e as orientações embutidas ficam disponíveis antes do download. O discador depende do aparelho e a chamada depende da cobertura.

## Ensaio de campo

Em Android e iOS, anotar modelo, sistema, versão do pacote, duração, carga inicial e final, brilho, precisão, perdas de sinal, desvios falsos e tempo de recuperação. Medir pontos percentuais de carga por hora. Caminhar em trecho conhecido com modo avião, verificar mapa após reinício e reconectar ao fim. Usar apenas dados de teste, sem completar chamadas de emergência. Registrar problemas antes do piloto.

### Ficha de aceite por aparelho (#40, #42, #44 e #47)

O ensaio ainda precisa ser feito em aparelho físico. Use uma conta de teste e um
percurso conhecido e seguro. Não registre coordenadas, trajeto pessoal, telefone
ou credenciais na ficha.

1. **Antes de sair:** confira se o pacote de teste anuncia `map` e se a API serve
   o [arquivo PMTiles](../../api/data/mapa/README.md) em `/v1/route/map`. Sem
   `ROUTE_TILES_FILE`, validar só o traçado não aprova o mapa de fundo (#44).
   Faça o primeiro download por Wi-Fi, interrompa no meio e tente novamente.
   Anote a versão do pacote, confirme “Mapa salvo” e a atribuição do mapa.
2. **Permissões:** recuse primeiro. Confira o acesso manual às etapas e ao mapa,
   sem posição nem novo pedido automático. Depois permita durante o uso; confira
   “Minha posição”, pause o app, retorne e confira novamente. Repita com o GPS
   desligado e com a permissão revogada nos ajustes.
3. **Modo avião:** feche e reabra o app sem rede. Confira fundo, linha, posição,
   etapas, apoios, primeiros socorros e passaporte. Não faça chamadas ou envie
   mensagens de emergência. Se faltar o fundo, diferencie “sem mapa” de perda
   de todo o pacote. Ao recuperar a rede, tente a atualização novamente.
4. **Caminhada:** use o mesmo brilho e o mesmo trecho nas comparações, sem
   carregar o aparelho. Registre a carga e as horas de início e fim durante
   o trecho em modo avião, antes de religar a rede. Compare versões no mesmo
   aparelho. Anote perdas e recuperação do sinal sem sair da rota para forçar
   alertas. Retome a conexão no fim e confirme que a sessão continua disponível.

| Medida | Android | iOS |
| --- | --- | --- |
| Modelo, sistema e versão do app | pendente | pendente |
| Pacote, mapa, brilho e modo de economia | pendente | pendente |
| Recusa, permissão, pausa e retomada | pendente | pendente |
| Reabertura em modo avião e mapa de fundo | pendente | pendente |
| Início / fim e duração em minutos | pendente | pendente |
| Carga inicial / final (%) | pendente | pendente |
| Consumo em pontos percentuais por hora | pendente | pendente |
| Precisão observada, perdas, recuperação e alertas indevidos | pendente | pendente |
| Problemas ao reconectar | pendente | pendente |

Consumo = (carga inicial − carga final) × 60 / minutos. Se o indicador não variar
num trecho curto, registre que a medição ficou abaixo da resolução do aparelho e
repita por mais tempo; não extrapole autonomia a partir de uma amostra curta.
