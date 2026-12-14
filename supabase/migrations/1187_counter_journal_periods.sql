-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one constraint widened, one unique index, one setting; counter_journal_key_store_v1 and counter_journal_sign_v1 take
-- one defaulted parameter more; counter_journal_on_receipt, counter_period_close_v1 and counter_journal_archive_v1
-- restated; counter_invoice_payment_v1 patched at one anchor; France's settle_invoice rows open; no row changes)
--
-- The French till journal's periods and archives (#4928, #4929, #4930) and a till payment of an invoice in it (#5017).
--   * A close freezes its period: per stream, the last entry before the period and the last entry of it (position and
--     hash), the period's bounds as instants and the time zone (`streams`, `from_at`, `to_at`, `time_zone`). The period
--     is read by these positions everywhere: its totals, the signer backlog, the archive. An entry written after the
--     period ended and before a delayed close (a day close, a parameter change) stays in the close's stream; the archive
--     carries it as a proof-only entry (`proof`), so the chain reaches the close whole, and it never counts in the
--     period's amounts. A close made before this file is kept as it was signed; its archive reads its bounds from its
--     dates the same way.
--   * The totals as of the period (`grand_totals_as_of`): the perpetual totals per till and currency up to the period's
--     last positions. `grand_totals` and `heads` keep their meaning: the state when the close was sealed.
--   * Completeness: a month is not closed while a till session it opened is open or not yet in a day close; a year is not
--     closed until each of its months is; every entry up to the period's end, and the close's stream up to the close,
--     is signed first. One close per period, also by a unique index.
--   * The fiscal year starts on the first of the month `counter.fiscal_year_start_month` names (1-12, January by
--     default); a year close covers twelve months from it, labelled by the year it starts in. A year overlapping a year
--     already closed is refused (DKL14 `year_overlap`), so a changed setting never makes two closes cover one day.
--   * Keys: the first key of a business is stored once (a second provisioning keeps the first and answers it); a
--     replacement is asked for (`p_rotate`). The signer reads the active key id with its private key, and a signature
--     names its key: one made with a key replaced meanwhile is refused (DKL17 `key_replaced`) and signed again on the
--     next run. The archive carries every public key, each with its rank, and each entry the key that signed it.
--   * A till payment of an invoice is journalled as its own kind, `payment`, chained and signed as every entry, and
--     never added to the sales or correction totals, a period's revenue or its as-of totals. France's settle_invoice
--     rows open as its issue_receipt rows are (the journal adapter under the register obligation).
-- Refusals: DKL14 `day_open` (sessions), `months_open` (months), `year_overlap`; DKL17 `key_replaced`.

-- ── 1. the payment kind, and one close per period ────────────────────────────────────────────────────────────────
alter table public.counter_journal_entries drop constraint counter_journal_entries_kind_check;
alter table public.counter_journal_entries add constraint counter_journal_entries_kind_check
  check (kind in ('receipt', 'correction', 'payment', 'duplicata', 'till_opened', 'till_closed', 'cash_entry',
                  'parameter_changed', 'day_close', 'month_close', 'year_close'));
create unique index counter_journal_entries_one_close on public.counter_journal_entries (workspace_id, kind, ((body::jsonb) ->> 'period'))
  where kind in ('month_close', 'year_close');

-- ── 2. the fiscal year's first month ─────────────────────────────────────────────────────────────────────────────
-- BEGIN GENERATED SEED (dart run tool/build_settings_seed.dart)
insert into public.setting_definitions
  (key, type, default_value, min_value, max_value, unit, group_key, scopes,
   edit_permission, floor_value, editable, choices, source, note)
values
('counter.fiscal_year_start_month', 'int', '1'::jsonb, 1, 12, '', 'business', array['workspace'], 'workspaceSettings', null, true, null, 'till journal periods (#4929)', 'The month the fiscal year starts in, on its first day (1 = January). The French till journal closes a year over twelve months from it, named by the year it starts in. A year that would overlap a year already closed is refused, so a change applies to the next year not yet closed.')
on conflict (key) do nothing;
-- END GENERATED SEED

-- ── 3. a payment is journalled as a payment, outside the sales totals ───────────────────────────────────────────
-- restates 1072
create or replace function public.counter_journal_on_receipt()
returns trigger language plpgsql security definer set search_path = public as $fn$
declare
  v_stream text;
  v_kind text;
