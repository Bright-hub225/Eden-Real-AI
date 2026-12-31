alter table public.ai_usage_events
  add column if not exists status text;

update public.ai_usage_events
set status = 'failed'
where status is null;

alter table public.ai_usage_events
  alter column status set not null;

create table public.eden_ai_request_lifecycle (
  user_id uuid not null references auth.users(id) on delete cascade,
  conversation_id uuid references public.ai_conversations(id) on delete cascade,
  request_id uuid not null,
  mode text not null check (mode in ('ask', 'study', 'research', 'compare')),
  status text not null check (status in (
    'in_progress',
    'completed',
    'partial',
    'fallback',
    'failed',
    'cancelled',
    'timed_out',
    'interrupted'
  )),
  answer_status text,
  answer_message_id uuid references public.ai_messages(id) on delete set null,
  answer_text text,
  provider_started_at timestamptz,
  provider_outcome_uncertain boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  completed_at timestamptz,
  primary key (user_id, request_id)
);

create index idx_eden_ai_request_lifecycle_conversation
  on public.eden_ai_request_lifecycle (user_id, conversation_id, updated_at desc);

create index idx_eden_ai_request_lifecycle_stale
  on public.eden_ai_request_lifecycle (status, updated_at)
  where status = 'in_progress';

alter table public.eden_ai_request_lifecycle enable row level security;

revoke all on table public.eden_ai_request_lifecycle
  from public, anon, authenticated, service_role;
grant select, insert, update on table public.eden_ai_request_lifecycle
  to service_role;

create or replace function public.claim_eden_ai_request(
  p_user_id uuid,
  p_conversation_id uuid,
  p_request_id uuid,
  p_mode text
)
returns jsonb
language plpgsql
security definer
set search_path = pg_catalog, public
as $$
declare
  lifecycle_row public.eden_ai_request_lifecycle%rowtype;
  inserted_count integer := 0;
  replay_answer_text text;
begin
  if p_mode not in ('ask', 'study', 'research', 'compare') then
    raise exception 'invalid_request_mode';
  end if;

  insert into public.eden_ai_request_lifecycle (
    user_id,
    conversation_id,
    request_id,
    mode,
    status
  )
  values (
    p_user_id,
    p_conversation_id,
    p_request_id,
    p_mode,
    'in_progress'
  )
  on conflict (user_id, request_id) do nothing;
  get diagnostics inserted_count = row_count;

  select *
  into lifecycle_row
  from public.eden_ai_request_lifecycle
  where user_id = p_user_id
    and request_id = p_request_id;

  if lifecycle_row.answer_message_id is not null then
    select message.content
    into replay_answer_text
    from public.ai_messages message
      where message.id = lifecycle_row.answer_message_id
        and message.user_id = p_user_id;
    if replay_answer_text is null then
      replay_answer_text := lifecycle_row.answer_text;
    end if;
    return jsonb_build_object(
      'status', lifecycle_row.status,
      'answer_status', lifecycle_row.answer_status,
      'conversation_id', lifecycle_row.conversation_id,
      'answer_message_id', lifecycle_row.answer_message_id,
      'answer_text', replay_answer_text,
      'provider_started_at', lifecycle_row.provider_started_at,
      'provider_outcome_uncertain', lifecycle_row.provider_outcome_uncertain,
      'claimed', inserted_count > 0
    );
  end if;

  return jsonb_build_object(
    'status', lifecycle_row.status,
    'answer_status', lifecycle_row.answer_status,
    'conversation_id', lifecycle_row.conversation_id,
    'answer_message_id', lifecycle_row.answer_message_id,
    'answer_text', lifecycle_row.answer_text,
    'provider_started_at', lifecycle_row.provider_started_at,
    'provider_outcome_uncertain', lifecycle_row.provider_outcome_uncertain,
    'claimed', inserted_count > 0
  );
end;
$$;

revoke all on function public.claim_eden_ai_request(uuid, uuid, uuid, text)
  from public, anon, authenticated;
grant execute on function public.claim_eden_ai_request(uuid, uuid, uuid, text)
  to service_role;

