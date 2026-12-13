-- +goose Up
CREATE TABLE panel_users (
 id uuid PRIMARY KEY, name text NOT NULL, email text UNIQUE NOT NULL,
 phone text NOT NULL, password_hash text NOT NULL,
 disabled_at timestamptz, password_changed_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE sessions ADD COLUMN panel_user_id uuid REFERENCES panel_users,
 ADD CONSTRAINT panel_owner CHECK ((audience='panel')=(panel_user_id IS NOT NULL));
ALTER TABLE verifications ADD COLUMN panel_user_id uuid REFERENCES panel_users;
CREATE TABLE panel_login_attempts (
 id bigserial PRIMARY KEY, email text NOT NULL, ip inet NOT NULL,
 panel_user_id uuid REFERENCES panel_users, success boolean NOT NULL,
 created_at timestamptz NOT NULL DEFAULT clock_timestamp()
);
CREATE INDEX panel_login_ip ON panel_login_attempts(ip,created_at) WHERE NOT success;
CREATE INDEX panel_login_email ON panel_login_attempts(email,created_at) WHERE NOT success;
CREATE INDEX panel_login_age ON panel_login_attempts(created_at);
-- +goose Down
DROP TABLE panel_login_attempts;
DELETE FROM sessions WHERE audience='panel';
ALTER TABLE sessions DROP COLUMN panel_user_id;
ALTER TABLE verifications DROP COLUMN panel_user_id;
DROP TABLE panel_users;
