create table if not exists public.ai_folders (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  name text not null check (length(btrim(name)) between 1 and 80),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create unique index if not exists idx_ai_folders_user_name
  on public.ai_folders (user_id, lower(name));

alter table public.ai_conversations
  add column if not exists folder_id uuid
  references public.ai_folders(id) on delete set null;

alter table public.ai_conversations
  add column if not exists archived_at timestamptz;

create index if not exists idx_ai_conversations_folder
  on public.ai_conversations (user_id, folder_id, archived_at, updated_at desc);

alter table public.ai_folders enable row level security;

drop policy if exists ai_folders_owner on public.ai_folders;
create policy ai_folders_owner on public.ai_folders
  for all using (user_id = auth.uid())
  with check (user_id = auth.uid());

drop policy if exists conversations_owner on public.ai_conversations;
create policy conversations_owner on public.ai_conversations
  for all using (user_id = auth.uid())
  with check (
    user_id = auth.uid()
    and (
      folder_id is null
      or exists (
        select 1
        from public.ai_folders f
        where f.id = folder_id
          and f.user_id = auth.uid()
      )
    )
  );
