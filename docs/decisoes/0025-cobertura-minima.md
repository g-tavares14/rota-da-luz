# 0025. Cobertura mínima de 80% nos testes

- **Estado:** aceita
- **Data:** 2026-12-01
- **Vale para:** todo o repositório
- **Origem:** pedido do Guilherme de 2026-11-30 (relatório de cobertura de testes, mínimo de 80%); complementa a [decisão 0018](0018-qualidade-no-ci.md)

## Contexto

A medição de 2026-11-30 mostrou as três partes acima de 80%, mas só porque
ninguém olhava o número: a `api/` ficava em 59% no CI enquanto os testes do
banco eram pulados, e pacotes inteiros (`cmd/api`, `internal/email`) não
tinham teste nenhum. Sem um limite no CI, a cobertura cai sem ninguém ver.

## Decisão

- Cada parte mede a cobertura de linhas no CI, em todo PR, e o job falha
  abaixo de **80%** no total da parte.
- `api/`: `go test -coverprofile` com o banco de teste ligado
  (`TEST_DATABASE_URL`), total do `go tool cover -func`.
- `painel/`: `vitest --coverage` com o `@vitest/coverage-v8` fixo no
  `package.json` e o limite em `coverage.thresholds`.
- `app/`: `flutter test --coverage` e uma checagem do `coverage/lcov.info`.
- Ficam fora da conta só os pontos de entrada que montam o programa
  (`main.tsx`, `main.dart`). O `cmd/api` da API tem teste e conta.
- O limite só sobe. Baixar o limite, ou tirar da conta um arquivo com regra
  de negócio, é uma decisão nova.

## Consequências

- Código novo chega com teste, senão o total da parte desce e, perto do
  limite, o PR fica vermelho.
- Cobertura diz que a linha rodou, não que o teste confere o resultado
  certo. A revisão continua olhando o que os testes afirmam.
- Os testes do banco viram parte da meta: se o serviço PostgreSQL sair do
  `api.yml`, a `api/` cai abaixo de 80% e o CI barra.

## Como conferir

- PR que baixa o limite, tira o passo de cobertura do CI ou acrescenta
  arquivos à lista de exclusões contraria esta decisão.
- Teste que só executa o código sem conferir nada, para subir o número,
  contraria esta decisão.
