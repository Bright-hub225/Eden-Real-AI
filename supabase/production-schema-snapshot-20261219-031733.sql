


SET statement_timeout = 0;
SET lock_timeout = 0;
SET idle_in_transaction_session_timeout = 0;
SET client_encoding = 'UTF8';
SET standard_conforming_strings = on;
SELECT pg_catalog.set_config('search_path', '', false);
SET check_function_bodies = false;
SET xmloption = content;
SET client_min_messages = warning;
SET row_security = off;


CREATE SCHEMA IF NOT EXISTS "extensions";


ALTER SCHEMA "extensions" OWNER TO "postgres";


CREATE SCHEMA IF NOT EXISTS "public";


ALTER SCHEMA "public" OWNER TO "pg_database_owner";


COMMENT ON SCHEMA "public" IS 'standard public schema';



CREATE TYPE "public"."ai_message_role" AS ENUM (
    'user',
    'assistant',
    'system'
);


ALTER TYPE "public"."ai_message_role" OWNER TO "postgres";


CREATE TYPE "public"."app_role" AS ENUM (
    'customer',
    'admin',
    'researcher'
);


ALTER TYPE "public"."app_role" OWNER TO "postgres";


CREATE TYPE "public"."conversation_status" AS ENUM (
    'active',
    'archived',
    'deleted'
);


ALTER TYPE "public"."conversation_status" OWNER TO "postgres";


CREATE TYPE "public"."notification_type" AS ENUM (
    'system',
    'daily_verse',
    'reading',
    'study',
    'research',
    'ai',
    'security',
    'account',
    'announcement'
);


ALTER TYPE "public"."notification_type" OWNER TO "postgres";


CREATE TYPE "public"."research_session_status" AS ENUM (
    'active',
    'completed',
    'archived'
);


ALTER TYPE "public"."research_session_status" OWNER TO "postgres";


CREATE TYPE "public"."sync_status" AS ENUM (
    'pending',
    'synced',
    'failed',
    'conflict'
);


ALTER TYPE "public"."sync_status" OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "extensions"."grant_pg_cron_access"() RETURNS "event_trigger"
    LANGUAGE "plpgsql"
    SET "search_path" TO 'pg_catalog', 'pg_temp'
    AS $$
BEGIN
  IF EXISTS (
    SELECT
    FROM pg_event_trigger_ddl_commands() AS ev
    JOIN pg_extension AS ext
    ON ev.objid = ext.oid
    WHERE ext.extname = 'pg_cron'
  )
  THEN
    grant usage on schema cron to postgres with grant option;

    alter default privileges in schema cron grant all on tables to postgres with grant option;
    alter default privileges in schema cron grant all on functions to postgres with grant option;
    alter default privileges in schema cron grant all on sequences to postgres with grant option;

    alter default privileges for user supabase_admin in schema cron grant all
        on sequences to postgres with grant option;
    alter default privileges for user supabase_admin in schema cron grant all
        on tables to postgres with grant option;
    alter default privileges for user supabase_admin in schema cron grant all
        on functions to postgres with grant option;

    grant all privileges on all tables in schema cron to postgres with grant option;
    revoke all on table cron.job from postgres;
    grant select on table cron.job to postgres with grant option;
    revoke trigger on cron.job_run_details from postgres;
  END IF;
END;
$$;


ALTER FUNCTION "extensions"."grant_pg_cron_access"() OWNER TO "supabase_admin";


COMMENT ON FUNCTION "extensions"."grant_pg_cron_access"() IS 'Grants access to pg_cron';



CREATE OR REPLACE FUNCTION "extensions"."grant_pg_graphql_access"() RETURNS "event_trigger"
    LANGUAGE "plpgsql"
    SET "search_path" TO 'pg_catalog', 'pg_temp'
    AS $_$
begin
    if not exists (
        select 1
        from pg_catalog.pg_event_trigger_ddl_commands() ev
        join pg_catalog.pg_extension e on ev.objid = e.oid
        where e.extname = 'pg_graphql'
    ) then
        return;
    end if;

    drop function if exists graphql_public.graphql;
    create or replace function graphql_public.graphql(
        "operationName" text default null,
        query text default null,
        variables jsonb default null,
        extensions jsonb default null
    )
        returns jsonb
        language sql
    as $$
        select graphql.resolve(
            query := query,
            variables := coalesce(variables, '{}'),
            "operationName" := "operationName",
            extensions := extensions
        );
    $$;

    -- Attach the wrapper to the extension so DROP EXTENSION cascades to it,
    -- which in turn triggers set_graphql_placeholder to reinstall the "not enabled" stub.
    alter extension pg_graphql add function graphql_public.graphql(text, text, jsonb, jsonb);

    grant usage on schema graphql to postgres, anon, authenticated, service_role;
    grant execute on function graphql.resolve to postgres, anon, authenticated, service_role;
    grant usage on schema graphql to postgres with grant option;
    grant usage on schema graphql_public to postgres with grant option;
end;
$_$;


ALTER FUNCTION "extensions"."grant_pg_graphql_access"() OWNER TO "supabase_admin";


COMMENT ON FUNCTION "extensions"."grant_pg_graphql_access"() IS 'Grants access to pg_graphql';



CREATE OR REPLACE FUNCTION "extensions"."grant_pg_net_access"() RETURNS "event_trigger"
    LANGUAGE "plpgsql"
    SET "search_path" TO 'pg_catalog', 'pg_temp'
    AS $$
BEGIN
  IF EXISTS (
    SELECT 1
    FROM pg_event_trigger_ddl_commands() AS ev
    JOIN pg_extension AS ext
    ON ev.objid = ext.oid
    WHERE ext.extname = 'pg_net'
  )
  THEN
    IF NOT EXISTS (
      SELECT 1
      FROM pg_roles
      WHERE rolname = 'supabase_functions_admin'
    )
    THEN
      CREATE USER supabase_functions_admin NOINHERIT CREATEROLE LOGIN NOREPLICATION;
    END IF;

    GRANT USAGE ON SCHEMA net TO supabase_functions_admin, postgres, anon, authenticated, service_role;

    IF EXISTS (
      SELECT FROM pg_extension
      WHERE extname = 'pg_net'
      -- all versions in use on existing projects as of 2025-02-20
      -- version 0.12.0 onwards don't need these applied
      AND extversion IN ('0.2', '0.6', '0.7', '0.7.1', '0.8.0', '0.10.0', '0.11.0')
    ) THEN
      ALTER function net.http_get(url text, params jsonb, headers jsonb, timeout_milliseconds integer) SECURITY DEFINER;
      ALTER function net.http_post(url text, body jsonb, params jsonb, headers jsonb, timeout_milliseconds integer) SECURITY DEFINER;

      ALTER function net.http_get(url text, params jsonb, headers jsonb, timeout_milliseconds integer) SET search_path = net;
      ALTER function net.http_post(url text, body jsonb, params jsonb, headers jsonb, timeout_milliseconds integer) SET search_path = net;

      REVOKE ALL ON FUNCTION net.http_get(url text, params jsonb, headers jsonb, timeout_milliseconds integer) FROM PUBLIC;
      REVOKE ALL ON FUNCTION net.http_post(url text, body jsonb, params jsonb, headers jsonb, timeout_milliseconds integer) FROM PUBLIC;

      GRANT EXECUTE ON FUNCTION net.http_get(url text, params jsonb, headers jsonb, timeout_milliseconds integer) TO supabase_functions_admin, postgres, anon, authenticated, service_role;
      GRANT EXECUTE ON FUNCTION net.http_post(url text, body jsonb, params jsonb, headers jsonb, timeout_milliseconds integer) TO supabase_functions_admin, postgres, anon, authenticated, service_role;
    END IF;
  END IF;
END;
$$;


ALTER FUNCTION "extensions"."grant_pg_net_access"() OWNER TO "supabase_admin";


COMMENT ON FUNCTION "extensions"."grant_pg_net_access"() IS 'Grants access to pg_net';



CREATE OR REPLACE FUNCTION "extensions"."pgrst_ddl_watch"() RETURNS "event_trigger"
    LANGUAGE "plpgsql"
    SET "search_path" TO 'pg_catalog', 'pg_temp'
    AS $$
DECLARE
  cmd record;
  obj_schema text;
BEGIN
  FOR cmd IN SELECT * FROM pg_event_trigger_ddl_commands()
  LOOP
    -- triggers and rules have no schema of their own (schema_name is NULL),
    -- so use the schema of the table they belong to
    obj_schema := CASE
      WHEN cmd.object_type IN ('trigger', 'rule')
        THEN (pg_identify_object_as_address(cmd.classid, cmd.objid, cmd.objsubid)).object_names[1]
      ELSE cmd.schema_name
    END;

    IF cmd.command_tag IN (
      'CREATE SCHEMA', 'ALTER SCHEMA'
    , 'CREATE TABLE', 'CREATE TABLE AS', 'SELECT INTO', 'ALTER TABLE'
    , 'CREATE FOREIGN TABLE', 'ALTER FOREIGN TABLE'
    , 'CREATE VIEW', 'ALTER VIEW'
    , 'CREATE MATERIALIZED VIEW', 'ALTER MATERIALIZED VIEW'
    , 'CREATE FUNCTION', 'ALTER FUNCTION'
    , 'CREATE TRIGGER'
    , 'CREATE TYPE', 'ALTER TYPE'
    , 'CREATE RULE'
    , 'COMMENT'
    )
    -- don't notify in case of CREATE TEMP table or other objects created on pg_temp
    -- also exclude any objects inside Supabase schemas
    AND COALESCE(obj_schema, '') NOT IN ('pg_temp', 'auth', 'realtime', '_realtime', 'storage')
    THEN
      NOTIFY pgrst, 'reload schema';
    END IF;
  END LOOP;
