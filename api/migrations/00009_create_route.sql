-- Rota da Luz: a linha do caminho, as etapas, os pontos de carimbo e os
-- apoios (água, comida, pouso, apoio, perigo e saúde).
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

-- Um ponto por cidade, onde se carimba o passaporte. A ordem é a do route_m.
CREATE TABLE stamp_points (
    -- Chave usada pelos carimbos (F4.4).
    id          uuid                     PRIMARY KEY,
    -- Sem cascata: apagar a rota não pode apagar a história de quem já
    -- carimbou num ponto.
    route_id    smallint                 NOT NULL REFERENCES routes (id) ON DELETE RESTRICT,
    -- Vai no QR assinado (F4.3) e no endereço da tela do app ("paraibuna").
    slug        text                     NOT NULL CHECK (slug ~ '^[a-z0-9]+(-[a-z0-9]+)*$'),
    town        text                     NOT NULL CHECK (char_length(town) BETWEEN 1 AND 60),
    -- Onde se carimba ("Paróquia São José"; no provisório, "Centro de ...").
    name        text                     NOT NULL CHECK (char_length(name) BETWEEN 1 AND 60),
    -- Nome quebrado para caber no selo ("Pindamo-\nnhangaba"); sem ele, vale
    -- o town.
    seal_label  text                     CHECK (char_length(seal_label) BETWEEN 1 AND 60),
    geog        geography(Point, 4326)   NOT NULL,
    -- Raio da geofence: 100 m no oficial, 300 m no provisório.
    radius_m    smallint                 NOT NULL CHECK (radius_m BETWEEN 30 AND 1000),
    -- Metro da rota do ponto da linha mais perto.
    route_m     integer                  NOT NULL CHECK (route_m >= 0),
    -- A chegada (Aparecida). No máximo um por rota (índice abaixo).
    is_final    boolean                  NOT NULL DEFAULT false,
    -- Sem valor padrão, como em routes (decisão 0027).
    provisional boolean                  NOT NULL,
    updated_at  timestamptz              NOT NULL DEFAULT now(),
    UNIQUE (route_id, slug)
);

-- Uma chegada por rota.
CREATE UNIQUE INDEX stamp_points_one_final_idx ON stamp_points (route_id)
    WHERE is_final;

-- O pacote offline e o painel leem os pontos em ordem da rota.
CREATE INDEX stamp_points_route_m_idx ON stamp_points (route_id, route_m);

-- Apoios pelo caminho. Os pontos de carimbo não entram aqui: têm raio, ordem
-- e regras próprias.
CREATE TABLE pois (
    id          uuid                   PRIMARY KEY,
    route_id    smallint               NOT NULL REFERENCES routes (id) ON DELETE CASCADE,
    -- No app: agua, comida, pouso, apoio, perigo e saude.
    kind        text                   NOT NULL
                                       CHECK (kind IN ('water', 'food', 'lodging', 'support', 'hazard', 'health')),
    name        text                   NOT NULL CHECK (char_length(name) BETWEEN 1 AND 60),
    description text                   CHECK (char_length(description) BETWEEN 1 AND 140),
    -- Telefone de estabelecimento (pousada, hospital) em E.164, nunca de
    -- pessoa. Os apoios hipotéticos da rota provisória não têm.
    phone       text                   CHECK (phone ~ '^\+[1-9][0-9]{1,14}$'),
    geog        geography(Point, 4326) NOT NULL,
    -- Metro da rota do ponto da linha mais perto.
    route_m     integer                NOT NULL CHECK (route_m >= 0),
    -- Sem valor padrão: os 64 apoios hipotéticos da rota provisória entram
    -- com true (decisão 0027).
    provisional boolean                NOT NULL,
    updated_at  timestamptz            NOT NULL DEFAULT now()
);

-- O pacote offline e o painel leem os apoios em ordem da rota.
CREATE INDEX pois_route_m_idx ON pois (route_id, route_m);

-- +goose Down
DROP TABLE pois;
DROP TABLE stamp_points;
DROP TABLE stages;
DROP TABLE routes;
-- A extensão fica: pode já existir antes desta migração (a imagem do
-- PostGIS cria) e outras coisas do banco podem usá-la.
