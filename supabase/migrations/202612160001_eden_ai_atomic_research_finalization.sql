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
set search_path = pg_catalog, public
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
    or jsonb_typeof(p_state) is distinct from 'object'
    or p_state->>'id' is distinct from p_session_id::text
    or p_state->>'status' is distinct from 'completed'
    or jsonb_typeof(p_items) is distinct from 'array'
  then
    raise exception 'Research finalization request is invalid'
      using errcode = '22023';
  end if;

  select s.status, s.investigation_revision, s.investigation_state
    into current_status, current_revision, current_state
  from public.research_sessions s
  where s.id = p_session_id
    and s.user_id = p_user_id
    and (
      s.conversation_id is null
      or exists (
        select 1
        from public.ai_conversations c
        where c.id = s.conversation_id
          and c.user_id = p_user_id
      )
    )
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

comment on function public.finalize_eden_ai_research(
  uuid, uuid, bigint, jsonb, jsonb
) is 'Atomically persist the final investigation checkpoint and complete its Research session.';

revoke all on function public.finalize_eden_ai_research(
  uuid, uuid, bigint, jsonb, jsonb
) from public, anon, authenticated;
grant execute on function public.finalize_eden_ai_research(
  uuid, uuid, bigint, jsonb, jsonb
) to service_role;
