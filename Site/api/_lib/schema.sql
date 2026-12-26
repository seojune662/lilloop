-- The store's ledger. Run once against the database the functions use
-- (DATABASE_URL). Every statement can be run again without harm.
--
-- Sandbox and live share the tables and never a row: the environment is part
-- of every key.

create table if not exists lilloop_orders (
  environment text not null check (environment in ('sandbox', 'live')),
  id text not null,                         -- Paddle transaction, txn_…
  owner text not null,                      -- SHA-256 of the install's secret
  offer text not null check (offer in ('single', 'five', 'all')),
  actors jsonb not null,                    -- the characters this order is for
  price text not null,                      -- the Paddle price the server asked for
  created_at timestamptz not null default now(),
  -- Set once, by a signed transaction.completed for this transaction.
  paid_at timestamptz,
  customer text,
  currency text,
  total bigint,
  primary key (environment, id)
);
create index if not exists lilloop_orders_owner on lilloop_orders (environment, owner, created_at desc);

-- Refunds and chargebacks, one row each, as Paddle last described them.
create table if not exists lilloop_adjustments (
  environment text not null check (environment in ('sandbox', 'live')),
  id text not null,                         -- adj_…
  transaction text not null,
  action text not null,
  status text not null,
  total bigint not null,
  currency text,
  updated_at timestamptz not null,          -- Paddle's clock; an older notice never replaces a newer one
  primary key (environment, id)
);
create index if not exists lilloop_adjustments_transaction on lilloop_adjustments (environment, transaction);

-- Every notification that was acted on, so that a repeat is recognised.
create table if not exists lilloop_events (
  environment text not null check (environment in ('sandbox', 'live')),
  id text not null,                         -- evt_…
  type text not null,
  digest text not null,
  occurred_at timestamptz not null,
  received_at timestamptz not null default now(),
  outcome text not null,
  primary key (environment, id)
);

-- Checkouts started, and codes tried in vain, per install and per address,
-- by the hour.
create table if not exists lilloop_rate (
  bucket text primary key,
  count integer not null,
  expires_at timestamptz not null
);

-- Characters made for particular people, handed over with a code. The rows
-- are written on the owner's Mac (api/_dev/gifts.js); the deployed functions
-- only read them, and note who used a code.
--
-- A file is kept once, under the SHA-256 of its contents, in parts small
-- enough for one answer. Sandbox and live share it: the same bytes are the
-- same file.
create table if not exists lilloop_files (
  sha256 text not null check (sha256 ~ '^[a-f0-9]{64}$'),
  part integer not null check (part >= 0),
  bytes bytea not null,
  primary key (sha256, part)
);

create table if not exists lilloop_characters (
  environment text not null check (environment in ('sandbox', 'live')),
  id text not null,
  version integer not null check (version > 0),  -- one more each time its files change
  title text not null,
  body text not null,                       -- whose body it moves with, a name the app knows
  needs integer not null,                   -- what the app must understand to show it
  files jsonb not null,                     -- [{ name, sha256, bytes }]
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  primary key (environment, id)
);

create table if not exists lilloop_codes (
  environment text not null check (environment in ('sandbox', 'live')),
  code text not null,                       -- letters and digits only, upper case
  character text not null,
  note text not null default '',            -- who it was given to, for the owner's eyes
  installs integer check (installs > 0),    -- how many Macs may use it; null for any number
  created_at timestamptz not null default now(),
  stopped_at timestamptz,                   -- no further Mac may use it
  revoked_at timestamptz,                   -- and those that did give the character back
  primary key (environment, code),
  foreign key (environment, character) references lilloop_characters (environment, id)
);

-- Which install used which code.
create table if not exists lilloop_grants (
  environment text not null check (environment in ('sandbox', 'live')),
  code text not null,
  owner text not null,                      -- SHA-256 of the install's secret
  created_at timestamptz not null default now(),
  primary key (environment, code, owner),
  foreign key (environment, code) references lilloop_codes (environment, code)
);
create index if not exists lilloop_grants_owner on lilloop_grants (environment, owner);

-- Only the functions' own connection, which owns the tables, may read or
-- write them. Where the database also answers a public API (Supabase's
-- PostgREST), row-level security with no policy turns every request away.
alter table lilloop_orders enable row level security;
alter table lilloop_adjustments enable row level security;
alter table lilloop_events enable row level security;
alter table lilloop_rate enable row level security;
alter table lilloop_files enable row level security;
alter table lilloop_characters enable row level security;
alter table lilloop_codes enable row level security;
alter table lilloop_grants enable row level security;
