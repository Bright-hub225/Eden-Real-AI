alter table public.ai_messages
  add column if not exists sequence_number bigint;

with ordered_messages as (
  select
    id,
    row_number() over (
      partition by conversation_id
      order by created_at asc, id asc
    ) as sequence_number
  from public.ai_messages
  where not exists (
    select 1
    from public.ai_messages as sequenced
    where sequenced.conversation_id = ai_messages.conversation_id
      and sequenced.sequence_number is not null
  )
)
update public.ai_messages as messages
set sequence_number = ordered_messages.sequence_number
from ordered_messages
where messages.id = ordered_messages.id
  and messages.sequence_number is null;

create index if not exists idx_ai_messages_conversation_sequence
  on public.ai_messages (conversation_id, sequence_number, created_at);
