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
  type_column text;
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

  select case
    when exists (
      select 1
      from information_schema.columns
      where table_schema = 'public'
        and table_name = 'notifications'
        and column_name = 'type'
    ) then 'type'
    when exists (
      select 1
      from information_schema.columns
      where table_schema = 'public'
        and table_name = 'notifications'
        and column_name = 'notification_type'
    ) then 'notification_type'
    else null
  end
  into type_column;

  if type_column is null then
    raise exception 'Notifications table has no supported type column';
  end if;

  execute format(
    'insert into public.notifications (user_id, title, message, %I)
     select account.id, $1, $2, ''announcement''
     from auth.users account
     where account.deleted_at is null',
    type_column
  )
  using btrim(p_title), btrim(p_message);

  get diagnostics recipient_count = row_count;
  return recipient_count;
end;
$$;

revoke all on function public.admin_broadcast_notification(text, text)
  from public, anon, service_role;

grant execute on function public.admin_broadcast_notification(text, text)
  to authenticated;
