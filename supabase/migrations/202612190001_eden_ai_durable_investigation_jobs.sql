create table if not exists public.research_investigation_jobs (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  session_id uuid not null,
  status text not null check (status in ('queued', 'running', 'retry_wait', 'completed', 'failed', 'cancelled')),
  payload jsonb not null default '{}'::jsonb,
  worker_id text,
  lease_until timestamptz,
  attempt_count integer not null default 0 check (attempt_count >= 0),
  max_attempts integer not null default 5 check (max_attempts between 1 and 20),
  next_run_at timestamptz not null default now(),
  last_error text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint research_investigation_jobs_user_session_fkey
    foreign key (user_id, session_id)
    references public.research_sessions(user_id, id)
    on delete cascade
);

revoke all privileges on table public.research_investigation_jobs
  from public, anon, authenticated, service_role;

create unique index if not exists research_investigation_jobs_active_session_key
  on public.research_investigation_jobs (session_id)
  where status in ('queued', 'running', 'retry_wait');

create index if not exists research_investigation_jobs_claimable
  on public.research_investigation_jobs (status, next_run_at, lease_until);

alter table public.research_investigation_jobs enable row level security;

create or replace trigger research_investigation_jobs_updated_at
  before update on public.research_investigation_jobs
  for each row execute function public.set_updated_at();

create or replace function public.enqueue_eden_ai_investigation_job(
  p_user_id uuid,
  p_session_id uuid,
  p_payload jsonb
)
returns uuid
language plpgsql
security definer
set search_path = pg_catalog, public
as $$
declare
  job_id uuid;
begin
  if p_user_id is null
    or p_session_id is null
    or jsonb_typeof(p_payload) is distinct from 'object'
  then
    raise exception 'Investigation job request is invalid'
      using errcode = '22023';
  end if;

  if not exists (
    select 1
    from public.research_sessions s
    where s.id = p_session_id
      and s.user_id = p_user_id
      and s.status = 'active'
  ) then
    raise exception 'Investigation job access denied'
      using errcode = '42501';
  end if;

  select j.id
    into job_id
  from public.research_investigation_jobs j
  where j.user_id = p_user_id
    and j.session_id = p_session_id
    and j.status in ('queued', 'running', 'retry_wait')
  for update;

  if job_id is not null then
    update public.research_investigation_jobs
    set status = 'queued',
        payload = p_payload,
        worker_id = null,
        lease_until = null,
        next_run_at = now(),
        last_error = null,
        updated_at = now()
    where id = job_id;
  else
    insert into public.research_investigation_jobs (
      user_id,
      session_id,
      status,
      payload,
      worker_id,
      lease_until,
      attempt_count,
      next_run_at
    )
    values (
      p_user_id,
      p_session_id,
      'queued',
      p_payload,
      null,
      null,
      0,
      now()
    )
    returning id into job_id;
  end if;

  return job_id;
end;
$$;

create or replace function public.claim_eden_ai_investigation_job(
  p_worker_id text,
  p_lease_seconds integer
)
returns table (
  id uuid,
  user_id uuid,
  session_id uuid,
  payload jsonb,
  attempt_count integer,
  max_attempts integer
)
language plpgsql
security definer
set search_path = pg_catalog, public
as $$
declare
  candidate public.research_investigation_jobs;
begin
  if nullif(btrim(p_worker_id), '') is null
    or p_lease_seconds is null
    or p_lease_seconds < 10
    or p_lease_seconds > 3600
  then
    raise exception 'Investigation worker claim is invalid'
      using errcode = '22023';
  end if;

  update public.research_investigation_jobs j
  set status = 'failed',
      worker_id = null,
      lease_until = null,
      last_error = coalesce(
        nullif(btrim(j.last_error), ''),
        'Maximum investigation attempts exhausted'
      ),
      updated_at = now()
  where j.attempt_count >= j.max_attempts
    and (
      j.status in ('queued', 'retry_wait')
      or (
        j.status = 'running'
        and (j.lease_until is null or j.lease_until <= now())
      )
    );

  select j.*
    into candidate
  from public.research_investigation_jobs j
  where j.status in ('queued', 'retry_wait', 'running')
    and j.attempt_count < j.max_attempts
    and j.next_run_at <= now()
    and (j.lease_until is null or j.lease_until <= now())
  order by j.next_run_at, j.created_at
  for update skip locked
  limit 1;

  if candidate.id is null then
    return;
  end if;

  update public.research_investigation_jobs j
  set status = 'running',
      worker_id = p_worker_id,
      lease_until = now() + make_interval(secs => p_lease_seconds),
      attempt_count = j.attempt_count + 1,
      updated_at = now()
  where j.id = candidate.id
  returning j.* into candidate;

  return query
  select candidate.id,
         candidate.user_id,
         candidate.session_id,
         candidate.payload,
         candidate.attempt_count,
         candidate.max_attempts;