END; $$;


ALTER FUNCTION "extensions"."pgrst_ddl_watch"() OWNER TO "supabase_admin";


CREATE OR REPLACE FUNCTION "extensions"."pgrst_drop_watch"() RETURNS "event_trigger"
    LANGUAGE "plpgsql"
    SET "search_path" TO 'pg_catalog', 'pg_temp'
    AS $$
DECLARE
  obj record;
  obj_schema text;
BEGIN
  FOR obj IN SELECT * FROM pg_event_trigger_dropped_objects()
  LOOP
    -- triggers and rules have no schema of their own (schema_name is NULL),
    -- so use the schema of the table they belonged to
    obj_schema := CASE
      WHEN obj.object_type IN ('trigger', 'rule') THEN obj.address_names[1]
      ELSE obj.schema_name
    END;

    IF obj.object_type IN (
      'schema'
    , 'table'
    , 'foreign table'
    , 'view'
    , 'materialized view'
    , 'function'
    , 'trigger'
    , 'type'
    , 'rule'
    )
    AND obj.is_temporary IS false -- no pg_temp objects
    -- also exclude any objects inside Supabase schemas
    AND COALESCE(obj_schema, '') NOT IN ('pg_temp', 'auth', 'realtime', '_realtime', 'storage')
    THEN
      NOTIFY pgrst, 'reload schema';
    END IF;
  END LOOP;
END; $$;


ALTER FUNCTION "extensions"."pgrst_drop_watch"() OWNER TO "supabase_admin";


CREATE OR REPLACE FUNCTION "extensions"."set_graphql_placeholder"() RETURNS "event_trigger"
    LANGUAGE "plpgsql"
    SET "search_path" TO 'pg_catalog', 'pg_temp'
    AS $_$
    DECLARE
    graphql_is_dropped bool;
    BEGIN
    graphql_is_dropped = (
        SELECT ev.schema_name = 'graphql_public'
        FROM pg_event_trigger_dropped_objects() AS ev
        WHERE ev.schema_name = 'graphql_public'
    );

    IF graphql_is_dropped
    THEN
        create or replace function graphql_public.graphql(
            "operationName" text default null,
            query text default null,
            variables jsonb default null,
            extensions jsonb default null
        )
            returns jsonb
            language plpgsql
            set search_path to ''
        as $$
            DECLARE
                server_version float;
            BEGIN
                server_version = (SELECT (SPLIT_PART((select version()), ' ', 2))::float);

                IF server_version >= 14 THEN
                    RETURN jsonb_build_object(
                        'errors', jsonb_build_array(
                            jsonb_build_object(
                                'message', 'pg_graphql extension is not enabled.'
                            )
                        )
                    );
                ELSE
                    RETURN jsonb_build_object(
                        'errors', jsonb_build_array(
                            jsonb_build_object(
                                'message', 'pg_graphql is only available on projects running Postgres 14 onwards.'
                            )
                        )
                    );
                END IF;
            END;
        $$;
    END IF;

    END;
$_$;


ALTER FUNCTION "extensions"."set_graphql_placeholder"() OWNER TO "supabase_admin";


COMMENT ON FUNCTION "extensions"."set_graphql_placeholder"() IS 'Reintroduces placeholder function for graphql_public.graphql';



CREATE OR REPLACE FUNCTION "public"."handle_new_user"() RETURNS "trigger"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
BEGIN

    INSERT INTO public.profiles (
        id,
        email,
        full_name,
        phone,
        country
    )
    VALUES (
        NEW.id,
        NEW.email,
        NEW.raw_user_meta_data ->> 'full_name',
        NEW.raw_user_meta_data ->> 'phone',
        NEW.raw_user_meta_data ->> 'country'
    )
    ON CONFLICT (id)
    DO UPDATE SET
        email = EXCLUDED.email,
        full_name = COALESCE(
            public.profiles.full_name,
            EXCLUDED.full_name
        ),
        phone = COALESCE(
            public.profiles.phone,
            EXCLUDED.phone
        ),
        country = COALESCE(
            public.profiles.country,
            EXCLUDED.country
        ),
        updated_at = now();

    RETURN NEW;

END;
$$;


ALTER FUNCTION "public"."handle_new_user"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."is_admin"() RETURNS boolean
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO ''
    AS $$
  select exists (
    select 1
    from public.profiles
    where id = auth.uid()
      and role::text = 'admin'
  );
$$;


ALTER FUNCTION "public"."is_admin"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."prevent_role_escalation"() RETURNS "trigger"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
BEGIN

    IF OLD.role IS DISTINCT FROM NEW.role
       AND NOT public.is_admin() THEN

        RAISE EXCEPTION
            'Only an administrator can change account roles';

    END IF;

    IF OLD.is_active IS DISTINCT FROM NEW.is_active
       AND NOT public.is_admin() THEN

        RAISE EXCEPTION
            'Only an administrator can change account activation status';

    END IF;

    RETURN NEW;

END;
$$;


ALTER FUNCTION "public"."prevent_role_escalation"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."set_updated_at"() RETURNS "trigger"
    LANGUAGE "plpgsql"
    AS $$
BEGIN
    NEW.updated_at = now();
    RETURN NEW;
END;
$$;


ALTER FUNCTION "public"."set_updated_at"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."sync_profile_email"() RETURNS "trigger"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
BEGIN

    UPDATE public.profiles
    SET
        email = NEW.email,
        updated_at = now()
    WHERE id = NEW.id;

    RETURN NEW;

END;
$$;


ALTER FUNCTION "public"."sync_profile_email"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."write_admin_audit_log"("p_action" "text", "p_target_table" "text" DEFAULT NULL::"text", "p_target_id" "text" DEFAULT NULL::"text", "p_metadata" "jsonb" DEFAULT '{}'::"jsonb") RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
begin

    if not is_admin() then
        raise exception 'Administrator privileges required';
    end if;

    insert into public.admin_audit_log (
        admin_user_id,
        action,
        target_table,
        target_id,
        metadata
    )
    values (
        auth.uid(),
        p_action,
        p_target_table,
        p_target_id,
        p_metadata
    );

end;
$$;


ALTER FUNCTION "public"."write_admin_audit_log"("p_action" "text", "p_target_table" "text", "p_target_id" "text", "p_metadata" "jsonb") OWNER TO "postgres";

SET default_tablespace = '';

SET default_table_access_method = "heap";


CREATE TABLE IF NOT EXISTS "public"."user_activity" (
    "id" bigint NOT NULL,
    "user_id" "uuid",
    "event_type" "text" NOT NULL,
    "reference" "text",
    "screen" "text",
    "metadata" "jsonb" DEFAULT '{}'::"jsonb" NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL
);


ALTER TABLE "public"."user_activity" OWNER TO "postgres";


CREATE OR REPLACE VIEW "public"."admin_activity_statistics" WITH ("security_invoker"='true') AS
 SELECT "count"(*) AS "total_events",
    "count"(*) FILTER (WHERE ("created_at" >= ("now"() - '24:00:00'::interval))) AS "events_24h",
    "count"(*) FILTER (WHERE ("created_at" >= ("now"() - '7 days'::interval))) AS "events_7d",
    "count"(*) FILTER (WHERE ("created_at" >= ("now"() - '30 days'::interval))) AS "events_30d"
   FROM "public"."user_activity";


ALTER VIEW "public"."admin_activity_statistics" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."ai_citations" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "message_id" "uuid" NOT NULL,
    "conversation_id" "uuid" NOT NULL,
    "user_id" "uuid" NOT NULL,
    "citation_type" "text" NOT NULL,
    "reference" "text" NOT NULL,
    "source" "text",
    "source_type" "text",
    "start_offset" integer,
    "end_offset" integer,
    "metadata" "jsonb" DEFAULT '{}'::"jsonb" NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL
);


ALTER TABLE "public"."ai_citations" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."ai_context_items" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "conversation_id" "uuid" NOT NULL,
    "message_id" "uuid",
    "user_id" "uuid" NOT NULL,
    "context_type" "text" NOT NULL,
    "reference" "text",
    "title" "text",
    "content" "text" NOT NULL,
    "provenance_type" "text",
    "provenance_source" "text",
    "source_identifier" "text",
    "confidence" numeric(5,4),
    "metadata" "jsonb" DEFAULT '{}'::"jsonb" NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL
);


ALTER TABLE "public"."ai_context_items" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."ai_conversations" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "user_id" "uuid" NOT NULL,
    "title" "text" DEFAULT 'New Eden AI Study'::"text" NOT NULL,
    "mode" "text" DEFAULT 'ask'::"text" NOT NULL,
    "status" "public"."conversation_status" DEFAULT 'active'::"public"."conversation_status" NOT NULL,
    "is_incognito" boolean DEFAULT false NOT NULL,
    "model_name" "text",
    "message_count" integer DEFAULT 0 NOT NULL,
    "last_message_preview" "text",
    "metadata" "jsonb" DEFAULT '{}'::"jsonb" NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "archived_at" timestamp with time zone
);


