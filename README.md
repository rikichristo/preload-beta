# Preload Beta

Rodin Motorsport driver briefs: Pre-Event Brief, Event Brief (one per session) and Post-Event Report, with logins for drivers, engineers and the coach.

- Front end: one static page (GitHub Pages).
- Data and logins: Supabase project `rodin-preload` (row-level security: drivers see only their own briefs; engineers see their drivers' sent briefs; the coach sees everything).
- `supabase/schema.sql` holds the database structure.

## Next to build
- Notifications: alerts to the coach and engineers when a driver sends a brief, and reminders to drivers who haven't filled theirs in. See `docs/notifications.md`.
