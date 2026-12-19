-- Optional, separate from the core AI reconciliation migration.
-- Creates a private bucket only when it is absent; existing bucket visibility
-- is intentionally left unchanged. This does not grant anonymous/public reads.
--
-- The current Flutter repository uses getPublicUrl(). That flow requires
-- explicit approval for public avatar access and is not compatible with this
-- private-by-default draft until the app uses authenticated/signed URLs.

do $$
begin
  if exists (
    select 1
    from storage.buckets
    where id = 'avatars'
      and public
  ) then
    raise exception
      'The avatars bucket is already public; review public-access approval before applying this draft';
  end if;

  if exists (
    select 1
    from pg_policies
    where schemaname = 'storage'
      and tablename = 'objects'
      and cmd in ('SELECT', 'ALL')
      and 'public' = any(roles)
      and coalesce(qual, '') ilike '%avatars%'
  ) then
    raise exception
      'An existing public avatars Storage policy must be reviewed before applying this draft';
  end if;
end;
$$;

insert into storage.buckets (id, name, public)
values ('avatars', 'avatars', false)
on conflict (id) do nothing;

create policy eden_avatars_owner_read on storage.objects
  for select
  to authenticated
  using (
    bucket_id = 'avatars'
    and (storage.foldername(name))[1] = auth.uid()::text
  );

create policy eden_avatars_owner_insert on storage.objects
  for insert
  to authenticated
  with check (
    bucket_id = 'avatars'
    and (storage.foldername(name))[1] = auth.uid()::text
  );

create policy eden_avatars_owner_update on storage.objects
  for update
  to authenticated
  using (
    bucket_id = 'avatars'
    and (storage.foldername(name))[1] = auth.uid()::text
  )
  with check (
    bucket_id = 'avatars'
    and (storage.foldername(name))[1] = auth.uid()::text
  );

create policy eden_avatars_owner_delete on storage.objects
  for delete
  to authenticated
  using (
    bucket_id = 'avatars'
    and (storage.foldername(name))[1] = auth.uid()::text
  );