ALTER TABLE "public"."ai_conversations" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."ai_messages" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "conversation_id" "uuid" NOT NULL,
    "user_id" "uuid" NOT NULL,
    "role" "public"."ai_message_role" NOT NULL,
    "content" "text" NOT NULL,
    "sequence_number" integer NOT NULL,
    "mode" "text",
    "is_incognito" boolean DEFAULT false NOT NULL,
    "metadata" "jsonb" DEFAULT '{}'::"jsonb" NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL
);


ALTER TABLE "public"."ai_messages" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."research_questions" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "user_id" "uuid" NOT NULL,
    "question" "text" NOT NULL,
    "normalized_question" "text",
    "conversation_id" "uuid",
    "research_session_id" "uuid",
    "status" "text" DEFAULT 'saved'::"text" NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL
);


ALTER TABLE "public"."research_questions" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."research_sessions" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "user_id" "uuid" NOT NULL,
    "title" "text" NOT NULL,
    "description" "text",
    "status" "public"."research_session_status" DEFAULT 'active'::"public"."research_session_status" NOT NULL,
    "research_question" "text",
    "metadata" "jsonb" DEFAULT '{}'::"jsonb" NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "completed_at" timestamp with time zone
);


ALTER TABLE "public"."research_sessions" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."saved_insights" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "user_id" "uuid" NOT NULL,
    "title" "text" NOT NULL,
    "content" "text" NOT NULL,
    "conversation_id" "uuid",
    "message_id" "uuid",
    "research_session_id" "uuid",
    "scripture_references" "text"[] DEFAULT '{}'::"text"[] NOT NULL,
    "metadata" "jsonb" DEFAULT '{}'::"jsonb" NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL
);


ALTER TABLE "public"."saved_insights" OWNER TO "postgres";


CREATE OR REPLACE VIEW "public"."admin_ai_statistics" WITH ("security_invoker"='true') AS
 SELECT ( SELECT "count"(*) AS "count"
           FROM "public"."ai_conversations") AS "total_conversations",
    ( SELECT "count"(*) AS "count"
           FROM "public"."ai_messages"
          WHERE ("ai_messages"."role" = 'user'::"public"."ai_message_role")) AS "total_ai_questions",
    ( SELECT "count"(*) AS "count"
           FROM "public"."ai_messages"
          WHERE ("ai_messages"."role" = 'assistant'::"public"."ai_message_role")) AS "total_ai_responses",
    ( SELECT "count"(*) AS "count"
           FROM "public"."ai_citations") AS "total_citations",
    ( SELECT "count"(*) AS "count"
           FROM "public"."ai_context_items") AS "total_context_items",
    ( SELECT "count"(*) AS "count"
           FROM "public"."saved_insights") AS "total_saved_insights",
    ( SELECT "count"(*) AS "count"
           FROM "public"."research_sessions") AS "total_research_sessions",
    ( SELECT "count"(*) AS "count"
           FROM "public"."research_questions") AS "total_research_questions";


ALTER VIEW "public"."admin_ai_statistics" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."ai_usage_events" (
    "id" bigint NOT NULL,
    "user_id" "uuid",
    "conversation_id" "uuid",
    "event_type" "text" NOT NULL,
    "model_name" "text",
    "input_tokens" integer,
    "output_tokens" integer,
    "total_tokens" integer,
    "latency_ms" integer,
    "success" boolean DEFAULT true NOT NULL,
    "error_code" "text",
    "metadata" "jsonb" DEFAULT '{}'::"jsonb" NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL
);


ALTER TABLE "public"."ai_usage_events" OWNER TO "postgres";


CREATE OR REPLACE VIEW "public"."admin_ai_usage_statistics" WITH ("security_invoker"='true') AS
 SELECT "count"(*) AS "total_usage_events",
    "count"(*) FILTER (WHERE ("created_at" >= ("now"() - '24:00:00'::interval))) AS "usage_24h",
    "count"(*) FILTER (WHERE ("created_at" >= ("now"() - '7 days'::interval))) AS "usage_7d",
    "count"(*) FILTER (WHERE ("created_at" >= ("now"() - '30 days'::interval))) AS "usage_30d"
   FROM "public"."ai_usage_events";


ALTER VIEW "public"."admin_ai_usage_statistics" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."admin_audit_log" (
    "id" bigint NOT NULL,
    "admin_user_id" "uuid",
    "action" "text" NOT NULL,
    "target_user_id" "uuid",
    "target_table" "text",
    "target_record_id" "text",
    "description" "text",
    "metadata" "jsonb" DEFAULT '{}'::"jsonb" NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL
);


ALTER TABLE "public"."admin_audit_log" OWNER TO "postgres";


ALTER TABLE "public"."admin_audit_log" ALTER COLUMN "id" ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME "public"."admin_audit_log_id_seq"
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);



CREATE TABLE IF NOT EXISTS "public"."notifications" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "user_id" "uuid",
    "type" "public"."notification_type" DEFAULT 'system'::"public"."notification_type" NOT NULL,
    "title" "text" NOT NULL,
    "message" "text" NOT NULL,
    "action_type" "text",
    "action_payload" "jsonb",
    "is_read" boolean DEFAULT false NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "read_at" timestamp with time zone,
    "expires_at" timestamp with time zone
);


ALTER TABLE "public"."notifications" OWNER TO "postgres";


CREATE OR REPLACE VIEW "public"."admin_notification_statistics" WITH ("security_invoker"='true') AS
 SELECT "count"(*) AS "total_notifications",
    "count"(*) FILTER (WHERE ("is_read" = false)) AS "unread_notifications",
    "count"(*) FILTER (WHERE ("created_at" >= ("now"() - '24:00:00'::interval))) AS "notifications_24h",
    "count"(*) FILTER (WHERE ("type" = 'announcement'::"public"."notification_type")) AS "announcements",
    "count"(*) FILTER (WHERE ("type" = 'daily_verse'::"public"."notification_type")) AS "daily_verse_notifications",
    "count"(*) FILTER (WHERE ("type" = 'ai'::"public"."notification_type")) AS "ai_notifications",
    "count"(*) FILTER (WHERE ("type" = 'security'::"public"."notification_type")) AS "security_notifications"
   FROM "public"."notifications";


ALTER VIEW "public"."admin_notification_statistics" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."profiles" (
    "id" "uuid" NOT NULL,
    "email" "text",
    "full_name" "text",
    "phone" "text",
    "country" "text",
    "avatar_url" "text",
    "role" "public"."app_role" DEFAULT 'customer'::"public"."app_role" NOT NULL,
    "is_active" boolean DEFAULT true NOT NULL,
    "onboarding_completed" boolean DEFAULT false NOT NULL,
    "preferred_translation" "text",
    "preferred_theme" "text" DEFAULT 'system'::"text" NOT NULL,
    "bible_font_size" double precision DEFAULT 18 NOT NULL,
    "ui_font_size" double precision DEFAULT 14 NOT NULL,
    "line_spacing" double precision DEFAULT 1.5 NOT NULL,
    "verse_spacing" double precision DEFAULT 8 NOT NULL,
    "last_seen_at" timestamp with time zone,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "display_name" "text",
    "account_status" "text" DEFAULT 'active'::"text" NOT NULL
);


ALTER TABLE "public"."profiles" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."user_bookmarks" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "user_id" "uuid" NOT NULL,
    "reference" "text" NOT NULL,
    "translation" "text",
    "title" "text",
    "note" "text",
    "color" "text",
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL
);


ALTER TABLE "public"."user_bookmarks" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."user_highlights" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "user_id" "uuid" NOT NULL,
    "reference" "text" NOT NULL,
    "translation" "text",
    "color" "text" DEFAULT 'yellow'::"text" NOT NULL,
    "start_verse" integer,
    "end_verse" integer,
    "note" "text",
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL
);


ALTER TABLE "public"."user_highlights" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."user_notes" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "user_id" "uuid" NOT NULL,
    "reference" "text",
    "translation" "text",
    "title" "text",
    "content" "text" NOT NULL,
    "note_type" "text" DEFAULT 'scripture'::"text" NOT NULL,
    "is_pinned" boolean DEFAULT false NOT NULL,
    "metadata" "jsonb" DEFAULT '{}'::"jsonb" NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL
);


ALTER TABLE "public"."user_notes" OWNER TO "postgres";


CREATE OR REPLACE VIEW "public"."admin_platform_statistics" WITH ("security_invoker"='true') AS
 SELECT ( SELECT "count"(*) AS "count"
           FROM "public"."profiles") AS "total_registered_users",
    ( SELECT "count"(*) AS "count"
           FROM "public"."profiles"
          WHERE ("profiles"."is_active" = true)) AS "active_users",
    ( SELECT "count"(*) AS "count"
           FROM "public"."ai_conversations") AS "total_ai_conversations",
    ( SELECT "count"(*) AS "count"
           FROM "public"."ai_messages") AS "total_ai_messages",
    ( SELECT "count"(*) AS "count"
           FROM "public"."research_sessions") AS "total_research_sessions",
    ( SELECT "count"(*) AS "count"
           FROM "public"."user_bookmarks") AS "total_bookmarks",
    ( SELECT "count"(*) AS "count"
           FROM "public"."user_notes") AS "total_notes",
    ( SELECT "count"(*) AS "count"
           FROM "public"."user_highlights") AS "total_highlights",
    ( SELECT "count"(*) AS "count"
           FROM "public"."notifications") AS "total_notifications",
    ( SELECT "count"(*) AS "count"
           FROM "public"."user_activity") AS "total_activity_events";


ALTER VIEW "public"."admin_platform_statistics" OWNER TO "postgres";


