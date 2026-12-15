create or replace function public.prevent_profile_role_change()
returns trigger
language plpgsql
security definer
set search_path = public, auth
as $$
begin
  if new.role = 'admin' and not public.is_admin() then
    raise exception 'Only an authorized administrator may assign the administrator role';
  end if;

  if tg_op = 'UPDATE'
     and old.role is distinct from new.role
     and not public.is_admin() then
    raise exception 'Only an authorized administrator may change a profile role';
  end if;

  return new;
end;
$$;

drop trigger if exists protect_profile_role on public.profiles;
create trigger protect_profile_role
before insert or update on public.profiles
for each row execute procedure public.prevent_profile_role_change();

create or replace function public.admin_broadcast_notification(
  p_title text,
  p_message text
)
returns integer
language plpgsql
security definer
set search_path = public, auth, pg_temp
as $$
declare
  recipient_count integer;
begin
  if not public.is_admin() then
    raise exception 'Administrator access is required to send notifications'
      using errcode = '42501';
  end if;

  if p_title is null or char_length(btrim(p_title)) not between 1 and 120 then
    raise exception 'Notification title must be between 1 and 120 characters'
      using errcode = '22023';
  end if;

  if p_message is null or char_length(btrim(p_message)) not between 1 and 4000 then
    raise exception 'Notification message must be between 1 and 4000 characters'
      using errcode = '22023';
  end if;

  insert into public.notifications (
    user_id,
    title,
    message,
    notification_type
  )
  select account.id, btrim(p_title), btrim(p_message), 'announcement'
  from auth.users account
  where account.deleted_at is null;

  get diagnostics recipient_count = row_count;
  return recipient_count;
end;
$$;

revoke all on function public.admin_broadcast_notification(text, text)
  from public, anon;
grant execute on function public.admin_broadcast_notification(text, text)
  to authenticated;

do $$
begin
  if exists (
    select 1 from pg_publication where pubname = 'supabase_realtime'
  ) and not exists (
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
