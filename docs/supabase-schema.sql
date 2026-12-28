-- Kurd Journey online account sync — Supabase schema.
-- Run once in the Supabase dashboard: SQL Editor -> New query -> paste -> Run.
-- Free tier is enough. No service-role key ever goes in the app;
-- the app ships only the anon/publishable key and row-level
-- security below is what protects each player's row.

-- One progress row per user. `data` is the JSON snapshot the app
-- sends (profile name/city + game progress; no payment data, ever).
create table if not exists public.progress (
  user_id uuid primary key references auth.users (id) on delete cascade,
  data jsonb not null default '{}'::jsonb,
  updated_at timestamptz not null default now()
);

alter table public.progress enable row level security;

-- Table privileges for signed-in users (RLS policies below still
-- restrict every row to its owner). Without these grants PostgREST
-- returns 403 permission denied even with correct policies.
grant select, insert, update, delete on public.progress to authenticated;

-- Players can only ever see/touch their own row.
drop policy if exists "own progress select" on public.progress;
create policy "own progress select"
  on public.progress for select
  to authenticated
  using (auth.uid() = user_id);

drop policy if exists "own progress insert" on public.progress;
create policy "own progress insert"
  on public.progress for insert
  to authenticated
  with check (auth.uid() = user_id);

drop policy if exists "own progress update" on public.progress;
create policy "own progress update"
  on public.progress for update
  to authenticated
  using (auth.uid() = user_id)
  with check (auth.uid() = user_id);

drop policy if exists "own progress delete" on public.progress;
create policy "own progress delete"
  on public.progress for delete
  to authenticated
  using (auth.uid() = user_id);

-- Keep updated_at honest on every upsert.
create or replace function public.touch_progress_updated_at()
returns trigger
language plpgsql
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

drop trigger if exists progress_touch_updated_at on public.progress;
create trigger progress_touch_updated_at
  before update on public.progress
  for each row execute function public.touch_progress_updated_at();

-- Self-service account deletion (Play requires a way to delete the
-- account from inside the app). Runs as the function owner so it can
-- remove the auth user; it only ever deletes the caller's own row
-- (progress cascades via the foreign key above).
create or replace function public.delete_own_account()
returns void
language plpgsql
security definer
set search_path = public, auth
as $$
begin
  if auth.uid() is null then
    raise exception 'not signed in';
  end if;
  delete from auth.users where id = auth.uid();
end;
$$;

revoke all on function public.delete_own_account() from public, anon;
grant execute on function public.delete_own_account() to authenticated;

-- Admin side: HeDi reads users/progress in the Supabase dashboard
-- (Table editor / Authentication) with his own login, or later via a
-- server using the service-role key. There is deliberately NO admin
-- policy for anon/authenticated roles, so no player can read anyone
-- else's row.
