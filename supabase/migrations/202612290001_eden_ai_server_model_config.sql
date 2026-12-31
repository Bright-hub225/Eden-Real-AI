create table if not exists public.eden_ai_model_config (
  mode text primary key check (mode in ('ask', 'study', 'research', 'compare')),
  model text not null check (
    length(btrim(model)) between 1 and 200
    and model ~ '^[A-Za-z0-9][A-Za-z0-9._-]*/[A-Za-z0-9][A-Za-z0-9._:/-]*$'
    and model !~* '^nvidia/nemotron-'
  ),
  enabled boolean not null default true,
  version integer not null default 1 check (version > 0),
  updated_at timestamptz not null default now(),
  updated_by uuid references public.profiles(id) on delete set null
);

create table if not exists public.eden_ai_model_config_audit (
  id bigint generated always as identity primary key,
  mode text not null check (mode in ('ask', 'study', 'research', 'compare')),
  version integer not null check (version > 0),
  action text not null check (action in ('update', 'disable', 'rollback')),
  actor_id uuid not null references public.profiles(id) on delete restrict,
  old_config jsonb,
  new_config jsonb not null check (jsonb_typeof(new_config) = 'object'),
  changed_at timestamptz not null default now(),
  unique (mode, version)
);

alter table public.eden_ai_model_config enable row level security;
alter table public.eden_ai_model_config_audit enable row level security;

revoke all on table public.eden_ai_model_config
  from public, anon, authenticated, service_role;
revoke all on table public.eden_ai_model_config_audit
  from public, anon, authenticated, service_role;
grant select on table public.eden_ai_model_config,
  public.eden_ai_model_config_audit to service_role;

create or replace function public.apply_eden_ai_model_config(
  p_mode text,
  p_expected_version integer,
  p_model text,
  p_enabled boolean,
  p_actor_id uuid,
  p_action text
)
returns setof public.eden_ai_model_config
language plpgsql
security definer
set search_path = pg_catalog, public, auth
as $$
declare
  current_row public.eden_ai_model_config%rowtype;
  updated_row public.eden_ai_model_config%rowtype;
  current_version integer := 0;
  next_version integer;
  old_snapshot jsonb;
begin
  if p_mode is null
      or p_expected_version is null
      or p_model is null
      or p_enabled is null
      or p_actor_id is null
      or p_action is null then
    raise exception 'invalid_model_configuration_update';
  end if;

  if not exists (
    select 1
    from public.profiles
    where id = p_actor_id
      and role = 'admin'
  ) then
    raise exception 'administrator_required';
  end if;

  if p_mode not in ('ask', 'study', 'research', 'compare')
      or p_expected_version < 0
      or p_action not in ('update', 'disable', 'rollback') then
    raise exception 'invalid_model_configuration_update';
  end if;

  perform pg_advisory_xact_lock(
    hashtextextended('eden_ai_model_config:' || p_mode, 0)
  );

  select *
  into current_row
  from public.eden_ai_model_config
  where mode = p_mode
  for update;

  if found then
    current_version := current_row.version;
    old_snapshot := to_jsonb(current_row);
  end if;
  if current_version <> p_expected_version then
    raise exception 'eden_ai_model_config_version_conflict';
  end if;

  next_version := current_version + 1;
  insert into public.eden_ai_model_config (
    mode,
    model,
    enabled,
    version,
    updated_at,
    updated_by
  )
  values (
    p_mode,
    p_model,
    p_enabled,
    next_version,
    now(),
    p_actor_id
  )
  on conflict (mode) do update
    set model = excluded.model,
        enabled = excluded.enabled,
        version = excluded.version,
        updated_at = excluded.updated_at,
        updated_by = excluded.updated_by
  returning * into updated_row;

  insert into public.eden_ai_model_config_audit (
    mode,
    version,
    action,
    actor_id,
    old_config,
    new_config
  )
  values (
    p_mode,
    next_version,
    p_action,
    p_actor_id,
    old_snapshot,
    to_jsonb(updated_row)
  );

  return next updated_row;
end;
$$;

revoke all on function public.apply_eden_ai_model_config(
  text, integer, text, boolean, uuid, text
) from public, anon, authenticated;
grant execute on function public.apply_eden_ai_model_config(
  text, integer, text, boolean, uuid, text
) to service_role;
