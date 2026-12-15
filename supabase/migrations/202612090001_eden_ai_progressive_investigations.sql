alter table public.research_sessions
  add column if not exists conversation_id uuid
  references public.ai_conversations(id) on delete cascade;

alter table public.research_sessions
  add column if not exists investigation_state jsonb not null default '{}'::jsonb,
  add column if not exists investigation_revision bigint not null default 0;

drop index if exists public.idx_research_sessions_user_conversation;

create table if not exists public.research_investigation_items (
  id uuid primary key default gen_random_uuid(),
  session_id uuid not null references public.research_sessions(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  item_type text not null,
  item_key text not null,
  payload jsonb not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (session_id, item_type, item_key)
);

create index if not exists idx_research_investigation_items_session
  on public.research_investigation_items (session_id, item_type, item_key);

alter table public.research_investigation_items enable row level security;

drop policy if exists research_investigation_items_owner
  on public.research_investigation_items;
create policy research_investigation_items_owner
  on public.research_investigation_items
  for all
  using (
    user_id = auth.uid()
    and exists (
      select 1
      from public.research_sessions s
      where s.id = session_id
        and s.user_id = auth.uid()
    )
  )
  with check (
    user_id = auth.uid()
    and exists (
      select 1
      from public.research_sessions s
      where s.id = session_id
        and s.user_id = auth.uid()
    )
  );

create or replace function public.save_eden_ai_investigation_checkpoint(
  p_user_id uuid,
  p_session_id uuid,
  p_expected_revision bigint,
  p_state jsonb,
  p_items jsonb
)
returns bigint
language plpgsql
security definer
set search_path = pg_catalog, public
as $$
declare
  next_revision bigint := p_expected_revision + 1;
  item jsonb;
begin
  if not exists (
    select 1
    from public.research_sessions s
    where s.id = p_session_id
      and s.user_id = p_user_id
  ) then
    raise exception 'Investigation session access denied'
      using errcode = '42501';
  end if;

  update public.research_sessions
  set investigation_state = p_state,
      investigation_revision = next_revision,
      updated_at = now()
  where id = p_session_id
    and user_id = p_user_id
    and investigation_revision = p_expected_revision;

  if not found then
    raise exception 'Investigation checkpoint revision conflict'
      using errcode = '40001';
  end if;

  for item in
    select value from jsonb_array_elements(coalesce(p_items, '[]'::jsonb))
  loop
    insert into public.research_investigation_items (
      session_id,
      user_id,
      item_type,
      item_key,
      payload,
      updated_at
    )
    values (
      p_session_id,
      p_user_id,
      item->>'type',
      item->>'key',
      item->'payload',
      now()
    )
    on conflict (session_id, item_type, item_key)
    do update set
      user_id = excluded.user_id,
      payload = excluded.payload,
      updated_at = excluded.updated_at;
  end loop;

  return next_revision;
end;
$$;

revoke all on function public.save_eden_ai_investigation_checkpoint(
  uuid, uuid, bigint, jsonb, jsonb
) from public, anon, authenticated;
grant execute on function public.save_eden_ai_investigation_checkpoint(
  uuid, uuid, bigint, jsonb, jsonb
) to service_role;
