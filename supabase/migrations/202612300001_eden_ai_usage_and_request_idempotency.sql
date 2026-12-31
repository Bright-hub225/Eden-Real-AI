alter table public.ai_usage_events
  add column if not exists event_type text,
  add column if not exists model_name text,
  add column if not exists total_tokens integer,
  add column if not exists success boolean,
  add column if not exists error_code text,
  add column if not exists metadata jsonb;

update public.ai_usage_events
set metadata = '{}'::jsonb
where metadata is null;

alter table public.ai_usage_events
  alter column metadata set default '{}'::jsonb,
  alter column metadata set not null;

-- Matches saveMessage's requestId metadata on user messages only.
create unique index if not exists idx_ai_messages_user_request_id
  on public.ai_messages (conversation_id, user_id, (metadata ->> 'requestId'))
  where role = 'user' and metadata ->> 'requestId' is not null;
