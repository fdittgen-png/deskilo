-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (five tables, one column, one setting; counter_readiness_v1 and counter_session_open_v1 take one defaulted parameter
-- more; counter_require_operation and counter_receipts_tse_gate restated; counter_receipt_finalize_v1 patched at one
-- anchor; new owner commands for the evidence, the exemption and the reopening after a TSE outage)
--
-- #4932 -- a till is commissioned before it sells, and is checked again where it matters (decisions of 14 Dec 2026 on
-- #4932).
--   * Readiness requires every applicable mandatory operation. Which operations are mandatory is data
--     (`counter_mandatory_operations`): issuing a receipt and reconciling a tender always; settling an invoice wherever
--     the registry offers it (a country that states it unavailable with its reason, as France and Germany do until
--     their signing is built, does not offer it); signing in Germany under the register obligation. A mandatory
--     operation the registry has no row for, a missing adapter or one turned off makes the business not ready.
--   * Commissioning evidence: which evidence counts is data per country and case (`counter_evidence_kinds`; another
--     country adds rows, not code). France: the certificate or attestation of the app release, and the installation id
--     of each till. Germany: the TSE certification of the connected TSS, and the provider's client registration of each
--     till. The owner records evidence (`counter_evidence`, append-only: the newest record of a kind counts). A record
--     binds the country it was made in, the site of its till, the release it names, or the TSS it was made for: a
--     changed country, site, release or TSS makes it stale. A record past its validity date is expired.
--   * Germany: the TSE must be connected live (a test TSS never commissions a till), and each till's client registered.
--   * The exemption: the owner only grants one, with a basis and an expiry, both required. It is kept as granted
--     (append-only, with who and when). While it runs, readiness says "exempt until"; once it passes, the till falls back
--     to not commissioned.
--   * The recheck: the state is computed when it is read, never stored, so a configuration change (the declaration,
--     the country, the TSE connection, the site of a till, the release) applies at the next check. It is checked when a
--     session opens (the till and the release the app opens it with), in counter_require_operation for issuing a
--     receipt and settling an invoice, and in the finalize before anything is numbered or taken (the sale's till and
--     the release of its session). A request already answered is answered again as it was (its request id), so the
--     recovery of an ambiguous earlier result stays.
--   * The German outage: a till keeps selling while its TSE does not answer; each such receipt carries the TSE failure
--     and the start of its outage; the outage's start and end are recorded per till (1067). After the cutoff
--     (`counter.tse_outage_cutoff_hours`, 48 by default: a product default, not a legal threshold) a new sale is refused
--     until the TSE answers or the owner records a reasoned decision (`counter_tse_reopenings`), which reopens selling
--     for one more period.
-- Refusals: DKL01 `not_commissioned` (with what is missing) and `tse_outage_cutoff`; DKL02 for a command's shape
-- (`evidence_kind`, `evidence_scope`, `evidence_reference`, `evidence_release`, `evidence_valid_until`, `tse_disconnected`,
-- `exemption`, `reopen_reason`, `outage`, `release`, `session_open_shape`); DKL03 `commissioning_kept`; DKN01 not the
-- owner.

-- ── 1. the mandatory operations ─────────────────────────────────────────────────────────────────────────────────────
create table public.counter_mandatory_operations (
  country_code text not null check (country_code ~ '^([A-Z]{2}|\*)$'),
  regime text not null check (regime in ('none', 'register_required')),
  operation text not null check (operation in ('issue_receipt', 'correct_receipt', 'reconcile_tender', 'sign_fiscal', 'export_fiscal', 'settle_invoice')),
  applies text not null default 'always' check (applies in ('always', 'offered')),
  primary key (country_code, regime, operation)
);
select public.ensure_system_columns('counter_mandatory_operations');
select public.ensure_table_guards('public.counter_mandatory_operations');
comment on table public.counter_mandatory_operations is
  'Reference data, written by migrations: the operations a till must have supported before it is ready, per country (* for every country) and declared case. always: required; offered: required unless the registry states it unavailable for the country (#4932).';

insert into public.counter_mandatory_operations (country_code, regime, operation, applies) values
  ('*', 'none', 'issue_receipt', 'always'),
  ('*', 'none', 'reconcile_tender', 'always'),
  ('*', 'none', 'settle_invoice', 'offered'),
  ('*', 'register_required', 'issue_receipt', 'always'),
  ('*', 'register_required', 'reconcile_tender', 'always'),
  ('*', 'register_required', 'settle_invoice', 'offered'),
  ('DE', 'register_required', 'sign_fiscal', 'always');

-- ── 2. the evidence that counts, per country ────────────────────────────────────────────────────────────────────────
create table public.counter_evidence_kinds (
  country_code text not null check (country_code ~ '^[A-Z]{2}$'),
  regime text not null check (regime in ('none', 'register_required')),
  kind text not null check (kind ~ '^[a-z][a-z0-9_]{1,39}$'),
  scope text not null check (scope in ('business', 'till')),
  binds text not null default 'none' check (binds in ('none', 'release', 'tse')),
  primary key (country_code, regime, kind)
);
select public.ensure_system_columns('counter_evidence_kinds');
select public.ensure_table_guards('public.counter_evidence_kinds');
comment on table public.counter_evidence_kinds is
  'Reference data, written by migrations: the commissioning evidence a till needs per country and declared case, for the business or for each till, and what a record binds (the app release, the connected TSS) (#4932).';

insert into public.counter_evidence_kinds (country_code, regime, kind, scope, binds) values
  ('FR', 'register_required', 'release_certificate', 'business', 'release'),
  ('FR', 'register_required', 'installation', 'till', 'none'),
  ('DE', 'register_required', 'tse_certification', 'business', 'tse'),
  ('DE', 'register_required', 'client_registration', 'till', 'tse');

