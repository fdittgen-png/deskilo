-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (two tables; retention_holds.retention_policy_id; place_retention_hold gains one defaulted parameter; the notice's manifest may name
--  a policy; current_privacy_notice returns the policy a notice names; export_workspace_records restated)
--
-- #4534 (WS-09, #4500 package 4) -- the data stores and retention policies a business keeps on record, when it keeps a record at all.
--   * retention_policies(workspace_id, name, period_months, basis, retired_at): how long what a policy covers is kept (1 to 1200
--     months, or none: as long as the basis says) and the basis for it. privacy_data_stores(workspace_id, name, purpose,
--     retention_policy_id, retired_at): a place personal data is kept, for a purpose, under a policy of the business or none. Both
--     are never deleted, only retired; their business never moves. Two active records of one kind of a business do not share a name.
--   * retention_policy_save_v1 / retention_policy_retire_v1 and privacy_data_store_save_v1 / privacy_data_store_retire_v1 are the
--     commands, for the right workspaceSettings and the feature privacyRecords (a child of memberDataExport). A record is read by
--     whoever holds workspaceSettings.
--   * A privacy notice of a business may carry `retention_policy_id` in its manifest: an active policy of the same business when it
--     is published; its words `retention` are then optional. current_privacy_notice returns the policy the business's notice names
--     (name, period, basis, retired) with the notice, so a policy retired later stays on the notice that names it.
--   * A retention hold may name a policy of its business (retention_holds.retention_policy_id, active when placed) beside its reason.
--   * Both tables join the business's export.
-- A refusal carries DKX06 (a privacy record or notice) or DKX07 (a retention hold), checked free in lib/core/codes/dk_code.dart, with
-- the reason in the detail; publishing by someone who may not is DKN01. The app's words name each code.

-- BEGIN FEATURE REGISTRY ROWS (dart run tool/build_feature_registry_sql.dart)
insert into public.feature_registry_entries (feature_key, parent, default_on, core, countries) values
('privacyRecords', 'memberDataExport', false, false, null)
on conflict (feature_key) do update set parent = excluded.parent, default_on = excluded.default_on, core = excluded.core, countries = excluded.countries;
-- END FEATURE REGISTRY ROWS

-- ── 1. the two records ────────────────────────────────────────────────────────────────────────────────────
create table public.retention_policies (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  name text not null check (char_length(btrim(name)) between 1 and 120),
  period_months integer check (period_months between 1 and 1200),
  basis text not null check (char_length(btrim(basis)) between 1 and 500),
  retired_at timestamptz
);
select public.ensure_system_columns('retention_policies');
create unique index retention_policies_active_name on public.retention_policies (workspace_id, lower(btrim(name)))
  where retired_at is null;
select public.ensure_table_guards('public.retention_policies', array['workspaceSettings']);

create table public.privacy_data_stores (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  name text not null check (char_length(btrim(name)) between 1 and 120),
  purpose text not null check (char_length(btrim(purpose)) between 1 and 500),
  retention_policy_id uuid references public.retention_policies (id),
  retired_at timestamptz
);
select public.ensure_system_columns('privacy_data_stores');
create unique index privacy_data_stores_active_name on public.privacy_data_stores (workspace_id, lower(btrim(name)))
  where retired_at is null;
create index privacy_data_stores_policy on public.privacy_data_stores (retention_policy_id);
select public.ensure_table_guards('public.privacy_data_stores', array['workspaceSettings']);

-- the rules of a row: never deleted (but with its business), its business never moves
create or replace function public.privacy_records_guard()
returns trigger language plpgsql set search_path = public as $fn$
begin
  if tg_op = 'DELETE' then
    if pg_trigger_depth() > 1 and not exists (select 1 from public.workspaces w where w.id = old.workspace_id) then
      return old;
    end if;
    raise exception 'a privacy record is retired, never deleted' using errcode = 'DKX06', detail = 'record_fixed';
  end if;
  if new.workspace_id <> old.workspace_id then
    raise exception 'a privacy record stays with its business' using errcode = 'DKX06', detail = 'record_fixed';
  end if;
  return new;
end;
$fn$;
revoke execute on function public.privacy_records_guard() from public, anon, authenticated;
create trigger retention_policies_rules before update or delete on public.retention_policies
  for each row execute function public.privacy_records_guard();
create trigger privacy_data_stores_rules before update or delete on public.privacy_data_stores
  for each row execute function public.privacy_records_guard();

-- an active policy of the business, or the refusal
create or replace function public.retention_policy_active(p_workspace_id uuid, p_policy_id uuid)
returns void language plpgsql stable set search_path = public as $fn$
begin
  if not exists (select 1 from public.retention_policies p
                  where p.id = p_policy_id and p.workspace_id = p_workspace_id and p.retired_at is null) then
    raise exception 'not an active retention policy of the business' using errcode = 'DKX06', detail = 'policy';
  end if;
end;
$fn$;
revoke execute on function public.retention_policy_active(uuid, uuid) from public, anon, authenticated;

-- ── 2. writing: one command creates or edits, one retires or brings back ──────────────────────────────────
create or replace function public.retention_policy_save_v1(p_workspace_id uuid, p_request_id uuid, p_policy jsonb)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_digest text;
  v_done jsonb;
  v_row public.retention_policies;
  v_name text;
  v_basis text;
  v_months integer;