CREATE OR REPLACE VIEW "public"."admin_research_statistics" WITH ("security_invoker"='true') AS
 SELECT "count"(*) AS "total_sessions",
    "count"(*) FILTER (WHERE ("status" = 'active'::"public"."research_session_status")) AS "active_sessions",
    "count"(*) FILTER (WHERE ("status" = 'completed'::"public"."research_session_status")) AS "completed_sessions",
    "count"(*) FILTER (WHERE ("status" = 'archived'::"public"."research_session_status")) AS "archived_sessions"
   FROM "public"."research_sessions";


ALTER VIEW "public"."admin_research_statistics" OWNER TO "postgres";


CREATE OR REPLACE VIEW "public"."admin_user_directory" WITH ("security_invoker"='true') AS
 SELECT "id",
    "email",
    "full_name",
    "phone",
    "country",
    "avatar_url",
    "role",
    "is_active",
    "onboarding_completed",
    "preferred_translation",
    "preferred_theme",
    "last_seen_at",
    "created_at",
    "updated_at"
   FROM "public"."profiles" "p";


ALTER VIEW "public"."admin_user_directory" OWNER TO "postgres";


CREATE OR REPLACE VIEW "public"."admin_user_overview" WITH ("security_invoker"='true') AS
 SELECT "id",
    "full_name",
    "phone",
    "country",
    "avatar_url",
    "role",
    "is_active",
    "onboarding_completed",
    "preferred_translation",
    "preferred_theme",
    "last_seen_at",
    "created_at",
    "updated_at",
    COALESCE(( SELECT "count"(*) AS "count"
           FROM "public"."ai_conversations" "c"
          WHERE ("c"."user_id" = "p"."id")), (0)::bigint) AS "ai_conversation_count",
    COALESCE(( SELECT "count"(*) AS "count"
           FROM "public"."ai_messages" "m"
          WHERE ("m"."user_id" = "p"."id")), (0)::bigint) AS "ai_message_count",
    COALESCE(( SELECT "count"(*) AS "count"
           FROM "public"."user_bookmarks" "b"
          WHERE ("b"."user_id" = "p"."id")), (0)::bigint) AS "bookmark_count",
    COALESCE(( SELECT "count"(*) AS "count"
           FROM "public"."user_notes" "n"
          WHERE ("n"."user_id" = "p"."id")), (0)::bigint) AS "note_count",
    COALESCE(( SELECT "count"(*) AS "count"
           FROM "public"."user_highlights" "h"
          WHERE ("h"."user_id" = "p"."id")), (0)::bigint) AS "highlight_count",
    COALESCE(( SELECT "count"(*) AS "count"
           FROM "public"."research_sessions" "r"
          WHERE ("r"."user_id" = "p"."id")), (0)::bigint) AS "research_session_count",
    COALESCE(( SELECT "count"(*) AS "count"
           FROM "public"."user_activity" "a"
          WHERE ("a"."user_id" = "p"."id")), (0)::bigint) AS "activity_count"
   FROM "public"."profiles" "p";


ALTER VIEW "public"."admin_user_overview" OWNER TO "postgres";


CREATE OR REPLACE VIEW "public"."admin_user_statistics" WITH ("security_invoker"='true') AS
 SELECT "count"(*) AS "total_users",
    "count"(*) FILTER (WHERE ("is_active" = true)) AS "active_users",
    "count"(*) FILTER (WHERE ("created_at" >= ("now"() - '24:00:00'::interval))) AS "new_users_24h",
    "count"(*) FILTER (WHERE ("created_at" >= ("now"() - '7 days'::interval))) AS "new_users_7d",
    "count"(*) FILTER (WHERE ("created_at" >= ("now"() - '30 days'::interval))) AS "new_users_30d",
    "count"(*) FILTER (WHERE ("last_seen_at" >= ("now"() - '24:00:00'::interval))) AS "active_24h",
    "count"(*) FILTER (WHERE ("last_seen_at" >= ("now"() - '7 days'::interval))) AS "active_7d",
    "count"(*) FILTER (WHERE ("role" = 'admin'::"public"."app_role")) AS "administrators",
    "count"(*) FILTER (WHERE ("role" = 'researcher'::"public"."app_role")) AS "researchers"
   FROM "public"."profiles";


ALTER VIEW "public"."admin_user_statistics" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."ai_response_feedback" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "user_id" "uuid" NOT NULL,
    "message_id" "text" NOT NULL,
    "conversation_id" "text",
    "rating" "text" NOT NULL,
    "details" "text",
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "ai_response_feedback_rating_check" CHECK (("rating" = ANY (ARRAY['positive'::"text", 'negative'::"text"])))
);


ALTER TABLE "public"."ai_response_feedback" OWNER TO "postgres";


ALTER TABLE "public"."ai_usage_events" ALTER COLUMN "id" ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME "public"."ai_usage_events_id_seq"
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);



CREATE TABLE IF NOT EXISTS "public"."reading_plan_items" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "plan_id" "uuid" NOT NULL,
    "user_id" "uuid" NOT NULL,
    "day_number" integer NOT NULL,
    "reference" "text" NOT NULL,
    "title" "text",
    "completed" boolean DEFAULT false NOT NULL,
    "completed_at" timestamp with time zone,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL
);


ALTER TABLE "public"."reading_plan_items" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."reading_plans" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "user_id" "uuid" NOT NULL,
    "name" "text" NOT NULL,
    "description" "text",
    "plan_type" "text" DEFAULT 'custom'::"text" NOT NULL,
    "total_days" integer,
    "current_day" integer DEFAULT 1 NOT NULL,
    "progress_percent" numeric(5,2) DEFAULT 0 NOT NULL,
    "started_at" timestamp with time zone,
    "completed_at" timestamp with time zone,
    "is_active" boolean DEFAULT true NOT NULL,
    "metadata" "jsonb" DEFAULT '{}'::"jsonb" NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL
);


ALTER TABLE "public"."reading_plans" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."reading_progress" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "user_id" "uuid" NOT NULL,
    "book" "text" NOT NULL,
    "chapter" integer NOT NULL,
    "verse" integer,
    "translation" "text",
    "progress_percent" numeric(5,2) DEFAULT 0 NOT NULL,
    "last_read_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "completed" boolean DEFAULT false NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL
);


ALTER TABLE "public"."reading_progress" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."reading_streaks" (
    "user_id" "uuid" NOT NULL,
    "current_streak" integer DEFAULT 0 NOT NULL,
    "longest_streak" integer DEFAULT 0 NOT NULL,
    "last_read_date" "date",
    "total_days_read" integer DEFAULT 0 NOT NULL,
    "total_chapters_read" integer DEFAULT 0 NOT NULL,
    "total_verses_read" integer DEFAULT 0 NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL
);


ALTER TABLE "public"."reading_streaks" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."research_session_items" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "session_id" "uuid" NOT NULL,
    "user_id" "uuid" NOT NULL,
    "item_type" "text" NOT NULL,
    "reference" "text",
    "title" "text",
    "content" "text",
    "source" "text",
    "provenance_type" "text",
    "source_identifier" "text",
    "metadata" "jsonb" DEFAULT '{}'::"jsonb" NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL
);


ALTER TABLE "public"."research_session_items" OWNER TO "postgres";


ALTER TABLE "public"."user_activity" ALTER COLUMN "id" ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME "public"."user_activity_id_seq"
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);



CREATE TABLE IF NOT EXISTS "public"."user_devices" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "user_id" "uuid" NOT NULL,
    "device_identifier" "text" NOT NULL,
    "platform" "text",
    "device_name" "text",
    "app_version" "text",
    "os_version" "text",
    "push_token" "text",
    "notifications_enabled" boolean DEFAULT true NOT NULL,
    "last_seen_at" timestamp with time zone,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL
);


ALTER TABLE "public"."user_devices" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."user_settings" (
    "user_id" "uuid" NOT NULL,
    "theme_mode" "text" DEFAULT 'system'::"text" NOT NULL,
    "bible_font_size" double precision DEFAULT 18 NOT NULL,
    "ui_font_size" double precision DEFAULT 14 NOT NULL,
    "line_spacing" double precision DEFAULT 1.5 NOT NULL,
    "verse_spacing" double precision DEFAULT 8 NOT NULL,
    "default_translation" "text",
    "default_book" "text",
    "remember_last_position" boolean DEFAULT true NOT NULL,
    "show_verse_numbers" boolean DEFAULT true NOT NULL,
    "show_chapter_headings" boolean DEFAULT true NOT NULL,
    "daily_verse_notifications" boolean DEFAULT true NOT NULL,
    "reading_reminders" boolean DEFAULT true NOT NULL,
    "study_reminders" boolean DEFAULT true NOT NULL,
    "ai_notifications" boolean DEFAULT true NOT NULL,
    "sync_enabled" boolean DEFAULT true NOT NULL,
    "incognito_mode" boolean DEFAULT false NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL
);


ALTER TABLE "public"."user_settings" OWNER TO "postgres";


ALTER TABLE ONLY "public"."admin_audit_log"
    ADD CONSTRAINT "admin_audit_log_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."ai_citations"
    ADD CONSTRAINT "ai_citations_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."ai_context_items"
    ADD CONSTRAINT "ai_context_items_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."ai_conversations"
    ADD CONSTRAINT "ai_conversations_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."ai_messages"
    ADD CONSTRAINT "ai_messages_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."ai_response_feedback"
    ADD CONSTRAINT "ai_response_feedback_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."ai_response_feedback"
    ADD CONSTRAINT "ai_response_feedback_user_id_message_id_key" UNIQUE ("user_id", "message_id");



