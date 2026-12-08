-- Preload Beta: people, events, briefs and notes, with row-level security by role.
-- Copied from the Driver Hub's live structure (8 Dec 2026). No data.

create table public.rh_series (
  id uuid primary key default gen_random_uuid(),
  name text not null unique,
  created_at timestamptz not null default now());

create table public.rh_drivers (
  id uuid primary key default gen_random_uuid(),
  series_id uuid references public.rh_series(id) on delete set null,
  car_no text not null default '',
  full_name text not null,
  nat text not null default '',
  active boolean not null default true,
  created_at timestamptz not null default now());

create table public.rh_profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  full_name text not null default '',
  role text not null default 'driver' check (role in ('coach','driver','engineer','trainer','manager')),
  driver_id uuid references public.rh_drivers(id) on delete set null,
  created_at timestamptz not null default now());

create table public.rh_engineer_drivers (
  engineer_id uuid not null references public.rh_profiles(id) on delete cascade,
  driver_id uuid not null references public.rh_drivers(id) on delete cascade,
  primary key (engineer_id, driver_id));

create table public.rh_events (
  id uuid primary key default gen_random_uuid(),
  series_id uuid references public.rh_series(id) on delete set null,
  kind text not null default 'test' check (kind in ('test','race','sim')),
  name text not null,
  location text not null default '',
  track text not null default '',
  track_info text not null default '',
  date_from date, date_to date,
  sessions jsonb not null default '[]'::jsonb,
  prev_event_id uuid references public.rh_events(id) on delete set null,
  created_at timestamptz not null default now(),
  car text not null default '',
  lat double precision, lon double precision,
  driver_ids uuid[],
  owner_driver_id uuid references public.rh_drivers(id) on delete cascade,
  created_by uuid default auth.uid() references auth.users(id) on delete set null);

create table public.rh_briefs (
  id uuid primary key default gen_random_uuid(),
  event_id uuid not null references public.rh_events(id) on delete cascade,
  driver_id uuid not null references public.rh_drivers(id) on delete cascade,
  kind text not null check (kind in ('pre','event','post')),
  data jsonb not null default '{}'::jsonb,
  status text not null default 'draft' check (status in ('draft','sent')),
  sent_at timestamptz,
  updated_at timestamptz not null default now(),
  updated_by uuid references auth.users(id) on delete set null,
  unique (event_id, driver_id, kind));

create table public.rh_notes (
  id uuid primary key default gen_random_uuid(),
  event_id uuid not null references public.rh_events(id) on delete cascade,
  driver_id uuid not null references public.rh_drivers(id) on delete cascade,
  session_key text,
  author_id uuid default auth.uid() references auth.users(id) on delete set null,
  author_role text not null default 'coach',
  source text not null default 'coach' check (source in ('fact','driver','coach','check')),
  body text not null default '',
  tags text[] not null default '{}',
  verified boolean not null default false,
  created_at timestamptz not null default now());

create table public.rh_timing (
  id uuid primary key default gen_random_uuid(),
  event_id uuid not null references public.rh_events(id) on delete cascade,
  session_key text not null,
  rows jsonb not null default '[]'::jsonb,
  source text not null default '',
  updated_at timestamptz not null default now(),
  unique (event_id, session_key));

create table public.rh_dnotes (
  id uuid primary key default gen_random_uuid(),
  driver_id uuid not null references public.rh_drivers(id) on delete cascade,
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  event_id uuid references public.rh_events(id) on delete set null,
  data jsonb not null default '{}'::jsonb,
  shared boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now());

create table public.rh_lists (
  user_id uuid primary key default auth.uid() references auth.users(id) on delete cascade,
  data jsonb not null default '{}'::jsonb,
  updated_at timestamptz not null default now());

create table public.rh_push_subs (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  endpoint text not null unique,
  sub jsonb not null,
  ua text not null default '',
  created_at timestamptz not null default now());

-- helpers
create function public.rh_my_role() returns text language sql stable security definer set search_path to '' as $$
  select role from public.rh_profiles where id = (select auth.uid()) $$;
create function public.rh_my_driver_id() returns uuid language sql stable security definer set search_path to '' as $$
  select driver_id from public.rh_profiles where id = (select auth.uid()) $$;
create function public.rh_can_see_driver(d uuid) returns boolean language sql stable security definer set search_path to '' as $$
  select exists (select 1 from public.rh_profiles p where p.id = (select auth.uid()) and (
      p.role in ('coach','trainer','manager') or p.driver_id = d
      or (p.role = 'engineer' and exists (select 1 from public.rh_engineer_drivers ed where ed.engineer_id = p.id and ed.driver_id = d)))) $$;
create function public.rh_can_see_driver_txt(t text) returns boolean language sql stable security definer set search_path to '' as $$
  select case when t ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then public.rh_can_see_driver(t::uuid) else false end $$;
