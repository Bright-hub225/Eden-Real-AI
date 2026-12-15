create or replace function public.replace_eden_ai_message_turn(
  p_user_id uuid,
  p_conversation_id uuid,
  p_user_sequence_number bigint,
  p_question text,
  p_answer text,
  p_mode text,
  p_model text
)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  user_message_id uuid;
  assistant_message_id uuid;
  matching_user_messages integer;
  matching_assistant_messages integer;
begin
  if not exists (
    select 1
    from public.ai_conversations
    where id = p_conversation_id
      and user_id = p_user_id
  ) then
    raise exception 'Conversation not found';
  end if;

  select count(*), (array_agg(id))[1]
  into matching_user_messages, user_message_id
  from public.ai_messages
  where conversation_id = p_conversation_id
    and user_id = p_user_id
    and role = 'user'
    and sequence_number = p_user_sequence_number;

  select count(*), (array_agg(id))[1]
  into matching_assistant_messages, assistant_message_id
  from public.ai_messages
  where conversation_id = p_conversation_id
    and user_id = p_user_id
    and role = 'assistant'
    and sequence_number = p_user_sequence_number + 1;

  if matching_user_messages <> 1 or matching_assistant_messages <> 1 then
    raise exception 'The selected conversation turn could not be uniquely identified';
  end if;

  update public.ai_messages
  set content = p_question,
      metadata = jsonb_build_object('mode', p_mode)
  where id = user_message_id;

  update public.ai_messages
  set content = p_answer,
      metadata = jsonb_build_object('model', p_model)
  where id = assistant_message_id;

  update public.ai_conversations
  set title = case
        when p_user_sequence_number = 1 then left(p_question, 80)
        else title
      end,
      updated_at = now()
  where id = p_conversation_id
    and user_id = p_user_id;
end;
$$;

revoke all on function public.replace_eden_ai_message_turn(
  uuid,
  uuid,
  bigint,
  text,
  text,
  text,
  text
) from public, anon, authenticated;

grant execute on function public.replace_eden_ai_message_turn(
  uuid,
  uuid,
  bigint,
  text,
  text,
  text,
  text
) to service_role;