ALTER TABLE ONLY "public"."ai_usage_events"
    ADD CONSTRAINT "ai_usage_events_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."notifications"
    ADD CONSTRAINT "notifications_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."profiles"
    ADD CONSTRAINT "profiles_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."reading_plan_items"
    ADD CONSTRAINT "reading_plan_items_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."reading_plans"
    ADD CONSTRAINT "reading_plans_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."reading_progress"
    ADD CONSTRAINT "reading_progress_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."reading_streaks"
    ADD CONSTRAINT "reading_streaks_pkey" PRIMARY KEY ("user_id");



ALTER TABLE ONLY "public"."research_questions"
    ADD CONSTRAINT "research_questions_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."research_session_items"
    ADD CONSTRAINT "research_session_items_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."research_sessions"
    ADD CONSTRAINT "research_sessions_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."saved_insights"
    ADD CONSTRAINT "saved_insights_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."user_activity"
    ADD CONSTRAINT "user_activity_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."user_bookmarks"
    ADD CONSTRAINT "user_bookmarks_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."user_devices"
    ADD CONSTRAINT "user_devices_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."user_highlights"
    ADD CONSTRAINT "user_highlights_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."user_notes"
    ADD CONSTRAINT "user_notes_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."user_settings"
    ADD CONSTRAINT "user_settings_pkey" PRIMARY KEY ("user_id");



CREATE INDEX "admin_audit_admin_idx" ON "public"."admin_audit_log" USING "btree" ("admin_user_id", "created_at" DESC);



CREATE INDEX "admin_audit_created_idx" ON "public"."admin_audit_log" USING "btree" ("created_at" DESC);



CREATE INDEX "admin_audit_target_idx" ON "public"."admin_audit_log" USING "btree" ("target_user_id", "created_at" DESC);



CREATE INDEX "ai_citations_message_idx" ON "public"."ai_citations" USING "btree" ("message_id");



CREATE INDEX "ai_citations_reference_idx" ON "public"."ai_citations" USING "btree" ("reference");



CREATE INDEX "ai_context_conversation_idx" ON "public"."ai_context_items" USING "btree" ("conversation_id", "created_at");



CREATE INDEX "ai_context_message_idx" ON "public"."ai_context_items" USING "btree" ("message_id");



CREATE INDEX "ai_context_user_idx" ON "public"."ai_context_items" USING "btree" ("user_id", "created_at" DESC);



CREATE INDEX "ai_conversations_mode_idx" ON "public"."ai_conversations" USING "btree" ("mode", "created_at" DESC);



CREATE INDEX "ai_conversations_recent_idx" ON "public"."ai_conversations" USING "btree" ("user_id", "updated_at" DESC);



CREATE INDEX "ai_conversations_status_idx" ON "public"."ai_conversations" USING "btree" ("user_id", "status");



CREATE INDEX "ai_conversations_user_idx" ON "public"."ai_conversations" USING "btree" ("user_id");



CREATE INDEX "ai_messages_conversation_idx" ON "public"."ai_messages" USING "btree" ("conversation_id", "created_at");



CREATE INDEX "ai_messages_role_idx" ON "public"."ai_messages" USING "btree" ("role", "created_at" DESC);



CREATE UNIQUE INDEX "ai_messages_sequence_idx" ON "public"."ai_messages" USING "btree" ("conversation_id", "sequence_number");



CREATE INDEX "ai_messages_user_idx" ON "public"."ai_messages" USING "btree" ("user_id", "created_at" DESC);



CREATE INDEX "ai_usage_conversation_idx" ON "public"."ai_usage_events" USING "btree" ("conversation_id");



CREATE INDEX "ai_usage_type_idx" ON "public"."ai_usage_events" USING "btree" ("event_type", "created_at" DESC);



CREATE INDEX "ai_usage_user_idx" ON "public"."ai_usage_events" USING "btree" ("user_id", "created_at" DESC);



CREATE INDEX "idx_ai_response_feedback_user_created" ON "public"."ai_response_feedback" USING "btree" ("user_id", "created_at" DESC);



CREATE INDEX "notifications_created_idx" ON "public"."notifications" USING "btree" ("created_at" DESC);



CREATE INDEX "notifications_type_idx" ON "public"."notifications" USING "btree" ("type", "created_at" DESC);



CREATE INDEX "notifications_unread_idx" ON "public"."notifications" USING "btree" ("user_id", "is_read", "created_at" DESC);



CREATE INDEX "notifications_user_idx" ON "public"."notifications" USING "btree" ("user_id");



CREATE INDEX "profiles_active_idx" ON "public"."profiles" USING "btree" ("is_active");



CREATE INDEX "profiles_email_idx" ON "public"."profiles" USING "btree" ("email");



CREATE INDEX "profiles_last_seen_idx" ON "public"."profiles" USING "btree" ("last_seen_at");



CREATE INDEX "profiles_role_idx" ON "public"."profiles" USING "btree" ("role");



CREATE UNIQUE INDEX "reading_plan_items_unique_idx" ON "public"."reading_plan_items" USING "btree" ("plan_id", "day_number", "reference");



CREATE INDEX "reading_plan_items_user_idx" ON "public"."reading_plan_items" USING "btree" ("user_id", "plan_id", "day_number");



CREATE INDEX "reading_plans_user_idx" ON "public"."reading_plans" USING "btree" ("user_id", "created_at" DESC);



CREATE UNIQUE INDEX "reading_progress_unique_idx" ON "public"."reading_progress" USING "btree" ("user_id", "book", "chapter", COALESCE("translation", ''::"text"));



CREATE INDEX "reading_progress_user_idx" ON "public"."reading_progress" USING "btree" ("user_id", "last_read_at" DESC);



CREATE INDEX "research_items_session_idx" ON "public"."research_session_items" USING "btree" ("session_id", "created_at");



CREATE INDEX "research_items_user_idx" ON "public"."research_session_items" USING "btree" ("user_id", "created_at" DESC);



CREATE INDEX "research_questions_status_idx" ON "public"."research_questions" USING "btree" ("status", "created_at" DESC);



CREATE INDEX "research_questions_user_idx" ON "public"."research_questions" USING "btree" ("user_id", "created_at" DESC);



CREATE INDEX "research_sessions_user_idx" ON "public"."research_sessions" USING "btree" ("user_id", "updated_at" DESC);



CREATE INDEX "saved_insights_session_idx" ON "public"."saved_insights" USING "btree" ("research_session_id");



CREATE INDEX "saved_insights_user_idx" ON "public"."saved_insights" USING "btree" ("user_id", "created_at" DESC);



CREATE INDEX "user_activity_created_idx" ON "public"."user_activity" USING "btree" ("created_at" DESC);



CREATE INDEX "user_activity_reference_idx" ON "public"."user_activity" USING "btree" ("reference");



CREATE INDEX "user_activity_type_idx" ON "public"."user_activity" USING "btree" ("event_type", "created_at" DESC);



CREATE INDEX "user_activity_user_event_idx" ON "public"."user_activity" USING "btree" ("user_id", "event_type", "created_at" DESC);



CREATE INDEX "user_activity_user_idx" ON "public"."user_activity" USING "btree" ("user_id", "created_at" DESC);



CREATE UNIQUE INDEX "user_bookmarks_unique_idx" ON "public"."user_bookmarks" USING "btree" ("user_id", "reference", COALESCE("translation", ''::"text"));



CREATE INDEX "user_bookmarks_user_idx" ON "public"."user_bookmarks" USING "btree" ("user_id", "created_at" DESC);



CREATE UNIQUE INDEX "user_devices_unique_idx" ON "public"."user_devices" USING "btree" ("user_id", "device_identifier");



CREATE INDEX "user_devices_user_idx" ON "public"."user_devices" USING "btree" ("user_id");



CREATE INDEX "user_highlights_reference_idx" ON "public"."user_highlights" USING "btree" ("reference");



CREATE INDEX "user_highlights_user_idx" ON "public"."user_highlights" USING "btree" ("user_id", "created_at" DESC);



CREATE INDEX "user_notes_reference_idx" ON "public"."user_notes" USING "btree" ("reference");



CREATE INDEX "user_notes_user_idx" ON "public"."user_notes" USING "btree" ("user_id", "updated_at" DESC);



CREATE OR REPLACE TRIGGER "ai_conversations_updated_at" BEFORE UPDATE ON "public"."ai_conversations" FOR EACH ROW EXECUTE FUNCTION "public"."set_updated_at"();



CREATE OR REPLACE TRIGGER "bookmarks_updated_at" BEFORE UPDATE ON "public"."user_bookmarks" FOR EACH ROW EXECUTE FUNCTION "public"."set_updated_at"();



CREATE OR REPLACE TRIGGER "highlights_updated_at" BEFORE UPDATE ON "public"."user_highlights" FOR EACH ROW EXECUTE FUNCTION "public"."set_updated_at"();



CREATE OR REPLACE TRIGGER "notes_updated_at" BEFORE UPDATE ON "public"."user_notes" FOR EACH ROW EXECUTE FUNCTION "public"."set_updated_at"();



CREATE OR REPLACE TRIGGER "profiles_updated_at" BEFORE UPDATE ON "public"."profiles" FOR EACH ROW EXECUTE FUNCTION "public"."set_updated_at"();



