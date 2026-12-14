# Rota da Luz

App de apoio aos peregrinos da Rota da Luz, de Mogi das Cruzes a Aparecida (SP).

O objetivo da v1: funcionar sem internet, apoiar a segurança do peregrino (SOS,
localização e avisos), ser simples de usar e carimbar o passaporte
automaticamente em cada cidade para o certificado no fim.

## Pastas

| Pasta            | O que tem                                       |
| ---------------- | ----------------------------------------------- |
| `app/`           | App do peregrino em Flutter (Android e iOS)     |
| `painel/`        | Painel web da associação (React + TypeScript)   |
| `api/`           | API em Go com PostgreSQL/PostGIS                |
| `docs/`          | Especificações e diagramas antes de implementar |
| `docs/decisoes/` | Histórico das principais decisões (ADR)         |

Para preparar o [piloto](docs/piloto.md), veja as pendências de campo e como
ensaiar a restauração do banco sem usar dados de peregrinos.

## Rodar o app

Precisa do Flutter 3.50 ou mais novo.

```sh
cd app
flutter pub get
flutter run          # com um emulador ou celular conectado
flutter test         # testes
flutter test --coverage   # cobertura em coverage/lcov.info (mínimo de 80% no CI, decisão 0025)
flutter analyze      # análise estática
```

### Endereço da API

Sem nada definido, o app usa a [API rodando no computador](api/README.md):
`http://10.0.2.2:8080` no emulador Android e `http://localhost:8080` no
simulador do iPhone. Para usar outro endereço, passe o `API_URL`:

```sh
flutter run --dart-define=API_URL=http://192.168.0.10:8080   # celular na mesma rede
flutter build apk --dart-define=API_URL=https://api.exemplo.com.br
```

O app publicado (release) exige o `API_URL` e só aceita HTTPS.

## Como o app está organizado

```
app/lib/
  main.dart                ponto de entrada
  app.dart                 tema, idioma (pt-BR) e navegação
  api/                     endereço da API, cliente HTTP e erros
  sessao/                  tokens da sessão e o cofre do celular
  tema/                    tokens de design: cores, fontes e medidas
  navegacao/               rotas (go_router) e barra de abas com o SOS
  componentes/             peças reutilizáveis
  offline/                 pacote local, GPS, mapa e telas de caminhada
  passaporte/              regiões, leitura de QR e carimbos por conta
  fila/                    fila persistente de envios por conta
  dados/                   dados de exemplo das telas visuais
  telas/                   telas, separadas por área (entrada, abas, carimbos, sos)
```

### Tema

- Duas paletas: **Sol** (padrão, para sol forte) e **Noite** (fundo preto).
  Nas telas, use `PaletaRota.of(context)` em vez de cores fixas, assim a mesma
  tela funciona nas duas.
- Vermelho só para SOS e emergência. Cor nunca aparece sozinha, sempre com
  ícone ou texto.
- Texto com contraste AAA; os testes em `app/test/tema_test.dart` conferem.
- Fonte Atkinson Hyperlegible Next (e Mono para códigos, CPF e telefone),
  embutida em `app/assets/fontes/` para funcionar offline. Licença OFL.
- Bordas de 3 dp e alvos de toque de no mínimo 56 dp.

### Navegação

| Endereço                | Tela                                               |
| ----------------------- | -------------------------------------------------- |
| `/`                     | Boas-vindas                                        |
| `/cadastro`             | Cadastro, passo 1 de 3: seus dados                 |
| `/entrar`               | Entrar com celular ou e-mail                       |
| `/caminho`              | Aba Caminho                                        |
| `/mapa`                 | Aba Mapa                                           |
| `/carimbos`             | Aba Carimbos: o passaporte digital                 |
| `/perfil`               | Aba Perfil                                         |
| `/sos`                  | Pedir ajuda e abrir o discador                      |
| `/sos/enviado`          | Pedir ajuda enquanto o envio está pendente                       |
| `/primeiros-socorros`   | Primeiros socorros, sem internet                   |
| `/tudo-bem`             | Prévia do "Tudo bem?"; a pergunta real aparece em Caminho |
| `/carimbos/certificado` | Passaporte até a emissão do certificado            |
| `/ler-qr`               | Ler QR ou digitar o código                         |
| `/carimbo/<cidade>`     | "Você ganhou o carimbo", ex.: `/carimbo/paraibuna` |
| `/chegada`              | Chegada em Aparecida e liberação do certificado    |