-- ── 3. the evidence recorded, the exemptions, the reopenings ────────────────────────────────────────────────────────
create table public.counter_evidence (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  till_id uuid,
  country_code text not null check (country_code ~ '^[A-Z]{2}$'),
  kind text not null check (kind ~ '^[a-z][a-z0-9_]{1,39}$'),
  reference text not null check (char_length(btrim(reference)) between 1 and 200),
  site_id uuid,
  binding text check (binding is null or char_length(binding) between 1 and 100),
  valid_until date,
  recorded_by_member_id uuid not null,
  recorded_at timestamptz not null default clock_timestamp(),
  foreign key (workspace_id, till_id) references public.counter_tills (workspace_id, id),
  foreign key (workspace_id, recorded_by_member_id) references public.members (workspace_id, id)
);
select public.ensure_system_columns('counter_evidence');
select public.ensure_table_guards('public.counter_evidence', array['manageSites']);
create index counter_evidence_latest on public.counter_evidence (workspace_id, kind, till_id, recorded_at desc);
comment on table public.counter_evidence is
  'The commissioning evidence the owner recorded, never edited: the newest record of a kind (per till for a till''s kind) counts (#4932).';

create table public.counter_exemptions (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  country_code text not null check (country_code ~ '^[A-Z]{2}$'),
  basis text not null check (char_length(btrim(basis)) between 1 and 1000),
  expires_at timestamptz not null,
  granted_by_member_id uuid not null,
  granted_at timestamptz not null default now(),
  check (expires_at > granted_at),
  foreign key (workspace_id, granted_by_member_id) references public.members (workspace_id, id)
);
select public.ensure_system_columns('counter_exemptions');
select public.ensure_table_guards('public.counter_exemptions', array['manageSites']);
create index counter_exemptions_latest on public.counter_exemptions (workspace_id, expires_at desc);
comment on table public.counter_exemptions is
  'The owner''s exemptions from the commissioning of the tills, never edited: its basis, its expiry, who granted it and when (#4932).';

create table public.counter_tse_reopenings (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  outage_id uuid not null,
  reason text not null check (char_length(btrim(reason)) between 1 and 1000),
  decided_by_member_id uuid not null,
  decided_at timestamptz not null default now(),
  open_until timestamptz not null,
  check (open_until > decided_at),
  foreign key (workspace_id, outage_id) references public.counter_tse_outages (workspace_id, id),
  foreign key (workspace_id, decided_by_member_id) references public.members (workspace_id, id)
);
select public.ensure_system_columns('counter_tse_reopenings');
select public.ensure_table_guards('public.counter_tse_reopenings', array['manageSites']);
create index counter_tse_reopenings_outage on public.counter_tse_reopenings (outage_id, open_until desc);
comment on table public.counter_tse_reopenings is
  'The owner''s reasoned decisions to sell on past the cutoff of a TSE outage, each for one more period, never edited (#4932).';

-- what was recorded stays as it was recorded: a later record replaces it in effect, never in place
create or replace function public.counter_commissioning_kept()
returns trigger language plpgsql set search_path = public as $fn$
begin
  perform public.refuse('DKL03', '{"reason": "commissioning_kept"}'::jsonb, 'a commissioning record is kept as it was recorded');
  return null;
end;
$fn$;
revoke execute on function public.counter_commissioning_kept() from public, anon, authenticated;
create trigger counter_evidence_kept before update on public.counter_evidence
  for each row execute function public.counter_commissioning_kept();
create trigger counter_exemptions_kept before update on public.counter_exemptions
  for each row execute function public.counter_commissioning_kept();
create trigger counter_tse_reopenings_kept before update on public.counter_tse_reopenings
  for each row execute function public.counter_commissioning_kept();

-- the app release a session was opened with: the release its commissioning was checked for
alter table public.counter_till_sessions add column app_release text
  check (app_release is null or char_length(app_release) between 1 and 100);
-- audience: all row readers (the release beside the till and the float of the session)
-- while the commissioning only warns, a session opened and a receipt made on a till not commissioned say so
alter table public.counter_till_sessions add column uncommissioned boolean not null default false;
alter table public.counter_receipts add column uncommissioned boolean not null default false;

-- ── 4. the cutoff ───────────────────────────────────────────────────────────────────────────────────────────────────
-- BEGIN GENERATED SEED (dart run tool/build_settings_seed.dart)
insert into public.setting_definitions
  (key, type, default_value, min_value, max_value, unit, group_key, scopes,
   edit_permission, floor_value, editable, choices, source, note)
values
('counter.tse_outage_cutoff_hours', 'int', '48'::jsonb, 1, 720, 'hours', 'business', array['workspace'], 'workspaceSettings', null, true, null, 'till commissioning (#4932)', 'How long a till in Germany keeps selling while its TSE does not answer, in hours from the start of the outage. Each sale meanwhile is marked as a TSE failure. After it, new sales are refused until the TSE answers or the owner reopens selling for one more period with a reason. A product default, not a legal threshold: have its legal basis confirmed by a tax adviser.'),
('counter.commissioning_mode', 'enum', '"warn"'::jsonb, null, null, '', 'business', array['workspace'], 'workspaceSettings', null, false, '["warn","enforce"]'::jsonb, 'till commissioning (#4932)', 'Whether the commissioning of the tills only warns (warn: a till not commissioned keeps opening and selling, says so, and each session and receipt records it) or is enforced (enforce: it opens and sells only commissioned, and a German till stops new sales past the TSE outage cutoff). Only the owner switches it, with the evidence or an exemption in place at that moment.')
on conflict (key) do nothing;
-- END GENERATED SEED

