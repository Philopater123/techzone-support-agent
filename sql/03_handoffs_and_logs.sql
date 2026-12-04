-- Human handoff state and message logging.
-- techzone_chat_histories (agent memory) is created automatically by n8n's Postgres Chat Memory node.

create table techzone_handoffs (
  id serial primary key,
  chat_id text not null,
  customer_name text,
  reason text,                      -- AI-written summary of the problem
  status text not null default 'open'
    check (status in ('open', 'closed')),
  created_at timestamptz default now(),
  closed_at timestamptz
);

-- A customer can only have one open handoff at a time (prevents duplicate staff notifications)
create unique index one_open_handoff_per_customer
  on techzone_handoffs (chat_id)
  where status = 'open';

alter table techzone_handoffs enable row level security;

create table techzone_message_logs (
  id bigserial primary key,
  chat_id text not null,
  user_message text,
  bot_reply text,
  outcome text not null check (outcome in
    ('bot_answered', 'handoff_requested', 'forwarded_to_staff', 'error')),
  tools_used jsonb default '[]',
  response_ms int,
  created_at timestamptz default now()
);

create index on techzone_message_logs (created_at);

alter table techzone_message_logs enable row level security;