create function public.rh_driver_engineers(d uuid) returns text language sql stable security definer set search_path to '' as $$
  select string_agg(split_part(p.full_name,' ',1), ' & ' order by p.full_name)
  from public.rh_engineer_drivers ed join public.rh_profiles p on p.id = ed.engineer_id
  where ed.driver_id = d and public.rh_can_see_driver(d) $$;
create function public.rh_touch_brief() returns trigger language plpgsql set search_path to '' as $$
begin new.updated_at := now(); new.updated_by := auth.uid(); return new; end $$;
create trigger rh_briefs_touch before insert or update on public.rh_briefs for each row execute function public.rh_touch_brief();
revoke execute on function public.rh_my_role(), public.rh_my_driver_id(), public.rh_can_see_driver(uuid), public.rh_can_see_driver_txt(text), public.rh_driver_engineers(uuid) from anon, public;
grant execute on function public.rh_my_role(), public.rh_my_driver_id(), public.rh_can_see_driver(uuid), public.rh_can_see_driver_txt(text), public.rh_driver_engineers(uuid) to authenticated;

-- row-level security
alter table public.rh_series enable row level security;
alter table public.rh_drivers enable row level security;
alter table public.rh_profiles enable row level security;
alter table public.rh_engineer_drivers enable row level security;
alter table public.rh_events enable row level security;
alter table public.rh_briefs enable row level security;
alter table public.rh_notes enable row level security;
alter table public.rh_timing enable row level security;
alter table public.rh_dnotes enable row level security;
alter table public.rh_lists enable row level security;
alter table public.rh_push_subs enable row level security;

create policy rh_series_read on public.rh_series for select to authenticated using (true);
create policy rh_series_ins on public.rh_series for insert to authenticated with check ((select public.rh_my_role()) = 'coach');
create policy rh_series_upd on public.rh_series for update to authenticated using ((select public.rh_my_role()) = 'coach') with check ((select public.rh_my_role()) = 'coach');
create policy rh_series_del on public.rh_series for delete to authenticated using ((select public.rh_my_role()) = 'coach');

create policy rh_drivers_read on public.rh_drivers for select to authenticated using (public.rh_can_see_driver(id));
create policy rh_drivers_ins on public.rh_drivers for insert to authenticated with check ((select public.rh_my_role()) = 'coach');
create policy rh_drivers_upd on public.rh_drivers for update to authenticated using ((select public.rh_my_role()) = 'coach') with check ((select public.rh_my_role()) = 'coach');
create policy rh_drivers_del on public.rh_drivers for delete to authenticated using ((select public.rh_my_role()) = 'coach');

create policy rh_profiles_read on public.rh_profiles for select to authenticated using (id = (select auth.uid()) or (select public.rh_my_role()) = 'coach');
create policy rh_profiles_ins on public.rh_profiles for insert to authenticated with check ((select public.rh_my_role()) = 'coach');
create policy rh_profiles_upd on public.rh_profiles for update to authenticated using ((select public.rh_my_role()) = 'coach') with check ((select public.rh_my_role()) = 'coach');
create policy rh_profiles_del on public.rh_profiles for delete to authenticated using ((select public.rh_my_role()) = 'coach');

create policy rh_engdrv_read on public.rh_engineer_drivers for select to authenticated using (engineer_id = (select auth.uid()) or (select public.rh_my_role()) = 'coach');
create policy rh_engdrv_ins on public.rh_engineer_drivers for insert to authenticated with check ((select public.rh_my_role()) = 'coach');
create policy rh_engdrv_upd on public.rh_engineer_drivers for update to authenticated using ((select public.rh_my_role()) = 'coach') with check ((select public.rh_my_role()) = 'coach');
create policy rh_engdrv_del on public.rh_engineer_drivers for delete to authenticated using ((select public.rh_my_role()) = 'coach');

create policy rh_events_read on public.rh_events for select to authenticated using (owner_driver_id is null or (select public.rh_can_see_driver(owner_driver_id)));
create policy rh_events_ins on public.rh_events for insert to authenticated with check ((select public.rh_my_role()) = 'coach' or (owner_driver_id = (select public.rh_my_driver_id()) and driver_ids = array[(select public.rh_my_driver_id())]));
create policy rh_events_upd on public.rh_events for update to authenticated using ((select public.rh_my_role()) = 'coach' or owner_driver_id = (select public.rh_my_driver_id())) with check ((select public.rh_my_role()) = 'coach' or (owner_driver_id = (select public.rh_my_driver_id()) and driver_ids = array[(select public.rh_my_driver_id())]));
create policy rh_events_del on public.rh_events for delete to authenticated using ((select public.rh_my_role()) = 'coach' or owner_driver_id = (select public.rh_my_driver_id()));

