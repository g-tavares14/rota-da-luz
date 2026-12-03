-- Rota da Luz: a linha do caminho e as etapas.
-- Especificação: docs/rota/README.md (seção 3); dados provisórios na
-- decisão 0027.

-- +goose Up
-- A imagem postgis/postgis (compose e CI) já traz a extensão; aqui ela é
-- ligada para o banco de produção também ter.
CREATE EXTENSION IF NOT EXISTS postgis;

-- Uma linha só, de Mogi das Cruzes a Aparecida. A tabela aceita outras rotas
-- da associação sem mudar o modelo.
CREATE TABLE routes (
    id            smallint                     GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    -- Nome estável usado no pacote offline e no ETag ("rota-da-luz").
    slug          text                         NOT NULL UNIQUE CHECK (slug ~ '^[a-z0-9]+(-[a-z0-9]+)*$'),
    name          text                         NOT NULL CHECK (char_length(name) BETWEEN 1 AND 60),
    -- A linha na ordem da caminhada, com a altitude em metros no Z.
    geog          geography(LineStringZ, 4326) NOT NULL,
    -- ST_Length(geog), arredondado.
    length_m      integer                      NOT NULL CHECK (length_m > 0),
    -- Distância da linha que dispara o aviso de fora da rota: 80 m no
    -- oficial, 300 m no provisório.
    off_route_m   smallint                     NOT NULL CHECK (off_route_m BETWEEN 30 AND 1000),
    -- Sem valor padrão: quem grava diz se o traçado é o provisório
    -- (decisão 0027).
    provisional   boolean                      NOT NULL,
    -- Arquivo importado e o SHA-256 dele, para saber qual GPX está no banco.
    source_file   text                         NOT NULL CHECK (source_file <> ''),
    source_sha256 text                         NOT NULL CHECK (source_sha256 ~ '^[0-9a-f]{64}$'),
    -- Versão do pacote offline: soma 1 a cada mudança na rota, nas etapas,
    -- nos pontos de carimbo ou nos apoios, na mesma transação.
    version       integer                      NOT NULL DEFAULT 1 CHECK (version >= 1),
    updated_at    timestamptz                  NOT NULL DEFAULT now()
);

-- Trechos de um dia, de cidade a cidade, dados pelo metro na rota
-- [start_m, end_m). A etapa não guarda linha: o app e a API cortam a da rota.
-- Que as etapas cobrem a linha inteira, sem buraco nem sobra, quem confere é
-- o import-route antes de gravar.
CREATE TABLE stages (
    route_id   smallint NOT NULL REFERENCES routes (id) ON DELETE CASCADE,
    number     smallint NOT NULL CHECK (number >= 1),
    start_town text     NOT NULL CHECK (char_length(start_town) BETWEEN 1 AND 60),
    end_town   text     NOT NULL CHECK (char_length(end_town) BETWEEN 1 AND 60),
    start_m    integer  NOT NULL CHECK (start_m >= 0),
    end_m      integer  NOT NULL,
    -- Subida acumulada e altitudes, das amostras a cada 100 m da etapa.
    ascent_m   smallint NOT NULL CHECK (ascent_m >= 0),
    min_alt_m  smallint NOT NULL,
    max_alt_m  smallint NOT NULL,
    -- Dica fixa da etapa. Avisos do dia (F6.8) ficam em outra tabela.
    note       text     CHECK (char_length(note) BETWEEN 1 AND 200),
    PRIMARY KEY (route_id, number),
    CHECK (end_m > start_m),
    CHECK (max_alt_m >= min_alt_m)
);

-- +goose Down
DROP TABLE stages;
DROP TABLE routes;
-- A extensão fica: pode já existir antes desta migração (a imagem do
-- PostGIS cria) e outras coisas do banco podem usá-la.
