-- Kurd Journey — Devin round 8 security fix (29 December 2026).
-- APPLY BY HAND in the live Supabase project
-- (olpinhssvoyugrpazsrh): Dashboard -> SQL Editor -> New query ->
-- paste this whole file -> Run. It is idempotent: running it twice
-- is harmless. The app cannot run SQL itself (PostgREST has no DDL),
-- so until this is run, the live database does NOT have these
-- protections yet — do not claim otherwise.
--
-- What it does:
-- 1. MFA (aal2) enforcement without lockout: sensitive RPCs
--    (delete_own_account, claim_admin, admin_stats, admin_users,
--    admin_delete_progress) require an aal2 token ONLY when the
--    caller has a verified MFA factor. Players without MFA (aal1)
--    keep full use of the app, including deleting their account.
--    A phished password / stolen refresh token (aal1) can no longer
--    delete an MFA-protected account or use the admin RPCs.
-- 2. claim_admin throttling: per-user attempt counter; 5 failed
--    attempts lock further attempts for 15 minutes. The counter is
--    committed (the function returns false instead of raising, so
--    the increment is not rolled back).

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

revoke all on function public.claim_admin(text) from public, anon;
revoke all on function public.admin_stats() from public, anon;
revoke all on function public.admin_users() from public, anon;
revoke all on function public.admin_delete_progress(uuid) from public, anon;
grant execute on function public.claim_admin(text) to authenticated;
grant execute on function public.admin_stats() to authenticated;
grant execute on function public.admin_users() to authenticated;
grant execute on function public.admin_delete_progress(uuid) to authenticated;

-- Verify after running (should list all six functions):
--   select proname from pg_proc
--    where pronamespace = 'public'::regnamespace
--      and proname in ('mfa_aal2_satisfied', 'delete_own_account',
--                      'claim_admin', 'admin_stats', 'admin_users',
--                      'admin_delete_progress');
