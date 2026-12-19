create table if not exists public.ai_folders (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  name text not null check (length(btrim(name)) between 1 and 80),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create unique index if not exists idx_ai_folders_user_name
  on public.ai_folders (user_id, lower(name));

create unique index if not exists ai_folders_user_id_id_key
  on public.ai_folders (user_id, id);

alter table public.ai_conversations
  add column if not exists folder_id uuid;

create unique index if not exists ai_conversations_user_id_id_key
  on public.ai_conversations (user_id, id);

do $$
begin
  if exists (
    select 1
    from public.ai_conversations c
    join public.ai_folders f on f.id = c.folder_id
    where c.folder_id is not null
      and c.user_id <> f.user_id
  ) then
    raise exception
      'Existing AI conversations contain folders owned by another user; resolve these rows before adding ownership constraints';
  end if;

  if not exists (
    select 1
    from pg_constraint
    where conrelid = 'public.ai_conversations'::regclass
      and conname = 'ai_conversations_user_folder_fkey'
  ) then
    alter table public.ai_conversations
      add constraint ai_conversations_user_folder_fkey
      foreign key (user_id, folder_id)
      references public.ai_folders (user_id, id)
      on delete set null (folder_id);
  end if;
end;
$$;

create index if not exists idx_ai_conversations_folder
  on public.ai_conversations (user_id, folder_id, archived_at, updated_at desc);

alter table public.ai_folders enable row level security;

create policy ai_folders_owner on public.ai_folders
  for all
  to authenticated
  using (user_id = auth.uid())
  with check (user_id = auth.uid());

create or replace trigger ai_folders_updated_at
  before update on public.ai_folders
  for each row execute function public.set_updated_at();

alter table public.research_sessions
  add column if not exists conversation_id uuid,
  add column if not exists investigation_state jsonb not null default '{}'::jsonb,
  add column if not exists investigation_revision bigint not null default 0;

create unique index if not exists research_sessions_user_id_id_key
  on public.research_sessions (user_id, id);

do $$
begin
  if exists (
    select 1
    from public.research_sessions s
    join public.ai_conversations c on c.id = s.conversation_id
    where s.conversation_id is not null
      and s.user_id <> c.user_id
  ) then
    raise exception
      'Existing research_sessions contain conversations owned by another user; resolve these rows before adding ownership constraints';
  end if;

  if not exists (
    select 1
    from pg_constraint
    where conrelid = 'public.research_sessions'::regclass
      and conname = 'research_sessions_user_conversation_fkey'
  ) then
    alter table public.research_sessions
      add constraint research_sessions_user_conversation_fkey
      foreign key (user_id, conversation_id)
      references public.ai_conversations (user_id, id)
      on delete set null (conversation_id);
  end if;
end;
$$;

create index if not exists idx_research_sessions_user_conversation_status
  on public.research_sessions (user_id, conversation_id, status, updated_at desc);

do $$
begin
  if exists (
    select 1
    from public.research_session_items i
    join public.research_sessions s on s.id = i.session_id
    where i.user_id <> s.user_id
  ) then
    raise exception
      'Existing research_session_items contain sessions owned by another user; resolve these rows before adding ownership constraints';
  end if;

  if not exists (
    select 1
    from pg_constraint
    where conrelid = 'public.research_session_items'::regclass
      and conname = 'research_session_items_user_session_fkey'
  ) then
    alter table public.research_session_items
      add constraint research_session_items_user_session_fkey
      foreign key (user_id, session_id)
      references public.research_sessions (user_id, id)
      on delete cascade;
  end if;
end;
$$;

create table if not exists public.research_events (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  session_id uuid not null,
  event_type text not null,
  event_data jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now(),
  constraint research_events_user_session_fkey
    foreign key (user_id, session_id)
    references public.research_sessions (user_id, id)
    on delete cascade
);

create index if not exists idx_research_events_session
  on public.research_events (session_id, created_at);

create index if not exists idx_research_events_user
  on public.research_events (user_id, created_at desc);

alter table public.research_events enable row level security;

create policy research_events_owner on public.research_events
  for all
  to authenticated
  using (user_id = auth.uid())
  with check (user_id = auth.uid());

create table if not exists public.research_investigation_items (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  session_id uuid not null,
  item_type text not null,
  item_key text not null,
  payload jsonb not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (session_id, item_type, item_key),
  constraint research_investigation_items_user_session_fkey
    foreign key (user_id, session_id)
    references public.research_sessions (user_id, id)
    on delete cascade
);

alter table public.research_investigation_items enable row level security;

create policy research_investigation_items_owner
  on public.research_investigation_items
  for all
  to authenticated
  using (user_id = auth.uid())
  with check (user_id = auth.uid());

create or replace trigger research_investigation_items_updated_at
  before update on public.research_investigation_items
  for each row execute function public.set_updated_at();

create or replace function public.replace_eden_ai_message_turn(
  p_user_id uuid,
  p_conversation_id uuid,
  p_user_sequence_number bigint,
  p_question text,
  p_answer text,
  p_mode text,
  p_model text
)
returns void
language plpgsql
security definer
set search_path = pg_catalog
as $$
declare
  locked_conversation_id uuid;
  user_message_id uuid;
  assistant_message_id uuid;
begin
  if p_user_id is null
    or p_conversation_id is null
    or p_user_sequence_number is null
    or p_user_sequence_number < 1
    or p_user_sequence_number >= 2147483647
    or p_question is null
    or p_answer is null
    or p_mode is null
    or p_model is null
  then
    raise exception 'Edited message request is invalid'
      using errcode = '22023';
  end if;

  select id into locked_conversation_id
  from public.ai_conversations
  where id = p_conversation_id
    and user_id = p_user_id
  for update;

  if not found then
    raise exception 'Conversation not found'
      using errcode = '42501';
  end if;

  select id into user_message_id
  from public.ai_messages
  where conversation_id = p_conversation_id
    and user_id = p_user_id
    and role = 'user'
    and sequence_number = p_user_sequence_number
  for update;

  if not found or exists (
    select 1
    from public.ai_messages
    where conversation_id = p_conversation_id
      and user_id = p_user_id
      and role = 'user'
      and sequence_number = p_user_sequence_number
      and id <> user_message_id
  ) then
    raise exception 'The selected user message could not be uniquely identified';
  end if;

  select id into assistant_message_id
  from public.ai_messages
  where conversation_id = p_conversation_id
    and user_id = p_user_id
    and role = 'assistant'
    and sequence_number = p_user_sequence_number + 1
  for update;

  if not found or exists (
    select 1
    from public.ai_messages
    where conversation_id = p_conversation_id
      and user_id = p_user_id
      and role = 'assistant'
      and sequence_number = p_user_sequence_number + 1
      and id <> assistant_message_id
  ) then
    raise exception 'The selected assistant message could not be uniquely identified';
  end if;

  update public.ai_messages
  set content = p_question,
      metadata = coalesce(metadata, '{}'::jsonb) || jsonb_build_object('mode', p_mode)
  where id = user_message_id;

  update public.ai_messages
  set content = p_answer,
      metadata = coalesce(metadata, '{}'::jsonb) || jsonb_build_object('model', p_model)
  where id = assistant_message_id;

  update public.ai_conversations
  set title = case
        when p_user_sequence_number = 1 then left(p_question, 80)
        else title
      end,
      updated_at = now()
  where id = p_conversation_id
    and user_id = p_user_id;
end;
$$;

revoke all on function public.replace_eden_ai_message_turn(
  uuid, uuid, bigint, text, text, text, text
) from public, anon, authenticated;

grant execute on function public.replace_eden_ai_message_turn(
  uuid, uuid, bigint, text, text, text, text
) to service_role;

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
set search_path = pg_catalog
as $$
declare
  next_revision bigint;
  item jsonb;
begin
  if p_user_id is null
    or p_session_id is null
    or p_expected_revision is null
    or p_expected_revision < 0
    or p_expected_revision >= 9007199254740991
    or jsonb_typeof(p_state) is distinct from 'object'
    or p_state->>'id' is distinct from p_session_id::text
    or jsonb_typeof(p_items) is distinct from 'array'
  then
    raise exception 'Investigation checkpoint request is invalid'
      using errcode = '22023';
  end if;

  next_revision := p_expected_revision + 1;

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
    if jsonb_typeof(item) is distinct from 'object'
      or item->>'type' is null
      or item->>'type' not in (
        'action',
        'evidence',
        'finding',
        'question',
        'stage',
        'interpretation',
        'contradiction'
      )
      or nullif(btrim(item->>'key'), '') is null
      or jsonb_typeof(item->'payload') is distinct from 'object'
    then
      raise exception 'Investigation item is invalid'
        using errcode = '22023';
    end if;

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

create or replace function public.finalize_eden_ai_research(
  p_user_id uuid,
  p_session_id uuid,
  p_expected_revision bigint,
  p_state jsonb,
  p_items jsonb
)
returns bigint
language plpgsql
security definer
set search_path = pg_catalog
as $$
declare
  current_status text;
  current_revision bigint;
  current_state jsonb;
  next_revision bigint;
begin
  if p_user_id is null
    or p_session_id is null
    or p_expected_revision is null
    or p_expected_revision < 0
    or p_expected_revision >= 9007199254740991
    or jsonb_typeof(p_state) is distinct from 'object'
    or p_state->>'id' is distinct from p_session_id::text
    or p_state->>'status' is distinct from 'completed'
    or jsonb_typeof(p_items) is distinct from 'array'
  then
    raise exception 'Research finalization request is invalid'
      using errcode = '22023';
  end if;

  select s.status::text, s.investigation_revision, s.investigation_state
    into current_status, current_revision, current_state
  from public.research_sessions s
  where s.id = p_session_id
    and s.user_id = p_user_id
  for update of s;

  if not found then
    raise exception 'Research session access denied'
      using errcode = '42501';
  end if;

  if current_status = 'completed' then
    if current_revision = p_expected_revision + 1
      and current_state = p_state
    then
      return current_revision;
    end if;
    raise exception 'Research finalization conflicts with completed session'
      using errcode = '40001';
  end if;

  if current_status <> 'active'
    or current_revision <> p_expected_revision
  then
    raise exception 'Research finalization revision conflict'
      using errcode = '40001';
  end if;

  next_revision := public.save_eden_ai_investigation_checkpoint(
    p_user_id,
    p_session_id,
    p_expected_revision,
    p_state,
    p_items
  );

  update public.research_sessions
  set status = 'completed',
      completed_at = now(),
      updated_at = now()
  where id = p_session_id
    and user_id = p_user_id
    and status = 'active'
    and investigation_revision = next_revision;

  if not found then
    raise exception 'Research session changed during finalization'
      using errcode = '40001';
  end if;

  return next_revision;
end;
$$;

revoke all on function public.finalize_eden_ai_research(
  uuid, uuid, bigint, jsonb, jsonb
) from public, anon, authenticated;

grant execute on function public.finalize_eden_ai_research(
  uuid, uuid, bigint, jsonb, jsonb
) to service_role;

create or replace function public.admin_broadcast_notification(
  p_title text,
  p_message text
)
returns integer
language plpgsql
security definer
set search_path = pg_catalog
as $$
declare
  recipient_count integer;
begin
  if not public.is_admin() then
    raise exception 'Administrator access is required to send notifications'
      using errcode = '42501';
  end if;

  if p_title is null
    or char_length(btrim(p_title)) not between 1 and 120
  then
    raise exception 'Notification title must be between 1 and 120 characters'
      using errcode = '22023';
  end if;

  if p_message is null
    or char_length(btrim(p_message)) not between 1 and 4000
  then
    raise exception 'Notification message must be between 1 and 4000 characters'
      using errcode = '22023';
  end if;

  insert into public.notifications (
    user_id,
    title,
    message,
    type
  )
  select account.id,
         btrim(p_title),
         btrim(p_message),
         'announcement'
  from auth.users account
  where account.deleted_at is null;

  get diagnostics recipient_count = row_count;
  return recipient_count;
end;
$$;

revoke all on function public.admin_broadcast_notification(text, text)
  from public, anon, service_role;

grant execute on function public.admin_broadcast_notification(text, text)
  to authenticated;

do $$
begin
  if not exists (
    select 1
    from pg_publication
    where pubname = 'supabase_realtime'
  ) then
    raise exception 'Required publication supabase_realtime does not exist';
  end if;

  if not exists (
    select 1
    from pg_publication_tables
    where pubname = 'supabase_realtime'
      and schemaname = 'public'
      and tablename = 'notifications'
  ) then
    execute 'alter publication supabase_realtime add table public.notifications';
  end if;
end;
$$;

create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = pg_catalog
as $$
begin
  insert into public.profiles (
    id,
    email,
    full_name,
    display_name,
    phone,
    country
  )
  values (
    new.id,
    new.email,
    coalesce(new.raw_user_meta_data ->> 'full_name',
             new.raw_user_meta_data ->> 'display_name'),
    coalesce(new.raw_user_meta_data ->> 'display_name',
             new.raw_user_meta_data ->> 'full_name'),
    new.raw_user_meta_data ->> 'phone',
    new.raw_user_meta_data ->> 'country'
  )
  on conflict (id) do update set
    email = excluded.email,
    full_name = coalesce(public.profiles.full_name, excluded.full_name),
    display_name = coalesce(public.profiles.display_name, excluded.display_name),
    phone = coalesce(public.profiles.phone, excluded.phone),
    country = coalesce(public.profiles.country, excluded.country),
    updated_at = now();

  return new;
end;
$$;

notify pgrst, 'reload schema';
