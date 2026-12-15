create table if not exists public.ai_response_feedback (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  message_id text not null,
  conversation_id text,
  rating text not null check (rating in ('positive', 'negative')),
  details text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (user_id, message_id)
);

create index if not exists idx_ai_response_feedback_user_created
  on public.ai_response_feedback (user_id, created_at desc);

alter table public.ai_response_feedback enable row level security;

create policy ai_response_feedback_owner_insert
  on public.ai_response_feedback
  for insert
  with check (user_id = auth.uid());

create policy ai_response_feedback_owner_select
  on public.ai_response_feedback
  for select
  using (user_id = auth.uid());

create policy ai_response_feedback_owner_update
  on public.ai_response_feedback
  for update
  using (user_id = auth.uid())
  with check (user_id = auth.uid());

create policy ai_response_feedback_admin_select
  on public.ai_response_feedback
  for select
  using (public.is_admin());
