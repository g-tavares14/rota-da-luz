# Ensaio de ponta a ponta do certificado

O fluxo de ensaio permite exercitar o pedido offline, enviar o lote, aplicar
a regra dos nove carimbos, revisar um pedido, gerar o PDF e conferir o código
sem emitir um certificado oficial. Use somente dados fictícios e um banco
descartável. Não aponte para uma base de desenvolvimento compartilhada que
contenha cadastros reais.

## Limites deliberados

- **Desligado por padrão.** A API não aceita o modo de ensaio em produção.
  O app e o painel só exibem o fluxo de ensaio quando compilados com suas
  opções explícitas. As prévias anteriores permanecem identificadas como tais.
- **Uma peregrinação por conta no ensaio.** Os carimbos existentes não
  identificam viagens distintas. Outro toque, aparelho, evento ou atualização
  de pacote não abre uma segunda emissão.
- **A decisão humana exige autorização específica.** Ser membro do painel
  não basta. Uma aprovação não dispensa as nove cidades oficiais, inclusive
  Aparecida, e a primeira decisão válida prevalece.
- **Dois canais.** O titular recebe o PDF privado. A consulta pelo código
  informa a emissão de ensaio sem revelar nome, CPF, PDF ou carimbos. O PDF
  tem marca de amostra sem validade. Não use domínio real ou dados de emissor
  oficial para testar.
- **Sem política de retenção presumida.** Apague a base descartável e os
  arquivos de ensaio ao terminar. Corrigir, recorrer, reemitir ou identificar
  várias viagens ainda exige regra explícita antes da emissão oficial.

## Como rodar

Use o ambiente de [desenvolvimento da API](../../api/README.md) com um banco
descartável, sem se conectar a serviços de produção. Na pasta `api/`:

```sh
go test ./cmd/api -run '^TestCertificateLabThroughServer$' -v
CERTIFICATES_DEV=true CERTIFICATE_ISSUER='Organização fictícia' \
  CERTIFICATE_BASE_URL=https://ensaio.invalid \
  CERTIFICATE_FONT_DIR=../app/assets/fontes go run ./cmd/api
```

O teste de integração exige `TEST_DATABASE_URL` de um PostGIS local e cria
seu próprio esquema. A API para o ensaio escuta somente no loopback. O
domínio reservado `ensaio.invalid` evita que o QR acesse um serviço externo;
para ver o resultado, copie somente o caminho `/v/…` para a origem local.

Para ver as telas de ensaio, use no app de depuração
`--dart-define=CERTIFICATES_DEMO=true`; para o painel local, use
`VITE_CERTIFICATES=true npm run dev` e abra Certificados → Pedidos.
A autorização é verificada na API; não basta ligar a tela. O teste semeia
apenas carimbos sintéticos e não reutiliza os da rota provisória.

## Critérios do ensaio

| Verificação | Deve acontecer |
| --- | --- |
| Sem habilitar ou em produção | Sem emissão ou consulta de ensaio. |
| Solicitar, repetir e trocar de aparelho | Um pedido por conta, sem confundir protocolo com emissão. |
| Nove cidades válidas | Aprovação sem revisão quando não há pendência ou suspeita. |
| Nove cidades e indicador de revisão | Aguardar autorização e decisão da equipe habilitada. |
| Falta Aparecida ou há carimbo de teste | Não emitir, inclusive após tentativa de aprovação manual. |
| Consultar PDF de outra conta ou código desconhecido | Não revelar a existência do pedido privado ou dados de terceiros. |
| Conferir QR e baixar PDF | Código confere sem login e sem dados pessoais; PDF só para o titular. |
| Fazer download, trocar de conta e testar offline | Só o dono acessa sua cópia; troca de conta não reaproveita estado ou arquivos. |

Antes de ativar a emissão oficial, confirmar emissor e domínio HTTPS, campos
públicos e privados, cadastro e revogação de revisores, identificação de
viagens, recursos e correções, além de retenção e exclusão. Nenhum desses
itens é deferido silenciosamente à configuração de ensaio.