CREATE OR REPLACE TRIGGER "protect_profile_role" BEFORE UPDATE ON "public"."profiles" FOR EACH ROW EXECUTE FUNCTION "public"."prevent_role_escalation"();



CREATE OR REPLACE TRIGGER "reading_plans_updated_at" BEFORE UPDATE ON "public"."reading_plans" FOR EACH ROW EXECUTE FUNCTION "public"."set_updated_at"();



CREATE OR REPLACE TRIGGER "reading_progress_updated_at" BEFORE UPDATE ON "public"."reading_progress" FOR EACH ROW EXECUTE FUNCTION "public"."set_updated_at"();



CREATE OR REPLACE TRIGGER "reading_streaks_updated_at" BEFORE UPDATE ON "public"."reading_streaks" FOR EACH ROW EXECUTE FUNCTION "public"."set_updated_at"();



CREATE OR REPLACE TRIGGER "research_sessions_updated_at" BEFORE UPDATE ON "public"."research_sessions" FOR EACH ROW EXECUTE FUNCTION "public"."set_updated_at"();



CREATE OR REPLACE TRIGGER "saved_insights_updated_at" BEFORE UPDATE ON "public"."saved_insights" FOR EACH ROW EXECUTE FUNCTION "public"."set_updated_at"();



CREATE OR REPLACE TRIGGER "user_bookmarks_updated_at" BEFORE UPDATE ON "public"."user_bookmarks" FOR EACH ROW EXECUTE FUNCTION "public"."set_updated_at"();



CREATE OR REPLACE TRIGGER "user_devices_updated_at" BEFORE UPDATE ON "public"."user_devices" FOR EACH ROW EXECUTE FUNCTION "public"."set_updated_at"();



CREATE OR REPLACE TRIGGER "user_highlights_updated_at" BEFORE UPDATE ON "public"."user_highlights" FOR EACH ROW EXECUTE FUNCTION "public"."set_updated_at"();



CREATE OR REPLACE TRIGGER "user_notes_updated_at" BEFORE UPDATE ON "public"."user_notes" FOR EACH ROW EXECUTE FUNCTION "public"."set_updated_at"();



CREATE OR REPLACE TRIGGER "user_settings_updated_at" BEFORE UPDATE ON "public"."user_settings" FOR EACH ROW EXECUTE FUNCTION "public"."set_updated_at"();



ALTER TABLE ONLY "public"."admin_audit_log"
    ADD CONSTRAINT "admin_audit_log_admin_user_id_fkey" FOREIGN KEY ("admin_user_id") REFERENCES "auth"."users"("id") ON DELETE SET NULL;



ALTER TABLE ONLY "public"."admin_audit_log"
    ADD CONSTRAINT "admin_audit_log_target_user_id_fkey" FOREIGN KEY ("target_user_id") REFERENCES "auth"."users"("id") ON DELETE SET NULL;



ALTER TABLE ONLY "public"."ai_citations"
    ADD CONSTRAINT "ai_citations_conversation_id_fkey" FOREIGN KEY ("conversation_id") REFERENCES "public"."ai_conversations"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."ai_citations"
    ADD CONSTRAINT "ai_citations_message_id_fkey" FOREIGN KEY ("message_id") REFERENCES "public"."ai_messages"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."ai_citations"
    ADD CONSTRAINT "ai_citations_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "auth"."users"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."ai_context_items"
    ADD CONSTRAINT "ai_context_items_conversation_id_fkey" FOREIGN KEY ("conversation_id") REFERENCES "public"."ai_conversations"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."ai_context_items"
    ADD CONSTRAINT "ai_context_items_message_id_fkey" FOREIGN KEY ("message_id") REFERENCES "public"."ai_messages"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."ai_context_items"
    ADD CONSTRAINT "ai_context_items_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "auth"."users"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."ai_conversations"
    ADD CONSTRAINT "ai_conversations_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "auth"."users"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."ai_messages"
    ADD CONSTRAINT "ai_messages_conversation_id_fkey" FOREIGN KEY ("conversation_id") REFERENCES "public"."ai_conversations"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."ai_messages"
    ADD CONSTRAINT "ai_messages_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "auth"."users"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."ai_response_feedback"
    ADD CONSTRAINT "ai_response_feedback_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "auth"."users"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."ai_usage_events"
    ADD CONSTRAINT "ai_usage_events_conversation_id_fkey" FOREIGN KEY ("conversation_id") REFERENCES "public"."ai_conversations"("id") ON DELETE SET NULL;



ALTER TABLE ONLY "public"."ai_usage_events"
    ADD CONSTRAINT "ai_usage_events_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "auth"."users"("id") ON DELETE SET NULL;



ALTER TABLE ONLY "public"."notifications"
    ADD CONSTRAINT "notifications_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "auth"."users"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."profiles"
    ADD CONSTRAINT "profiles_id_fkey" FOREIGN KEY ("id") REFERENCES "auth"."users"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."reading_plan_items"
    ADD CONSTRAINT "reading_plan_items_plan_id_fkey" FOREIGN KEY ("plan_id") REFERENCES "public"."reading_plans"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."reading_plan_items"
    ADD CONSTRAINT "reading_plan_items_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "auth"."users"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."reading_plans"
    ADD CONSTRAINT "reading_plans_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "auth"."users"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."reading_progress"
    ADD CONSTRAINT "reading_progress_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "auth"."users"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."reading_streaks"
    ADD CONSTRAINT "reading_streaks_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "auth"."users"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."research_questions"
    ADD CONSTRAINT "research_questions_conversation_id_fkey" FOREIGN KEY ("conversation_id") REFERENCES "public"."ai_conversations"("id") ON DELETE SET NULL;



ALTER TABLE ONLY "public"."research_questions"
    ADD CONSTRAINT "research_questions_research_session_id_fkey" FOREIGN KEY ("research_session_id") REFERENCES "public"."research_sessions"("id") ON DELETE SET NULL;



ALTER TABLE ONLY "public"."research_questions"
    ADD CONSTRAINT "research_questions_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "auth"."users"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."research_session_items"
    ADD CONSTRAINT "research_session_items_session_id_fkey" FOREIGN KEY ("session_id") REFERENCES "public"."research_sessions"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."research_session_items"
    ADD CONSTRAINT "research_session_items_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "auth"."users"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."research_sessions"
    ADD CONSTRAINT "research_sessions_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "auth"."users"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."saved_insights"
    ADD CONSTRAINT "saved_insights_conversation_id_fkey" FOREIGN KEY ("conversation_id") REFERENCES "public"."ai_conversations"("id") ON DELETE SET NULL;



ALTER TABLE ONLY "public"."saved_insights"
    ADD CONSTRAINT "saved_insights_message_id_fkey" FOREIGN KEY ("message_id") REFERENCES "public"."ai_messages"("id") ON DELETE SET NULL;



ALTER TABLE ONLY "public"."saved_insights"
    ADD CONSTRAINT "saved_insights_research_session_id_fkey" FOREIGN KEY ("research_session_id") REFERENCES "public"."research_sessions"("id") ON DELETE SET NULL;



ALTER TABLE ONLY "public"."saved_insights"
    ADD CONSTRAINT "saved_insights_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "auth"."users"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."user_activity"
    ADD CONSTRAINT "user_activity_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "auth"."users"("id") ON DELETE SET NULL;



ALTER TABLE ONLY "public"."user_bookmarks"
    ADD CONSTRAINT "user_bookmarks_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "auth"."users"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."user_devices"
    ADD CONSTRAINT "user_devices_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "auth"."users"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."user_highlights"
    ADD CONSTRAINT "user_highlights_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "auth"."users"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."user_notes"
    ADD CONSTRAINT "user_notes_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "auth"."users"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."user_settings"
    ADD CONSTRAINT "user_settings_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "auth"."users"("id") ON DELETE CASCADE;



CREATE POLICY "activity_admin_read" ON "public"."user_activity" FOR SELECT TO "authenticated" USING ((("user_id" = "auth"."uid"()) OR "public"."is_admin"()));



CREATE POLICY "activity_owner" ON "public"."user_activity" FOR INSERT TO "authenticated" WITH CHECK (("user_id" = "auth"."uid"()));



CREATE POLICY "admin_audit_admin_only" ON "public"."admin_audit_log" FOR SELECT TO "authenticated" USING ("public"."is_admin"());



ALTER TABLE "public"."admin_audit_log" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."ai_citations" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "ai_citations_admin_select" ON "public"."ai_citations" FOR SELECT TO "authenticated" USING ("public"."is_admin"());



CREATE POLICY "ai_citations_owner" ON "public"."ai_citations" TO "authenticated" USING (("user_id" = "auth"."uid"())) WITH CHECK (("user_id" = "auth"."uid"()));



CREATE POLICY "ai_context_admin_select" ON "public"."ai_context_items" FOR SELECT TO "authenticated" USING ("public"."is_admin"());



ALTER TABLE "public"."ai_context_items" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "ai_context_owner" ON "public"."ai_context_items" TO "authenticated" USING (("user_id" = "auth"."uid"())) WITH CHECK (("user_id" = "auth"."uid"()));



ALTER TABLE "public"."ai_conversations" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "ai_conversations_admin_select" ON "public"."ai_conversations" FOR SELECT TO "authenticated" USING ("public"."is_admin"());



CREATE POLICY "ai_conversations_owner" ON "public"."ai_conversations" TO "authenticated" USING (("user_id" = "auth"."uid"())) WITH CHECK (("user_id" = "auth"."uid"()));