-- ── 5. the state, computed where it is read ─────────────────────────────────────────────────────────────────────────
create or replace function public.counter_tse_outage_cutoff(p_workspace_id uuid)
returns interval language sql stable security definer set search_path = public as $fn$
  select make_interval(hours => (public.setting_value(p_workspace_id, 'counter.tse_outage_cutoff_hours') #>> '{}')::int)
$fn$;
revoke execute on function public.counter_tse_outage_cutoff(uuid) from public, anon, authenticated;

-- The open outages of a till (of every till with none named): when each started, when its cutoff falls, until when the
-- owner reopened it, and whether selling is stopped now.
create or replace function public.counter_tse_outage_state(p_workspace_id uuid, p_till_id uuid)
returns jsonb language sql stable security definer set search_path = public as $fn$
  select coalesce(jsonb_agg(jsonb_build_object(
           'outage_id', o.id, 'till_id', o.till_id, 'started_at', o.started_at, 'reason', o.reason,
           'cutoff_at', o.started_at + c.cutoff, 'reopened_until', r.open_until,
           'blocked', now() >= o.started_at + c.cutoff and (r.open_until is null or r.open_until <= now()))
           order by o.started_at), '[]'::jsonb)
    from public.counter_tse_outages o
    cross join (select public.counter_tse_outage_cutoff(p_workspace_id) as cutoff) c
    left join lateral (select max(x.open_until) as open_until from public.counter_tse_reopenings x
                        where x.workspace_id = o.workspace_id and x.outage_id = o.id) r on true
   where o.workspace_id = p_workspace_id and o.ended_at is null and (p_till_id is null or o.till_id = p_till_id)
$fn$;
revoke execute on function public.counter_tse_outage_state(uuid, uuid) from public, anon, authenticated;

-- The business's commissioning mode: warn (nothing is refused for it) or enforce (switched on by the owner).
create or replace function public.counter_commissioning_mode(p_workspace_id uuid)
returns text language sql stable security definer set search_path = public as $fn$
  select public.setting_value(p_workspace_id, 'counter.commissioning_mode') #>> '{}'
$fn$;
revoke execute on function public.counter_commissioning_mode(uuid) from public, anon, authenticated;

-- A new sale on a till whose TSE has been out past the cutoff, with no reopening running, is refused where the
-- commissioning is enforced; where it only warns, the till sells on and the readiness says so.
create or replace function public.counter_tse_outage_require(p_workspace_id uuid, p_till_id uuid)
returns void language plpgsql stable security definer set search_path = public as $fn$
declare
  v_out jsonb;
begin
  if p_till_id is null or not public.counter_tse_required(p_workspace_id)
     or public.counter_commissioning_mode(p_workspace_id) is distinct from 'enforce' then
    return;
  end if;
  select e into v_out from jsonb_array_elements(public.counter_tse_outage_state(p_workspace_id, p_till_id)) e
   where (e ->> 'blocked')::boolean limit 1;
  if v_out is not null then
    perform public.refuse('DKL01', jsonb_build_object('reason', 'tse_outage_cutoff', 'operation', 'issue_receipt',
      'outage_id', v_out ->> 'outage_id', 'started_at', v_out ->> 'started_at', 'cutoff_at', v_out ->> 'cutoff_at'),
      'the TSE has not answered since before the cutoff: a new sale waits for it or for the owner''s decision');
  end if;
end;
$fn$;
revoke execute on function public.counter_tse_outage_require(uuid, uuid) from public, anon, authenticated;

-- The commissioning of the business (no till named: its own evidence and its TSE connection) or of one till (its
-- evidence too, and the release it runs). commissioned, exempt (something is missing and an exemption runs),
-- not_commissioned, or not_required where the country names no evidence and no TSE is required.
create or replace function public.counter_commissioning_state(p_workspace_id uuid, p_till_id uuid, p_release text)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_country text;
  v_regime text;
  v_tse boolean;
  v_conn public.counter_tse_connections;
  v_missing jsonb := '[]'::jsonb;
  v_evidence jsonb := '[]'::jsonb;
  v_ex public.counter_exemptions;
  v_lapsed timestamptz;
  v_today date;
  v_site uuid;
  v_required boolean;
  v_why text;
  k public.counter_evidence_kinds;
  e public.counter_evidence;
begin
  select w.country_code into v_country from public.workspaces w where w.id = p_workspace_id;
  v_regime := coalesce(public.setting_value(p_workspace_id, 'counter.fiscal_obligation') #>> '{}', 'register_required');
  v_tse := public.counter_tse_required(p_workspace_id);
  v_today := public.workspace_today(p_workspace_id);
  if p_till_id is not null then
    select t.site_id into v_site from public.counter_tills t where t.workspace_id = p_workspace_id and t.id = p_till_id;
  end if;
  if v_tse then
    select * into v_conn from public.counter_tse_connections c where c.workspace_id = p_workspace_id;
    if v_conn.workspace_id is null then
      v_missing := v_missing || jsonb_build_array(jsonb_build_object('kind', 'tse_connection', 'scope', 'business', 'reason', 'tse_disconnected'));
    elsif v_conn.environment <> 'live' then
      v_missing := v_missing || jsonb_build_array(jsonb_build_object('kind', 'tse_connection', 'scope', 'business', 'reason', 'tse_test'));
    end if;
    if p_till_id is not null and not exists (select 1 from public.counter_tse_clients c
                                               where c.workspace_id = p_workspace_id and c.till_id = p_till_id) then
      v_missing := v_missing || jsonb_build_array(jsonb_build_object('kind', 'tse_client', 'scope', 'till', 'reason', 'tse_client_missing',
        'till_id', p_till_id));
    end if;
  end if;
  for k in select * from public.counter_evidence_kinds x where x.country_code = v_country and x.regime = v_regime
            order by x.scope, x.kind loop
    continue when k.scope = 'till' and p_till_id is null;
    select * into e from public.counter_evidence d
     where d.workspace_id = p_workspace_id and d.kind = k.kind and d.country_code = v_country
       and d.till_id is not distinct from (case when k.scope = 'till' then p_till_id end)
     order by d.recorded_at desc, d.id desc limit 1;
    v_why := case
      when e.id is null then 'missing'
      when e.valid_until is not null and e.valid_until < v_today then 'expired'
      when k.scope = 'till' and e.site_id is distinct from v_site then 'site_changed'
      when k.binds = 'release' and (p_release is not null or p_till_id is not null) and e.binding is distinct from p_release then 'release_changed'
      when k.binds = 'tse' and e.binding is distinct from v_conn.tss_id::text then 'tse_replaced'
      else '' end;
    if v_why <> '' then
      v_missing := v_missing || jsonb_build_array(jsonb_strip_nulls(jsonb_build_object('kind', k.kind, 'scope', k.scope, 'reason', v_why,
        'till_id', case when k.scope = 'till' then p_till_id end)));
    end if;
    if e.id is not null then
      v_evidence := v_evidence || jsonb_build_array(jsonb_strip_nulls(jsonb_build_object('kind', k.kind, 'scope', k.scope,
        'till_id', e.till_id, 'reference', e.reference, 'valid_until', e.valid_until, 'binding', e.binding,
        'recorded_at', e.recorded_at, 'state', coalesce(nullif(v_why, ''), 'valid'))));
    end if;
  end loop;
  v_required := v_tse or exists (select 1 from public.counter_evidence_kinds x where x.country_code = v_country and x.regime = v_regime);
  select * into v_ex from public.counter_exemptions x
   where x.workspace_id = p_workspace_id and x.country_code = v_country and x.expires_at > now()
   order by x.expires_at desc, x.id desc limit 1;
  if v_ex.id is null then
    select max(x.expires_at) into v_lapsed from public.counter_exemptions x
     where x.workspace_id = p_workspace_id and x.country_code = v_country;
  end if;
  return jsonb_strip_nulls(jsonb_build_object(
    'state', case when not v_required then 'not_required'
                  when jsonb_array_length(v_missing) = 0 then 'commissioned'
                  when v_ex.id is not null then 'exempt'
                  else 'not_commissioned' end,
    'exempt_until', v_ex.expires_at, 'exemption_basis', v_ex.basis, 'exemption_lapsed_at', v_lapsed,
    'tse_environment', v_conn.environment,
    'missing', v_missing, 'evidence', v_evidence,
    'kinds', (select coalesce(jsonb_agg(jsonb_build_object('kind', x.kind, 'scope', x.scope, 'binds', x.binds) order by x.scope, x.kind), '[]'::jsonb)
                from public.counter_evidence_kinds x where x.country_code = v_country and x.regime = v_regime)));
end;
$fn$;
revoke execute on function public.counter_commissioning_state(uuid, uuid, text) from public, anon, authenticated;

-- The gate where the commissioning is enforced: commissioned, exempt or not required, else refused before anything is
-- numbered or taken. Where it only warns, nothing is refused here: the session and the receipt record it.
create or replace function public.counter_commissioning_require(p_workspace_id uuid, p_till_id uuid, p_release text, p_operation text)
returns void language plpgsql stable security definer set search_path = public as $fn$
declare
  v_state jsonb;
begin
  if public.counter_commissioning_mode(p_workspace_id) is distinct from 'enforce' then
    return;
  end if;
  v_state := public.counter_commissioning_state(p_workspace_id, p_till_id, p_release);
  if v_state ->> 'state' = 'not_commissioned' then
    perform public.refuse('DKL01', jsonb_build_object('reason', 'not_commissioned', 'operation', p_operation,
      'country', (select w.country_code from public.workspaces w where w.id = p_workspace_id), 'till_id', p_till_id,
      'missing', v_state -> 'missing', 'exemption_lapsed_at', v_state -> 'exemption_lapsed_at'),
      'this till is not commissioned here: its evidence is missing or stale, and no exemption runs');
  end if;
end;
$fn$;
revoke execute on function public.counter_commissioning_require(uuid, uuid, text, text) from public, anon, authenticated;

-- ── 6. the readiness ────────────────────────────────────────────────────────────────────────────────────────────────
-- restates 0893 (with 1072's adapter switch): every applicable mandatory operation, the commissioning, the outages
drop function if exists public.counter_readiness_v1(uuid);
create function public.counter_readiness_v1(p_workspace_id uuid, p_till_id uuid default null, p_release text default null)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_country text;
  v_regime text;
  v_ops jsonb := '[]'::jsonb;
  v_ready boolean := true;
  o public.counter_country_operations;
  m public.counter_mandatory_operations;
  v_eff text;
  v_why text;
  v_mandatory boolean;
  v_release text := nullif(btrim(coalesce(p_release, '')), '');
  v_comm jsonb;
  v_outages jsonb;
  v_tills jsonb := '[]'::jsonb;
  v_details boolean;
  v_ops_ready boolean;
begin
  if public.mcp_is_delegated() or auth.uid() is null
     or not (public.has_permission(p_workspace_id, 'issueInvoices') or public.has_permission(p_workspace_id, 'viewFinances')) then
    perform public.refuse('DKN01', null, 'not allowed to read the counter readiness');
  end if;
  if not public.feature_effective(p_workspace_id, 'counterReceipts') then
    perform public.refuse('DKG01', null, 'counter receipts are off in this business');
  end if;
  if p_till_id is not null and not exists (select 1 from public.counter_tills t where t.workspace_id = p_workspace_id and t.id = p_till_id) then
    perform public.refuse('DKL12', '{"reason": "till_unknown"}'::jsonb, 'not a till of this business');
  end if;
  select w.country_code into v_country from public.workspaces w where w.id = p_workspace_id;
  v_regime := coalesce(public.setting_value(p_workspace_id, 'counter.fiscal_obligation') #>> '{}', 'register_required');
  for o in select * from public.counter_country_operations x
            where x.country_code = v_country and x.regime = v_regime
            order by array_position(array['issue_receipt', 'correct_receipt', 'reconcile_tender', 'sign_fiscal', 'export_fiscal', 'settle_invoice'], x.operation) loop
    v_eff := case when o.outcome = 'supported' and o.adapter = any (public.counter_adapters())
                       and public.counter_adapter_on(p_workspace_id, o.adapter) then 'supported' else 'unavailable' end;
    v_why := case when o.outcome <> 'supported' then 'unavailable'
                  when not (o.adapter = any (public.counter_adapters())) then 'adapter_missing'
                  when v_eff = 'unavailable' then 'adapter_off' else '' end;
    select * into m from public.counter_mandatory_operations y
     where y.country_code in ('*', v_country) and y.regime = v_regime and y.operation = o.operation
     order by y.country_code = '*' limit 1;
    -- mandatory: always, or wherever the registry offers it
    v_mandatory := m.operation is not null and (m.applies = 'always' or o.outcome = 'supported');
    v_ops := v_ops || jsonb_build_array(jsonb_build_object(
      'operation', o.operation, 'outcome', v_eff, 'registry_outcome', o.outcome, 'reason', v_why, 'note', o.reason,
      'specification', o.specification, 'specification_version', o.specification_version, 'effective_from', o.effective_from,
      'adapter', o.adapter, 'confirmed', o.confirmed, 'mandatory', v_mandatory));
    if v_mandatory and v_eff <> 'supported' then
      v_ready := false;
    end if;
  end loop;
  -- a mandatory operation the registry has no row for: not ready, and said so
  for m in select distinct on (y.operation) * from public.counter_mandatory_operations y
            where y.country_code in ('*', v_country) and y.regime = v_regime
              and not exists (select 1 from public.counter_country_operations x
                               where x.country_code = v_country and x.regime = v_regime and x.operation = y.operation)
            order by y.operation, y.country_code = '*' loop
    v_ops := v_ops || jsonb_build_array(jsonb_build_object('operation', m.operation, 'outcome', 'unavailable', 'reason', 'no_row',
      'note', '', 'confirmed', false, 'mandatory', true));
    v_ready := false;
  end loop;
  v_ops_ready := v_ready;
  v_comm := public.counter_commissioning_state(p_workspace_id, p_till_id, v_release);
  if v_comm ->> 'state' = 'not_commissioned' then
    v_ready := false;
  end if;
  v_outages := case when public.counter_tse_required(p_workspace_id) then public.counter_tse_outage_state(p_workspace_id, p_till_id)
                    else '[]'::jsonb end;
  if p_till_id is not null and exists (select 1 from jsonb_array_elements(v_outages) x where (x ->> 'blocked')::boolean) then
    v_ready := false;
  end if;
  -- the details (evidence references, the exemption's basis, an outage's reason) are for the owner and who manages the
  -- sites; a cashier reads the state, the dates and the missing kinds only
  v_details := public.is_owner_of(p_workspace_id) or public.has_permission(p_workspace_id, 'manageSites');
  if not v_details then
    v_comm := v_comm - 'evidence' - 'exemption_basis';
    select coalesce(jsonb_agg(x.e - 'reason' order by x.n), '[]'::jsonb) into v_outages
      from jsonb_array_elements(v_outages) with ordinality x(e, n);
  end if;
  -- named no till: each active till with what it still misses of its own
  if p_till_id is null then
    select coalesce(jsonb_agg(jsonb_build_object('till_id', t.id, 'name', t.name, 'state', c.s ->> 'state',
             'missing', (select coalesce(jsonb_agg(x), '[]'::jsonb) from jsonb_array_elements(c.s -> 'missing') x where x ->> 'scope' = 'till'))
             order by lower(t.name)), '[]'::jsonb)
      into v_tills
      from public.counter_tills t
      cross join lateral (select public.counter_commissioning_state(p_workspace_id, t.id, v_release) as s) c
     where t.workspace_id = p_workspace_id and t.active;
  end if;
  return jsonb_build_object('country', v_country, 'fiscal_obligation', v_regime, 'ready', v_ready, 'operations', v_ops,
    'commissioning', v_comm, 'outages', v_outages, 'tills', v_tills, 'owner', public.is_owner_of(p_workspace_id), 'details', v_details,
    'operations_ready', v_ops_ready, 'mode', public.counter_commissioning_mode(p_workspace_id),
    'outage_cutoff_hours', (public.setting_value(p_workspace_id, 'counter.tse_outage_cutoff_hours') #>> '{}')::int);
end;
$fn$;
revoke execute on function public.counter_readiness_v1(uuid, uuid, text) from public, anon;
grant execute on function public.counter_readiness_v1(uuid, uuid, text) to authenticated;

-- ── 7. the recheck ──────────────────────────────────────────────────────────────────────────────────────────────────
-- restates 0893 (with 1072's adapter switch): issuing a receipt and settling an invoice need the business commissioned too
create or replace function public.counter_require_operation(p_workspace_id uuid, p_operation text)
returns public.counter_country_operations language plpgsql stable security definer set search_path = public as $fn$
declare
  v_row public.counter_country_operations;
  v_country text;
  v_regime text;
  v_why text;
begin
  v_row := public.counter_operation_row(p_workspace_id, p_operation);
  select w.country_code into v_country from public.workspaces w where w.id = p_workspace_id;
  v_regime := coalesce(public.setting_value(p_workspace_id, 'counter.fiscal_obligation') #>> '{}', 'register_required');
  if v_row.id is null then
    v_why := 'no_row';
  elsif v_row.outcome <> 'supported' then
    v_why := 'unavailable';
  elsif not (v_row.adapter = any (public.counter_adapters())) then
    v_why := 'adapter_missing';
  elsif not public.counter_adapter_on(p_workspace_id, v_row.adapter) then
    v_why := 'adapter_off';
  end if;
  if v_why is not null then
    raise exception 'this operation is not supported here: %', p_operation using errcode = 'DKL01',
      detail = jsonb_build_object('operation', p_operation, 'country', v_country, 'fiscal_obligation', v_regime, 'reason', v_why)::text;
  end if;
  if p_operation in ('issue_receipt', 'settle_invoice') then
    perform public.counter_commissioning_require(p_workspace_id, null, null, p_operation);
  end if;
  return v_row;
end;
$fn$;
revoke execute on function public.counter_require_operation(uuid, text) from public, anon, authenticated;

-- restates 0907: a session opens on a commissioned till, for the release the app names, which the session keeps
drop function if exists public.counter_session_open_v1(uuid, uuid, uuid, bigint, jsonb);
create function public.counter_session_open_v1(p_workspace_id uuid, p_request_id uuid, p_till_id uuid, p_float_minor bigint,
  p_denominations jsonb, p_release text default null)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_me uuid;
  v_digest text;
  v_done jsonb;
  v_till public.counter_tills;
  v_by_denomination boolean;
  v_session public.counter_till_sessions;
  v_result jsonb;
  v_release text := nullif(btrim(coalesce(p_release, '')), '');
  v_uncommissioned boolean;
begin
  v_me := public.counter_till_actor(p_workspace_id);
  if p_request_id is null or p_till_id is null or p_float_minor is null or p_float_minor < 0 then
    perform public.refuse('DKL02', '{"reason": "session_open_shape"}'::jsonb, 'a session is opened with a request id, a till and its float');
  end if;
  if char_length(v_release) > 100 then
    perform public.refuse('DKL02', '{"reason": "release"}'::jsonb, 'an app release is named in at most 100 characters');
  end if;
  v_by_denomination := coalesce((public.setting_value(p_workspace_id, 'counter.count_by_denomination') #>> '{}')::boolean, false);
  if v_by_denomination and public.counter_denominations_total(p_denominations) is distinct from p_float_minor then
    raise exception 'the float is counted by denomination and adds up' using errcode = 'DKL13', detail = jsonb_build_object('reason', 'denominations')::text;
  end if;
  v_digest := md5(p_till_id::text || '|' || p_float_minor::text || '|' || coalesce(p_denominations::text, ''));
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'counter_session_open', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
  select * into v_till from public.counter_tills t where t.id = p_till_id and t.workspace_id = p_workspace_id for update;
  if v_till.id is null or not v_till.active then
    raise exception 'not an active till of this business' using errcode = 'DKL12', detail = jsonb_build_object('reason', 'till_unknown')::text;
  end if;
  -- the day close holds this key exclusively while it builds its report: an open waits for it, then sees the day closed; a close
  -- waits for an open that took the key first, then sees the till open
  perform pg_advisory_xact_lock_shared(hashtextextended('counter_day_close:' || p_workspace_id::text, 0));
  -- a day closed for the site (or for the business as a whole) takes no session: it could never be part of that close
  if exists (select 1 from public.counter_day_closes c where c.workspace_id = p_workspace_id and c.business_date = public.workspace_today(p_workspace_id)
                and c.site_key in ('', coalesce(v_till.site_id::text, ''))) then
    raise exception 'the day of this till is already closed' using errcode = 'DKL15', detail = jsonb_build_object('reason', 'day_closed', 'till_id', v_till.id)::text;
  end if;
  v_uncommissioned := (public.counter_commissioning_state(p_workspace_id, v_till.id, v_release) ->> 'state') = 'not_commissioned';
  begin
    insert into public.counter_till_sessions (workspace_id, till_id, opened_by_member_id, float_minor, float_denominations, app_release,
                                              uncommissioned)
    values (p_workspace_id, v_till.id, v_me, p_float_minor, case when v_by_denomination then p_denominations end, v_release,
            v_uncommissioned)
    returning * into v_session;
  exception when unique_violation then
    raise exception 'this till is already open' using errcode = 'DKL12',
      detail = jsonb_build_object('reason', 'already_open', 'till_id', v_till.id,
                                  'session_id', (select s.id from public.counter_till_sessions s where s.till_id = v_till.id and s.state = 'open'))::text;
  end;
  -- checked again at each open, after what the till's own rules refuse: the declaration, the country, the TSE, the till's
  -- site or the release may have moved; a refusal takes the session back with it
  perform public.counter_commissioning_require(p_workspace_id, v_till.id, v_release, 'open_session');
  v_result := jsonb_build_object('session_id', v_session.id, 'till_id', v_till.id, 'float_minor', p_float_minor::text, 'replayed', false,
                                 'uncommissioned', v_uncommissioned);
  return public.purchase_request_end(p_workspace_id, p_request_id, 'counter_session_open', v_digest, v_result);
end;
$fn$;
revoke execute on function public.counter_session_open_v1(uuid, uuid, uuid, bigint, jsonb, text) from public, anon;
grant execute on function public.counter_session_open_v1(uuid, uuid, uuid, bigint, jsonb, text) to authenticated;

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language plpgsql as $f$
begin
  if position(p_old in p_def) = 0 then return null; end if;
  return replace(p_def, p_old, p_new);
end
$f$;

-- the finalize: the sale's till commissioned for the release of its session, and its TSE not out past the cutoff,
-- before anything is numbered or taken
do $patch$
declare v_def text; v_new text;
begin
  v_def := pg_get_functiondef('public.counter_receipt_finalize_v1(uuid, uuid, uuid, int, jsonb)'::regprocedure);
  v_new := pg_temp.anchor_replace(v_def,
    $o$  v_op := public.counter_require_operation(p_workspace_id, 'issue_receipt');
$o$,
    $n$  v_op := public.counter_require_operation(p_workspace_id, 'issue_receipt');
  perform public.counter_commissioning_require(p_workspace_id, v_sess.till_id, v_sess.app_release, 'issue_receipt');
  perform public.counter_tse_outage_require(p_workspace_id, v_sess.till_id);
$n$);
  if v_new is null then raise exception '1185: counter_receipt_finalize_v1 commissioning anchor not found' using errcode = 'P0001'; end if;
  execute v_new;
end
$patch$;

-- restates 1067: a failed signature carries the start of its outage, and after the cutoff a new sale is refused
create or replace function public.counter_receipts_tse_gate()
returns trigger language plpgsql security definer set search_path = public as $fn$
declare
  v_country text;
  v_regime text;
  v_tx public.counter_tse_transactions;
  v_paid jsonb;
  v_outage public.counter_tse_outages;
begin
  if not (old.state = 'draft' and new.state = 'finalized') then return new; end if;
  select w.country_code into v_country from public.workspaces w where w.id = new.workspace_id;
  v_regime := coalesce(public.setting_value(new.workspace_id, 'counter.fiscal_obligation') #>> '{}', 'register_required');
  if v_country is distinct from 'DE' or v_regime <> 'register_required' then return new; end if;
  select * into v_tx from public.counter_tse_transactions t
   where t.workspace_id = new.workspace_id and t.receipt_id = new.id and t.draft_revision = old.revision
     and t.state in ('signed', 'failed');
  -- what the tenders pay, per payment type, as the transaction signed it
  select coalesce(jsonb_agg(jsonb_build_object('payment_type', p.payment_type, 'amount', public.counter_tse_amount(p.amount),
                                               'currency_code', new.currency) order by p.payment_type), '[]'::jsonb)
    into v_paid
    from (select case when t.kind = 'cash' then 'CASH' else 'NON_CASH' end payment_type, sum(t.amount_minor)::bigint amount
            from public.counter_tenders t where t.workspace_id = new.workspace_id and t.receipt_id = new.id
           group by 1) p;
  -- signed is what is final: the same amounts per payment type and per VAT rate, from the lines as they are now
  if v_tx.id is null or v_tx.signed_data -> 'amounts_per_payment_type' <> v_paid
     or v_tx.signed_data -> 'amounts_per_vat_rate' <> public.counter_tse_vat_amounts(new.workspace_id, new.id) then
    perform public.refuse('DKL01', jsonb_build_object('reason', 'tse_unsigned', 'operation', 'sign_fiscal', 'country', v_country),
      'a German sale is final once the TSE signed it, or with its outage recorded');
  end if;
  -- a failure is the outage procedure until its cutoff: the receipt carries the failure and when the outage started
  if v_tx.state = 'failed' then
    select * into v_outage from public.counter_tse_outages o where o.workspace_id = new.workspace_id and o.id = v_tx.outage_id;
    perform public.counter_tse_outage_require(new.workspace_id, v_outage.till_id);
  end if;
  new.frozen := new.frozen || jsonb_build_object('tse', public.counter_tse_block(v_tx)
    || case when v_outage.id is not null then jsonb_build_object('outage_started_at', v_outage.started_at) else '{}'::jsonb end);
  return new;
end;
$fn$;
revoke execute on function public.counter_receipts_tse_gate() from public, anon, authenticated;

-- ── 8. the owner's acts ─────────────────────────────────────────────────────────────────────────────────────────────
-- The owner records a piece of evidence of the business (no till) or of a till, as the country names it.
create or replace function public.counter_evidence_record_v1(p_workspace_id uuid, p_till_id uuid, p_kind text, p_reference text,
  p_release text, p_valid_until date)
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_me uuid;
  v_country text;
  v_regime text;
  v_kind public.counter_evidence_kinds;
  v_till public.counter_tills;
  v_binding text;
  v_tss uuid;
  v_row public.counter_evidence;
begin
  if public.mcp_is_delegated() or not public.is_owner_of(p_workspace_id) then
    perform public.refuse('DKN01', null, 'only the owner records the commissioning evidence');
  end if;
  select m.id into v_me from public.members m where m.workspace_id = p_workspace_id and m.user_id = auth.uid();
  select w.country_code into v_country from public.workspaces w where w.id = p_workspace_id;
  v_regime := coalesce(public.setting_value(p_workspace_id, 'counter.fiscal_obligation') #>> '{}', 'register_required');
  select * into v_kind from public.counter_evidence_kinds x where x.country_code = v_country and x.regime = v_regime and x.kind = p_kind;
  if v_kind.kind is null then
    perform public.refuse('DKL02', jsonb_build_object('reason', 'evidence_kind', 'kind', p_kind), 'this evidence is not one the country names');
  end if;
  if p_till_id is not null then
    select * into v_till from public.counter_tills t where t.workspace_id = p_workspace_id and t.id = p_till_id and t.active;
  end if;
  if (v_kind.scope = 'till') <> (v_till.id is not null) or (v_kind.scope = 'business' and p_till_id is not null) then
    perform public.refuse('DKL02', jsonb_build_object('reason', 'evidence_scope', 'scope', v_kind.scope),
      'evidence of a till names an active till; evidence of the business names none');
  end if;
  if char_length(btrim(coalesce(p_reference, ''))) not between 1 and 200 then
    perform public.refuse('DKL02', '{"reason": "evidence_reference"}'::jsonb, 'evidence is recorded with its reference');
  end if;
  if v_kind.binds = 'release' then
    v_binding := nullif(btrim(coalesce(p_release, '')), '');
    if v_binding is null or char_length(v_binding) > 100 then
      perform public.refuse('DKL02', '{"reason": "evidence_release"}'::jsonb, 'this evidence names the app release it covers');
    end if;
  elsif v_kind.binds = 'tse' then
    select c.tss_id into v_tss from public.counter_tse_connections c where c.workspace_id = p_workspace_id;
    if v_tss is null then
      perform public.refuse('DKL02', '{"reason": "tse_disconnected"}'::jsonb, 'this evidence is recorded for the connected TSE');
    end if;
    v_binding := v_tss::text;
  end if;
  if p_valid_until is not null and p_valid_until < public.workspace_today(p_workspace_id) then
    perform public.refuse('DKL02', '{"reason": "evidence_valid_until"}'::jsonb, 'evidence already expired is not recorded');
  end if;
  insert into public.counter_evidence (workspace_id, till_id, country_code, kind, reference, site_id, binding, valid_until, recorded_by_member_id)
  values (p_workspace_id, v_till.id, v_country, v_kind.kind, btrim(p_reference), v_till.site_id, v_binding, p_valid_until, v_me)
  returning * into v_row;
  return jsonb_strip_nulls(jsonb_build_object('id', v_row.id, 'kind', v_row.kind, 'till_id', v_row.till_id, 'reference', v_row.reference,
    'binding', v_row.binding, 'valid_until', v_row.valid_until, 'recorded_at', v_row.recorded_at));
end;
$fn$;
revoke execute on function public.counter_evidence_record_v1(uuid, uuid, text, text, text, date) from public, anon;
grant execute on function public.counter_evidence_record_v1(uuid, uuid, text, text, text, date) to authenticated;

-- The owner exempts the business's tills from the commissioning: a basis and an expiry, both required.
create or replace function public.counter_exemption_grant_v1(p_workspace_id uuid, p_basis text, p_expires_at timestamptz)
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_me uuid;
  v_row public.counter_exemptions;
begin
  if public.mcp_is_delegated() or not public.is_owner_of(p_workspace_id) then
    perform public.refuse('DKN01', null, 'only the owner grants an exemption from the commissioning');
  end if;
  if char_length(btrim(coalesce(p_basis, ''))) not between 1 and 1000 or p_expires_at is null or p_expires_at <= now() then
    perform public.refuse('DKL02', '{"reason": "exemption"}'::jsonb, 'an exemption names its basis and an expiry still to come');
  end if;
  select m.id into v_me from public.members m where m.workspace_id = p_workspace_id and m.user_id = auth.uid();
  insert into public.counter_exemptions (workspace_id, country_code, basis, expires_at, granted_by_member_id)
  select p_workspace_id, w.country_code, btrim(p_basis), p_expires_at, v_me from public.workspaces w where w.id = p_workspace_id
  returning * into v_row;
  return jsonb_build_object('id', v_row.id, 'basis', v_row.basis, 'expires_at', v_row.expires_at, 'granted_at', v_row.granted_at);
end;
$fn$;
revoke execute on function public.counter_exemption_grant_v1(uuid, text, timestamptz) from public, anon;
grant execute on function public.counter_exemption_grant_v1(uuid, text, timestamptz) to authenticated;

-- The owner reopens selling on a till whose TSE is out past the cutoff, with a reason, for one more period.
create or replace function public.counter_tse_outage_reopen_v1(p_workspace_id uuid, p_outage_id uuid, p_reason text)
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_me uuid;
  v_outage public.counter_tse_outages;
begin
  if public.mcp_is_delegated() or not public.is_owner_of(p_workspace_id) then
    perform public.refuse('DKN01', null, 'only the owner reopens selling during a TSE outage');
  end if;
  if char_length(btrim(coalesce(p_reason, ''))) not between 1 and 1000 then
    perform public.refuse('DKL02', '{"reason": "reopen_reason"}'::jsonb, 'selling is reopened with a reason');
  end if;
  select * into v_outage from public.counter_tse_outages o
   where o.workspace_id = p_workspace_id and o.id = p_outage_id and o.ended_at is null for update;
  if v_outage.id is null then
    perform public.refuse('DKL02', '{"reason": "outage"}'::jsonb, 'no open TSE outage of this business');
  end if;
  select m.id into v_me from public.members m where m.workspace_id = p_workspace_id and m.user_id = auth.uid();
  insert into public.counter_tse_reopenings (workspace_id, outage_id, reason, decided_by_member_id, open_until)
  values (p_workspace_id, v_outage.id, btrim(p_reason), v_me, now() + public.counter_tse_outage_cutoff(p_workspace_id));
  return coalesce((select e from jsonb_array_elements(public.counter_tse_outage_state(p_workspace_id, v_outage.till_id)) e
                    where e ->> 'outage_id' = v_outage.id::text), '{}'::jsonb);
end;
$fn$;
revoke execute on function public.counter_tse_outage_reopen_v1(uuid, uuid, text) from public, anon;
grant execute on function public.counter_tse_outage_reopen_v1(uuid, uuid, text) to authenticated;

-- ── 9. the mode: warn by default, enforced only by the owner's command ─────────────────────────────────────────────
-- A receipt made final on a till not commissioned says so while the commissioning only warns (where it is enforced,
-- such a sale was refused before it was numbered).
create or replace function public.counter_receipts_commissioning_mark()
returns trigger language plpgsql security definer set search_path = public as $fn$
declare
  v_sess public.counter_till_sessions;
begin
  if not (old.state = 'draft' and new.state = 'finalized') then return new; end if;
  select * into v_sess from public.counter_till_sessions s where s.workspace_id = new.workspace_id and s.id = new.till_session_id;
  new.uncommissioned := (public.counter_commissioning_state(new.workspace_id, v_sess.till_id, v_sess.app_release) ->> 'state') = 'not_commissioned';
  return new;
end;
$fn$;
revoke execute on function public.counter_receipts_commissioning_mark() from public, anon, authenticated;
create trigger counter_receipts_commissioning_mark before update on public.counter_receipts
  for each row execute function public.counter_receipts_commissioning_mark();

-- No write of the settings turns the enforcement on: only the owner's command, which checks the commissioning first.
create or replace function public.counter_commissioning_mode_guard()
returns trigger language plpgsql set search_path = public as $fn$
begin
  if new.key = 'counter.commissioning_mode' and new.value = '"enforce"'::jsonb
     and (tg_op = 'INSERT' or new.value is distinct from old.value)
     and current_setting('deskilo.counter_commissioning_switch', true) is distinct from 'on' then
    perform public.refuse('DKL01', '{"reason": "enforce_by_command"}'::jsonb, 'the owner switches the commissioning on with its own command');
  end if;
  return new;
end;
$fn$;
revoke execute on function public.counter_commissioning_mode_guard() from public, anon, authenticated;
create trigger counter_commissioning_mode_guard before insert or update on public.setting_values
  for each row execute function public.counter_commissioning_mode_guard();

-- The owner switches the mode. To enforce, the business and each of its active tills must be commissioned (or
-- exempt) for the app release named at that moment, so the switch never closes a till in the same step. Recorded as a
-- setting change, with who and when.
create or replace function public.counter_commissioning_mode_set_v1(p_workspace_id uuid, p_mode text, p_release text default null)
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_release text := nullif(btrim(coalesce(p_release, '')), '');
  v_missing jsonb := '[]'::jsonb;
  v_state jsonb;
  t public.counter_tills;
begin
  if public.mcp_is_delegated() or not public.is_owner_of(p_workspace_id) then
    perform public.refuse('DKN01', null, 'only the owner switches the commissioning mode');
  end if;
  if coalesce(p_mode, '') not in ('warn', 'enforce') then
    perform public.refuse('DKL02', '{"reason": "commissioning_mode"}'::jsonb, 'the commissioning warns or is enforced');
  end if;
  if p_mode = 'enforce' then
    v_state := public.counter_commissioning_state(p_workspace_id, null, v_release);
    if v_state ->> 'state' = 'not_commissioned' then
      v_missing := v_missing || (v_state -> 'missing');
    end if;
    for t in select * from public.counter_tills x where x.workspace_id = p_workspace_id and x.active order by x.id loop
      v_state := public.counter_commissioning_state(p_workspace_id, t.id, v_release);
      if v_state ->> 'state' = 'not_commissioned' then
        v_missing := v_missing || (select coalesce(jsonb_agg(m), '[]'::jsonb) from jsonb_array_elements(v_state -> 'missing') m
                                    where m ->> 'scope' = 'till');
      end if;
    end loop;
    if jsonb_array_length(v_missing) > 0 then
      perform public.refuse('DKL01', jsonb_build_object('reason', 'enforce_not_commissioned', 'missing', v_missing),
        'the commissioning is enforced only once its evidence or an exemption is in place');
    end if;
    perform set_config('deskilo.counter_commissioning_switch', 'on', true);
  end if;
  perform public.store_setting(p_workspace_id, 'counter.commissioning_mode', to_jsonb(p_mode), 'switched by the owner', auth.uid());
  perform set_config('deskilo.counter_commissioning_switch', '', true);
  return jsonb_build_object('mode', public.counter_commissioning_mode(p_workspace_id));
end;
$fn$;
revoke execute on function public.counter_commissioning_mode_set_v1(uuid, text, text) from public, anon;
grant execute on function public.counter_commissioning_mode_set_v1(uuid, text, text) to authenticated;

-- a card authorization asked on a till not commissioned is refused at the request too, where the commissioning is
-- enforced (the sale itself could never be made final)
do $patch$
declare v_def text; v_new text;
begin
  v_def := pg_get_functiondef('public.counter_tender_request_v1(uuid, uuid, uuid, text, bigint)'::regprocedure);
  v_new := pg_temp.anchor_replace(v_def,
    $o$  perform public.counter_require_operation(p_workspace_id, 'reconcile_tender');
$o$,
    $n$  perform public.counter_require_operation(p_workspace_id, 'reconcile_tender');
  perform public.counter_commissioning_require(p_workspace_id, s.till_id, s.app_release, 'reconcile_tender')
     from public.counter_till_sessions s where s.workspace_id = p_workspace_id and s.id = v_rec.till_session_id;
$n$);
  if v_new is null then raise exception '1185: counter_tender_request_v1 commissioning anchor not found' using errcode = 'P0001'; end if;
  execute v_new;
end
$patch$;

select public.set_deskilo_schema_version(1185);