create policy rh_briefs_read on public.rh_briefs for select to authenticated using ((select public.rh_my_role()) = 'coach' or driver_id = (select public.rh_my_driver_id()) or (status = 'sent' and (select public.rh_can_see_driver(driver_id))));
create policy rh_briefs_ins on public.rh_briefs for insert to authenticated with check ((select public.rh_my_role()) = 'coach' or driver_id = (select public.rh_my_driver_id()));
create policy rh_briefs_upd on public.rh_briefs for update to authenticated using ((select public.rh_my_role()) = 'coach' or driver_id = (select public.rh_my_driver_id())) with check ((select public.rh_my_role()) = 'coach' or driver_id = (select public.rh_my_driver_id()));
create policy rh_briefs_del on public.rh_briefs for delete to authenticated using ((select public.rh_my_role()) = 'coach');

create policy rh_notes_read on public.rh_notes for select to authenticated using ((select public.rh_my_role()) = 'coach' or author_id = (select auth.uid()) or (source = 'fact' and public.rh_can_see_driver(driver_id)));
create policy rh_notes_ins on public.rh_notes for insert to authenticated with check (author_id = (select auth.uid()) and public.rh_can_see_driver(driver_id));
create policy rh_notes_upd on public.rh_notes for update to authenticated using (author_id = (select auth.uid()) or (select public.rh_my_role()) = 'coach') with check (author_id = (select auth.uid()) or (select public.rh_my_role()) = 'coach');
create policy rh_notes_del on public.rh_notes for delete to authenticated using (author_id = (select auth.uid()) or (select public.rh_my_role()) = 'coach');

create policy rh_timing_read on public.rh_timing for select to authenticated using (true);
create policy rh_timing_ins on public.rh_timing for insert to authenticated with check ((select public.rh_my_role()) = 'coach');
create policy rh_timing_upd on public.rh_timing for update to authenticated using ((select public.rh_my_role()) = 'coach') with check ((select public.rh_my_role()) = 'coach');

create policy rh_dnotes_read on public.rh_dnotes for select to authenticated using (user_id = (select auth.uid()) or ((select public.rh_my_role()) in ('coach','engineer','manager','trainer') and (select public.rh_can_see_driver(driver_id))));
create policy rh_dnotes_ins on public.rh_dnotes for insert to authenticated with check (user_id = (select auth.uid()) and driver_id = (select public.rh_my_driver_id()));
create policy rh_dnotes_upd on public.rh_dnotes for update to authenticated using (user_id = (select auth.uid()) or ((select public.rh_my_role()) in ('coach','engineer') and (select public.rh_can_see_driver(driver_id)))) with check (user_id = (select auth.uid()) or ((select public.rh_my_role()) in ('coach','engineer') and (select public.rh_can_see_driver(driver_id))));
create policy rh_dnotes_del on public.rh_dnotes for delete to authenticated using (user_id = (select auth.uid()));

create policy rh_lists_own on public.rh_lists for all to authenticated using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));

create policy rh_push_subs_sel on public.rh_push_subs for select to authenticated using (user_id = (select auth.uid()));
create policy rh_push_subs_ins on public.rh_push_subs for insert to authenticated with check (user_id = (select auth.uid()));
create policy rh_push_subs_upd on public.rh_push_subs for update to authenticated using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create policy rh_push_subs_del on public.rh_push_subs for delete to authenticated using (user_id = (select auth.uid()));

grant select, insert, update, delete on all tables in schema public to authenticated;
revoke all on all tables in schema public from anon;

-- photos
insert into storage.buckets (id, name, public) values ('rh-photos', 'rh-photos', false) on conflict (id) do nothing;
create policy rh_photos_read on storage.objects for select to authenticated using (bucket_id = 'rh-photos' and (select public.rh_can_see_driver_txt((storage.foldername(name))[2])));
create policy rh_photos_ins on storage.objects for insert to authenticated with check (bucket_id = 'rh-photos' and (storage.foldername(name))[1] in ('b','n') and (
  (storage.foldername(name))[2] = (select public.rh_my_driver_id())::text or (select public.rh_my_role()) = 'coach'
  or ((storage.foldername(name))[1] = 'n' and (select public.rh_my_role()) = 'engineer' and (select public.rh_can_see_driver_txt((storage.foldername(name))[2])))));
create policy rh_photos_del on storage.objects for delete to authenticated using (bucket_id = 'rh-photos' and ((storage.foldername(name))[2] = (select public.rh_my_driver_id())::text or (select public.rh_my_role()) = 'coach'));

-- 8 Dec 2026: team notes (coach and engineers add notes and photos under a driver's answers); engineers read drafts
-- see migration team_notes_and_draft_reading
