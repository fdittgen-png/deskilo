-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (three tables; triggers on the till's own tables write the journal; the French register_required rows of the
-- readiness registry open for the journal adapter; nothing stored moves)
--
-- #4371 (CS9) -- France: a till's records are unalterable, chained and closed by period (art. 286 I 3° bis CGI), the
-- technical conditions a certification audit (NF 525) checks. Nothing here makes a till certified, and nothing says so.
--   * The journal: one row per event, never changed and never deleted, whoever asks (owner and service role included);
--     a signature is the one thing written later, once, from empty. Each row chains on the one before it in its stream
--     (a till, or the business for its closes and parameters):
--         hash = sha256("<position>|<previous_hash>|<kind>|<body>")
--     with `body` the canonical text written once and hashed as stored, so the app's verifier (till_journal.dart)
--     checks an archive without re-encoding anything. Writes are serialised per stream.
--   * What is journalled, with `counterIscaFr` on: a finalised receipt or correction, a reprint (duplicata, with its
--     copy number), a till opened or closed, a cash entry, a till's parameters and a counter setting changed, a day
--     close, and the month and year closes this file adds. Triggers on the till's tables write it: no RPC is patched.
--   * Perpetual totals: per till and currency, the sales and the corrections (in absolute value), only ever growing.
--   * The signature (decision of 3 Dec on #4371): ECDSA P-256 over the entry's hash, by the `counter-journal-sign`
--     edge function with the business's private key in Vault; the public key is a row every member reads.
--   * The registry: under register_required in France, issue_receipt, correct_receipt and reconcile_tender are
--     supported by the adapter `isca_fr_v1` -- and only with the journal on: without it readiness says so and each
--     operation is refused (DKL01, `adapter_off`). sign_fiscal and export_fiscal stay unavailable: no certificate exists.

-- BEGIN FEATURE REGISTRY ROWS (dart run tool/build_feature_registry_sql.dart)
insert into public.feature_registry_entries (feature_key, parent, default_on, core, countries) values
('counterIscaFr', 'counterTillSessions', false, false, array['FR'])
on conflict (feature_key) do update set parent = excluded.parent, default_on = excluded.default_on, core = excluded.core, countries = excluded.countries;
-- END FEATURE REGISTRY ROWS

-- ── 1. the keys: one active public key per business ──────────────────────────────────────────────────────────────
create table public.counter_journal_keys (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  algo int not null default 1 check (algo = 1),
  -- base64 of the uncompressed P-256 point (65 bytes), WebCrypto's `raw` export
  public_key text not null check (public_key ~ '^[A-Za-z0-9+/]{87}=$'),
  fingerprint text not null check (fingerprint ~ '^[0-9a-f]{64}$'),
  created_at timestamptz not null default now(),
  retired_at timestamptz,
  unique (workspace_id, id)
);
select public.ensure_system_columns('counter_journal_keys');
create unique index counter_journal_keys_active on public.counter_journal_keys (workspace_id) where retired_at is null;
select public.ensure_table_guards('public.counter_journal_keys');

-- ── 2. the journal ───────────────────────────────────────────────────────────────────────────────────────────────
create table public.counter_journal_entries (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  stream text not null check (stream = 'business' or stream ~ '^till:[0-9a-f-]{36}$'),
  position bigint not null check (position > 0),
  kind text not null check (kind in ('receipt', 'correction', 'duplicata', 'till_opened', 'till_closed', 'cash_entry',
                                     'parameter_changed', 'day_close', 'month_close', 'year_close')),
  ref_id uuid,
  occurred_at timestamptz not null default now(),
  body text not null,
  previous_hash text not null check (previous_hash ~ '^[0-9a-f]{64}$'),
  hash text not null check (hash ~ '^[0-9a-f]{64}$'),
  key_id uuid,
  signature text not null default '',
  signature_algo int not null default 0 check (signature_algo in (0, 1)),
  signed_at timestamptz,
  unique (workspace_id, stream, position),
  foreign key (workspace_id, key_id) references public.counter_journal_keys (workspace_id, id),
  check ((signature = '') = (key_id is null) and (signature = '') = (signature_algo = 0))
);
select public.ensure_system_columns('counter_journal_entries');
create index counter_journal_entries_unsigned on public.counter_journal_entries (workspace_id, stream, position)
  where signature = '';
create index counter_journal_entries_kind on public.counter_journal_entries (workspace_id, kind, occurred_at);
select public.ensure_table_guards('public.counter_journal_entries', array['viewFinances']);

-- ── 3. the perpetual totals ──────────────────────────────────────────────────────────────────────────────────────
create table public.counter_grand_totals (
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  stream text not null,
  currency text not null,
  sales_minor bigint not null default 0 check (sales_minor >= 0),
  corrections_minor bigint not null default 0 check (corrections_minor >= 0),
  receipts bigint not null default 0 check (receipts >= 0),
  primary key (workspace_id, stream, currency)
);
select public.ensure_system_columns('counter_grand_totals');
select public.ensure_table_guards('public.counter_grand_totals', array['viewFinances']);

-- ── 4. kept: no delete, no truncate, no change but a signature once and a key's retirement once ─────────────────
create or replace function public.counter_journal_kept()
returns trigger language plpgsql set search_path = public as $fn$
declare
  v_loose text[];
begin
  if tg_op in ('DELETE', 'TRUNCATE') then
    perform public.refuse('DKL17', jsonb_build_object('reason', 'kept', 'table', tg_table_name), 'these rows are kept');
  end if;
  v_loose := case tg_table_name
    when 'counter_journal_entries' then array['key_id', 'signature', 'signature_algo', 'signed_at']
    when 'counter_journal_keys' then array['retired_at']
    when 'counter_grand_totals' then array['sales_minor', 'corrections_minor', 'receipts']
  end;
  if (to_jsonb(new) - public.system_column_names() - v_loose) is distinct from (to_jsonb(old) - public.system_column_names() - v_loose) then
    perform public.refuse('DKL17', jsonb_build_object('reason', 'immutable', 'table', tg_table_name), 'these rows are never changed');
  end if;
  if tg_table_name = 'counter_journal_entries' and to_jsonb(old) ->> 'signature' <> ''
     and (to_jsonb(new) ->> 'signature', to_jsonb(new) ->> 'key_id', to_jsonb(new) ->> 'signed_at')
         is distinct from (to_jsonb(old) ->> 'signature', to_jsonb(old) ->> 'key_id', to_jsonb(old) ->> 'signed_at') then
    perform public.refuse('DKL17', '{"reason": "signed_once"}'::jsonb, 'a journal entry is signed once');
  end if;
  if tg_table_name = 'counter_journal_keys' and (to_jsonb(old) ->> 'retired_at') is not null
     and (to_jsonb(new) ->> 'retired_at') is distinct from (to_jsonb(old) ->> 'retired_at') then
    perform public.refuse('DKL17', '{"reason": "retired"}'::jsonb, 'a retired key stays retired');
  end if;
  if tg_table_name = 'counter_grand_totals'
     and ((to_jsonb(new) ->> 'sales_minor')::bigint < (to_jsonb(old) ->> 'sales_minor')::bigint
       or (to_jsonb(new) ->> 'corrections_minor')::bigint < (to_jsonb(old) ->> 'corrections_minor')::bigint
       or (to_jsonb(new) ->> 'receipts')::bigint < (to_jsonb(old) ->> 'receipts')::bigint) then
    perform public.refuse('DKL17', '{"reason": "grows"}'::jsonb, 'a perpetual total only grows');
  end if;
  return new;
end;
$fn$;
revoke execute on function public.counter_journal_kept() from public, anon, authenticated;

create trigger counter_journal_entries_kept before update or delete on public.counter_journal_entries
  for each row execute function public.counter_journal_kept();
create trigger counter_journal_entries_kept_truncate before truncate on public.counter_journal_entries
  for each statement execute function public.counter_journal_kept();
create trigger counter_journal_keys_kept before update or delete on public.counter_journal_keys
  for each row execute function public.counter_journal_kept();
create trigger counter_journal_keys_kept_truncate before truncate on public.counter_journal_keys
  for each statement execute function public.counter_journal_kept();
create trigger counter_grand_totals_kept before update or delete on public.counter_grand_totals
  for each row execute function public.counter_journal_kept();
create trigger counter_grand_totals_kept_truncate before truncate on public.counter_grand_totals
  for each statement execute function public.counter_journal_kept();

-- ── 5. the chain: one writer, serialised per stream ──────────────────────────────────────────────────────────────
create or replace function public.counter_journal_hash(p_position bigint, p_previous text, p_kind text, p_body text)
returns text language sql immutable set search_path = public as $fn$
  select encode(extensions.digest(convert_to(p_position::text || '|' || p_previous || '|' || p_kind || '|' || p_body, 'UTF8'),
                                  'sha256'), 'hex')
$fn$;
revoke execute on function public.counter_journal_hash(bigint, text, text, text) from public, anon;

create or replace function public.counter_journal_append(p_workspace_id uuid, p_stream text, p_kind text, p_ref_id uuid,
                                                         p_body jsonb)
returns public.counter_journal_entries language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_last public.counter_journal_entries;
  v_position bigint;
  v_previous text;
  v_body text := p_body::text;
  v_row public.counter_journal_entries;
begin
  perform pg_advisory_xact_lock(hashtextextended('counter_journal:' || p_workspace_id::text || ':' || p_stream, 0));
  select * into v_last from public.counter_journal_entries e
   where e.workspace_id = p_workspace_id and e.stream = p_stream order by e.position desc limit 1;
  v_position := coalesce(v_last.position, 0) + 1;
  v_previous := coalesce(v_last.hash, repeat('0', 64));
  insert into public.counter_journal_entries (workspace_id, stream, position, kind, ref_id, body, previous_hash, hash)
  values (p_workspace_id, p_stream, v_position, p_kind, p_ref_id, v_body, v_previous,
          public.counter_journal_hash(v_position, v_previous, p_kind, v_body))
  returning * into v_row;
  return v_row;
end;
$fn$;
revoke execute on function public.counter_journal_append(uuid, text, text, uuid, jsonb) from public, anon, authenticated;

-- A till's stream, or the business's when a receipt has no till session.
create or replace function public.counter_journal_stream(p_session_id uuid)
returns text language sql stable security definer set search_path = public as $fn$
  select coalesce((select 'till:' || s.till_id::text from public.counter_till_sessions s where s.id = p_session_id), 'business')
$fn$;
revoke execute on function public.counter_journal_stream(uuid) from public, anon, authenticated;

-- ── 6. what is journalled: triggers on the till's own tables ────────────────────────────────────────────────────
create or replace function public.counter_journal_on_receipt()
returns trigger language plpgsql security definer set search_path = public as $fn$
declare
  v_stream text;
  v_kind text;
begin
  -- a sale is finalised from its draft; a correction is written final at once
  if not (new.state = 'finalized' and (tg_op = 'INSERT' or old.state = 'draft')) then return new; end if;
  if not public.feature_effective(new.workspace_id, 'counterIscaFr') then return new; end if;
  -- a correction is on the till of the sale it corrects
  v_stream := public.counter_journal_stream(coalesce(new.till_session_id,
    (select r.till_session_id from public.counter_receipts r where r.id = new.corrects_receipt_id)));
  v_kind := case when new.kind = 'correction' then 'correction' else 'receipt' end;
  perform public.counter_journal_append(new.workspace_id, v_stream, v_kind, new.id, jsonb_build_object(
    'receipt_id', new.id, 'number', new.number, 'kind', new.kind, 'currency', new.currency,
    'total_minor', new.total_minor, 'tax_minor', new.tax_minor, 'finalized_at', new.finalized_at,
    'corrects_receipt_id', new.corrects_receipt_id, 'source_ref', new.source_ref,
    'frozen_sha256', encode(extensions.digest(convert_to(coalesce(new.frozen::text, ''), 'UTF8'), 'sha256'), 'hex')));
  insert into public.counter_grand_totals as g (workspace_id, stream, currency, sales_minor, corrections_minor, receipts)
  values (new.workspace_id, v_stream, new.currency,
          case when v_kind = 'receipt' then greatest(new.total_minor, 0) else 0 end,
          case when v_kind = 'correction' then abs(new.total_minor) else 0 end, 1)
  on conflict (workspace_id, stream, currency) do update
     set sales_minor = g.sales_minor + excluded.sales_minor,
         corrections_minor = g.corrections_minor + excluded.corrections_minor,
         receipts = g.receipts + 1;
  return new;
end;
$fn$;
revoke execute on function public.counter_journal_on_receipt() from public, anon, authenticated;
create trigger counter_journal_on_receipt after insert or update on public.counter_receipts
  for each row execute function public.counter_journal_on_receipt();

create or replace function public.counter_journal_on_event()
returns trigger language plpgsql security definer set search_path = public as $fn$
declare
  v_new jsonb := to_jsonb(new);
  v_ws uuid := (to_jsonb(new) ->> 'workspace_id')::uuid;
begin
  if v_ws is null or not public.feature_effective(v_ws, 'counterIscaFr') then return new; end if;
  case tg_table_name
  when 'counter_receipt_copies' then
    perform public.counter_journal_append(v_ws,
      public.counter_journal_stream((select r.till_session_id from public.counter_receipts r where r.id = new.receipt_id)),
      'duplicata', new.id, jsonb_build_object('receipt_id', new.receipt_id, 'copy_no', new.copy_no,
        'number', (select r.number from public.counter_receipts r where r.id = new.receipt_id), 'at', new.created_datetime));
  when 'counter_till_sessions' then
    if tg_op = 'INSERT' then
      perform public.counter_journal_append(v_ws, 'till:' || new.till_id::text, 'till_opened', new.id,
        jsonb_build_object('session_id', new.id, 'opened_at', new.opened_at, 'float_minor', new.float_minor));
    elsif old.state is distinct from new.state and new.state = 'closed' then
      perform public.counter_journal_append(v_ws, 'till:' || new.till_id::text, 'till_closed', new.id,
        jsonb_build_object('session_id', new.id, 'closed_at', new.closed_at, 'counted_minor', new.counted_minor,
                           'expected_minor', new.expected_minor, 'difference_minor', new.difference_minor));
    end if;
  when 'counter_cash_entries' then
    perform public.counter_journal_append(v_ws, public.counter_journal_stream(new.session_id), 'cash_entry', new.id,
      jsonb_build_object('entry_id', new.id, 'kind', new.kind, 'amount_minor', new.amount_minor, 'reason', new.reason,
                         'at', new.created_datetime));
  when 'counter_tills' then
    if tg_op = 'INSERT' or (v_new - public.system_column_names()) is distinct from (to_jsonb(old) - public.system_column_names()) then
      perform public.counter_journal_append(v_ws, 'till:' || new.id::text, 'parameter_changed', new.id,
        jsonb_build_object('till', v_new - public.system_column_names()));
    end if;
  when 'setting_values' then
    if v_new ->> 'scope' = 'workspace' and v_new ->> 'key' like 'counter.%' then
      perform public.counter_journal_append(v_ws, 'business', 'parameter_changed', null,
        jsonb_build_object('setting', v_new ->> 'key', 'value', v_new -> 'value'));
    end if;
  when 'counter_day_closes' then
    perform public.counter_journal_append(v_ws, 'business', 'day_close', new.id, jsonb_build_object(
      'day_close_id', new.id, 'number', new.number, 'site_key', new.site_key, 'business_date', new.business_date,
      'report_sha256', encode(extensions.digest(convert_to(new.report::text, 'UTF8'), 'sha256'), 'hex'),
      'grand_totals', public.counter_journal_totals(v_ws), 'heads', public.counter_journal_heads(v_ws)));
  end case;
  return new;
end;
$fn$;
revoke execute on function public.counter_journal_on_event() from public, anon, authenticated;

-- The perpetual totals and each stream's last entry, as a close states them.
create or replace function public.counter_journal_totals(p_workspace_id uuid)
returns jsonb language sql stable security definer set search_path = public as $fn$
  select coalesce(jsonb_agg(jsonb_build_object('stream', g.stream, 'currency', g.currency, 'sales_minor', g.sales_minor,
                                               'corrections_minor', g.corrections_minor, 'receipts', g.receipts)
                            order by g.stream, g.currency), '[]'::jsonb)
    from public.counter_grand_totals g where g.workspace_id = p_workspace_id
$fn$;
revoke execute on function public.counter_journal_totals(uuid) from public, anon, authenticated;

create or replace function public.counter_journal_heads(p_workspace_id uuid)
returns jsonb language sql stable security definer set search_path = public as $fn$
  select coalesce(jsonb_object_agg(h.stream, jsonb_build_object('position', h.position, 'hash', h.hash)), '{}'::jsonb)
    from (select distinct on (e.stream) e.stream, e.position, e.hash from public.counter_journal_entries e
           where e.workspace_id = p_workspace_id order by e.stream, e.position desc) h
$fn$;
revoke execute on function public.counter_journal_heads(uuid) from public, anon, authenticated;

create trigger counter_journal_on_copy after insert on public.counter_receipt_copies
  for each row execute function public.counter_journal_on_event();
create trigger counter_journal_on_session after insert or update on public.counter_till_sessions
  for each row execute function public.counter_journal_on_event();
create trigger counter_journal_on_cash after insert on public.counter_cash_entries
  for each row execute function public.counter_journal_on_event();
create trigger counter_journal_on_till after insert or update on public.counter_tills
  for each row execute function public.counter_journal_on_event();
create trigger counter_journal_on_setting after insert on public.setting_values
  for each row execute function public.counter_journal_on_event();
create trigger counter_journal_on_day_close after insert on public.counter_day_closes
  for each row execute function public.counter_journal_on_event();

-- The journal turned on or off is itself journalled, on the business stream: a gap in a till's stream is then explained
-- by the entry that turned it off, never silent.
create or replace function public.counter_journal_on_switch()
returns trigger language plpgsql security definer set search_path = public as $fn$
declare
  v_was boolean := public.feature_effective_in(old.feature_flags, 'counterIscaFr') and public.feature_available_in(old.country_code, 'counterIscaFr');
  v_is boolean := public.feature_effective_in(new.feature_flags, 'counterIscaFr') and public.feature_available_in(new.country_code, 'counterIscaFr');
begin
  if v_was is distinct from v_is then
    perform public.counter_journal_append(new.id, 'business', 'parameter_changed', null,
      jsonb_build_object('feature', 'counterIscaFr', 'on', v_is, 'country', new.country_code));
  end if;
  return new;
end;
$fn$;
revoke execute on function public.counter_journal_on_switch() from public, anon, authenticated;
create trigger counter_journal_on_switch after update of feature_flags, country_code on public.workspaces
  for each row execute function public.counter_journal_on_switch();

-- Under a French register obligation the till does nothing the journal would not see: with the journal off, opening a
-- till, a cash entry, a reprint and a day close are refused as a sale is (DKL01 adapter_off).
create or replace function public.counter_journal_required()
returns trigger language plpgsql security definer set search_path = public as $fn$
declare
  v_ws uuid := (to_jsonb(new) ->> 'workspace_id')::uuid;
begin
  if (select w.country_code from public.workspaces w where w.id = v_ws) is distinct from 'FR'
     or coalesce(public.setting_value(v_ws, 'counter.fiscal_obligation') #>> '{}', 'register_required') <> 'register_required'
     or public.feature_effective(v_ws, 'counterIscaFr') then
    return new;
  end if;
  perform public.refuse('DKL01', jsonb_build_object('reason', 'adapter_off', 'operation', tg_table_name, 'country', 'FR'),
                        'the till journal is off where a fiscal register is required');
  return new;
end;
$fn$;
revoke execute on function public.counter_journal_required() from public, anon, authenticated;
create trigger counter_journal_required before insert on public.counter_till_sessions
  for each row execute function public.counter_journal_required();
create trigger counter_journal_required before insert on public.counter_cash_entries
  for each row execute function public.counter_journal_required();
create trigger counter_journal_required before insert on public.counter_receipt_copies
  for each row execute function public.counter_journal_required();
create trigger counter_journal_required before insert on public.counter_day_closes
  for each row execute function public.counter_journal_required();

-- ── 7. the month and year closes: once each, after the period, every entry of it signed ─────────────────────────
create or replace function public.counter_period_close_v1(p_workspace_id uuid, p_request_id uuid, p_kind text, p_period text)
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_me uuid;
  v_digest text;
  v_done jsonb;
  v_from date;
  v_to date;
  v_tz text;
  v_close public.counter_journal_entries;
  v_unsigned bigint;
  v_sales jsonb;
  v_result jsonb;
begin
  v_me := public.counter_finance_actor(p_workspace_id);
  if p_request_id is null or p_kind not in ('month', 'year')
     or (p_kind = 'month' and p_period !~ '^\d{4}-(0[1-9]|1[0-2])$') or (p_kind = 'year' and p_period !~ '^\d{4}$') then
    perform public.refuse('DKL14', '{"reason": "period"}'::jsonb, 'a period is closed with a request id, month or year, and its period');
  end if;
  if not public.feature_effective(p_workspace_id, 'counterIscaFr') then
    perform public.refuse('DKL14', jsonb_build_object('reason', 'journal_off'));
  end if;
  v_from := case p_kind when 'month' then (p_period || '-01')::date else (p_period || '-01-01')::date end;
  v_to := case p_kind when 'month' then (v_from + make_interval(months => 1))::date else (v_from + make_interval(years => 1))::date end;
  if v_to > public.workspace_today(p_workspace_id) then
    perform public.refuse('DKL14', jsonb_build_object('reason', 'future'));
  end if;
  v_digest := md5(p_kind || '|' || p_period);
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'counter_period_close', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
  perform pg_advisory_xact_lock(hashtextextended('counter_journal:' || p_workspace_id::text || ':business', 0));
  -- closed twice is closed once: the first close is the answer
  select * into v_close from public.counter_journal_entries e
   where e.workspace_id = p_workspace_id and e.stream = 'business' and e.kind = p_kind || '_close'
     and e.body::jsonb ->> 'period' = p_period;
  if v_close.id is null then
    select coalesce(w.timezone, 'UTC') into v_tz from public.workspaces w where w.id = p_workspace_id;
    select count(*) into v_unsigned from public.counter_journal_entries e
     where e.workspace_id = p_workspace_id and e.signature = '' and (e.occurred_at at time zone v_tz)::date < v_to;
    if v_unsigned > 0 then
      perform public.refuse('DKL14', jsonb_build_object('reason', 'unsigned', 'entries', v_unsigned));
    end if;
    select coalesce(jsonb_agg(jsonb_build_object('currency', s.currency, 'sales_minor', s.sales, 'corrections_minor', s.corrections,
                                                 'receipts', s.receipts) order by s.currency), '[]'::jsonb)
      into v_sales
      from (select b ->> 'currency' currency,
                   sum(case when e.kind = 'receipt' then greatest((b ->> 'total_minor')::bigint, 0) else 0 end) sales,
                   sum(case when e.kind = 'correction' then abs((b ->> 'total_minor')::bigint) else 0 end) corrections,
                   count(*) receipts
              from public.counter_journal_entries e, lateral (select e.body::jsonb b) x
             where e.workspace_id = p_workspace_id and e.kind in ('receipt', 'correction')
               and (e.occurred_at at time zone v_tz)::date >= v_from and (e.occurred_at at time zone v_tz)::date < v_to
             group by 1) s;
    v_close := public.counter_journal_append(p_workspace_id, 'business', p_kind || '_close', null, jsonb_build_object(
      'period', p_period, 'from', v_from, 'to', v_to, 'closed_by_member_id', v_me, 'period_totals', v_sales,
      'grand_totals', public.counter_journal_totals(p_workspace_id), 'heads', public.counter_journal_heads(p_workspace_id)));
  end if;
  v_result := jsonb_build_object('entry_id', v_close.id, 'position', v_close.position, 'hash', v_close.hash,
                                 'body', v_close.body::jsonb, 'replayed', false);
  return public.purchase_request_end(p_workspace_id, p_request_id, 'counter_period_close', v_digest, v_result);
end;
$fn$;
revoke execute on function public.counter_period_close_v1(uuid, uuid, text, text) from public, anon;
grant execute on function public.counter_period_close_v1(uuid, uuid, text, text) to authenticated;

-- ── 8. the signer's side: the service role only ──────────────────────────────────────────────────────────────────
create or replace function public.counter_journal_key_secret_name(p_workspace_id uuid)
returns text language sql immutable set search_path = public as $fn$
  select 'counter_journal:' || p_workspace_id::text || ':private'
$fn$;
revoke execute on function public.counter_journal_key_secret_name(uuid) from public, anon, authenticated;

-- A new key pair made by the edge function: the private key goes to Vault, the public key to its row; the old key retires.
create or replace function public.counter_journal_key_store_v1(p_workspace_id uuid, p_public_key text, p_private_key text)
returns uuid language plpgsql volatile security definer set search_path = public, vault as $fn$
declare
  v_id uuid;
  v_secret uuid;
  v_name text := public.counter_journal_key_secret_name(p_workspace_id);
begin
  update public.counter_journal_keys set retired_at = now() where workspace_id = p_workspace_id and retired_at is null;
  insert into public.counter_journal_keys (workspace_id, public_key, fingerprint)
  values (p_workspace_id, p_public_key, encode(extensions.digest(decode(p_public_key, 'base64'), 'sha256'), 'hex'))
  returning id into v_id;
  select id into v_secret from vault.secrets where name = v_name;
  if v_secret is null then
    perform vault.create_secret(p_private_key, v_name, 'DesKilo till journal signing key');
  else
    perform vault.update_secret(v_secret, p_private_key);
  end if;
  return v_id;
end;
$fn$;
revoke execute on function public.counter_journal_key_store_v1(uuid, text, text) from public, anon, authenticated;
grant execute on function public.counter_journal_key_store_v1(uuid, text, text) to service_role;

create or replace function public.counter_journal_private_key_v1(p_workspace_id uuid)
returns text language sql stable security definer set search_path = public, vault as $fn$
  select decrypted_secret from vault.decrypted_secrets where name = public.counter_journal_key_secret_name(p_workspace_id)
$fn$;
revoke execute on function public.counter_journal_private_key_v1(uuid) from public, anon, authenticated;
grant execute on function public.counter_journal_private_key_v1(uuid) to service_role;

-- What waits for a signature, oldest first, leaving out the businesses this run could not sign for (so one business
-- never holds the others back).
create or replace function public.counter_journal_unsigned_v1(p_limit int default 100, p_skip uuid[] default '{}')
returns table (entry_id uuid, workspace_id uuid, hash text) language sql stable security definer set search_path = public as $fn$
  select e.id, e.workspace_id, e.hash from public.counter_journal_entries e
   where e.signature = '' and not (e.workspace_id = any (coalesce(p_skip, '{}')))
   order by e.created_datetime, e.position limit greatest(1, least(coalesce(p_limit, 100), 1000))
$fn$;
revoke execute on function public.counter_journal_unsigned_v1(int, uuid[]) from public, anon, authenticated;
grant execute on function public.counter_journal_unsigned_v1(int, uuid[]) to service_role;

-- A signature written once, with the business's active key.
create or replace function public.counter_journal_sign_v1(p_entry_id uuid, p_signature text)
returns void language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_key uuid;
begin
  if p_signature !~ '^[A-Za-z0-9+/]{86}==$' then
    perform public.refuse('DKL17', '{"reason": "signature_format"}'::jsonb, 'a signature is base64 of r and s (64 bytes)');
  end if;
  select k.id into v_key from public.counter_journal_keys k join public.counter_journal_entries e on e.workspace_id = k.workspace_id
   where e.id = p_entry_id and k.retired_at is null;
  if v_key is null then
    perform public.refuse('DKL17', '{"reason": "no_key"}'::jsonb, 'no signing key for this business');
  end if;
  update public.counter_journal_entries
     set signature = p_signature, signature_algo = 1, key_id = v_key, signed_at = now()
   where id = p_entry_id and signature = '';
end;
$fn$;
revoke execute on function public.counter_journal_sign_v1(uuid, text) from public, anon, authenticated;
grant execute on function public.counter_journal_sign_v1(uuid, text) to service_role;

-- What the schedule runs: one post to counter-journal-sign, or nothing when the functions URL or the shared secret is
-- missing ('not_configured'). Operator, before the schedule signs anything on a project: set the Edge secret
-- COUNTER_JOURNAL_SECRET and the Vault secret deskilo_counter_journal_secret to the same value, and deploy the function.
create or replace function public.counter_journal_sign_tick()
returns text language plpgsql security definer set search_path = '' as $fn$
declare
  v_cfg public.push_config;
  v_secret text;
begin
  if not exists (select 1 from public.counter_journal_entries e where e.signature = '') then
    return 'nothing_to_sign';
  end if;
  select * into v_cfg from public.push_config where id;
  select decrypted_secret into v_secret from vault.decrypted_secrets where name = 'deskilo_counter_journal_secret';
  if v_cfg.functions_url is null or nullif(v_secret, '') is null then
    raise notice 'till journal signer not configured: the functions URL or the Vault secret deskilo_counter_journal_secret is missing';
    return 'not_configured';
  end if;
  perform net.http_post(
    url := v_cfg.functions_url || '/counter-journal-sign',
    headers := jsonb_build_object('Authorization', 'Bearer ' || v_cfg.anon_key, 'Content-Type', 'application/json',
                                  'x-deskilo-journal-secret', v_secret),
    body := '{}'::jsonb);
  return 'posted';
end;
$fn$;
revoke execute on function public.counter_journal_sign_tick() from public, anon, authenticated;
grant execute on function public.counter_journal_sign_tick() to service_role;

-- Every minute: an entry waits about a minute for its signature, and a close waits for every entry of its period.
do $cron$
begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.unschedule('deskilo-counter-journal-sign')
      where exists (select 1 from cron.job where jobname = 'deskilo-counter-journal-sign');
    perform cron.schedule('deskilo-counter-journal-sign', '* * * * *', $job$select public.counter_journal_sign_tick()$job$);
  else
    raise notice 'pg_cron unavailable: an operator runs counter_journal_sign_tick() instead';
  end if;
end
$cron$;

-- ── 9. the archive of a closed period, for the app to keep and verify ───────────────────────────────────────────
create or replace function public.counter_journal_archive_v1(p_workspace_id uuid, p_close_entry_id uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_close public.counter_journal_entries;
  v_body jsonb;
  v_tz text;
begin
  if not public.has_permission(p_workspace_id, 'viewFinances') then
    perform public.refuse('DKL14', jsonb_build_object('reason', 'not_allowed'));
  end if;
  select * into v_close from public.counter_journal_entries e
   where e.workspace_id = p_workspace_id and e.id = p_close_entry_id and e.kind in ('month_close', 'year_close');
  if v_close.id is null then
    perform public.refuse('DKL14', jsonb_build_object('reason', 'not_a_close'));
  end if;
  v_body := v_close.body::jsonb;
  select coalesce(w.timezone, 'UTC') into v_tz from public.workspaces w where w.id = p_workspace_id;
  return jsonb_build_object(
    'period', v_body ->> 'period',
    'public_key', (select k.public_key from public.counter_journal_keys k where k.workspace_id = p_workspace_id and k.retired_at is null),
    'starts_at', (select coalesce(jsonb_object_agg(f.stream, jsonb_build_object('position', f.position - 1, 'hash', f.previous_hash)), '{}'::jsonb)
                    from (select distinct on (e.stream) e.stream, e.position, e.previous_hash from public.counter_journal_entries e
                           where e.workspace_id = p_workspace_id and (e.occurred_at at time zone v_tz)::date >= (v_body ->> 'from')::date
                             and ((e.occurred_at at time zone v_tz)::date < (v_body ->> 'to')::date or e.id = v_close.id)
                             and (e.stream <> 'business' or e.position <= v_close.position)
                           order by e.stream, e.position) f
                   where f.position > 1),
    'entries', (select coalesce(jsonb_agg(jsonb_build_object('stream', e.stream, 'position', e.position, 'kind', e.kind,
                                 'body', e.body, 'previous_hash', e.previous_hash, 'hash', e.hash, 'signature', e.signature,
                                 'signature_algo', e.signature_algo) order by e.stream, e.position), '[]'::jsonb)
                  from public.counter_journal_entries e
                 where e.workspace_id = p_workspace_id and (e.occurred_at at time zone v_tz)::date >= (v_body ->> 'from')::date
                   and ((e.occurred_at at time zone v_tz)::date < (v_body ->> 'to')::date or e.id = v_close.id)
                   and (e.stream <> 'business' or e.position <= v_close.position)));
end;
$fn$;
revoke execute on function public.counter_journal_archive_v1(uuid, uuid) from public, anon;
grant execute on function public.counter_journal_archive_v1(uuid, uuid) to authenticated;

-- ── 10. the registry: France under a register obligation, with the journal on ───────────────────────────────────
-- An adapter serves a business only when what it needs is on: the French journal needs `counterIscaFr`. Readiness and
-- every operation's check read the same answer (`adapter_off`), so a business is never shown ready for a sale the
-- server would refuse.
create or replace function public.counter_adapter_on(p_workspace_id uuid, p_adapter text)
returns boolean language sql stable security definer set search_path = public as $fn$
  select case p_adapter when 'isca_fr_v1' then public.feature_effective(p_workspace_id, 'counterIscaFr') else true end
$fn$;
revoke execute on function public.counter_adapter_on(uuid, text) from public, anon, authenticated;

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text
language plpgsql
as $f$
declare
  v_pattern text;
  v_out text;
begin
  if position(p_old in p_def) > 0 then
    return replace(p_def, p_old, p_new);
  end if;
  v_pattern := regexp_replace(btrim(p_old, E' \t\n'), '([.^$*+?()\[\]{}|\\])', '\\\1', 'g');
  v_pattern := regexp_replace(v_pattern, '\s+', '\\s*', 'g');
  v_out := regexp_replace(p_def, v_pattern, replace(btrim(p_new, E' \t\n'), '\', '\\'), 'g');
  return case when v_out = p_def then null else v_out end;
end
$f$;

do $patch$
declare v_def text;
begin
  select pg_get_functiondef('public.counter_readiness_v1(uuid)'::regprocedure) into v_def;
  v_def := pg_temp.anchor_replace(v_def,
    $a$v_eff := case when o.outcome = 'supported' and o.adapter = any (public.counter_adapters()) then 'supported' else 'unavailable' end;
    v_why := case when o.outcome <> 'supported' then 'unavailable' when v_eff = 'unavailable' then 'adapter_missing' else '' end;$a$,
    $a$v_eff := case when o.outcome = 'supported' and o.adapter = any (public.counter_adapters())
                       and public.counter_adapter_on(p_workspace_id, o.adapter) then 'supported' else 'unavailable' end;
    v_why := case when o.outcome <> 'supported' then 'unavailable'
                  when not (o.adapter = any (public.counter_adapters())) then 'adapter_missing'
                  when v_eff = 'unavailable' then 'adapter_off' else '' end;$a$);
  if v_def is null then raise exception '1070: the readiness anchor moved' using errcode = 'P0001'; end if;
  execute v_def;

  select pg_get_functiondef('public.counter_require_operation(uuid, text)'::regprocedure) into v_def;
  v_def := pg_temp.anchor_replace(v_def,
    $a$  elsif not (v_row.adapter = any (public.counter_adapters())) then
    v_why := 'adapter_missing';
$a$,
    $a$  elsif not (v_row.adapter = any (public.counter_adapters())) then
    v_why := 'adapter_missing';
  elsif not public.counter_adapter_on(p_workspace_id, v_row.adapter) then
    v_why := 'adapter_off';
$a$);
  if v_def is null then raise exception '1070: the operation check anchor moved' using errcode = 'P0001'; end if;
  execute v_def;
end
$patch$;

-- restates 1067
create or replace function public.counter_adapters()
returns text[] language sql immutable set search_path = public as $fn$
  select array['counter_receipt_v1', 'fiskaly_sign_de_v2', 'isca_fr_v1']
$fn$;
revoke execute on function public.counter_adapters() from public, anon, authenticated;

update public.counter_country_operations
   set adapter = 'isca_fr_v1', outcome = 'supported', reason = '', confirmed = false,
       evidence = 'pgTAP 673 (a French sale under a register obligation is journalled, chained and totalled; the journal is kept '
                  'as every role; technical conditions only, not certified)'
 where country_code = 'FR' and regime = 'register_required' and operation in ('issue_receipt', 'correct_receipt', 'reconcile_tender');

notify pgrst, 'reload schema';
select public.set_deskilo_schema_version(1070);
