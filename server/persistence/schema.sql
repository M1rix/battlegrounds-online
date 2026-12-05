CREATE TABLE IF NOT EXISTS accounts (
    id uuid PRIMARY KEY,
    username varchar(24) NOT NULL UNIQUE CHECK (username ~ '^[a-z0-9_]{3,24}$'),
    password_hash bytea NOT NULL,
    password_salt bytea NOT NULL,
    created_at timestamptz NOT NULL DEFAULT now()
);
CREATE TABLE IF NOT EXISTS profiles (
    account_id uuid PRIMARY KEY REFERENCES accounts(id) ON DELETE RESTRICT,
    race_id integer NOT NULL CHECK (race_id IN (1,5)),
    class_id integer NOT NULL DEFAULT 8 CHECK (class_id = 8),
    level integer NOT NULL DEFAULT 10 CHECK (level = 10),
    rating integer NOT NULL DEFAULT 0 CHECK (rating >= 0),
    honor bigint NOT NULL DEFAULT 0 CHECK (honor >= 0),
    gold bigint NOT NULL DEFAULT 0 CHECK (gold >= 0),
    revision integer NOT NULL DEFAULT 1 CHECK (revision >= 1)
);