begin
  -- a sale is finalised from its draft; a correction and a payment are written final at once
  if not (new.state = 'finalized' and (tg_op = 'INSERT' or old.state = 'draft')) then return new; end if;
  if not public.feature_effective(new.workspace_id, 'counterIscaFr') then return new; end if;
  -- a correction is on the till of the sale it corrects
  v_stream := public.counter_journal_stream(coalesce(new.till_session_id,
    (select r.till_session_id from public.counter_receipts r where r.id = new.corrects_receipt_id)));
  v_kind := case new.kind when 'correction' then 'correction' when 'payment' then 'payment' else 'receipt' end;
  perform public.counter_journal_append(new.workspace_id, v_stream, v_kind, new.id, jsonb_build_object(
    'receipt_id', new.id, 'number', new.number, 'kind', new.kind, 'currency', new.currency,
    'total_minor', new.total_minor, 'tax_minor', new.tax_minor, 'finalized_at', new.finalized_at,
    'corrects_receipt_id', new.corrects_receipt_id, 'source_ref', new.source_ref,
    'frozen_sha256', encode(extensions.digest(convert_to(coalesce(new.frozen::text, ''), 'UTF8'), 'sha256'), 'hex')));
  -- a payment settles an invoice the invoice already counts: it is in the chain, never in the sales totals
  if v_kind = 'payment' then return new; end if;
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

-- ── 4. a period's bounds, its totals and its totals as of its end ───────────────────────────────────────────────
-- Per stream with an entry before the period's end: the last entry before the period (`start`, position 0 on the
-- genesis hash when none) and the last entry of the period (`end`). Positions decide, so every reader of a period reads
-- the same entries.
create or replace function public.counter_journal_bounds(p_workspace_id uuid, p_from timestamptz, p_to timestamptz)
returns jsonb language sql stable security definer set search_path = public as $fn$
  select coalesce(jsonb_object_agg(b.stream, jsonb_build_object(
           'start', jsonb_build_object('position', coalesce(s.position, 0), 'hash', coalesce(s.hash, repeat('0', 64))),
           'end', jsonb_build_object('position', b.position, 'hash', b.hash))), '{}'::jsonb)
    from (select distinct on (e.stream) e.stream, e.position, e.hash from public.counter_journal_entries e
           where e.workspace_id = p_workspace_id and e.occurred_at < p_to order by e.stream, e.position desc) b
    left join lateral (select x.position, x.hash from public.counter_journal_entries x
                        where x.workspace_id = p_workspace_id and x.stream = b.stream and x.occurred_at < p_from
                        order by x.position desc limit 1) s on true
$fn$;
revoke execute on function public.counter_journal_bounds(uuid, timestamptz, timestamptz) from public, anon, authenticated;

