do $$
declare
  has_legacy boolean;
  has_canonical boolean;
  legacy_type text;
  canonical_type text;
  has_conflicts boolean;
begin
  if to_regclass('public.ai_conversations') is null then
    raise exception 'Required table public.ai_conversations does not exist';
  end if;

  lock table public.ai_conversations in access exclusive mode;

  select exists (
    select 1
    from information_schema.columns
    where table_schema = 'public'
      and table_name = 'ai_conversations'
      and column_name = 'incognito'
  ) into has_legacy;

  select exists (
    select 1
    from information_schema.columns
    where table_schema = 'public'
      and table_name = 'ai_conversations'
      and column_name = 'is_incognito'
  ) into has_canonical;

  if has_legacy then
    select data_type into legacy_type
    from information_schema.columns
    where table_schema = 'public'
      and table_name = 'ai_conversations'
      and column_name = 'incognito';

    if legacy_type <> 'boolean' then
      raise exception 'public.ai_conversations.incognito must be boolean, found %', legacy_type;
    end if;
  end if;

  if has_canonical then
    select data_type into canonical_type
    from information_schema.columns
    where table_schema = 'public'
      and table_name = 'ai_conversations'
      and column_name = 'is_incognito';

    if canonical_type <> 'boolean' then
      raise exception 'public.ai_conversations.is_incognito must be boolean, found %', canonical_type;
    end if;
  end if;

  if has_legacy and has_canonical then
    execute
      'select exists (
         select 1
         from public.ai_conversations
         where incognito is distinct from is_incognito
       )'
      into has_conflicts;

    if has_conflicts then
      raise exception 'Conflicting values found in public.ai_conversations.incognito and is_incognito';
    end if;

    alter table public.ai_conversations drop column incognito;
  elsif has_legacy then
    alter table public.ai_conversations rename column incognito to is_incognito;
  elsif not has_canonical then
    alter table public.ai_conversations
      add column is_incognito boolean not null default false;
  end if;

  update public.ai_conversations
    set is_incognito = false
    where is_incognito is null;

  alter table public.ai_conversations
    alter column is_incognito set default false,
    alter column is_incognito set not null;
end;
$$;
