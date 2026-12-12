# Caminhada offline no celular

F3.1 a F3.9. Ver [diagramas](diagramas.md), [pacote](../pacote-offline/README.md), [mapa](../mapa-offline/README.md) e [fila](../fila-de-saida/README.md).

O pacote público pertence ao aparelho. Sem pacote, Caminho oferece configuração inclusive para uma conta antiga. O primeiro download é explícito. Na abertura com pacote, consultar atualizações sem bloquear a leitura. Nunca invalidar a sessão por erro do pacote.

Validar formato 3, coordenadas, elevações, etapas e conteúdo antes de gravar. Manter o arquivo parcial por hash. Retomar apenas a partir do byte esperado. Se o servidor devolver o arquivo inteiro, recomeçar. Conferir tamanho e SHA-256 antes de renomear no mesmo diretório. Só então publicar a nova referência no SQLite. Sem mapa anunciado, preservar o mapa anterior e a atribuição. Erros mantêm a versão anterior e permitem repetir.

Pedir localização durante o uso. Recusar mantém a consulta manual. Ao sair do primeiro plano, interromper o GPS. Descartar leituras com precisão pior que metade do limite de desvio. Confirmar desvio após duas leituras consecutivas além do limite mais a incerteza, e limpar ao retornar com margem. A posição fica em memória. A distância representa a projeção na linha e não comprova a caminhada.

Os apoios provisórios são fictícios. O app deve identificá-los. Os telefones de emergência e as orientações embutidas ficam disponíveis antes do download. O discador depende do aparelho e a chamada depende da cobertura.

## Ensaio de campo

Em Android e iOS, anotar modelo, sistema, versão do pacote, duração, carga inicial e final, brilho, precisão, perdas de sinal, desvios falsos e tempo de recuperação. Medir pontos percentuais de carga por hora. Caminhar em trecho conhecido com modo avião, verificar mapa após reinício e reconectar ao fim. Usar apenas dados de teste, sem completar chamadas de emergência. Registrar problemas antes do piloto.
