# Supabase setup

1. Create a Supabase project.
2. Apply the checked-in migrations in chronological order with the Supabase CLI or SQL editor. Edited Eden AI turns require `supabase/migrations/202611240001_eden_ai_edit_message_turn.sql` to be applied before deploying the matching gateway code.
3. Configure email/password authentication.
4. Publish the WordPress confirmation page at `https://awakeningchristian.org/eden-email-confirmed/`. Its content should tell users: “Email confirmed. You can now log in to your Eden App and have a good moment.”
5. In Supabase **Authentication → URL Configuration**, set the Site URL to `https://awakeningchristian.org` and add `https://awakeningchristian.org/eden-email-confirmed/` to the allowed Redirect URLs. Keep the confirmation email template’s action link as Supabase’s `{{ .ConfirmationURL }}` so the verification token is validated before redirecting.
6. Create `config\eden.local.json` from `config\eden.local.json.example` if it does not already exist. In PowerShell, copy the example only when the local file is absent:

```powershell
if (-not (Test-Path config\eden.local.json)) {
  Copy-Item config\eden.local.json.example config\eden.local.json
}
```

Fill in `SUPABASE_URL`, `SUPABASE_ANON_KEY`, and `EDEN_GATEWAY_URL`. This local file is ignored by Git; do not overwrite an existing local file.

Verify that Git ignores the file:

```powershell
git check-ignore -v config\eden.local.json
```

To check that required definitions exist without printing their values:

```powershell
$config = Get-Content -Raw config\eden.local.json | ConvertFrom-Json
@('SUPABASE_URL', 'SUPABASE_ANON_KEY', 'EDEN_GATEWAY_URL') | ForEach-Object {
  $property = $config.PSObject.Properties[$_]
  $status = if ($null -ne $property -and -not [string]::IsNullOrWhiteSpace([string]$property.Value)) { 'PRESENT' } else { 'MISSING' }
  Write-Output ('{0}: {1}' -f $_, $status)
}
```

In VS Code, select **Flutter App (Supabase)** and launch with F5. The launch profile and release script both read `config\eden.local.json` through Flutter's `--dart-define-from-file`.

Build the optimized release APK from the repository root with:

```text
dart tool/build_release.dart
```

The script fails with missing definition names if the local JSON is absent, invalid, incomplete, or still contains example placeholders. It rejects unexpected definitions rather than embedding them. It invokes Flutter release mode with `--dart-define-from-file=config\eden.local.json`.

Validate the local configuration without building:

```text
dart tool/build_release.dart --validate-only
```

The app initializes Supabase only when both Supabase values are supplied. The anon/publishable key is client-side configuration, not a privileged secret; enforce access through Supabase Auth and correctly configured RLS. Never place a service-role key, AI provider key, password, or other backend secret in this file. The migration creates a new-user profile trigger, owner-scoped RLS policies, indexes, and user-owned AI/research/notification tables.

The migration does not grant client-side admin promotion. Profile role changes are protected by a database trigger, and admin visibility policies use the server-side `is_admin()` function.

Never commit `config\eden.local.json` or place real configuration values in the example file, source code, launch profile, or logs. `config\eden.local.json.example` contains placeholders only.
