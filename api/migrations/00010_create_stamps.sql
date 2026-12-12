-- +goose Up
CREATE TABLE stamps (
    id uuid PRIMARY KEY,
    account_id uuid NOT NULL REFERENCES accounts(id) ON DELETE CASCADE,
    point_id uuid NOT NULL REFERENCES stamp_points(id) ON DELETE RESTRICT,
    route_version integer NOT NULL CHECK (route_version > 0),
    provisional boolean NOT NULL,
    method text NOT NULL CHECK (method IN ('gps','qr','manual')),
    distance_m double precision,
    accuracy_m double precision,
    manual_code text,
    recorded_at timestamptz NOT NULL,
    received_at timestamptz NOT NULL DEFAULT now(),
    needs_review boolean NOT NULL DEFAULT false,
    UNIQUE (account_id, point_id, provisional)
);
CREATE INDEX stamps_by_point ON stamps(point_id);

-- +goose Down
DROP TABLE stamps;
