-- +goose Up
CREATE TABLE stamp_reviews (
 stamp_id uuid PRIMARY KEY REFERENCES stamps ON DELETE CASCADE,
 panel_user_id uuid NOT NULL REFERENCES panel_users,
 decision text NOT NULL CHECK (decision IN ('approved','rejected')),
 reason text NOT NULL CHECK (char_length(trim(reason)) BETWEEN 1 AND 500),
 reviewed_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX stamps_pending ON stamps(recorded_at) WHERE needs_review;

-- +goose Down
DROP INDEX stamps_pending;
DROP TABLE stamp_reviews;
