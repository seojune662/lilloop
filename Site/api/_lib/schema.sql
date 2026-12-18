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

-- Checkouts started per install and per address, by the hour.
create table if not exists lilloop_rate (
  bucket text primary key,
  count integer not null,
  expires_at timestamptz not null
);

-- Only the functions' own connection, which owns the tables, may read or
-- write them. Where the database also answers a public API (Supabase's
-- PostgREST), row-level security with no policy turns every request away.
alter table lilloop_orders enable row level security;
alter table lilloop_adjustments enable row level security;
alter table lilloop_events enable row level security;
alter table lilloop_rate enable row level security;
