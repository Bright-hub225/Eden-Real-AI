alter table public.ai_usage_events
  add column if not exists provider text,
  add column if not exists error_message text;

create table if not exists public.ai_citations (
  id uuid primary key default gen_random_uuid(),
  message_id uuid not null references public.ai_messages(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  source_type text not null,
  source_label text not null,
  content text not null,
  reference text,
  created_at timestamptz not null default now()
);

create table if not exists public.research_events (
  id uuid primary key default gen_random_uuid(),
  session_id uuid not null references public.research_sessions(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  event_type text not null,
  event_data jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);

create index if not exists idx_ai_citations_message on public.ai_citations(message_id, created_at);
create index if not exists idx_ai_citations_user on public.ai_citations(user_id, created_at desc);
create index if not exists idx_research_events_session on public.research_events(session_id, created_at);
create index if not exists idx_research_events_user on public.research_events(user_id, created_at desc);

alter table public.ai_citations enable row level security;
alter table public.research_events enable row level security;

create policy citations_owner on public.ai_citations for all using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy research_events_owner on public.research_events for all using (user_id = auth.uid()) with check (user_id = auth.uid());

drop policy if exists citations_owner on public.ai_citations;
create policy citations_owner on public.ai_citations
  for all
  using (user_id = auth.uid() and exists (select 1 from public.ai_messages m where m.id = message_id and m.user_id = auth.uid()))
  with check (user_id = auth.uid() and exists (select 1 from public.ai_messages m where m.id = message_id and m.user_id = auth.uid()));

drop policy if exists research_events_owner on public.research_events;
create policy research_events_owner on public.research_events
  for all
  using (user_id = auth.uid() and exists (select 1 from public.research_sessions s where s.id = session_id and s.user_id = auth.uid()))
  with check (user_id = auth.uid() and exists (select 1 from public.research_sessions s where s.id = session_id and s.user_id = auth.uid()));