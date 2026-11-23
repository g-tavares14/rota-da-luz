# Rota da Luz

App de apoio aos peregrinos da Rota da Luz, de Mogi das Cruzes a Aparecida (SP).

O objetivo da v1: funcionar sem internet, apoiar a segurança do peregrino (SOS,
localização e avisos), ser simples de usar e carimbar o passaporte
automaticamente em cada cidade para o certificado no fim.

## Pastas

| Pasta  | O que tem                                   |
| ------ | ------------------------------------------- |
| `app/` | App do peregrino em Flutter (Android e iOS) |

A API (Go + PostgreSQL/PostGIS) e o painel web da associação entram depois, em
pastas irmãs.

## Rodar o app

Precisa do Flutter 3.50 ou mais novo.

```sh
cd app
flutter pub get
flutter run          # com um emulador ou celular conectado
flutter test         # testes
flutter analyze      # análise estática
```

## Como o app está organizado

```
app/lib/
  main.dart                ponto de entrada
  app.dart                 tema, idioma (pt-BR) e navegação
  tema/                    tokens de design: cores, fontes e medidas
  navegacao/               rotas (go_router) e barra de abas com o SOS
  componentes/             peças reutilizáveis
  telas/                   telas, separadas por área (entrada, abas, sos)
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

| Endereço    | Tela                                   |
| ----------- | -------------------------------------- |
| `/`         | Boas-vindas                            |
| `/cadastro` | Cadastro (em construção)               |
| `/entrar`   | Entrar, para quem já tem conta (idem)  |
| `/caminho`  | Aba Caminho                            |
| `/mapa`     | Aba Mapa                               |
| `/carimbos` | Aba Carimbos                           |
| `/perfil`   | Aba Perfil                             |
| `/sos`      | SOS, em tela cheia por cima das abas   |

Cada aba guarda o próprio histórico. Enquanto o cadastro não existe, as telas
de Cadastro e Entrar têm um botão provisório "Ir para o app".
