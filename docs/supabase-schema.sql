-- Kurd Journey online account sync — Supabase schema.
-- Includes the Devin round 8 fix (29 December 2026): aal2 MFA
-- enforcement when a verified factor exists (no lockout for
-- players without MFA) and claim_admin attempt throttling.
-- Existing live project: run docs/supabase-aal2-fix.sql instead.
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

-- Helper: true when the caller may do sensitive actions — either
-- they have no verified MFA factor, or this token is aal2.
create or replace function public.mfa_aal2_satisfied()
returns boolean
language sql
security definer
set search_path = public, auth
stable
as $$
  select
    not exists (
      select 1
        from auth.mfa_factors f
       where f.user_id = auth.uid()
         and f.status = 'verified'
    )
    or coalesce(auth.jwt() ->> 'aal', 'aal1') = 'aal2';
$$;

revoke all on function public.mfa_aal2_satisfied() from public, anon;
grant execute on function public.mfa_aal2_satisfied() to authenticated;

-- Self-service account deletion, now aal2-gated when MFA is on.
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
  if not public.mfa_aal2_satisfied() then
    raise exception 'mfa required: aal2' using errcode = '42501';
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

-- ------------------------------------------------------------------
-- Owner Admin Dashboard (in-app, server-enforced).
-- Only the owner can claim admin, once, with a one-time code whose
-- sha256 hash is inserted into admin_claim by hand in the SQL editor
-- (the code itself is never stored). After the claim, claim_admin
-- always returns false because the admins table is no longer empty.
-- Players have NO direct access to these tables (RLS on, no
-- policies, no grants); everything goes through the RPCs below,
-- which check is_admin() on the server for every call.
create extension if not exists pgcrypto;

create table if not exists public.admins (
  user_id uuid primary key references auth.users (id) on delete cascade,
  claimed_at timestamptz not null default now()
);
alter table public.admins enable row level security;
revoke all on public.admins from public, anon, authenticated;

create table if not exists public.admin_claim (
  code_hash text primary key,
  used boolean not null default false
);
alter table public.admin_claim enable row level security;
revoke all on public.admin_claim from public, anon, authenticated;

create or replace function public.is_admin()
returns boolean
language sql
security definer
set search_path = public
stable
as $$
  select exists (
    select 1 from public.admins where user_id = auth.uid()
  );
$$;

-- claim_admin attempt throttling (per user).
create table if not exists public.admin_claim_attempts (
  user_id uuid primary key references auth.users (id) on delete cascade,
  attempts integer not null default 0,
  locked_until timestamptz,
  updated_at timestamptz not null default now()
);
alter table public.admin_claim_attempts enable row level security;
revoke all on public.admin_claim_attempts from public, anon, authenticated;

create or replace function public.claim_admin(p_code text)
returns boolean
language plpgsql
security definer
set search_path = public, extensions
as $$
declare
  v_hash text;
  v_attempts integer;
  v_locked_until timestamptz;
begin
  if auth.uid() is null or p_code is null or length(trim(p_code)) = 0 then
    return false;
  end if;
  if exists (select 1 from public.admins) then
    return false;
  end if;
  if not public.mfa_aal2_satisfied() then
    raise exception 'mfa required: aal2' using errcode = '42501';
  end if;

  insert into public.admin_claim_attempts (user_id)
  values (auth.uid())
  on conflict (user_id) do nothing;

  select attempts, locked_until
    into v_attempts, v_locked_until
    from public.admin_claim_attempts
   where user_id = auth.uid()
   for update;

  if v_locked_until is not null and v_locked_until > now() then
    return false;
  end if;

  v_hash := encode(digest(trim(p_code), 'sha256'), 'hex');
  update public.admin_claim
     set used = true
   where code_hash = v_hash and used = false;

  if not found then
    v_attempts := v_attempts + 1;
    if v_attempts >= 5 then
      update public.admin_claim_attempts
         set attempts = 0,
             locked_until = now() + interval '15 minutes',
             updated_at = now()
       where user_id = auth.uid();
    else
      update public.admin_claim_attempts
         set attempts = v_attempts,
             locked_until = null,
             updated_at = now()
       where user_id = auth.uid();
    end if;
    return false;
  end if;

  delete from public.admin_claim_attempts where user_id = auth.uid();
  insert into public.admins (user_id) values (auth.uid())
  on conflict (user_id) do nothing;
  return true;
end;
$$;

create or replace function public.admin_stats()
returns jsonb
language plpgsql
security definer
set search_path = public
stable
as $$
begin
  if not public.is_admin() then
    return null;
  end if;
  if not public.mfa_aal2_satisfied() then
    raise exception 'mfa required: aal2' using errcode = '42501';
  end if;
  return jsonb_build_object(
    'total_users', (select count(*) from auth.users),
    'progress_rows', (select count(*) from public.progress),
    'admins', (select count(*) from public.admins)
  );
end;
$$;

create or replace function public.admin_users()
returns table (
  user_id uuid,
  email text,
  created_at timestamptz,
  last_sign_in_at timestamptz,
  has_progress boolean
)
language plpgsql
security definer
set search_path = public
stable
as $$
begin
  if not public.is_admin() then
    raise exception 'not admin';
  end if;
  if not public.mfa_aal2_satisfied() then
    raise exception 'mfa required: aal2' using errcode = '42501';
  end if;
  return query
    select u.id,
           u.email::text,
           u.created_at,
           u.last_sign_in_at,
           exists (select 1 from public.progress p where p.user_id = u.id)
      from auth.users u
     order by u.created_at desc
     limit 500;
end;
$$;

-- Deletes a player's saved progress row only. It deliberately does
-- NOT delete their auth account (players delete their own account
-- in-app via delete_own_account; full removal is a dashboard job).
create or replace function public.admin_delete_progress(p_user uuid)
returns boolean
language plpgsql
security definer
set search_path = public
as $$
begin
  if not public.is_admin() then
    return false;
  end if;
  if not public.mfa_aal2_satisfied() then
    raise exception 'mfa required: aal2' using errcode = '42501';
  end if;
  delete from public.progress where user_id = p_user;
  return found;
end;
$$;

revoke all on function public.is_admin() from public, anon;
revoke all on function public.claim_admin(text) from public, anon;
revoke all on function public.admin_stats() from public, anon;
revoke all on function public.admin_users() from public, anon;
revoke all on function public.admin_delete_progress(uuid) from public, anon;
grant execute on function public.is_admin() to authenticated;
grant execute on function public.claim_admin(text) to authenticated;
grant execute on function public.admin_stats() to authenticated;
grant execute on function public.admin_users() to authenticated;
grant execute on function public.admin_delete_progress(uuid) to authenticated;

-- Owner claim setup (run once by hand in the SQL editor, with the
-- sha256 hex of the one-time code; never put the code itself here):
--   insert into public.admin_claim (code_hash) values ('<sha256-hex>')
--   on conflict (code_hash) do nothing;
