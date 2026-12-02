-- Pending migration: CI generates its version using the pinned Supabase CLI.
-- Commercial enforcement is OFF on installation. Existing RLS and local/export
-- access remain unchanged. No prices or default limits are chosen here.
create schema if not exists stk_backup_private;
revoke all on schema stk_backup_private from public, anon, authenticated;
grant usage on schema stk_backup_private to authenticated;

create table stk_backup_private.policy (
  singleton boolean primary key default true check (singleton),
  enforcement_enabled boolean not null default false
);
insert into stk_backup_private.policy(singleton,enforcement_enabled) values(true,false);
create table stk_backup_private.allowances (
  user_id uuid primary key references auth.users(id) on delete cascade,
  period_start timestamptz not null,
  period_end timestamptz not null,
  upload_limit integer not null check(upload_limit >= 0),
  max_payload_bytes bigint not null check(max_payload_bytes > 0),
  check(period_end > period_start)
);
create table stk_backup_private.usage (
  user_id uuid not null references auth.users(id) on delete cascade,
  period_start timestamptz not null,
  uploads bigint not null check(uploads >= 0),
  primary key(user_id,period_start)
);
alter table stk_backup_private.policy enable row level security;
alter table stk_backup_private.allowances enable row level security;
alter table stk_backup_private.usage enable row level security;
revoke all on all tables in schema stk_backup_private from public,anon,authenticated;

-- Runs AFTER the actual INSERT or UPDATE: an upsert consumes exactly one
-- allowance, and raising an exception rolls back both the write and usage.
create function stk_backup_private.enforce_upload()
returns trigger language plpgsql security definer set search_path='' as $$
declare
  enabled boolean;
  allowance stk_backup_private.allowances%rowtype;
  consumed bigint;
begin
  select enforcement_enabled into enabled
    from stk_backup_private.policy where singleton for share;
  if enabled is false then return new; end if;
  if auth.uid() is distinct from new.user_id
     or coalesce((auth.jwt()->>'is_anonymous')::boolean,false) then
    raise exception 'STK_BACKUP_ACCOUNT_REQUIRED';
  end if;
  select * into allowance from stk_backup_private.allowances
    where user_id=new.user_id for share;
  if not found or now()<allowance.period_start or now()>=allowance.period_end then
    raise exception 'STK_BACKUP_ACCESS_REQUIRED';
  end if;
  if pg_catalog.octet_length(new.backup_payload::text)>allowance.max_payload_bytes then
    raise exception 'STK_BACKUP_SIZE_EXCEEDED';
  end if;
  if allowance.upload_limit=0 then
    raise exception 'STK_BACKUP_QUOTA_EXCEEDED';
  end if;
  insert into stk_backup_private.usage as u(user_id,period_start,uploads)
    values(new.user_id,allowance.period_start,1)
    on conflict(user_id,period_start) do update
      set uploads=u.uploads+1 where u.uploads<allowance.upload_limit
    returning uploads into consumed;
  if consumed is null then raise exception 'STK_BACKUP_QUOTA_EXCEEDED'; end if;
  return new;
end;
$$;
revoke all on function stk_backup_private.enforce_upload() from public,anon,authenticated;
create trigger stk_enforce_cloud_backup_upload
after insert or update on public.stk_haven_cloud_backups
for each row execute function stk_backup_private.enforce_upload();

-- Read-only own snapshot. No user ID argument or ability to grant allowances.
create function stk_backup_private.own_upload_policy()
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare
  uid uuid := auth.uid();
  enabled boolean;
  allowance stk_backup_private.allowances%rowtype;
  used bigint;
begin
  if uid is null or coalesce((auth.jwt()->>'is_anonymous')::boolean,false) then
    raise exception 'STK_BACKUP_ACCOUNT_REQUIRED';
  end if;
  select enforcement_enabled into enabled from stk_backup_private.policy where singleton;
  if enabled is false then
    return pg_catalog.jsonb_build_object('enforced',false,'can_upload',true);
  end if;
  select * into allowance from stk_backup_private.allowances where user_id=uid;
  if not found or now()<allowance.period_start or now()>=allowance.period_end then
    return pg_catalog.jsonb_build_object('enforced',true,'can_upload',false);
  end if;
  select uploads into used from stk_backup_private.usage
    where user_id=uid and period_start=allowance.period_start;
  used:=coalesce(used,0);
  return pg_catalog.jsonb_build_object('enforced',true,
    'can_upload',used<allowance.upload_limit,'upload_limit',allowance.upload_limit,
    'uploads_used',used,'max_payload_bytes',allowance.max_payload_bytes,
    'period_end',allowance.period_end);
end;
$$;
revoke all on function stk_backup_private.own_upload_policy() from public,anon,authenticated;
grant execute on function stk_backup_private.own_upload_policy() to authenticated;
create function public.stk_get_own_cloud_backup_policy()
returns jsonb language sql stable security invoker set search_path='' as $$
  select stk_backup_private.own_upload_policy();
$$;
revoke all on function public.stk_get_own_cloud_backup_policy() from public,anon,authenticated;
grant execute on function public.stk_get_own_cloud_backup_policy() to authenticated;