-- The sales and corrections of a period by currency, read by its bounds: a payment is not revenue.
create or replace function public.counter_journal_period_totals(p_workspace_id uuid, p_streams jsonb)
returns jsonb language sql stable security definer set search_path = public as $fn$
  select coalesce(jsonb_agg(jsonb_build_object('currency', t.currency, 'sales_minor', t.sales, 'corrections_minor', t.corrections,
                                               'receipts', t.receipts) order by t.currency), '[]'::jsonb)
    from (select e.body::jsonb ->> 'currency' currency,
                 sum(case when e.kind = 'receipt' then greatest((e.body::jsonb ->> 'total_minor')::bigint, 0) else 0 end) sales,
                 sum(case when e.kind = 'correction' then abs((e.body::jsonb ->> 'total_minor')::bigint) else 0 end) corrections,
                 count(*) receipts
            from public.counter_journal_entries e
            join jsonb_each(coalesce(p_streams, '{}'::jsonb)) b on b.key = e.stream
           where e.workspace_id = p_workspace_id and e.kind in ('receipt', 'correction')
             and e.position > (b.value #>> '{start,position}')::bigint and e.position <= (b.value #>> '{end,position}')::bigint
           group by 1) t
$fn$;
revoke execute on function public.counter_journal_period_totals(uuid, jsonb) from public, anon, authenticated;

-- The perpetual totals per stream and currency up to each stream's last entry of the period, shaped as
-- counter_journal_totals states them.
create or replace function public.counter_journal_totals_as_of(p_workspace_id uuid, p_streams jsonb)
returns jsonb language sql stable security definer set search_path = public as $fn$
  select coalesce(jsonb_agg(jsonb_build_object('stream', t.stream, 'currency', t.currency, 'sales_minor', t.sales,
                                               'corrections_minor', t.corrections, 'receipts', t.receipts)
                            order by t.stream, t.currency), '[]'::jsonb)
    from (select e.stream, e.body::jsonb ->> 'currency' currency,
                 sum(case when e.kind = 'receipt' then greatest((e.body::jsonb ->> 'total_minor')::bigint, 0) else 0 end) sales,
                 sum(case when e.kind = 'correction' then abs((e.body::jsonb ->> 'total_minor')::bigint) else 0 end) corrections,
                 count(*) receipts
            from public.counter_journal_entries e
            join jsonb_each(coalesce(p_streams, '{}'::jsonb)) b on b.key = e.stream
           where e.workspace_id = p_workspace_id and e.kind in ('receipt', 'correction')
             and e.position <= (b.value #>> '{end,position}')::bigint
           group by 1, 2) t
$fn$;
revoke execute on function public.counter_journal_totals_as_of(uuid, jsonb) from public, anon, authenticated;

-- ── 5. the month and year closes: complete, frozen, once ────────────────────────────────────────────────────────
-- restates 1072: 44 of 92 lines change
create or replace function public.counter_period_close_v1(p_workspace_id uuid, p_request_id uuid, p_kind text, p_period text)
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_me uuid;
  v_digest text;
  v_done jsonb;
  v_from date;
  v_to date;
  v_tz text;
  v_from_at timestamptz;
  v_to_at timestamptz;
  v_start_month int;
  v_close public.counter_journal_entries;
  v_streams jsonb;
  v_open bigint;
  v_unsigned bigint;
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
  -- a fiscal year starts on the first of its configured month and is named by the year it starts in
  v_start_month := coalesce((public.setting_value(p_workspace_id, 'counter.fiscal_year_start_month') #>> '{}')::int, 1);
  v_from := case p_kind when 'month' then (p_period || '-01')::date else make_date(p_period::int, v_start_month, 1) end;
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
    v_from_at := v_from::timestamp at time zone v_tz;
    v_to_at := v_to::timestamp at time zone v_tz;
    if p_kind = 'year' then
      -- two closes never cover one day: a year starting elsewhere than a closed year it overlaps is refused
      if exists (select 1 from public.counter_journal_entries e
                  where e.workspace_id = p_workspace_id and e.stream = 'business' and e.kind = 'year_close'
                    and (e.body::jsonb ->> 'from')::date < v_to and (e.body::jsonb ->> 'to')::date > v_from) then
        perform public.refuse('DKL14', jsonb_build_object('reason', 'year_overlap'));
      end if;
      select count(*) into v_open from generate_series(v_from, v_to - 1, make_interval(months => 1)) m(d)
       where not exists (select 1 from public.counter_journal_entries e
                          where e.workspace_id = p_workspace_id and e.stream = 'business' and e.kind = 'month_close'
                            and e.body::jsonb ->> 'period' = to_char(m.d, 'YYYY-MM'));
      if v_open > 0 then
        perform public.refuse('DKL14', jsonb_build_object('reason', 'months_open', 'months', v_open));
      end if;
    else
      -- each day of the month is closed first: no session it opened is still open or outside a day close
      select count(*) into v_open from public.counter_till_sessions s
       where s.workspace_id = p_workspace_id and s.opened_at >= v_from_at and s.opened_at < v_to_at
         and (s.state <> 'closed' or s.day_close_id is null);
      if v_open > 0 then
        perform public.refuse('DKL14', jsonb_build_object('reason', 'day_open', 'sessions', v_open));
      end if;
    end if;
    v_streams := public.counter_journal_bounds(p_workspace_id, v_from_at, v_to_at);
    -- every entry up to the period's end is signed, and the business stream up to the close
    select count(*) into v_unsigned from public.counter_journal_entries e
      left join jsonb_each(v_streams) b on b.key = e.stream
     where e.workspace_id = p_workspace_id and e.signature = ''
       and (e.stream = 'business' or e.position <= (b.value #>> '{end,position}')::bigint);
    if v_unsigned > 0 then
      perform public.refuse('DKL14', jsonb_build_object('reason', 'unsigned', 'entries', v_unsigned));
    end if;
    v_close := public.counter_journal_append(p_workspace_id, 'business', p_kind || '_close', null, jsonb_build_object(
      'period', p_period, 'from', v_from, 'to', v_to, 'closed_by_member_id', v_me,
      'period_totals', public.counter_journal_period_totals(p_workspace_id, v_streams),
      'grand_totals', public.counter_journal_totals(p_workspace_id), 'heads', public.counter_journal_heads(p_workspace_id),
      'bounds_format', 1, 'time_zone', v_tz, 'from_at', v_from_at, 'to_at', v_to_at, 'streams', v_streams,
      'grand_totals_as_of', public.counter_journal_totals_as_of(p_workspace_id, v_streams))
      || case when p_kind = 'year' then jsonb_build_object('fiscal_year_start_month', v_start_month) else '{}'::jsonb end);
  end if;
  v_result := jsonb_build_object('entry_id', v_close.id, 'position', v_close.position, 'hash', v_close.hash,
                                 'body', v_close.body::jsonb, 'replayed', false);
  return public.purchase_request_end(p_workspace_id, p_request_id, 'counter_period_close', v_digest, v_result);
end;
$fn$;
revoke execute on function public.counter_period_close_v1(uuid, uuid, text, text) from public, anon;
grant execute on function public.counter_period_close_v1(uuid, uuid, text, text) to authenticated;

-- ── 6. the archive of a closed period: its frozen bounds, the proof to the close, every key ─────────────────────
-- restates 1072
create or replace function public.counter_journal_archive_v1(p_workspace_id uuid, p_close_entry_id uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_close public.counter_journal_entries;
  v_body jsonb;
  v_tz text;
  v_streams jsonb;
  v_proof_from bigint;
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
  -- a close states its bounds; one sealed before they were stated is read from its dates the same way, never re-signed
  v_streams := v_body -> 'streams';
  if v_streams is null then
    select coalesce(w.timezone, 'UTC') into v_tz from public.workspaces w where w.id = p_workspace_id;
    v_streams := public.counter_journal_bounds(p_workspace_id, (v_body ->> 'from')::date::timestamp at time zone v_tz,
                                               (v_body ->> 'to')::date::timestamp at time zone v_tz);
  end if;
  -- the close's stream goes on from the period's end to the close: those entries are proof only
  v_proof_from := coalesce((v_streams #>> array[v_close.stream, 'end', 'position'])::bigint, 0);
  return jsonb_build_object(
    'format', 2,
    'period', v_body ->> 'period',
    'kind', v_close.kind,
    'close', jsonb_build_object('stream', v_close.stream, 'position', v_close.position, 'hash', v_close.hash),
    'streams', v_streams,
    'states_bounds', v_body ? 'streams',
    'public_key', (select k.public_key from public.counter_journal_keys k where k.workspace_id = p_workspace_id and k.retired_at is null),
    'keys', (select coalesce(jsonb_agg(jsonb_build_object('key_id', k.id, 'version', k.version, 'public_key', k.public_key,
                                       'fingerprint', k.fingerprint, 'created_at', k.created_at, 'retired_at', k.retired_at)
                                       order by k.version), '[]'::jsonb)
               from (select x.*, row_number() over (order by x.created_at, x.id) version from public.counter_journal_keys x
                      where x.workspace_id = p_workspace_id) k),
    'starts_at', (select coalesce(jsonb_object_agg(b.key, b.value -> 'start'), '{}'::jsonb) from jsonb_each(v_streams) b
                   where (b.value #>> '{start,position}')::bigint > 0
                     and ((b.value #>> '{end,position}')::bigint > (b.value #>> '{start,position}')::bigint or b.key = v_close.stream)),
    'entries', (select coalesce(jsonb_agg(jsonb_build_object('stream', e.stream, 'position', e.position, 'kind', e.kind,
                                 'body', e.body, 'previous_hash', e.previous_hash, 'hash', e.hash, 'signature', e.signature,
                                 'signature_algo', e.signature_algo, 'key_id', e.key_id,
                                 'proof', e.stream = v_close.stream and e.position > v_proof_from and e.id <> v_close.id)
                                 order by e.stream, e.position), '[]'::jsonb)
                  from public.counter_journal_entries e
                  left join jsonb_each(v_streams) b on b.key = e.stream
                 where e.workspace_id = p_workspace_id
                   and ((e.position > (b.value #>> '{start,position}')::bigint and e.position <= (b.value #>> '{end,position}')::bigint)
                     or (e.stream = v_close.stream and e.position > v_proof_from and e.position <= v_close.position))));
end;
$fn$;
revoke execute on function public.counter_journal_archive_v1(uuid, uuid) from public, anon;
grant execute on function public.counter_journal_archive_v1(uuid, uuid) to authenticated;

-- ── 7. keys: the first stored once, a replacement asked for, a signature naming its key ─────────────────────────
drop function if exists public.counter_journal_key_store_v1(uuid, text, text);
-- restates 1072
create or replace function public.counter_journal_key_store_v1(p_workspace_id uuid, p_public_key text, p_private_key text,
                                                               p_rotate boolean default false)
returns uuid language plpgsql volatile security definer set search_path = public, vault as $fn$
declare
  v_id uuid;
  v_secret uuid;
  v_name text := public.counter_journal_key_secret_name(p_workspace_id);
begin
  perform pg_advisory_xact_lock(hashtextextended('counter_journal_key:' || p_workspace_id::text, 0));
  -- two first provisionings at once: the first key stays, the second is answered with it
  select k.id into v_id from public.counter_journal_keys k where k.workspace_id = p_workspace_id and k.retired_at is null;
  if v_id is not null and not coalesce(p_rotate, false) then
    return v_id;
  end if;
  -- a replaced key keeps its public row for ever: what it signed stays verifiable. The clock, not the transaction's
  -- start, dates both: a key's rank follows its creation even when two are made in one transaction.
  update public.counter_journal_keys set retired_at = clock_timestamp() where workspace_id = p_workspace_id and retired_at is null;
  insert into public.counter_journal_keys (workspace_id, public_key, fingerprint, created_at)
  values (p_workspace_id, p_public_key, encode(extensions.digest(decode(p_public_key, 'base64'), 'sha256'), 'hex'), clock_timestamp())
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
revoke execute on function public.counter_journal_key_store_v1(uuid, text, text, boolean) from public, anon, authenticated;
grant execute on function public.counter_journal_key_store_v1(uuid, text, text, boolean) to service_role;

-- The active key's id with its private key, read together: a signature then names the key it was made with.
create or replace function public.counter_journal_signing_key_v1(p_workspace_id uuid)
returns jsonb language sql stable security definer set search_path = public, vault as $fn$
  select jsonb_build_object('key_id', k.id, 'private_key', s.decrypted_secret)
    from public.counter_journal_keys k
    join vault.decrypted_secrets s on s.name = public.counter_journal_key_secret_name(p_workspace_id)
   where k.workspace_id = p_workspace_id and k.retired_at is null
$fn$;
revoke execute on function public.counter_journal_signing_key_v1(uuid) from public, anon, authenticated;
grant execute on function public.counter_journal_signing_key_v1(uuid) to service_role;

drop function if exists public.counter_journal_sign_v1(uuid, text);
-- restates 1072
create or replace function public.counter_journal_sign_v1(p_entry_id uuid, p_signature text, p_key_id uuid default null)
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
  -- a signature made with a key replaced meanwhile is not recorded under the new one: the next run signs it again
  if p_key_id is not null and p_key_id <> v_key then
    perform public.refuse('DKL17', '{"reason": "key_replaced"}'::jsonb, 'this signature was made with a key replaced since');
  end if;
  update public.counter_journal_entries
     set signature = p_signature, signature_algo = 1, key_id = v_key, signed_at = now()
   where id = p_entry_id and signature = '';
end;
$fn$;
revoke execute on function public.counter_journal_sign_v1(uuid, text, uuid) from public, anon, authenticated;
grant execute on function public.counter_journal_sign_v1(uuid, text, uuid) to service_role;

-- ── 8. a till payment of an invoice in France: journalled, so taken ─────────────────────────────────────────────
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
revoke execute on function pg_temp.anchor_replace(text, text, text) from public;

do $patch$
declare v_def text; v_new text;
begin
  v_def := pg_get_functiondef('public.counter_invoice_payment_v1(uuid, uuid, uuid, uuid, bigint, jsonb)'::regprocedure);
  v_new := pg_temp.anchor_replace(v_def,
    $a$  -- a journalled business writes no payment receipt the journal would count as a sale (#5017)
  if public.feature_effective(p_workspace_id, 'counterIscaFr') then
    perform public.refuse('DKL01', jsonb_build_object('reason', 'journal', 'operation', 'settle_invoice'),
      'a journalled till takes no payment of an invoice yet');
  end if;
$a$,
    $a$  -- a journalled business writes the payment as an entry of its own kind, outside the sales totals
$a$);
  if v_new is null then
    raise exception '1187: counter_invoice_payment_v1 journal anchor not found' using errcode = 'P0001';
  end if;
  execute v_new;
end
$patch$;

-- France states settle_invoice as it states issue_receipt in each case: the journal adapter under the register
-- obligation (and so not without the journal), the receipt adapter without it
update public.counter_country_operations s
   set adapter = i.adapter, outcome = i.outcome, reason = i.reason, confirmed = false,
       evidence = case when i.outcome = 'supported'
                       then 'pgTAP 786 (a till payment of an invoice is journalled as a payment, outside the sales totals)'
                       else i.evidence end
  from public.counter_country_operations i
 where s.country_code = 'FR' and s.operation = 'settle_invoice'
   and i.country_code = 'FR' and i.operation = 'issue_receipt' and i.regime = s.regime;

notify pgrst, 'reload schema';
select public.set_deskilo_schema_version(1187);
