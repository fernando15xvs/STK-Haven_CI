begin;
select plan(16);
select ok((select relrowsecurity from pg_class where oid='stk_backup_private.allowances'::regclass),'allowances RLS');
select ok(not has_table_privilege('authenticated','stk_backup_private.allowances','INSERT'),'no self grant');
select ok(not has_table_privilege('authenticated','stk_backup_private.usage','UPDATE'),'no usage modification');
select ok(not has_function_privilege('anon','public.stk_get_own_cloud_backup_policy()','EXECUTE'),'anon denied');
insert into auth.users(id,aud,role,email,encrypted_password,email_confirmed_at,created_at,updated_at,raw_app_meta_data,raw_user_meta_data) values
('ab900000-0000-0000-0000-000000000001','authenticated','authenticated','backup-a@example.com','',now(),now(),now(),'{}','{}'),
('ab900000-0000-0000-0000-000000000002','authenticated','authenticated','backup-b@example.com','',now(),now(),now(),'{}','{}');
set local role authenticated;
select set_config('request.jwt.claims','{"sub":"ab900000-0000-0000-0000-000000000001","role":"authenticated","is_anonymous":false}',true);
select is(public.stk_get_own_cloud_backup_policy()->>'enforced','false','development enforcement off');
select lives_ok($$insert into public.stk_haven_cloud_backups(user_id,backup_payload,schema_version) values('ab900000-0000-0000-0000-000000000001','{"sample":1}',1)$$,'existing uploads work without commercial rules');
reset role;
update stk_backup_private.policy set enforcement_enabled=true;
insert into stk_backup_private.allowances(user_id,period_start,period_end,upload_limit,max_payload_bytes) values
('ab900000-0000-0000-0000-000000000001',now()-interval '1 day',now()+interval '1 day',1,256);
set local role authenticated;
select set_config('request.jwt.claims','{"sub":"ab900000-0000-0000-0000-000000000002","role":"authenticated","is_anonymous":false}',true);
select is(public.stk_get_own_cloud_backup_policy()->>'can_upload','false','B lacks allowance');
select throws_ok($$insert into public.stk_haven_cloud_backups(user_id,backup_payload,schema_version) values('ab900000-0000-0000-0000-000000000002','{}',1)$$,'P0001','STK_BACKUP_ACCESS_REQUIRED','B upload denied');
select is((select count(*) from public.stk_haven_cloud_backups),0::bigint,'B cannot read A copy');
select set_config('request.jwt.claims','{"sub":"ab900000-0000-0000-0000-000000000001","role":"authenticated","is_anonymous":false}',true);
select throws_ok($$update public.stk_haven_cloud_backups set backup_payload=jsonb_build_object('huge',repeat('x',500)) where user_id='ab900000-0000-0000-0000-000000000001'$$,'P0001','STK_BACKUP_SIZE_EXCEEDED','size checked before usage');
select is(public.stk_get_own_cloud_backup_policy()->>'uploads_used','0','failed upload does not consume quota');
select lives_ok($$insert into public.stk_haven_cloud_backups(user_id,backup_payload,schema_version) values('ab900000-0000-0000-0000-000000000001','{"sample":2}',1) on conflict(user_id) do update set backup_payload=excluded.backup_payload$$,'upsert consumes one allowance');
select is(public.stk_get_own_cloud_backup_policy()->>'uploads_used','1','one upsert one count');
select throws_ok($$update public.stk_haven_cloud_backups set backup_payload='{"sample":3}' where user_id='ab900000-0000-0000-0000-000000000001'$$,'P0001','STK_BACKUP_QUOTA_EXCEEDED','direct update cannot bypass quota');
select is((select backup_payload->>'sample' from public.stk_haven_cloud_backups where user_id='ab900000-0000-0000-0000-000000000001'),'2','owner can read last valid backup even at limit');
select is(public.stk_get_own_cloud_backup_policy()->>'can_upload','false','quota snapshot reflects denial');
reset role;
select * from finish();
rollback;
