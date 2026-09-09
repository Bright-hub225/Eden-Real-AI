create extension if not exists pgcrypto;

create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  display_name text,
  avatar_url text,
  role text not null default 'user' check (role in ('user', 'admin')),
  account_status text not null default 'active',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  last_seen_at timestamptz
);

create table if not exists public.user_settings (
  user_id uuid primary key references auth.users(id) on delete cascade,
  settings jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.ai_conversations (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  title text not null,
  mode text not null,
  context_summary text not null default '',
  incognito boolean not null default false,
  archived_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.ai_messages (
  id uuid primary key default gen_random_uuid(),
  conversation_id uuid not null references public.ai_conversations(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  role text not null check (role in ('user', 'assistant', 'system')),
  content text not null,
  metadata jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);

create table if not exists public.research_sessions (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  title text not null,
  description text not null default '',
  status text not null default 'active' check (status in ('active', 'completed', 'archived')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  completed_at timestamptz
);

create table if not exists public.research_session_items (
  id uuid primary key default gen_random_uuid(),
  session_id uuid not null references public.research_sessions(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  item_type text not null,
  item_key text not null,
  content jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);

create table if not exists public.notifications (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  title text not null,
  message text not null,
  notification_type text not null,
  action jsonb,
  is_read boolean not null default false,
  read_at timestamptz,
  created_at timestamptz not null default now()
);

create table if not exists public.ai_usage_events (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  request_id text,
  conversation_id uuid references public.ai_conversations(id) on delete set null,
  model text,
  input_tokens integer,
  output_tokens integer,
  latency_ms integer,
  status text not null,
  created_at timestamptz not null default now()
);

create index if not exists idx_ai_conversations_user_updated on public.ai_conversations(user_id, updated_at desc);
create index if not exists idx_ai_messages_conversation_created on public.ai_messages(conversation_id, created_at);
create index if not exists idx_research_sessions_user_updated on public.research_sessions(user_id, updated_at desc);
create index if not exists idx_notifications_user_read on public.notifications(user_id, is_read, created_at desc);
create index if not exists idx_ai_usage_user_created on public.ai_usage_events(user_id, created_at desc);

create or replace function public.is_admin() returns boolean language sql stable security definer set search_path = public, auth as $$
  select exists (select 1 from public.profiles where id = auth.uid() and role = 'admin');
$$;

create or replace function public.prevent_profile_role_change() returns trigger language plpgsql security definer set search_path = public as $$
begin
  if old.role is distinct from new.role and not public.is_admin() then
    raise exception 'Only an authorized administrator may change a profile role';
  end if;
  return new;
end;
$$;

drop trigger if exists protect_profile_role on public.profiles;
create trigger protect_profile_role before update on public.profiles for each row execute procedure public.prevent_profile_role_change();

create or replace function public.handle_new_user() returns trigger language plpgsql security definer set search_path = public as $$
begin
  insert into public.profiles (id, display_name) values (new.id, new.raw_user_meta_data ->> 'display_name') on conflict (id) do nothing;
  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created after insert on auth.users for each row execute procedure public.handle_new_user();

alter table public.profiles enable row level security;
alter table public.user_settings enable row level security;
alter table public.ai_conversations enable row level security;
alter table public.ai_messages enable row level security;
alter table public.research_sessions enable row level security;
alter table public.research_session_items enable row level security;
alter table public.notifications enable row level security;
alter table public.ai_usage_events enable row level security;

create policy profiles_owner_select on public.profiles for select using (id = auth.uid() or public.is_admin());
create policy profiles_owner_insert on public.profiles for insert with check (id = auth.uid());
create policy profiles_owner_update on public.profiles for update using (id = auth.uid() or public.is_admin()) with check (id = auth.uid() or public.is_admin());
create policy profiles_owner_delete on public.profiles for delete using (id = auth.uid() or public.is_admin());
create policy settings_owner on public.user_settings for all using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy conversations_owner on public.ai_conversations for all using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy messages_owner on public.ai_messages for all using (user_id = auth.uid()) with check (user_id = auth.uid() and exists (select 1 from public.ai_conversations c where c.id = conversation_id and c.user_id = auth.uid()));
create policy sessions_owner on public.research_sessions for all using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy session_items_owner on public.research_session_items for all using (user_id = auth.uid()) with check (user_id = auth.uid() and exists (select 1 from public.research_sessions s where s.id = session_id and s.user_id = auth.uid()));
create policy notifications_owner on public.notifications for all using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy usage_owner on public.ai_usage_events for select using (user_id = auth.uid());
create policy conversations_admin_select on public.ai_conversations for select using (public.is_admin());
create policy sessions_admin_select on public.research_sessions for select using (public.is_admin());
create policy usage_admin_select on public.ai_usage_events for select using (public.is_admin());
