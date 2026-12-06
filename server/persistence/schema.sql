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

-- Additive, idempotent migration; existing accounts/volumes preserved.
CREATE TABLE IF NOT EXISTS profile_spells (
    account_id uuid NOT NULL REFERENCES profiles(account_id) ON DELETE RESTRICT,
    spell_id integer NOT NULL CHECK (spell_id > 0),
    provenance varchar(24) NOT NULL CHECK (provenance = 'STARTING_SKILL'),
    source_commit char(40) NOT NULL CHECK (source_commit ~ '^[0-9a-f]{40}$'),
    learned_at timestamptz NOT NULL DEFAULT now(),
    PRIMARY KEY (account_id, spell_id)
);

-- Direct training receipts remain separate from skill-learn starters.
-- Internal transaction seam only; no purchase endpoint in M05.
CREATE TABLE IF NOT EXISTS profile_trained_spells (
    account_id uuid NOT NULL REFERENCES profiles(account_id) ON DELETE RESTRICT,
    spell_id integer NOT NULL CHECK (spell_id IN (116,118,122,143,205,1459,2136,5143,7300)),
    trainer_id integer NOT NULL CHECK (trainer_id = 16),
    source_commit char(40) NOT NULL CHECK (source_commit ~ '^[0-9a-f]{40}$'),
    source_sql_sha char(64) NOT NULL CHECK (source_sql_sha ~ '^[0-9a-f]{64}$'),
    acquisition_sha char(64) NOT NULL CHECK (acquisition_sha ~ '^[0-9a-f]{64}$'),
    paid_copper bigint NOT NULL CHECK (paid_copper > 0),
    learned_at timestamptz NOT NULL DEFAULT now(),
    PRIMARY KEY (account_id, spell_id)
);

-- Explicit copper denomination. Preserve legacy prototype gold as-is; no migration
-- or reward grants without verified source policy.
ALTER TABLE profiles ADD COLUMN IF NOT EXISTS copper bigint NOT NULL DEFAULT 0 CHECK(copper BETWEEN 0 AND 2147483647);
CREATE TABLE IF NOT EXISTS profile_city_spells (
    account_id uuid NOT NULL REFERENCES profiles(account_id) ON DELETE RESTRICT,
    spell_id integer NOT NULL CHECK(spell_id IN (116,118,122,143,205,587,1459,2136,5143,5504,5505,7300)),
    npc_id integer NOT NULL CHECK(npc_id IN (328,2128)),
    base_reputation integer NOT NULL CHECK(base_reputation=4000),
    paid_copper bigint NOT NULL CHECK(paid_copper>0),
    source_commit char(40) NOT NULL CHECK(source_commit ~ '^[0-9a-f]{40}$'),
    source_sql_sha char(64) NOT NULL CHECK(source_sql_sha ~ '^[0-9a-f]{64}$'),
    acquisition_sha char(64) NOT NULL CHECK(acquisition_sha ~ '^[0-9a-f]{64}$'),
    learned_at timestamptz NOT NULL DEFAULT now(),
    PRIMARY KEY(account_id,spell_id)
);

-- Private Mage-10 conjured inventory; independent revision and single-writer lease.
CREATE TABLE IF NOT EXISTS profile_inventory_state (
    account_id uuid PRIMARY KEY REFERENCES profiles(account_id) ON DELETE RESTRICT,
    revision bigint NOT NULL DEFAULT 0 CHECK(revision>=0),
    session_id uuid,
    last_seen timestamptz,
    offline_since timestamptz,
    CHECK((session_id IS NULL AND last_seen IS NULL) OR
          (session_id IS NOT NULL AND last_seen IS NOT NULL AND offline_since IS NULL))
);
CREATE TABLE IF NOT EXISTS profile_inventory_slots (
    account_id uuid NOT NULL REFERENCES profile_inventory_state(account_id) ON DELETE RESTRICT,
    slot smallint NOT NULL CHECK(slot BETWEEN 0 AND 15),
    item_id integer NOT NULL CHECK(item_id IN (2288,5349,5350)),
    quantity smallint NOT NULL CHECK(quantity BETWEEN 1 AND 20),
    source_commit char(40) NOT NULL CHECK(source_commit ~ '^[0-9a-f]{40}$'),
    utility_sha char(64) NOT NULL CHECK(utility_sha ~ '^[0-9a-f]{64}$'),
    PRIMARY KEY(account_id,slot)
);
CREATE TABLE IF NOT EXISTS profile_inventory_operations (
    account_id uuid NOT NULL REFERENCES profile_inventory_state(account_id) ON DELETE RESTRICT,
    operation_id uuid NOT NULL,
    session_id uuid NOT NULL,
    base_revision bigint NOT NULL CHECK(base_revision>=0),
    kind text NOT NULL CHECK(kind IN ('conjure','consume')),
    source_id integer NOT NULL,
    status text NOT NULL CHECK(status IN ('OK','INVENTORY_FULL','ITEM_NOT_OWNED')),
    quantity integer NOT NULL CHECK(quantity BETWEEN 0 AND 14),
    result_revision bigint NOT NULL CHECK(result_revision>=base_revision),
    created_at timestamptz NOT NULL DEFAULT now(),
    PRIMARY KEY(account_id,operation_id),
    CHECK((kind='conjure' AND source_id IN (587,5504,5505)) OR
          (kind='consume' AND source_id IN (2288,5349,5350))),
    CHECK((status='OK' AND quantity>0 AND result_revision=base_revision+1) OR
          (status<>'OK' AND quantity=0 AND result_revision=base_revision))
);
