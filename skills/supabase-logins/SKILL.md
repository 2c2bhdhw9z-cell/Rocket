---
name: supabase-logins
description: Apps with logins and saved data on rocket-apps (Supabase). Use when an app needs accounts, sharing between people, or data that must survive a new phone.
license: MIT
---
# Apps with logins on Supabase

- The app gets only three values: the project URL, the publishable key and its schema name. Read them from `src/supabase.ts`; never put any other key in the app.
- Change the database only with the `write_migration` tool. Each migration creates tables in the app's schema with row level security switched on.
- Every table gets a policy using `private.is_member()` so only this app's members see rows.
- Use the starter `src/auth/Login.tsx` screen (email magic link). Redirect URLs are registered by Rocket.
- Never write `DROP`, `TRUNCATE` or `DELETE` without `WHERE` unless the owner asked; Rocket asks the owner before applying those.
