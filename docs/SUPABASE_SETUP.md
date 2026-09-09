# Supabase setup

1. Create a Supabase project.
2. Apply `supabase/migrations/202609060001_eden_core.sql` with the Supabase CLI or SQL editor.
3. Configure email/password authentication and the email redirect URL.
4. Build/run Flutter with only the publishable anon key and URL:

```text
flutter run --dart-define=SUPABASE_URL=https://<project>.supabase.co --dart-define=SUPABASE_ANON_KEY=<publishable-anon-key>
```

The app initializes Supabase only when both values are supplied. The anon key is client-safe when RLS is correctly configured; never ship a service-role key. The migration creates a new-user profile trigger, owner-scoped RLS policies, indexes, and user-owned AI/research/notification tables.

The migration does not grant client-side admin promotion. Profile role changes are protected by a database trigger, and admin visibility policies use the server-side `is_admin()` function.

No real project URL, key, password, or service-role credential belongs in this repository.