begin
  perform public.command_actor(p_workspace_id, 'workspaceSettings', 'privacyRecords', 'not allowed to keep the privacy records', 'the privacy records are off');
  if p_policy is null or jsonb_typeof(p_policy) <> 'object' then
    raise exception 'a retention policy is an object' using errcode = 'DKX06', detail = 'failed';
  end if;
  v_digest := md5(p_workspace_id::text || '|' || p_policy::text);
  v_done := public.request_begin(p_workspace_id, p_request_id, 'retention_policy_save', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
  v_name := btrim(coalesce(p_policy ->> 'name', ''));
  v_basis := btrim(coalesce(p_policy ->> 'basis', ''));
  if char_length(v_name) not between 1 and 120 then
    raise exception 'a policy is named in 1 to 120 characters' using errcode = 'DKX06', detail = 'name';
  end if;
  if jsonb_typeof(p_policy -> 'period_months') not in ('number', 'null') or (p_policy ->> 'period_months') !~ '^[0-9]{1,4}$'
     and p_policy ->> 'period_months' is not null then
    raise exception 'a period is a whole number of months' using errcode = 'DKX06', detail = 'period';
  end if;
  v_months := (p_policy ->> 'period_months')::integer;
  if v_months is not null and v_months not between 1 and 1200 then
    raise exception 'a period is 1 to 1200 months' using errcode = 'DKX06', detail = 'period';
  end if;
  if char_length(v_basis) not between 1 and 500 then
    raise exception 'a policy names its basis in 1 to 500 characters' using errcode = 'DKX06', detail = 'text';
  end if;
  if nullif(p_policy ->> 'id', '') is not null then
    select * into v_row from public.retention_policies
     where id = (p_policy ->> 'id')::uuid and workspace_id = p_workspace_id for update;
    if v_row.id is null then
      raise exception 'no such retention policy of the business' using errcode = 'DKX06', detail = 'record_unknown';
    end if;
  end if;
  if exists (select 1 from public.retention_policies x
              where x.workspace_id = p_workspace_id and x.retired_at is null and x.id is distinct from v_row.id
                and lower(x.name) = lower(v_name)) then
    raise exception 'another active policy has this name' using errcode = 'DKX06', detail = 'name';
  end if;
  if v_row.id is null then
    insert into public.retention_policies (workspace_id, name, period_months, basis)
    values (p_workspace_id, v_name, v_months, v_basis) returning * into v_row;
  else
    update public.retention_policies set name = v_name, period_months = v_months, basis = v_basis
     where id = v_row.id returning * into v_row;
  end if;
  return public.request_finish(p_workspace_id, p_request_id, 'retention_policy_save', v_digest,
    jsonb_build_object('id', v_row.id, 'name', v_row.name, 'period_months', v_row.period_months, 'basis', v_row.basis,
                       'retired', v_row.retired_at is not null));
end;
$fn$;
revoke execute on function public.retention_policy_save_v1(uuid, uuid, jsonb) from public, anon;
grant execute on function public.retention_policy_save_v1(uuid, uuid, jsonb) to authenticated;

create or replace function public.privacy_data_store_save_v1(p_workspace_id uuid, p_request_id uuid, p_store jsonb)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_digest text;
  v_done jsonb;
  v_row public.privacy_data_stores;
  v_name text;
  v_purpose text;
  v_policy uuid;
begin
  perform public.command_actor(p_workspace_id, 'workspaceSettings', 'privacyRecords', 'not allowed to keep the privacy records', 'the privacy records are off');
  if p_store is null or jsonb_typeof(p_store) <> 'object' then
    raise exception 'a data store is an object' using errcode = 'DKX06', detail = 'failed';
  end if;
  v_digest := md5(p_workspace_id::text || '|' || p_store::text);
  v_done := public.request_begin(p_workspace_id, p_request_id, 'privacy_data_store_save', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
  v_name := btrim(coalesce(p_store ->> 'name', ''));
  v_purpose := btrim(coalesce(p_store ->> 'purpose', ''));
  v_policy := nullif(p_store ->> 'retention_policy_id', '')::uuid;
  if char_length(v_name) not between 1 and 120 then
    raise exception 'a data store is named in 1 to 120 characters' using errcode = 'DKX06', detail = 'name';
  end if;
  if char_length(v_purpose) not between 1 and 500 then
    raise exception 'a data store names its purpose in 1 to 500 characters' using errcode = 'DKX06', detail = 'text';
  end if;
  if nullif(p_store ->> 'id', '') is not null then
    select * into v_row from public.privacy_data_stores
     where id = (p_store ->> 'id')::uuid and workspace_id = p_workspace_id for update;
    if v_row.id is null then
      raise exception 'no such data store of the business' using errcode = 'DKX06', detail = 'record_unknown';
    end if;
  end if;
  -- a store keeps the policy it already names, retired since or not; a policy it newly names is an active one of the business
  if v_policy is not null and v_policy is distinct from v_row.retention_policy_id then
    perform public.retention_policy_active(p_workspace_id, v_policy);
  end if;
  if exists (select 1 from public.privacy_data_stores x
              where x.workspace_id = p_workspace_id and x.retired_at is null and x.id is distinct from v_row.id
                and lower(x.name) = lower(v_name)) then
    raise exception 'another active data store has this name' using errcode = 'DKX06', detail = 'name';
  end if;
  if v_row.id is null then
    insert into public.privacy_data_stores (workspace_id, name, purpose, retention_policy_id)
    values (p_workspace_id, v_name, v_purpose, v_policy) returning * into v_row;
  else
    update public.privacy_data_stores set name = v_name, purpose = v_purpose, retention_policy_id = v_policy
     where id = v_row.id returning * into v_row;
  end if;
  return public.request_finish(p_workspace_id, p_request_id, 'privacy_data_store_save', v_digest,
    jsonb_build_object('id', v_row.id, 'name', v_row.name, 'purpose', v_row.purpose,
                       'retention_policy_id', v_row.retention_policy_id, 'retired', v_row.retired_at is not null));
end;
$fn$;
revoke execute on function public.privacy_data_store_save_v1(uuid, uuid, jsonb) from public, anon;
grant execute on function public.privacy_data_store_save_v1(uuid, uuid, jsonb) to authenticated;

create or replace function public.retention_policy_retire_v1(p_workspace_id uuid, p_request_id uuid, p_id uuid, p_retired boolean)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_digest text;
  v_done jsonb;
  v_row public.retention_policies;
begin
  perform public.command_actor(p_workspace_id, 'workspaceSettings', 'privacyRecords', 'not allowed to keep the privacy records', 'the privacy records are off');
  v_digest := md5(p_workspace_id::text || '|' || coalesce(p_id::text, '') || '|' || coalesce(p_retired::text, ''));
  v_done := public.request_begin(p_workspace_id, p_request_id, 'retention_policy_retire', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
  select * into v_row from public.retention_policies where id = p_id and workspace_id = p_workspace_id for update;
  if v_row.id is null then
    raise exception 'no such retention policy of the business' using errcode = 'DKX06', detail = 'record_unknown';
  end if;
  -- bringing one back must not meet another active policy of the same name
  if not coalesce(p_retired, true) and v_row.retired_at is not null and exists (
       select 1 from public.retention_policies x
        where x.workspace_id = p_workspace_id and x.retired_at is null and lower(x.name) = lower(v_row.name)) then
    raise exception 'another active policy has this name' using errcode = 'DKX06', detail = 'name';
  end if;
  update public.retention_policies set retired_at = case when coalesce(p_retired, true) then coalesce(retired_at, now()) end
   where id = v_row.id returning * into v_row;
  return public.request_finish(p_workspace_id, p_request_id, 'retention_policy_retire', v_digest,
    jsonb_build_object('id', v_row.id, 'retired', v_row.retired_at is not null));
end;
$fn$;
revoke execute on function public.retention_policy_retire_v1(uuid, uuid, uuid, boolean) from public, anon;
grant execute on function public.retention_policy_retire_v1(uuid, uuid, uuid, boolean) to authenticated;

create or replace function public.privacy_data_store_retire_v1(p_workspace_id uuid, p_request_id uuid, p_id uuid, p_retired boolean)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_digest text;
  v_done jsonb;
  v_row public.privacy_data_stores;
begin
  perform public.command_actor(p_workspace_id, 'workspaceSettings', 'privacyRecords', 'not allowed to keep the privacy records', 'the privacy records are off');
  v_digest := md5(p_workspace_id::text || '|' || coalesce(p_id::text, '') || '|' || coalesce(p_retired::text, ''));
  v_done := public.request_begin(p_workspace_id, p_request_id, 'privacy_data_store_retire', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
  select * into v_row from public.privacy_data_stores where id = p_id and workspace_id = p_workspace_id for update;
  if v_row.id is null then
    raise exception 'no such data store of the business' using errcode = 'DKX06', detail = 'record_unknown';
  end if;
  if not coalesce(p_retired, true) and v_row.retired_at is not null and exists (
       select 1 from public.privacy_data_stores x
        where x.workspace_id = p_workspace_id and x.retired_at is null and lower(x.name) = lower(v_row.name)) then
    raise exception 'another active data store has this name' using errcode = 'DKX06', detail = 'name';
  end if;
  update public.privacy_data_stores set retired_at = case when coalesce(p_retired, true) then coalesce(retired_at, now()) end
   where id = v_row.id returning * into v_row;
  return public.request_finish(p_workspace_id, p_request_id, 'privacy_data_store_retire', v_digest,
    jsonb_build_object('id', v_row.id, 'retired', v_row.retired_at is not null));
end;
$fn$;
revoke execute on function public.privacy_data_store_retire_v1(uuid, uuid, uuid, boolean) from public, anon;
grant execute on function public.privacy_data_store_retire_v1(uuid, uuid, uuid, boolean) to authenticated;

-- ── 3. a notice names a policy ────────────────────────────────────────────────────────────────────────────
-- restates 0329: the retention is the words or a policy's id (a uuid), at least one of them
create or replace function public.privacy_notice_manifest_valid(p jsonb)
returns boolean
language sql immutable set search_path = public as $fn$
  select jsonb_typeof(p) = 'object'
     -- No credential-shaped key anywhere: the notice is public.
     and p::text !~* '"[a-z_]*(secret|password|token|api_key|apikey|credential|private_key)[a-z_]*"\s*:'
     and coalesce(btrim(p->'controller'->>'name'), '') <> ''
     and coalesce(btrim(p->'controller'->>'contact'), '') <> ''
     and coalesce(btrim(p->>'rights_contact'), '') <> ''
     and (coalesce(btrim(p->>'retention'), '') <> '' or p ? 'retention_policy_id')
     and (not p ? 'retention_policy_id' or (jsonb_typeof(p->'retention_policy_id') = 'string'
          and (p->>'retention_policy_id') ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'))
     and jsonb_typeof(p->'recipients') = 'array'
     and not exists (
       select 1 from jsonb_array_elements(p->'recipients') r
        where coalesce(btrim(r->>'name'), '') = ''
           or coalesce(r->>'role', '') not in ('processor', 'sub_processor', 'independent_controller')
           or coalesce(btrim(r->>'purpose'), '') = ''
           or coalesce(r->>'legal_basis', '') not in ('contract', 'legal_obligation',
                'legitimate_interest', 'consent', 'vital_interest', 'public_task')
           or jsonb_typeof(r->'data_categories') is distinct from 'array'
           or coalesce(btrim(r->>'region'), '') = ''
           or coalesce(r->>'transfer_mechanism', '') not in ('none_needed', 'adequacy',
                'scc', 'other', 'unknown')
           or jsonb_typeof(r->'essential') is distinct from 'boolean');
$fn$;
revoke execute on function public.privacy_notice_manifest_valid(jsonb) from public, anon;
grant execute on function public.privacy_notice_manifest_valid(jsonb) to authenticated;

-- restates 0329: a policy the manifest names is an active policy of the business the notice is published for
create or replace function public.publish_privacy_notice(
  p_workspace_id uuid, p_version text, p_manifest jsonb
) returns jsonb
language plpgsql security definer set search_path = public as $fn$
declare
  v_row public.privacy_notices;
begin
  if p_workspace_id is null then
    if not public.is_instance_operator() then
      raise exception 'only the operator of this installation publishes its privacy notice' using errcode = 'DKN01', detail = 'not_operator';
    end if;
  elsif auth.uid() is null or not public.is_owner_of(p_workspace_id) then
    raise exception 'only the owner publishes the privacy notice of a space' using errcode = 'DKN01', detail = 'not_owner';
  end if;
  if p_version is null or p_version !~ '^[0-9A-Za-z._-]{1,40}$' then
    raise exception 'a notice version is 1 to 40 letters, digits, dots, dashes or underscores' using errcode = 'DKX06', detail = 'notice_version';
  end if;
  if not public.privacy_notice_manifest_valid(p_manifest) then
    raise exception 'a notice names its controller, rights contact, retention and, per recipient, role, purpose, legal basis, data categories, region, transfer mechanism and whether it is essential — and holds no credential' using errcode = 'DKX06', detail = 'notice_manifest';
  end if;
  if p_manifest ? 'retention_policy_id' then
    if p_workspace_id is null then
      raise exception 'the installation''s notice names its retention in words' using errcode = 'DKX06', detail = 'policy';
    end if;
    perform public.retention_policy_active(p_workspace_id, (p_manifest ->> 'retention_policy_id')::uuid);
  end if;
  if exists (select 1 from public.privacy_notices n
              where n.space_id is not distinct from p_workspace_id
                and n.version = p_version) then
    perform public.refuse('DKX06', '{"reason": "notice_version_taken"}'::jsonb, 'that version was already published; publish a new one');
  end if;
  update public.privacy_notices n set status = 'superseded'
   where n.space_id is not distinct from p_workspace_id and n.status = 'published';
  insert into public.privacy_notices (space_id, version, manifest, published_by)
  values (p_workspace_id, p_version, p_manifest - 'seeded', auth.uid())
  returning * into v_row;
  return to_jsonb(v_row) - 'published_by';
end $fn$;
revoke execute on function public.publish_privacy_notice(uuid, text, jsonb) from public, anon;
grant execute on function public.publish_privacy_notice(uuid, text, jsonb) to authenticated;

-- the policy a business's notice names, as its readers see it: retired or not, it stays on the notice
create or replace function public.privacy_notice_policy_json(p_workspace_id uuid, p_manifest jsonb)
returns jsonb language sql stable set search_path = public as $fn$
  select jsonb_build_object('id', p.id, 'name', p.name, 'period_months', p.period_months, 'basis', p.basis,
                            'retired', p.retired_at is not null)
    from public.retention_policies p
   where p_manifest ? 'retention_policy_id' and p.workspace_id = p_workspace_id
     and p.id::text = p_manifest ->> 'retention_policy_id';
$fn$;
revoke execute on function public.privacy_notice_policy_json(uuid, jsonb) from public, anon, authenticated;

-- restates 0329: the business's notice carries the policy it names
create or replace function public.current_privacy_notice(p_workspace_id uuid default null)
returns jsonb
language sql stable security definer set search_path = public as $fn$
  select jsonb_build_object(
    'installation', (select jsonb_build_object('id', n.id, 'version', n.version,
                       'published_at', n.published_at, 'manifest', n.manifest)
                       from public.privacy_notices n
                      where n.space_id is null and n.status = 'published'),
    'workspace', case when p_workspace_id is not null and public.is_member_of(p_workspace_id) then
                   (select jsonb_build_object('id', n.id, 'version', n.version,
                       'published_at', n.published_at, 'manifest', n.manifest,
                       'retention_policy', public.privacy_notice_policy_json(n.space_id, n.manifest))
                      from public.privacy_notices n
                     where n.space_id = p_workspace_id and n.status = 'published')
                 end,
    'acknowledged', (select coalesce(jsonb_agg(jsonb_build_object(
                        'version', n.version, 'workspace_id', n.space_id,
                        'acknowledged_at', a.acknowledged_at, 'legacy', a.legacy)
                        order by a.acknowledged_at), '[]'::jsonb)
                       from public.privacy_notice_acknowledgments a
                       join public.privacy_notices n on n.id = a.notice_id
                      where a.user_id = auth.uid()))
   where auth.uid() is not null;
$fn$;
revoke execute on function public.current_privacy_notice(uuid) from public, anon;
grant execute on function public.current_privacy_notice(uuid) to authenticated;

-- ── 4. a hold names a policy ──────────────────────────────────────────────────────────────────────────────
-- audience: all row readers
alter table public.retention_holds
  add column if not exists retention_policy_id uuid references public.retention_policies (id);
-- a compiled form of the stamp function cached earlier in the session rebuilds a row without the new column
alter function public.system_columns_stamp() cost 100;

-- restates 0604: the policy a hold names
create or replace function public.retention_holds_json(p_hold public.retention_holds)
returns jsonb
language sql stable set search_path = public as $fn$
  select jsonb_build_object('id', p_hold.id, 'workspace_id', p_hold.workspace_id,
    'issuer_site_id', p_hold.issuer_site_id, 'class', p_hold.doc_class, 'reason', p_hold.reason,
    'placed_at', p_hold.placed_at, 'released_at', p_hold.released_at,
    'release_reason', p_hold.release_reason, 'retention_policy_id', p_hold.retention_policy_id);
$fn$;
revoke execute on function public.retention_holds_json(public.retention_holds) from public, anon, authenticated;

-- restates 0604 (place_retention_hold): one defaulted parameter, the policy the hold names
drop function if exists public.place_retention_hold(uuid, uuid, text, text);
create or replace function public.place_retention_hold(
  p_workspace_id uuid, p_issuer_site_id uuid, p_doc_class text, p_reason text, p_retention_policy_id uuid default null)
returns jsonb
language plpgsql security definer set search_path = public as $fn$
declare
  v_hold public.retention_holds;
begin
  perform public.retention_hold_writer(p_workspace_id);
  if p_issuer_site_id is not null and not exists (
       select 1 from public.sites s where s.id = p_issuer_site_id and s.workspace_id = p_workspace_id) then
    raise exception 'the issuer is not a site of this workspace' using errcode = 'DKX07', detail = 'hold_issuer';
  end if;
  if p_doc_class is not null and not exists (
       select 1 from public.tax_reference t where t.domain = 'retention' and t.key = p_doc_class) then
    raise exception 'no retention rule knows this class of record' using errcode = 'DKX07', detail = 'hold_class';
  end if;
  if char_length(btrim(coalesce(p_reason, ''))) not between 1 and 500 then
    raise exception 'a hold names its reason' using errcode = 'DKX07', detail = 'hold_reason';
  end if;
  if p_retention_policy_id is not null then
    perform public.retention_policy_active(p_workspace_id, p_retention_policy_id);
  end if;
  -- One active hold per scope: a second tap does not stack a duplicate.
  if exists (select 1 from public.retention_holds h
              where h.workspace_id = p_workspace_id and h.released_at is null
                and h.issuer_site_id is not distinct from p_issuer_site_id
                and h.doc_class is not distinct from p_doc_class) then
    raise exception 'this hold is already in place' using errcode = '23505';
  end if;
  insert into public.retention_holds (workspace_id, issuer_site_id, doc_class, reason, placed_by, retention_policy_id)
  values (p_workspace_id, p_issuer_site_id, p_doc_class, btrim(p_reason), auth.uid(), p_retention_policy_id)
  returning * into v_hold;
  return public.retention_holds_json(v_hold);
end;
$fn$;
revoke execute on function public.place_retention_hold(uuid, uuid, text, text, uuid) from public, anon;
grant execute on function public.place_retention_hold(uuid, uuid, text, text, uuid) to authenticated;

-- ── 5. the two tables join the business's export ─────────────────────────────────────────────────────────────
-- restates 1027 (export_workspace_records), from the live definition
CREATE OR REPLACE FUNCTION public.export_workspace_records(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_tables text[] := array[
    -- configuration, readable (the XML stays the re-importable copy)
    'sites', 'fee_bands', 'packages', 'credit_products', 'vat_rates',
    'accessories', 'seat_accessories', 'closure_days', 'validation_policies',
    'workspace_roles', 'workspace_role_members', 'workspace_field_definitions',
    'workspace_field_values', 'number_sequences', 'charging_stations',
    'plan_images', 'setting_values',
    -- member accounts
    'member_credits', 'member_credit_uses', 'price_negotiations',
    'quota_extensions', 'usage_records', 'invoice_matches', 'invoice_reminders',
    'invoice_dunning_holds', 'tax_exemption_certificates',
    -- purchases, premises, assets, books
    'suppliers', 'purchase_documents', 'purchase_lines', 'purchase_obligations',
    'outgoing_payments', 'expense_schedules', 'expense_occurrences',
    'expense_repartitions', 'premises_leases', 'lease_terms',
    'lease_settlements', 'room_rentals', 'room_rental_fees', 'workspace_assets',
    'asset_valuation_batches', 'asset_valuation_rows', 'book_profiles',
    'book_accounts', 'book_mappings', 'book_periods', 'vat_declarations',
    'einvoice_inbox',
    -- people the space is accountable to
    'guest_participations', 'rights_requests',
    -- #3307 the orders to the suppliers
    'purchase_orders', 'purchase_order_lines', 'purchase_order_sends',
    'purchase_order_receipts', 'purchase_order_receipt_lines',
    -- #3308 the passes the space sells and the passes it sold
    'guest_pass_offers', 'guest_passes',
    -- #3824 the goods ledger
    'item_units', 'item_codes', 'stock_locations', 'stock_lots', 'stock_movements',
    'stock_balances',
    -- #4362 the tags bound to items, places and pieces, and the named pieces
    'stock_tags', 'stock_tagged_units', 'stock_movement_units',
    'stock_handling_units', 'stock_handling_unit_lines', 'stock_handling_unit_pieces', 'stock_movement_handling_units',
    'stock_repacks', 'stock_repack_lines',
    -- #4184 the counter's receipts, their lines and their tenders
    'counter_receipts', 'counter_receipt_lines', 'counter_tenders', 'counter_refunds',
    -- #4367 the tills, their sessions, the cash entries and the day closes
    'counter_tills', 'counter_till_sessions', 'counter_cash_entries', 'counter_day_closes',
    -- #4373 the sales a till made offline, as the server received them
    'counter_offline_sales',
    -- #4164 the billing identity of each customer the business invoices
    'billing_parties',
    -- #4166 the customer quotes, their revisions, the decisions the issuer recorded and
    -- the conversions into invoices
    'customer_quotes', 'customer_quote_revisions', 'customer_quote_decisions',
    'customer_quote_conversions',
    -- #4169 the variants and the supplier's article
    'item_dimensions', 'item_dimension_values', 'item_variants', 'item_variant_values',
    'supplier_item_mappings',
    -- #4171 what was put away from a delivery
    'stock_receipt_allocations',
    -- #4170 the transfers between sites and what each loaded
    'stock_transfers', 'stock_transfer_lines',
    -- #4294 the reorder points
    'stock_reorder_points', 'item_groups', 'item_group_history',
    -- #4172 the returns, and what each line reversed
    'stock_returns', 'stock_reversals',
    -- #4172 the counts and their decisions
    'stock_counts',
    -- #4295 the plans, the tasks and their lines
    'stock_count_plans', 'stock_count_tasks', 'stock_count_task_lines',
    -- #4178 the engagements of the services ordered, their steps and the invoice
    -- lines that billed a direct commitment
    'service_fulfilments', 'service_fulfilment_transitions', 'service_fulfilment_invoice_links',
    -- #4436 the track IDs frozen on the goods lines of an issued invoice
    'invoice_line_tracks',
    -- #4442 the units of measure of the business and their conversions
    'workspace_units', 'unit_conversions', 'expense_categories', 'supplier_contact_roles', 'supplier_contacts', 'payment_term_profiles', 'service_categories', 'accounting_export_profiles', 'retention_policies', 'privacy_data_stores',
    -- #4476 the copies printed of a counter receipt
    'counter_receipt_copies'];
  v_left_out text[] := public.system_column_names() || array['workspace_id', 'source_xml'];
  v_table text;
  v_columns text[];
  v_rows jsonb;
  v_out jsonb := '[]'::jsonb;
begin
  if auth.uid() is null or not public.has_permission(p_workspace_id, 'exportData') then
    raise exception 'only someone who may export this workspace''s data reads its records'
      using errcode = 'DKN01';
  end if;
  foreach v_table in array v_tables loop
    -- the sessions, their entries and the day closes carry the expected cash and the differences: the finances' to export
    if v_table in ('counter_till_sessions', 'counter_cash_entries', 'counter_day_closes', 'counter_offline_sales', 'invoice_line_tracks') and not public.has_permission(p_workspace_id, 'viewFinances') then
      continue;
    end if;
    select array_agg(c.column_name::text order by c.ordinal_position) into v_columns
      from information_schema.columns c
     where c.table_schema = 'public' and c.table_name = v_table
       and c.column_name <> all (v_left_out);
    execute format(
      'select coalesce(jsonb_agg(jsonb_build_array(%s) order by created_datetime), ''[]''::jsonb)
         from public.%I where workspace_id = $1',
      (select string_agg(format('%I', c), ', ') from unnest(v_columns) c), v_table)
      into v_rows using p_workspace_id;
    v_out := v_out || jsonb_build_array(jsonb_build_object(
      'table', v_table, 'columns', to_jsonb(v_columns), 'rows', v_rows));
  end loop;
  return v_out;
end;
$function$;
revoke execute on function public.export_workspace_records(uuid) from public, anon;

-- ── the builtin association template writes the feature flags: it names every feature of the tree, privacyRecords (#4534) among them (dart run tool/build_builtin_templates.dart) ──
-- restates 1027
insert into public.workspace_templates
  (key, name, description, sort_order, visibility, schema_version, template_version,
   tags, entities, configuration, floor_plan)
values (
  'association_fr',
  'Association de coworking (France)',
  'Pour une association de coworking en France : demi-journées de 7 h à 13 h et de 13 h à 19 h du lundi au vendredi, jours fériés de l''année et de la suivante, cotisations à 50 % et 100 %, deux carnets prépayés pour qui ne cotise pas, les rôles du bureau, un calendrier où se prennent les validations, les mots de l''association, et deux étages prêts à réserver.',
  1,
  'builtin',
  1,
  1,
  array['association', 'coworking', 'france'],
  array['identity', 'tariffs', 'credit_products', 'floor_plan', 'booking_rules', 'closure_days', 'lexicon', 'workspace_roles', 'features'],
  $cfg${"workspace":{"default_locale":"fr","vat_regime":"not_subject","booking_rules":{"granularity":"half_day","open_weekdays":[1,2,3,4,5],"work_start_minutes":420,"half_boundary_minutes":780,"work_end_minutes":1140,"max_series_days":180,"advance_horizon_days":90,"max_duration_minutes":1440,"min_duration_minutes":30},"subscription_levels":{"allow_custom":false,"extra_levels":[],"enabled_presets":[50,100]},"feature_flags":{"accessorySupplements":false,"accountingBook":false,"accountingConnectors":false,"accountingExportProfiles":false,"accountingPeriods":false,"adminInvoicing":false,"adminLevelAssign":false,"adminSeatBlocking":false,"assetRegister":false,"autoCheckInOut":false,"badgeSignIn":false,"bankImport":false,"biReportDesigner":false,"billingCustomers":false,"bookForOthers":true,"bookingGate":true,"bookingPolicies":true,"calendarFileExport":true,"calendarHub":true,"calendarTab":true,"calendarValidations":true,"calendarViews":true,"capacityKpi":false,"captureProtection":true,"carnets":true,"coOwner":false,"configurableSettings":false,"configurationTransfer":false,"counterCashReasons":false,"counterEmbeddedTerminal":false,"counterOfflineCash":false,"counterReceiptPrinter":false,"counterReceipts":false,"counterStockOnKeys":false,"counterTillLayout":false,"counterTillSessions":false,"customFields":false,"customRoles":true,"customerQuotes":false,"dataAccessLog":false,"dataExport":true,"dataReport":true,"decisionSurface":false,"deletionRequests":true,"demoMode":false,"deployments":false,"documents":true,"dunning":false,"einvoiceCustomerDelivery":false,"environmentPairs":false,"eventsTab":false,"expenseCategories":false,"expenseRepartition":false,"expenseRepartitionWizard":false,"externalRooms":false,"financeFaces":true,"foreignCurrencyPurchases":false,"formHelpHints":true,"guestParticipation":false,"guestPasses":false,"holidayImport":false,"inputVat":false,"instanceWizard":false,"invoiceAddressWindow":false,"invoiceEmail":false,"invoiceJourney":false,"invoicePdfTemplate":false,"invoiceSettlement":false,"invoicing":true,"invoicingWizard":false,"kioskEnrolment":false,"kioskMemberPhotos":false,"kioskMode":false,"letterStandard":false,"levelBooking":false,"managedProfileAccess":false,"managedProfiles":false,"mcpAccess":false,"meetingRooms":false,"memberAccountMenu":false,"memberDataExport":true,"memberEnvironments":false,"memberGettingStarted":true,"memberNotifications":true,"memberOrigin":false,"memberPage":false,"memberPaymentTerms":false,"memberReports":false,"membersDirectory":false,"messageForwarding":true,"messageGestures":true,"messageMentions":true,"messagesHub":true,"moneyTab":true,"mtdSubmission":false,"multiSite":false,"navigationStyle":true,"nfcBadges":false,"nfcSeatTags":false,"notificationGrouping":false,"numberSequences":false,"onlinePayments":false,"organisation":true,"parking":false,"paymentReminders":false,"paymentTermProfiles":false,"pdfExport":true,"personalInfo":true,"personalShell":false,"placeBooking":true,"placeFeedback":true,"planDecor":true,"planMemberPhotos":false,"planObjectDelete":true,"premisesLease":false,"priceNegotiations":false,"privacyRecords":false,"publicHolidays":false,"publicListings":false,"purchaseAnalytics":false,"purchaseOrders":false,"purchases":false,"pushNotifications":true,"qrBadges":false,"quickSearch":true,"recapitulativeStatement":false,"recordingPrivacy":false,"regionalFormats":true,"reminderEmail":false,"reportDesignExchange":false,"reportDesigner":false,"reportLayouts":false,"reportTexts":false,"richMessageRefs":true,"roleAssignment":true,"roleManagement":true,"salesTax":false,"scheduledExpenses":false,"seatDayTimeline":true,"seriesBooking":true,"serviceCategories":false,"serviceFulfilment":false,"services":true,"settlementFold":false,"setupGuide":true,"singleRoomLevelNames":true,"spaceInquiries":true,"spaceQrCodes":true,"standaloneInvoicing":false,"stockCountReasons":false,"stockCounts":false,"stockCycleCounts":false,"stockExpiryReport":false,"stockHandlingUnits":false,"stockItemGroups":false,"stockLabels":false,"stockLots":false,"stockManagement":false,"stockReceiving":false,"stockReorder":false,"stockReturns":false,"stockScanning":false,"stockTagReads":false,"stockTags":false,"stockTakeOut":false,"subscriptionInvoices":false,"supplierContacts":false,"supplyClassification":false,"supplyExpenses":false,"taskRecorder":false,"tillCategories":false,"uiAnimations":true,"uniqueMonograms":true,"unitsOfMeasure":false,"usageInvoices":false,"usageRecords":false,"usageReport":false,"validationChain":false,"validationScopes":false,"vatCounterparty":false,"vatDeclarations":false,"vatGroups":false,"vatManagement":false,"vatRateHistory":false,"vatReport":false,"viesVerification":false,"webMcp":false,"whatsappIntegration":false,"workingHours":true,"workspaceBranding":false,"workspaceLibrary":false,"workspaceOverview":false,"workspaceStatus":false,"workspaceVocabulary":true},"lexicon":{"fr":{"spaceKindSeat":"Place","spaceKindLevel":"Étage","shellReserveButton":"Réservations"}}},"tables":{"fee_bands":[{"from_pct":0,"to_pct":50,"fee_cents":5000,"overage_fee_cents":0},{"from_pct":50,"to_pct":100,"fee_cents":10000,"overage_fee_cents":0}],"workspace_roles":[{"key":"tresorier","names":{"fr":"Trésorier·ère","en":"Treasurer","de":"Kassenwart","es":"Tesorero/a","it":"Tesoriere"},"permissions":["viewFinances","issueInvoices","manageBilling","approveExpenses","exportData"],"sort_order":1,"active":true},{"key":"secretaire","names":{"fr":"Secrétaire","en":"Secretary","de":"Schriftführer","es":"Secretario/a","it":"Segretario"},"permissions":["manageMembers","manageDocuments","viewPersonalData"],"sort_order":2,"active":true},{"key":"referent_salle","names":{"fr":"Référent·e de salle","en":"Room steward","de":"Raumverantwortlicher","es":"Responsable de sala","it":"Referente di sala"},"permissions":["manageReservations","manageValidation","operateKiosk"],"sort_order":3,"active":true}],"credit_products":[{"name":"Carnet 10 demi-journées","half_days":10,"price_cents":5000,"validity_months":null,"active":true,"sort_order":1},{"name":"Carnet 20 demi-journées","half_days":20,"price_cents":8000,"validity_months":null,"active":true,"sort_order":2}]},"holidays":{"years":2}}$cfg$::jsonb,
  $tpl$[{"name":"Rez-de-chaussée","sort_order":0,"bookable_as_whole":false,"price_cents":0,"background_path":"","site":null,"images":[],"offices":[{"name":"Salle principale","color":0,"bookable_as_whole":true,"price_cents":0,"x":0,"y":0,"w":40,"h":24,"desks":[{"name":"Table 1","x":2,"y":2,"w":14,"h":8,"bookable_as_whole":true,"price_cents":0,"seats":[{"name":"A1","x":4,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]},{"name":"A2","x":12,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]}]},{"name":"Table 2","x":22,"y":2,"w":14,"h":8,"bookable_as_whole":true,"price_cents":0,"seats":[{"name":"B1","x":24,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]},{"name":"B2","x":32,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]}]}]}]},{"name":"Étage","sort_order":1,"bookable_as_whole":false,"price_cents":0,"background_path":"","site":null,"images":[],"offices":[{"name":"Salle du haut","color":0,"bookable_as_whole":true,"price_cents":0,"x":0,"y":0,"w":40,"h":24,"desks":[{"name":"Table 3","x":2,"y":2,"w":14,"h":8,"bookable_as_whole":true,"price_cents":0,"seats":[{"name":"C1","x":4,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]},{"name":"C2","x":12,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]}]},{"name":"Table 4","x":22,"y":2,"w":14,"h":8,"bookable_as_whole":true,"price_cents":0,"seats":[{"name":"D1","x":24,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]},{"name":"D2","x":32,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]}]}]}]}]$tpl$::jsonb
)
on conflict (key) where owner_workspace_id is null do update
  set name = excluded.name,
      description = excluded.description,
      sort_order = excluded.sort_order,
      schema_version = excluded.schema_version,
      template_version = public.workspace_templates.template_version + 1,
      tags = excluded.tags,
      entities = excluded.entities,
      configuration = excluded.configuration,
      floor_plan = excluded.floor_plan;