create or replace function public.complete_eden_ai_request(
  p_user_id uuid,
  p_request_id uuid,
  p_status text,
  p_answer_status text,
  p_answer_message_id uuid,
  p_answer_text text
)
returns void
language plpgsql
security definer
set search_path = pg_catalog, public
as $$
declare
  updated_count integer := 0;
begin
  if p_status not in (
    'completed',
    'partial',
    'fallback',
    'failed',
    'cancelled',
    'timed_out',
    'interrupted'
  ) then
    raise exception 'invalid_request_status';
  end if;

  update public.eden_ai_request_lifecycle
  set status = p_status,
      answer_status = p_answer_status,
      answer_message_id = p_answer_message_id,
      answer_text = p_answer_text,
      provider_outcome_uncertain = case
        when p_status in ('completed', 'partial', 'fallback') then false
        when provider_started_at is null then false
        else true
      end,
      updated_at = now(),
      completed_at = case
        when p_status in ('completed', 'partial', 'fallback') then now()
        else null
      end
  where user_id = p_user_id
    and request_id = p_request_id
    and status = 'in_progress';
  get diagnostics updated_count = row_count;
  if updated_count <> 1 then
    raise exception 'request_lifecycle_completion_failed';
  end if;
end;
$$;

revoke all on function public.complete_eden_ai_request(uuid, uuid, text, text, uuid, text)
  from public, anon, authenticated;
grant execute on function public.complete_eden_ai_request(uuid, uuid, text, text, uuid, text)
  to service_role;

create or replace function public.bind_eden_ai_request_conversation(
  p_user_id uuid,
  p_request_id uuid,
  p_conversation_id uuid
)
returns void
language plpgsql
security definer
set search_path = pg_catalog, public
as $$
declare
  updated_count integer := 0;
begin
  update public.eden_ai_request_lifecycle lifecycle
  set conversation_id = p_conversation_id,
      updated_at = now()
  where lifecycle.user_id = p_user_id
    and lifecycle.request_id = p_request_id
    and lifecycle.status = 'in_progress'
    and exists (
      select 1
      from public.ai_conversations conversation
      where conversation.id = p_conversation_id
        and conversation.user_id = p_user_id
    );
  get diagnostics updated_count = row_count;
  if updated_count <> 1 then
    raise exception 'request_lifecycle_bind_failed';
  end if;
end;
$$;

revoke all on function public.bind_eden_ai_request_conversation(uuid, uuid, uuid)
  from public, anon, authenticated;
grant execute on function public.bind_eden_ai_request_conversation(uuid, uuid, uuid)
  to service_role;

create or replace function public.mark_eden_ai_request_provider_started(
  p_user_id uuid,
  p_request_id uuid
)
returns void
language plpgsql
security definer
set search_path = pg_catalog, public
as $$
declare
  updated_count integer := 0;
begin
  update public.eden_ai_request_lifecycle
  set provider_started_at = coalesce(provider_started_at, now()),
      provider_outcome_uncertain = true,
      updated_at = now()
  where user_id = p_user_id
    and request_id = p_request_id
    and status = 'in_progress';
  get diagnostics updated_count = row_count;
  if updated_count <> 1 then
    raise exception 'request_lifecycle_provider_mark_failed';
  end if;
end;
$$;

revoke all on function public.mark_eden_ai_request_provider_started(uuid, uuid)
  from public, anon, authenticated;
grant execute on function public.mark_eden_ai_request_provider_started(uuid, uuid)
  to service_role;

create or replace function public.recover_eden_ai_request(
  p_user_id uuid,
  p_request_id uuid
)
returns text
language plpgsql
security definer
set search_path = pg_catalog, public
as $$
declare
  recovery_status text;
begin
  update public.eden_ai_request_lifecycle
  set status = case
        when provider_started_at is null then 'failed'
        else 'interrupted'
      end,
      answer_status = 'failed',
      completed_at = null,
      updated_at = now()
  where user_id = p_user_id
    and request_id = p_request_id
    and status = 'in_progress'
  returning status into recovery_status;

  if recovery_status is null then
    raise exception 'request_lifecycle_not_in_progress';
  end if;
  return recovery_status;
end;
$$;

revoke all on function public.recover_eden_ai_request(uuid, uuid)
  from public, anon, authenticated;
grant execute on function public.recover_eden_ai_request(uuid, uuid)
  to service_role;