Cada aba guarda o próprio histórico. "Começar" e "Já tenho conta" levam à
mesma tela de entrar (não tem senha, o código chega por SMS ou e-mail).

O cadastro salva o perfil na API (`PUT /v1/me/profile`), com as mesmas
regras e mensagens da API conferidas antes na tela
(`app/lib/telas/entrada/regras_do_cadastro.dart`). O Perfil mostra a cópia
guardada no celular e tem "Sair deste celular". "Editar" e "Contato de
emergência" no Perfil ainda não abrem o formulário.

### Caminhada offline

O app iniciado por `main.dart` usa o [pacote local](docs/app-offline/README.md).
Na primeira vez, abra Caminho, configure a localização e baixe a rota. O
Perfil permite atualizar o pacote. A rota e os apoios provisórios são para
testes. O GPS funciona em primeiro plano e a consulta manual dispensa
permissão. A posição usada para navegar não é enviada à associação.

A API deve ter uma rota importada. Para o mapa de fundo, configure
`ROUTE_TILES_FILE` conforme o [guia de geração](api/data/mapa/README.md).
Sem o arquivo, continuam disponíveis o traçado, os pontos, as etapas e os
primeiros socorros. A atualização usa ETag e a retomada do mapa usa Range.

O [SOS](docs/sos/README.md) abre o discador com 193, 192 ou 190.
Segurar o botão por 3 segundos aciona a [API de SOS](api/README.md#sos-do-peregrino)
com sessão válida. Se não houver confirmação em até 5 segundos, o app oferece
um SMS com a posição disponível e o link do mapa. O envio exige confirmação
no celular. O atendimento no painel e a detecção de parada continuam pendentes.

Os dados de exemplo da caminhada ficam em `app/test/app_de_teste.dart`.
O app usa o pacote do aparelho por padrão.

O passaporte usa os pontos do pacote local. Na rota provisória os selos
são de teste e não valem para o certificado. A emissão de certificado e
o NFC ficam para entregas futuras.

Com o app aberto, o GPS confirma a entrada no raio do ponto. Para permitir
a detecção em segundo plano, selecione a localização “Sempre” nos ajustes
do aparelho. O sistema pode atrasar o aviso. Sem essa permissão ainda é
possível usar o GPS durante o uso ou registrar a passagem pelo código.

Para habilitar a câmera, configure a chave pública Ed25519 da associação
(32 bytes em base64 padrão) em `STAMP_PUBLIC_KEY` na API e compile o app
com `flutter run --dart-define=STAMP_PUBLIC_KEY=...` em `app/`. Use somente
a chave pública. O QR é verificado offline. O código digitado fica pendente
de revisão pela associação, mesmo depois do envio.

Para testar em aparelho com o pacote baixado, ative o modo avião e simule
a entrada em um ponto. Confira “Guardado no celular”, reabra o app e volte
ao mesmo ponto. O carimbo deve aparecer uma vez. Ao recuperar a conexão,
a fila envia o lote para `POST /v1/outbox` e a aba passa a mostrar “Enviado”.
Repita com o app em segundo plano e confira o passaporte ao reabrir.

### Pedidos à API

O `ClienteApi` (`app/lib/api/cliente_api.dart`) faz os pedidos em JSON. A tela
Entrar já usa o cliente (via `VerificacaoApi`) para pedir o código em
`POST /v1/verifications`, e a tela do código para confirmar em
`POST /v1/verifications/{id}/confirmation`; as outras telas entram nas
próximas entregas. Tudo o
que dá errado vira uma `FalhaDaApi`, com a `mensagem` pronta para a tela:

- `ErroDaApi`: a API respondeu `{"error": "...", "message": "..."}`. O app
  decide o que fazer pelo `codigo` (o `error`), nunca pelo texto.
- `SemResposta`: sem conexão, 20 segundos sem a resposta inteira, ou uma
  resposta que não é da API (de um proxy ou da página de login de um Wi-Fi).

`passageira` diz se vale tentar de novo depois: sem resposta ou `5xx`. Uma
falha passageira nunca apaga dados nem tira a pessoa da conta
([decisão 0013](docs/decisoes/0013-sem-internet-nao-derruba-a-sessao.md)).

### Sessão

O código certo abre a sessão: a API devolve o par de tokens e o app guarda
em `app/lib/sessao/` ([especificação da sessão](docs/sessao/README.md)).

- `Sessao` sabe se há alguém dentro e avisa o roteador quando isso muda.
  Quem já entrou não vê Boas-vindas, Entrar nem o código: vai para o
  cadastro, se a conta ainda não passou por ele, ou para o Caminho. Assim o
  app reabre logado.
- `Cofre` guarda os tokens. No celular é o `CofreSeguro`
  (`flutter_secure_storage`: Keychain no iOS, Keystore no Android); nos
  testes, o `CofreNaMemoria`. O `main.dart` lê o cofre antes da primeira tela.
- `ClienteDaSessao` faz os pedidos às rotas protegidas com o token de
  acesso. Renova o par (`POST /v1/sessions/refresh`) quando faltam menos de
  5 minutos para o acesso vencer, e uma vez quando um pedido recebe `401`;
  vários pedidos ao mesmo tempo esperam a mesma renovação. O par novo é
  gravado antes de ser usado.
- Sem internet, tempo esgotado ou `5xx` na renovação, os tokens ficam e o
  app tenta de novo no próximo pedido. Só um `401` na renovação termina a
  sessão: o app apaga os tokens e volta para Entrar com "Sua sessão
  terminou. Entre de novo com o código.", menos no SOS e nos primeiros
  socorros, que nunca dependem da sessão.
- O cadastro guarda uma cópia do perfil no cofre, para o Perfil e o SOS sem
  internet. "Sair deste celular" pede `DELETE /v1/sessions/current` e apaga
  os tokens e a cópia mesmo sem resposta. Quando a API termina a sessão, a
  cópia fica; se outra conta entra no celular, ela sai.
- Os tokens, o CPF e os celulares nunca vão para o log.

## Painel web da associação

Fica em `painel/`, separado do app: React 19 + TypeScript, Vite e React
Router. Inicie a API e [crie o usuário da equipe](api/README.md#equipe-da-associação).
O Vite encaminha `/v1` para a porta 8080. Abra o painel em
`http://localhost:5173` e confirme a senha com o código que chegou ao
[Mailpit local](http://localhost:8025). Use localhost no navegador, com
suporte a cookies `Secure` locais (como no Chromium), ou configure HTTPS.

```sh
cd painel
npm install
npm run dev          # abre em http://localhost:5173
npm test             # testes (Vitest + Testing Library) e cobertura mínima de 80% (decisão 0025)
npm run tipos        # checagem de tipos
npm run formatar     # Prettier
```

As prévias com dados fictícios ficam no suporte aos testes de layout.
O painel usa os dados da API mesmo quando uma lista está vazia.
As capturas das páginas protegidas dependem de uma sessão autenticada.

| Endereço        | Página                            |
| --------------- | --------------------------------- |
| `/entrar`       | Entrar no painel                  |
| `/`             | Visão geral                       |
| `/ocorrencias`  | Ocorrências (em breve)            |
| `/peregrinos`   | Peregrinos                        |
| `/certificados` | Certificados (revisão antifraude) |
| `/avisos`       | Avisos (em breve)                 |
| `/pontos`       | Pontos de carimbo                 |

- Mesma paleta Sol e mesmas fontes do app (copiadas em
  `painel/src/tema/fontes/`, licença OFL). Cores como variáveis CSS em
  `painel/src/tema/base.css`; os testes de `cores.test.ts` conferem o
  contraste AAA.
- O vermelho fica reservado para SOS.
- Cada página tem o próprio `.module.css` ao lado do `.tsx`.