end;
$$;

create or replace function public.heartbeat_eden_ai_investigation_job(
  p_job_id uuid,
  p_worker_id text,
  p_lease_seconds integer
)
returns boolean
language plpgsql
security definer
set search_path = pg_catalog, public
as $$
begin
  update public.research_investigation_jobs
  set lease_until = now() + make_interval(secs => p_lease_seconds),
      updated_at = now()
  where id = p_job_id
    and worker_id = p_worker_id
    and status = 'running';
  return found;
end;
$$;

create or replace function public.complete_eden_ai_investigation_job(
  p_job_id uuid,
  p_worker_id text
)
returns boolean
language plpgsql
security definer
set search_path = pg_catalog, public
as $$
begin
  update public.research_investigation_jobs
  set status = 'completed',
      worker_id = null,
      lease_until = null,
      last_error = null,
      updated_at = now()
  where id = p_job_id
    and worker_id = p_worker_id
    and status = 'running';
  return found;
end;
$$;

create or replace function public.fail_eden_ai_investigation_job(
  p_job_id uuid,
  p_worker_id text,
  p_retry_at timestamptz,
  p_error text
)
returns boolean
language plpgsql
security definer
set search_path = pg_catalog, public
as $$
declare
  job record;
begin
  select *
    into job
  from public.research_investigation_jobs
  where id = p_job_id
    and worker_id = p_worker_id
    and status = 'running'
  for update;

  if not found then
    return false;
  end if;

  update public.research_investigation_jobs
  set status = case
        when p_retry_at is not null and job.attempt_count < job.max_attempts
          then 'retry_wait'
        else 'failed'
      end,
      next_run_at = coalesce(p_retry_at, now()),
      worker_id = null,
      lease_until = null,
      last_error = left(coalesce(p_error, 'Investigation worker failed'), 4000),
      updated_at = now()
  where id = p_job_id;
  return true;
end;
$$;

create or replace function public.cancel_eden_ai_investigation_job(
  p_user_id uuid,
  p_session_id uuid
)
returns boolean
language plpgsql
security definer
set search_path = pg_catalog, public
as $$
begin
  update public.research_investigation_jobs
  set status = 'cancelled',
      worker_id = null,
      lease_until = null,
      updated_at = now()
  where user_id = p_user_id
    and session_id = p_session_id
    and status in ('queued', 'running', 'retry_wait');
  return found;
end;
$$;

alter function public.enqueue_eden_ai_investigation_job(uuid, uuid, jsonb) owner to postgres;
alter function public.claim_eden_ai_investigation_job(text, integer) owner to postgres;
alter function public.heartbeat_eden_ai_investigation_job(uuid, text, integer) owner to postgres;
alter function public.complete_eden_ai_investigation_job(uuid, text) owner to postgres;
alter function public.fail_eden_ai_investigation_job(uuid, text, timestamptz, text) owner to postgres;
alter function public.cancel_eden_ai_investigation_job(uuid, uuid) owner to postgres;

revoke all on function public.enqueue_eden_ai_investigation_job(uuid, uuid, jsonb) from public, anon, authenticated;
revoke all on function public.claim_eden_ai_investigation_job(text, integer) from public, anon, authenticated;
revoke all on function public.heartbeat_eden_ai_investigation_job(uuid, text, integer) from public, anon, authenticated;
revoke all on function public.complete_eden_ai_investigation_job(uuid, text) from public, anon, authenticated;
revoke all on function public.fail_eden_ai_investigation_job(uuid, text, timestamptz, text) from public, anon, authenticated;
revoke all on function public.cancel_eden_ai_investigation_job(uuid, uuid) from public, anon, authenticated;

grant execute on function public.enqueue_eden_ai_investigation_job(uuid, uuid, jsonb) to service_role;
grant execute on function public.claim_eden_ai_investigation_job(text, integer) to service_role;
grant execute on function public.heartbeat_eden_ai_investigation_job(uuid, text, integer) to service_role;
grant execute on function public.complete_eden_ai_investigation_job(uuid, text) to service_role;
grant execute on function public.fail_eden_ai_investigation_job(uuid, text, timestamptz, text) to service_role;
grant execute on function public.cancel_eden_ai_investigation_job(uuid, uuid) to service_role;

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
set search_path = pg_catalog, public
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
        'contradiction',
        'synthesis'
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