-- ── the setup levels name privacyRecords (dart run tool/build_setup_steps.dart, #2923) ──
-- restates 1027
create or replace function public.setup_level_catalogue()
returns jsonb language sql immutable set search_path = public as $fn$
  select $json${"processes":[{"process":"bookings","levels":[{"level":"none","features":[],"needs":[]},{"level":"simple","features":["seriesBooking","bookForOthers","spaceQrCodes","workingHours","planObjectDelete","bookingPolicies","seatDayTimeline","bookingGate","singleRoomLevelNames","calendarFileExport","placeFeedback","planDecor","placeBooking"],"needs":[]},{"level":"resources","features":["adminSeatBlocking","levelBooking","adminLevelAssign","planMemberPhotos","multiSite","publicHolidays","holidayImport","guestParticipation","meetingRooms","parking","externalRooms"],"needs":[]},{"level":"measured","features":["kioskMode","nfcBadges","autoCheckInOut","nfcSeatTags","qrBadges","kioskMemberPhotos","badgeSignIn","capacityKpi","kioskEnrolment"],"needs":[]}]},{"process":"community","levels":[{"level":"basic","features":["calendarTab","eventsTab","pushNotifications","membersDirectory","memberNotifications","deletionRequests","roleManagement","notificationGrouping","calendarHub","richMessageRefs","personalInfo","messageGestures","calendarViews","messagesHub","memberPage","messageForwarding","captureProtection","roleAssignment","messageMentions"],"needs":[]},{"level":"organised","features":["whatsappIntegration","coOwner","validationScopes","validationChain","calendarValidations","managedProfiles","managedProfileAccess","memberOrigin","customRoles","customFields"],"needs":[]}]},{"process":"money","levels":[{"level":"none","features":[],"needs":[]},{"level":"statements","features":["moneyTab","services","accessorySupplements","memberReports","dataAccessLog","financeFaces","priceNegotiations","serviceCategories"],"needs":[]},{"level":"invoices","features":["invoicing","adminInvoicing","invoicePdfTemplate","invoiceAddressWindow","dunning","paymentReminders","usageRecords","reportDesignExchange","reportLayouts","numberSequences","workspaceStatus","memberPaymentTerms","reportTexts","usageReport","letterStandard","subscriptionInvoices","usageInvoices","invoiceSettlement","invoiceJourney","reportDesigner","invoicingWizard","settlementFold","carnets","guestPasses","reminderEmail","invoiceEmail","standaloneInvoicing","billingCustomers","customerQuotes","serviceFulfilment","paymentTermProfiles"],"needs":[]}]},{"process":"payments","levels":[{"level":"off","features":[],"needs":[]},{"level":"online","features":["onlinePayments"],"needs":[{"process":"money","level":"statements"}]}]},{"process":"tax","levels":[{"level":"none","features":[],"needs":[]},{"level":"vat","features":["vatManagement","vatDeclarations","vatGroups","vatRateHistory","vatCounterparty","vatReport","supplyClassification","viesVerification","recapitulativeStatement","inputVat","salesTax"],"needs":[{"process":"money","level":"invoices"}]},{"level":"books","features":["einvoiceCustomerDelivery","accountingBook","accountingPeriods","accountingConnectors","bankImport","mtdSubmission","accountingExportProfiles"],"needs":[{"process":"money","level":"invoices"}]}]},{"process":"purchases","levels":[{"level":"none","features":[],"needs":[]},{"level":"expenses","features":["supplyExpenses","expenseRepartitionWizard","scheduledExpenses","expenseRepartition","expenseCategories","supplierContacts"],"needs":[{"process":"money","level":"invoices"}]},{"level":"full","features":["purchases","premisesLease","assetRegister","purchaseAnalytics","foreignCurrencyPurchases","purchaseOrders","stockManagement","stockLots","stockReceiving","stockTakeOut","stockReorder","stockReturns","stockCounts","stockCycleCounts","stockItemGroups","stockTags","stockScanning","counterReceipts","counterTillSessions","stockTagReads","stockExpiryReport","stockHandlingUnits","counterOfflineCash","unitsOfMeasure","counterTillLayout","counterReceiptPrinter","counterEmbeddedTerminal","counterCashReasons","stockLabels","counterStockOnKeys","tillCategories","stockCountReasons"],"needs":[{"process":"money","level":"invoices"}]}]},{"process":"presentation","levels":[{"level":"basic","features":["uniqueMonograms"],"needs":[]},{"level":"branded","features":["workspaceVocabulary","workspaceBranding"],"needs":[]},{"level":"public","features":["publicListings","spaceInquiries"],"needs":[]}]},{"process":"operations","levels":[{"level":"basic","features":["pdfExport","dataExport","documents","formHelpHints","uiAnimations","regionalFormats","memberDataExport","navigationStyle","demoMode","memberAccountMenu","memberGettingStarted","setupGuide","dataReport","quickSearch","organisation","privacyRecords"],"needs":[]},{"level":"insight","features":["decisionSurface","biReportDesigner","workspaceOverview"],"needs":[]},{"level":"advanced","features":["environmentPairs","deployments","configurationTransfer","instanceWizard","memberEnvironments","workspaceLibrary","configurableSettings"],"needs":[]}]},{"process":"assistant","levels":[{"level":"off","features":[],"needs":[]},{"level":"on","features":["recordingPrivacy","mcpAccess","taskRecorder","webMcp"],"needs":[]}]}],"presets":[{"preset":"essentiel","levels":[{"process":"bookings","level":"simple"},{"process":"community","level":"basic"},{"process":"money","level":"statements"},{"process":"payments","level":"off"},{"process":"tax","level":"none"},{"process":"purchases","level":"none"},{"process":"presentation","level":"basic"},{"process":"operations","level":"basic"},{"process":"assistant","level":"off"}]},{"preset":"standard","levels":[{"process":"bookings","level":"resources"},{"process":"community","level":"organised"},{"process":"money","level":"invoices"},{"process":"payments","level":"off"},{"process":"tax","level":"none"},{"process":"purchases","level":"expenses"},{"process":"presentation","level":"branded"},{"process":"operations","level":"insight"},{"process":"assistant","level":"off"}]},{"preset":"complet","levels":[{"process":"bookings","level":"measured"},{"process":"community","level":"organised"},{"process":"money","level":"invoices"},{"process":"payments","level":"online"},{"process":"tax","level":"books"},{"process":"purchases","level":"full"},{"process":"presentation","level":"public"},{"process":"operations","level":"advanced"},{"process":"assistant","level":"off"}]}]}$json$::jsonb;
$fn$;
revoke execute on function public.setup_level_catalogue() from public, anon, authenticated;

select public.set_deskilo_schema_version(1036);