ALTER TABLE "public"."ai_messages" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "ai_messages_admin_select" ON "public"."ai_messages" FOR SELECT TO "authenticated" USING ("public"."is_admin"());



CREATE POLICY "ai_messages_owner" ON "public"."ai_messages" TO "authenticated" USING (("user_id" = "auth"."uid"())) WITH CHECK (("user_id" = "auth"."uid"()));



ALTER TABLE "public"."ai_response_feedback" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "ai_response_feedback_admin_select" ON "public"."ai_response_feedback" FOR SELECT USING ("public"."is_admin"());



CREATE POLICY "ai_response_feedback_owner_insert" ON "public"."ai_response_feedback" FOR INSERT WITH CHECK (("user_id" = "auth"."uid"()));



CREATE POLICY "ai_response_feedback_owner_select" ON "public"."ai_response_feedback" FOR SELECT USING (("user_id" = "auth"."uid"()));



CREATE POLICY "ai_response_feedback_owner_update" ON "public"."ai_response_feedback" FOR UPDATE USING (("user_id" = "auth"."uid"())) WITH CHECK (("user_id" = "auth"."uid"()));



ALTER TABLE "public"."ai_usage_events" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "ai_usage_owner" ON "public"."ai_usage_events" FOR SELECT TO "authenticated" USING ((("user_id" = "auth"."uid"()) OR "public"."is_admin"()));



CREATE POLICY "bookmarks_owner" ON "public"."user_bookmarks" TO "authenticated" USING (("user_id" = "auth"."uid"())) WITH CHECK (("user_id" = "auth"."uid"()));



CREATE POLICY "devices_owner" ON "public"."user_devices" TO "authenticated" USING (("user_id" = "auth"."uid"())) WITH CHECK (("user_id" = "auth"."uid"()));



CREATE POLICY "highlights_owner" ON "public"."user_highlights" TO "authenticated" USING (("user_id" = "auth"."uid"())) WITH CHECK (("user_id" = "auth"."uid"()));



CREATE POLICY "notes_owner" ON "public"."user_notes" TO "authenticated" USING (("user_id" = "auth"."uid"())) WITH CHECK (("user_id" = "auth"."uid"()));



ALTER TABLE "public"."notifications" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "notifications_admin_delete" ON "public"."notifications" FOR DELETE TO "authenticated" USING ("public"."is_admin"());



CREATE POLICY "notifications_admin_insert" ON "public"."notifications" FOR INSERT TO "authenticated" WITH CHECK ("public"."is_admin"());



CREATE POLICY "notifications_owner" ON "public"."notifications" FOR SELECT TO "authenticated" USING ((("user_id" = "auth"."uid"()) OR "public"."is_admin"()));



CREATE POLICY "notifications_update_owner" ON "public"."notifications" FOR UPDATE TO "authenticated" USING (("user_id" = "auth"."uid"())) WITH CHECK (("user_id" = "auth"."uid"()));



CREATE POLICY "plan_items_owner" ON "public"."reading_plan_items" TO "authenticated" USING (("user_id" = "auth"."uid"())) WITH CHECK (("user_id" = "auth"."uid"()));



CREATE POLICY "plans_owner" ON "public"."reading_plans" TO "authenticated" USING (("user_id" = "auth"."uid"())) WITH CHECK (("user_id" = "auth"."uid"()));



ALTER TABLE "public"."profiles" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "profiles_admin_select" ON "public"."profiles" FOR SELECT TO "authenticated" USING ("public"."is_admin"());



CREATE POLICY "profiles_select_own" ON "public"."profiles" FOR SELECT TO "authenticated" USING ((("id" = "auth"."uid"()) OR "public"."is_admin"()));



CREATE POLICY "profiles_update_own" ON "public"."profiles" FOR UPDATE TO "authenticated" USING (("id" = "auth"."uid"())) WITH CHECK (("id" = "auth"."uid"()));



CREATE POLICY "progress_owner" ON "public"."reading_progress" TO "authenticated" USING (("user_id" = "auth"."uid"())) WITH CHECK (("user_id" = "auth"."uid"()));



ALTER TABLE "public"."reading_plan_items" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."reading_plans" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."reading_progress" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."reading_streaks" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "research_items_admin_select" ON "public"."research_session_items" FOR SELECT TO "authenticated" USING ("public"."is_admin"());



CREATE POLICY "research_items_owner" ON "public"."research_session_items" TO "authenticated" USING (("user_id" = "auth"."uid"())) WITH CHECK (("user_id" = "auth"."uid"()));



ALTER TABLE "public"."research_questions" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "research_questions_admin_select" ON "public"."research_questions" FOR SELECT TO "authenticated" USING ("public"."is_admin"());



CREATE POLICY "research_questions_owner" ON "public"."research_questions" TO "authenticated" USING (("user_id" = "auth"."uid"())) WITH CHECK (("user_id" = "auth"."uid"()));



ALTER TABLE "public"."research_session_items" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."research_sessions" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "research_sessions_admin_select" ON "public"."research_sessions" FOR SELECT TO "authenticated" USING ("public"."is_admin"());



CREATE POLICY "research_sessions_owner" ON "public"."research_sessions" TO "authenticated" USING (("user_id" = "auth"."uid"())) WITH CHECK (("user_id" = "auth"."uid"()));



ALTER TABLE "public"."saved_insights" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "saved_insights_admin_select" ON "public"."saved_insights" FOR SELECT TO "authenticated" USING ("public"."is_admin"());



CREATE POLICY "saved_insights_owner" ON "public"."saved_insights" TO "authenticated" USING (("user_id" = "auth"."uid"())) WITH CHECK (("user_id" = "auth"."uid"()));



CREATE POLICY "streak_owner" ON "public"."reading_streaks" TO "authenticated" USING (("user_id" = "auth"."uid"())) WITH CHECK (("user_id" = "auth"."uid"()));



ALTER TABLE "public"."user_activity" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."user_bookmarks" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."user_devices" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."user_highlights" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."user_notes" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."user_settings" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "user_settings_owner" ON "public"."user_settings" TO "authenticated" USING (("user_id" = "auth"."uid"())) WITH CHECK (("user_id" = "auth"."uid"()));



GRANT USAGE ON SCHEMA "extensions" TO "anon";
GRANT USAGE ON SCHEMA "extensions" TO "authenticated";
GRANT USAGE ON SCHEMA "extensions" TO "service_role";
GRANT ALL ON SCHEMA "extensions" TO "dashboard_user";



GRANT USAGE ON SCHEMA "public" TO "postgres";
GRANT USAGE ON SCHEMA "public" TO "anon";
GRANT USAGE ON SCHEMA "public" TO "authenticated";
GRANT USAGE ON SCHEMA "public" TO "service_role";



REVOKE ALL ON FUNCTION "extensions"."grant_pg_cron_access"() FROM "supabase_admin";
GRANT ALL ON FUNCTION "extensions"."grant_pg_cron_access"() TO "supabase_admin" WITH GRANT OPTION;
GRANT ALL ON FUNCTION "extensions"."grant_pg_cron_access"() TO "dashboard_user";



GRANT ALL ON FUNCTION "extensions"."grant_pg_graphql_access"() TO "postgres" WITH GRANT OPTION;



REVOKE ALL ON FUNCTION "extensions"."grant_pg_net_access"() FROM "supabase_admin";
GRANT ALL ON FUNCTION "extensions"."grant_pg_net_access"() TO "supabase_admin" WITH GRANT OPTION;
GRANT ALL ON FUNCTION "extensions"."grant_pg_net_access"() TO "dashboard_user";



GRANT ALL ON FUNCTION "extensions"."pgrst_ddl_watch"() TO "postgres" WITH GRANT OPTION;



GRANT ALL ON FUNCTION "extensions"."pgrst_drop_watch"() TO "postgres" WITH GRANT OPTION;



GRANT ALL ON FUNCTION "extensions"."set_graphql_placeholder"() TO "postgres" WITH GRANT OPTION;



GRANT ALL ON FUNCTION "public"."handle_new_user"() TO "anon";
GRANT ALL ON FUNCTION "public"."handle_new_user"() TO "authenticated";
GRANT ALL ON FUNCTION "public"."handle_new_user"() TO "service_role";



GRANT ALL ON FUNCTION "public"."is_admin"() TO "anon";
GRANT ALL ON FUNCTION "public"."is_admin"() TO "authenticated";
GRANT ALL ON FUNCTION "public"."is_admin"() TO "service_role";



GRANT ALL ON FUNCTION "public"."prevent_role_escalation"() TO "anon";
GRANT ALL ON FUNCTION "public"."prevent_role_escalation"() TO "authenticated";
GRANT ALL ON FUNCTION "public"."prevent_role_escalation"() TO "service_role";



GRANT ALL ON FUNCTION "public"."set_updated_at"() TO "anon";
GRANT ALL ON FUNCTION "public"."set_updated_at"() TO "authenticated";
GRANT ALL ON FUNCTION "public"."set_updated_at"() TO "service_role";



GRANT ALL ON FUNCTION "public"."sync_profile_email"() TO "anon";
GRANT ALL ON FUNCTION "public"."sync_profile_email"() TO "authenticated";
GRANT ALL ON FUNCTION "public"."sync_profile_email"() TO "service_role";



