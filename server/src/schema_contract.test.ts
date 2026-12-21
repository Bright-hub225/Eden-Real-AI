import { readFileSync } from 'node:fs';
import { describe, expect, it } from 'vitest';

const coreMigration = readFileSync(
  new URL('../../supabase/migrations/202612180001_eden_production_reconciliation.sql', import.meta.url),
  'utf8',
);
const notificationCompatibilityMigration = readFileSync(
  new URL('../../supabase/migrations/202612210001_eden_notification_schema_compatibility.sql', import.meta.url),
  'utf8',
);
const avatarDraft = readFileSync(
  new URL('../../supabase/optional/eden_avatar_storage_private.sql', import.meta.url),
  'utf8',
);

describe('Supabase reconciliation migration contract', () => {
  it('keeps avatar storage outside the core migration and does not replace policies', () => {
    expect(coreMigration).not.toMatch(/storage\./i);
    expect(coreMigration).not.toMatch(/drop\s+policy/i);
    expect(coreMigration).not.toMatch(/create\s+policy\s+ai_conversations_owner/i);
    expect(avatarDraft).toMatch(/values\s*\('avatars',\s*'avatars',\s*false\)\s*on conflict\s*\(id\)\s*do nothing/i);
    expect(avatarDraft).not.toMatch(/avatars_public_read/i);
    expect(avatarDraft).not.toMatch(/set\s+public\s*=/i);
  });

  it('uses composite ownership foreign keys for folders and research records', () => {
    expect(coreMigration).toMatch(
      /foreign key\s*\(user_id,\s*folder_id\)\s*references public\.ai_folders\s*\(user_id,\s*id\)/i,
    );
    expect(coreMigration).toMatch(
      /foreign key\s*\(user_id,\s*conversation_id\)\s*references public\.ai_conversations\s*\(user_id,\s*id\)/i,
    );
    expect(coreMigration).toMatch(
      /foreign key\s*\(user_id,\s*session_id\)\s*references public\.research_sessions\s*\(user_id,\s*id\)/i,
    );
    expect(coreMigration.match(
      /foreign key\s*\(user_id,\s*session_id\)\s*references public\.research_sessions\s*\(user_id,\s*id\)/gi,
    )).toHaveLength(3);
    expect(coreMigration).toMatch(/research_events_user_session_fkey/i);
    expect(coreMigration).toMatch(/research_investigation_items_user_session_fkey/i);
    expect(coreMigration).toMatch(/research_session_items_user_session_fkey/i);
    expect(coreMigration).toMatch(/Existing research_session_items contain sessions owned by another user/i);
  });

  it('preserves legacy research when a conversation is deleted and retains message metadata', () => {
    expect(coreMigration).toMatch(
      /add constraint research_sessions_user_conversation_fkey[\s\S]*?on delete set null\s*\(conversation_id\)/i,
    );
    expect(coreMigration).toMatch(
      /set content = p_question,\s*metadata = coalesce\(metadata,\s*'\{\}'::jsonb\)\s*\|\|\s*jsonb_build_object\('mode',\s*p_mode\)/i,
    );
    expect(coreMigration).toMatch(
      /set content = p_answer,\s*metadata = coalesce\(metadata,\s*'\{\}'::jsonb\)\s*\|\|\s*jsonb_build_object\('model',\s*p_model\)/i,
    );
    expect(coreMigration.match(/p_expected_revision >= 9007199254740991/g)).toHaveLength(2);
    expect(coreMigration).not.toMatch(/\b(drop\s+table|drop\s+column|truncate|delete\s+from)\b/i);
  });

  it('keeps elevated RPCs restricted and validates research checkpoint input', () => {
    for (const routine of [
      'replace_eden_ai_message_turn',
      'save_eden_ai_investigation_checkpoint',
      'finalize_eden_ai_research',
    ]) {
      expect(coreMigration).toMatch(
        new RegExp(`create or replace function public\\.${routine}[\\s\\S]*?security definer[\\s\\S]*?set search_path = pg_catalog`, 'i'),
      );
      expect(coreMigration).toMatch(
        new RegExp(`revoke all on function public\\.${routine}[\\s\\S]*?from public, anon, authenticated`, 'i'),
      );
      expect(coreMigration).toMatch(
        new RegExp(`grant execute on function public\\.${routine}[\\s\\S]*?to service_role`, 'i'),
      );
    }

    expect(coreMigration).toMatch(/jsonb_typeof\(p_state\) is distinct from 'object'/i);
    expect(coreMigration).toMatch(/jsonb_typeof\(p_items\) is distinct from 'array'/i);
    expect(coreMigration).toMatch(/research_sessions_user_conversation_fkey/i);
  });

  it('authorizes broadcast admins and adds notifications without replacing publication members', () => {
    expect(coreMigration).toMatch(/if not public\.is_admin\(\) then/i);
    expect(coreMigration).toMatch(/insert into public\.notifications\s*\([\s\S]*?\btype\b/i);
    expect(coreMigration).toMatch(/from public, anon, service_role/i);
    expect(coreMigration).toMatch(/to authenticated/i);
    expect(coreMigration).toMatch(/alter publication supabase_realtime add table public\.notifications/i);
  });

  it('broadcasts across both supported notification type column names', () => {
    expect(notificationCompatibilityMigration).toMatch(
      /column_name = 'type'[\s\S]*?column_name = 'notification_type'/i,
    );
    expect(notificationCompatibilityMigration).toMatch(
      /execute format\([\s\S]*%I[\s\S]*using btrim\(p_title\), btrim\(p_message\)/i,
    );
    expect(notificationCompatibilityMigration).toMatch(
      /revoke all on function public\.admin_broadcast_notification[\s\S]*from public, anon, service_role/i,
    );
    expect(notificationCompatibilityMigration).toMatch(
      /grant execute on function public\.admin_broadcast_notification[\s\S]*to authenticated/i,
    );
  });

  it('maps signup display metadata without accepting privileged role metadata', () => {
    const handler = coreMigration.match(
      /create or replace function public\.handle_new_user\(\)([\s\S]*?)\$\$;/i,
    )?.[1];
    expect(handler).toBeDefined();
    expect(handler).toMatch(/raw_user_meta_data\s*->>\s*'display_name'/i);
    expect(handler).not.toMatch(/raw_user_meta_data\s*->>\s*'(role|is_active|account_status)'/i);
    expect(handler).not.toMatch(/insert into public\.profiles\s*\([^)]*\b(role|is_active|account_status)\b/i);
  });
});