GRANT ALL ON FUNCTION "public"."write_admin_audit_log"("p_action" "text", "p_target_table" "text", "p_target_id" "text", "p_metadata" "jsonb") TO "anon";
GRANT ALL ON FUNCTION "public"."write_admin_audit_log"("p_action" "text", "p_target_table" "text", "p_target_id" "text", "p_metadata" "jsonb") TO "authenticated";
GRANT ALL ON FUNCTION "public"."write_admin_audit_log"("p_action" "text", "p_target_table" "text", "p_target_id" "text", "p_metadata" "jsonb") TO "service_role";



GRANT ALL ON TABLE "public"."user_activity" TO "anon";
GRANT ALL ON TABLE "public"."user_activity" TO "authenticated";
GRANT ALL ON TABLE "public"."user_activity" TO "service_role";



GRANT ALL ON TABLE "public"."admin_activity_statistics" TO "anon";
GRANT ALL ON TABLE "public"."admin_activity_statistics" TO "authenticated";
GRANT ALL ON TABLE "public"."admin_activity_statistics" TO "service_role";



GRANT ALL ON TABLE "public"."ai_citations" TO "anon";
GRANT ALL ON TABLE "public"."ai_citations" TO "authenticated";
GRANT ALL ON TABLE "public"."ai_citations" TO "service_role";



GRANT ALL ON TABLE "public"."ai_context_items" TO "anon";
GRANT ALL ON TABLE "public"."ai_context_items" TO "authenticated";
GRANT ALL ON TABLE "public"."ai_context_items" TO "service_role";



GRANT ALL ON TABLE "public"."ai_conversations" TO "anon";
GRANT ALL ON TABLE "public"."ai_conversations" TO "authenticated";
GRANT ALL ON TABLE "public"."ai_conversations" TO "service_role";



GRANT ALL ON TABLE "public"."ai_messages" TO "anon";
GRANT ALL ON TABLE "public"."ai_messages" TO "authenticated";
GRANT ALL ON TABLE "public"."ai_messages" TO "service_role";



GRANT ALL ON TABLE "public"."research_questions" TO "anon";
GRANT ALL ON TABLE "public"."research_questions" TO "authenticated";
GRANT ALL ON TABLE "public"."research_questions" TO "service_role";



GRANT ALL ON TABLE "public"."research_sessions" TO "anon";
GRANT ALL ON TABLE "public"."research_sessions" TO "authenticated";
GRANT ALL ON TABLE "public"."research_sessions" TO "service_role";



GRANT ALL ON TABLE "public"."saved_insights" TO "anon";
GRANT ALL ON TABLE "public"."saved_insights" TO "authenticated";
GRANT ALL ON TABLE "public"."saved_insights" TO "service_role";



GRANT ALL ON TABLE "public"."admin_ai_statistics" TO "anon";
GRANT ALL ON TABLE "public"."admin_ai_statistics" TO "authenticated";
GRANT ALL ON TABLE "public"."admin_ai_statistics" TO "service_role";



GRANT ALL ON TABLE "public"."ai_usage_events" TO "anon";
GRANT ALL ON TABLE "public"."ai_usage_events" TO "authenticated";
GRANT ALL ON TABLE "public"."ai_usage_events" TO "service_role";



GRANT ALL ON TABLE "public"."admin_ai_usage_statistics" TO "anon";
GRANT ALL ON TABLE "public"."admin_ai_usage_statistics" TO "authenticated";
GRANT ALL ON TABLE "public"."admin_ai_usage_statistics" TO "service_role";



GRANT ALL ON TABLE "public"."admin_audit_log" TO "anon";
GRANT ALL ON TABLE "public"."admin_audit_log" TO "authenticated";
GRANT ALL ON TABLE "public"."admin_audit_log" TO "service_role";



GRANT ALL ON SEQUENCE "public"."admin_audit_log_id_seq" TO "anon";
GRANT ALL ON SEQUENCE "public"."admin_audit_log_id_seq" TO "authenticated";
GRANT ALL ON SEQUENCE "public"."admin_audit_log_id_seq" TO "service_role";



GRANT ALL ON TABLE "public"."notifications" TO "anon";
GRANT ALL ON TABLE "public"."notifications" TO "authenticated";
GRANT ALL ON TABLE "public"."notifications" TO "service_role";



GRANT ALL ON TABLE "public"."admin_notification_statistics" TO "anon";
GRANT ALL ON TABLE "public"."admin_notification_statistics" TO "authenticated";
GRANT ALL ON TABLE "public"."admin_notification_statistics" TO "service_role";



GRANT ALL ON TABLE "public"."profiles" TO "anon";
GRANT ALL ON TABLE "public"."profiles" TO "authenticated";
GRANT ALL ON TABLE "public"."profiles" TO "service_role";



GRANT ALL ON TABLE "public"."user_bookmarks" TO "anon";
GRANT ALL ON TABLE "public"."user_bookmarks" TO "authenticated";
GRANT ALL ON TABLE "public"."user_bookmarks" TO "service_role";



GRANT ALL ON TABLE "public"."user_highlights" TO "anon";
GRANT ALL ON TABLE "public"."user_highlights" TO "authenticated";
GRANT ALL ON TABLE "public"."user_highlights" TO "service_role";



GRANT ALL ON TABLE "public"."user_notes" TO "anon";
GRANT ALL ON TABLE "public"."user_notes" TO "authenticated";
GRANT ALL ON TABLE "public"."user_notes" TO "service_role";



GRANT ALL ON TABLE "public"."admin_platform_statistics" TO "anon";
GRANT ALL ON TABLE "public"."admin_platform_statistics" TO "authenticated";
GRANT ALL ON TABLE "public"."admin_platform_statistics" TO "service_role";



GRANT ALL ON TABLE "public"."admin_research_statistics" TO "anon";
GRANT ALL ON TABLE "public"."admin_research_statistics" TO "authenticated";
GRANT ALL ON TABLE "public"."admin_research_statistics" TO "service_role";



GRANT ALL ON TABLE "public"."admin_user_directory" TO "anon";
GRANT ALL ON TABLE "public"."admin_user_directory" TO "authenticated";
GRANT ALL ON TABLE "public"."admin_user_directory" TO "service_role";



GRANT ALL ON TABLE "public"."admin_user_overview" TO "anon";
GRANT ALL ON TABLE "public"."admin_user_overview" TO "authenticated";
GRANT ALL ON TABLE "public"."admin_user_overview" TO "service_role";



GRANT ALL ON TABLE "public"."admin_user_statistics" TO "anon";
GRANT ALL ON TABLE "public"."admin_user_statistics" TO "authenticated";
GRANT ALL ON TABLE "public"."admin_user_statistics" TO "service_role";



GRANT ALL ON TABLE "public"."ai_response_feedback" TO "anon";
GRANT ALL ON TABLE "public"."ai_response_feedback" TO "authenticated";
GRANT ALL ON TABLE "public"."ai_response_feedback" TO "service_role";



GRANT ALL ON SEQUENCE "public"."ai_usage_events_id_seq" TO "anon";
GRANT ALL ON SEQUENCE "public"."ai_usage_events_id_seq" TO "authenticated";
GRANT ALL ON SEQUENCE "public"."ai_usage_events_id_seq" TO "service_role";



GRANT ALL ON TABLE "public"."reading_plan_items" TO "anon";
GRANT ALL ON TABLE "public"."reading_plan_items" TO "authenticated";
GRANT ALL ON TABLE "public"."reading_plan_items" TO "service_role";



GRANT ALL ON TABLE "public"."reading_plans" TO "anon";
GRANT ALL ON TABLE "public"."reading_plans" TO "authenticated";
GRANT ALL ON TABLE "public"."reading_plans" TO "service_role";



GRANT ALL ON TABLE "public"."reading_progress" TO "anon";
GRANT ALL ON TABLE "public"."reading_progress" TO "authenticated";
GRANT ALL ON TABLE "public"."reading_progress" TO "service_role";



GRANT ALL ON TABLE "public"."reading_streaks" TO "anon";
GRANT ALL ON TABLE "public"."reading_streaks" TO "authenticated";
GRANT ALL ON TABLE "public"."reading_streaks" TO "service_role";



GRANT ALL ON TABLE "public"."research_session_items" TO "anon";
GRANT ALL ON TABLE "public"."research_session_items" TO "authenticated";
GRANT ALL ON TABLE "public"."research_session_items" TO "service_role";



GRANT ALL ON SEQUENCE "public"."user_activity_id_seq" TO "anon";
GRANT ALL ON SEQUENCE "public"."user_activity_id_seq" TO "authenticated";
GRANT ALL ON SEQUENCE "public"."user_activity_id_seq" TO "service_role";



GRANT ALL ON TABLE "public"."user_devices" TO "anon";
GRANT ALL ON TABLE "public"."user_devices" TO "authenticated";
GRANT ALL ON TABLE "public"."user_devices" TO "service_role";



GRANT ALL ON TABLE "public"."user_settings" TO "anon";
GRANT ALL ON TABLE "public"."user_settings" TO "authenticated";
GRANT ALL ON TABLE "public"."user_settings" TO "service_role";












ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON SEQUENCES TO "postgres";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON SEQUENCES TO "anon";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON SEQUENCES TO "authenticated";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON SEQUENCES TO "service_role";






ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON FUNCTIONS TO "postgres";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON FUNCTIONS TO "anon";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON FUNCTIONS TO "authenticated";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON FUNCTIONS TO "service_role";






ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON TABLES TO "postgres";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON TABLES TO "anon";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON TABLES TO "authenticated";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON TABLES TO "service_role";







