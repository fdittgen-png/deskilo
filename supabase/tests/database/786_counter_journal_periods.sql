-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4928 #4929 #5017 (1187): a French till journal's month and year closes freeze their period, and a till payment of
-- an invoice is journalled outside the sales totals.
--   * The period is read by the positions the close froze per stream. A close made after business-stream entries
--     written once the period ended (a delayed close) keeps them in its archive as proof-only entries, so the chain
--     reaches the close whole; on time, an empty period, the January after a December close made in January, and a
--     sale at 00:30 local time on the first of a month (still the previous day in UTC) each archive a whole chain.
--     Exports after later activity, and after a late correction, are the same archive.
--   * The period's totals leave out later sales; its totals as of its end are the perpetual totals up to its last
--     positions, by currency. A month waits for its sessions to be in a day close; a year waits for its months. The
--     fiscal year starts in its configured month (July–June here), and a year overlapping a closed one is refused. A
--     period closed again, by another request, is the first close; a second close entry of one period is refused.
--   * A till payment of an invoice in France is an entry of kind payment, chained on its till, never in the grand
--     totals or a period's revenue, and so is its reversal (1485); France offers the operation with the journal and refuses it without.
-- The archive is checked here as the app's verifier checks it (till_journal.dart): every stream continues from its
-- starting point, position after position, each entry on the hash of the one before. Rolled back.
begin;
select plan(41);

create or replace function pg_temp.u(n int) returns uuid language sql immutable as $f$
  select format('00000000-0000-4000-8000-%s', lpad(n::text, 12, '0'))::uuid
$f$;
create or replace function pg_temp.run_as(p_user uuid, p_sql text) returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', p_user, 'role', 'authenticated', 'aal', 'aal2')::text, true);
  set local role authenticated;
  begin
    execute p_sql into v;
  exception when others then
    get stacked diagnostics d = pg_exception_detail;
    v := 'ERR ' || sqlstate || coalesce(' ' || nullif(d, ''), '');
  end;
  reset role;
  perform set_config('request.jwt.claims', '', true);
  return v;
end
$f$;
create or replace function pg_temp.f(p text, k text) returns text language sql immutable as $f$
  select case when p like '{%' then p::jsonb ->> k else p end
$f$;
-- an entry written at a moment of the past, chained on its stream as counter_journal_append chains it
create or replace function pg_temp.put(p_ws int, p_stream text, p_kind text, p_body jsonb, p_at timestamptz) returns bigint language plpgsql as $f$
declare v_last public.counter_journal_entries; v_pos bigint; v_prev text;
begin
  select * into v_last from public.counter_journal_entries e where e.workspace_id = pg_temp.u(p_ws) and e.stream = p_stream
   order by e.position desc limit 1;
  v_pos := coalesce(v_last.position, 0) + 1;
  v_prev := coalesce(v_last.hash, repeat('0', 64));
  insert into public.counter_journal_entries (workspace_id, stream, position, kind, body, previous_hash, hash, occurred_at)
  values (pg_temp.u(p_ws), p_stream, v_pos, p_kind, p_body::text, v_prev, public.counter_journal_hash(v_pos, v_prev, p_kind, p_body::text), p_at);
  return v_pos;
end
$f$;
create or replace function pg_temp.sale(p_ws int, p_stream text, p_kind text, p_minor bigint, p_at timestamptz, p_currency text default 'EUR')
returns bigint language sql as $f$
  select pg_temp.put(p_ws, p_stream, p_kind, jsonb_build_object('currency', p_currency, 'total_minor', p_minor, 'tax_minor', 0), p_at)
$f$;
-- the signer's pass: every entry waiting is signed with the business's key
create or replace function pg_temp.sign_all(p_ws int) returns void language plpgsql as $f$
begin
  perform public.counter_journal_key_store_v1(pg_temp.u(p_ws), 'BC3LUNTLpzOrGzdbLxfR6f4eGMDzPx8F+86jSAJfn4p6ZluKzoHbep1nkyMP+ySGpSRttF7Au0al4Jg4QFGjTiU=', 'pk');
  perform public.counter_journal_sign_v1(e.id, repeat('A', 86) || '==') from public.counter_journal_entries e
   where e.workspace_id = pg_temp.u(p_ws) and e.signature = '';
end
$f$;
create or replace function pg_temp.pclose(p_ws int, p_req int, p_kind text, p_period text) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(1), format('select public.counter_period_close_v1(%L, %L, %L, %L)::text', pg_temp.u(p_ws), pg_temp.u(p_req), p_kind, p_period))
$f$;
create or replace function pg_temp.arch(p_ws int, p_close text) returns jsonb language sql as $f$
  select pg_temp.run_as(pg_temp.u(1), format('select public.counter_journal_archive_v1(%L, %L)::text', pg_temp.u(p_ws), pg_temp.f(p_close, 'entry_id')))::jsonb
$f$;
-- what the verifier finds in an archive: an entry not continuing its stream from the archive's starting point
create or replace function pg_temp.faults(p_archive jsonb) returns bigint language sql immutable as $f$
  select count(*) from (
    select (e ->> 'position')::bigint pos, e ->> 'previous_hash' prev_hash, e ->> 'hash' hash, e ->> 'kind' kind, e ->> 'body' body,
           coalesce(lag((e ->> 'position')::bigint) over w, (p_archive #>> array['starts_at', e ->> 'stream', 'position'])::bigint, 0) want_pos,
           coalesce(lag(e ->> 'hash') over w, p_archive #>> array['starts_at', e ->> 'stream', 'hash'], repeat('0', 64)) want_hash
      from jsonb_array_elements(p_archive -> 'entries') with ordinality a(e, n)
    window w as (partition by e ->> 'stream' order by n)) x
   where x.pos <> x.want_pos + 1 or x.prev_hash <> x.want_hash
      or x.hash <> public.counter_journal_hash(x.pos, x.prev_hash, x.kind, x.body)
$f$;
-- the archive's entries as stream#position, proof-only ones marked with a star
create or replace function pg_temp.shape(p_archive jsonb) returns text language sql immutable as $f$
  select string_agg(case when e ->> 'stream' = 'business' then 'B' else 'T' end || (e ->> 'position')
                    || case when (e ->> 'proof')::boolean then '*' else '' end, ',' order by n)
    from jsonb_array_elements(p_archive -> 'entries') with ordinality a(e, n)
$f$;
create or replace function pg_temp.totals(p_close text) returns text language sql immutable as $f$
  select coalesce(string_agg((t ->> 'currency') || ':' || (t ->> 'sales_minor') || '/' || (t ->> 'corrections_minor') || '/' || (t ->> 'receipts'),
                             ',' order by t ->> 'currency'), '')
    from jsonb_array_elements(p_close::jsonb -> 'body' -> 'period_totals') t
$f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'cper-' || n || '@deskilo.test', '', now(), now(), now()
  from generate_series(1, 3) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, vat_regime, feature_flags, role_permissions)
select pg_temp.u(w), 'Périodes ' || w, 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), 'vat_registered',
       ('{"services": true, "invoicing": true, "standaloneInvoicing": true, "counterReceipts": true, "counterTillSessions": true'
        || case when w = 106 then '' else ', "counterIscaFr": true' end || '}')::jsonb,
       '{"member": ["issueInvoices"], "admin": ["issueInvoices", "viewFinances"]}'
  from unnest(array[101, 102, 103, 104, 105, 106]) w;
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status)
select pg_temp.u(100 + w), pg_temp.u(w), pg_temp.u(1), true, true, 'active' from unnest(array[101, 102, 103, 104, 105, 106]) w;
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values
  (pg_temp.u(305), pg_temp.u(105), pg_temp.u(3), false, false, 'active'),
  (pg_temp.u(306), pg_temp.u(106), pg_temp.u(3), false, false, 'active');
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, group_key)
select pg_temp.u(800 + w), pg_temp.u(w), 'Standard', 20, 'S', true, 'standard' from unnest(array[101, 105, 106]) w;
select set_config('t.t', 'till:' || pg_temp.u(901), false);

-- ── 101: a delayed April close, a DST edge, a later sale and a second currency ──
do $d$ begin
  perform pg_temp.put(101, current_setting('t.t'), 'till_opened', '{}', '2025-03-05 08:00+01');
  perform pg_temp.sale(101, current_setting('t.t'), 'receipt', 200, '2025-03-10 10:00+01');
  perform pg_temp.put(101, 'business', 'day_close', '{"business_date": "2025-03-31"}', '2025-03-31 20:00+02');
  perform pg_temp.sale(101, current_setting('t.t'), 'receipt', 1000, '2025-04-10 10:00+02');
  perform pg_temp.sale(101, current_setting('t.t'), 'receipt', 500, '2025-04-30 23:00+02');
  perform pg_temp.sale(101, current_setting('t.t'), 'receipt', 900, '2025-04-15 12:00+02', 'USD');
  perform pg_temp.put(101, 'business', 'day_close', '{"business_date": "2025-04-30"}', '2025-04-30 21:00+02');
  -- 00:30 on 1 May in Paris is still 30 April in UTC: it is May's
  perform pg_temp.sale(101, current_setting('t.t'), 'receipt', 700, '2025-04-30 22:30+00');
  -- written after April ended and before its close: a parameter of the business, and a new sale
  perform pg_temp.put(101, 'business', 'parameter_changed', '{"setting": "counter.blind_count"}', '2025-05-02 09:00+02');
  perform pg_temp.sale(101, current_setting('t.t'), 'receipt', 300, '2025-05-03 10:00+02');
end $d$;
select is(pg_temp.pclose(101, 7001, 'month', '2025-04'), 'ERR DKL14 {"reason": "unsigned", "entries": 8}',
  'a month waits for its entries and the business stream up to the close to be signed');
select pg_temp.sign_all(101);
select set_config('t.apr', pg_temp.pclose(101, 7002, 'month', '2025-04'), false);
select is(pg_temp.totals(current_setting('t.apr')), 'EUR:1500/0/2,USD:900/0/1',
  'April''s totals are its own sales, by currency: not March''s, not the sale at 00:30 on 1 May, not the sale after its end');
select is((select string_agg((t ->> 'currency') || ':' || (t ->> 'sales_minor'), ',' order by t ->> 'currency')
             from jsonb_array_elements(current_setting('t.apr')::jsonb #> '{body,grand_totals_as_of}') t),
  'EUR:1700,USD:900', 'its totals as of its end are the perpetual totals up to April''s last positions, currencies apart');
select is((current_setting('t.apr')::jsonb #>> array['body', 'streams', current_setting('t.t'), 'end', 'position'])
          || '/' || (current_setting('t.apr')::jsonb #>> '{body,streams,business,end,position}')
          || '/' || (current_setting('t.apr')::jsonb #>> '{body,time_zone}'),
  '5/2/Europe/Paris', 'the close freezes each stream''s last position of the period, and the time zone');
-- the close is signed by the signer's next pass; the archive kept is the one of the signed period
select pg_temp.sign_all(101);
select set_config('t.a1', pg_temp.arch(101, current_setting('t.apr'))::text, false);
select is(pg_temp.shape(current_setting('t.a1')::jsonb), 'B2,B3*,B4,T3,T4,T5',
  'the delayed close''s archive: April''s entries, then the business entry written before the close as proof only, then the close');
select is(pg_temp.faults(current_setting('t.a1')::jsonb), 0::bigint, 'and its chain is whole from where each stream starts');
select is(current_setting('t.a1')::jsonb #>> array['starts_at', current_setting('t.t'), 'position'], '2',
  'the till stream starts after March''s last entry');

-- later activity, then a late correction of an April sale, after the close
do $d$ begin
  perform pg_temp.sale(101, current_setting('t.t'), 'receipt', 400, now() + interval '1 hour');
  perform pg_temp.put(101, 'business', 'parameter_changed', '{"setting": "counter.blind_count"}', now() + interval '2 hours');
  perform pg_temp.sale(101, current_setting('t.t'), 'correction', -500, now() + interval '3 hours');
  perform pg_temp.sign_all(101);
end $d$;
select is(pg_temp.arch(101, current_setting('t.apr')) - 'keys', current_setting('t.a1')::jsonb - 'keys',
  'exported again after later activity and a late correction, the archive is the same: a signed period is never rewritten');
select is(pg_temp.f(pg_temp.pclose(101, 7003, 'month', '2025-04'), 'entry_id'), pg_temp.f(current_setting('t.apr'), 'entry_id'),
  'closed again by another request, the period is its first close');
select is((select pg_temp.f(r, 'replayed') from (select pg_temp.pclose(101, 7002, 'month', '2025-04') r) x), 'true',
  'the same request again is a replay');
select throws_ok(format($q$select public.counter_journal_append(%L, 'business', 'month_close', null, '{"period": "2025-04"}'::jsonb)$q$, pg_temp.u(101)),
  '23505', null, 'a second close entry of one period is refused by the database itself');

-- ── 101: each day of a month is closed before the month ──
do $d$
declare v_till text; v_s text;
begin
  v_till := pg_temp.f(pg_temp.run_as(pg_temp.u(1), format('select public.counter_till_save_v1(%L, %L, null, %L, null, true)::text', pg_temp.u(101), pg_temp.u(7101), 'Caisse')), 'till_id');
  v_s := pg_temp.f(pg_temp.run_as(pg_temp.u(1), format('select public.counter_session_open_v1(%L, %L, %L, 0, null)::text', pg_temp.u(101), pg_temp.u(7102), v_till)), 'session_id');
  update public.counter_till_sessions set opened_at = '2025-06-10 09:00+02' where id = v_s::uuid;
end $d$;
select is(pg_temp.pclose(101, 7103, 'month', '2025-06'), 'ERR DKL14 {"reason": "day_open", "sessions": 1}',
  'a month with a session still open, or outside a day close, is not closed');

-- ── 102: on time, then an empty period ──
do $d$ begin
  perform pg_temp.sale(102, current_setting('t.t'), 'receipt', 1200, '2025-02-12 11:00+01');
  perform pg_temp.sign_all(102);
end $d$;
select set_config('t.feb', pg_temp.pclose(102, 7201, 'month', '2025-02'), false);
select is(pg_temp.shape(pg_temp.arch(102, current_setting('t.feb'))), 'B1,T1', 'a close on time: the period''s entries and the close, no proof');
select is(pg_temp.totals(current_setting('t.feb')), 'EUR:1200/0/1', 'with the month''s sale');
select pg_temp.sign_all(102);
select set_config('t.jan', pg_temp.pclose(102, 7202, 'month', '2025-01'), false);
select is(pg_temp.totals(current_setting('t.jan')) || '|' || pg_temp.shape(pg_temp.arch(102, current_setting('t.jan'))), '|B1*,B2',
  'an empty month has no totals; its archive is the business stream up to its close');
select is(pg_temp.faults(pg_temp.arch(102, current_setting('t.jan'))), 0::bigint, 'and that chain is whole');

-- ── 103: the January after a December close made in January ──
do $d$ begin
  perform pg_temp.sale(103, current_setting('t.t'), 'receipt', 800, '2024-12-20 15:00+01');
  perform pg_temp.put(103, 'business', 'month_close', '{"period": "2024-12", "from": "2024-12-01", "to": "2025-01-01"}', '2025-01-03 09:00+01');
  perform pg_temp.sale(103, current_setting('t.t'), 'receipt', 600, '2025-01-10 10:00+01');
  perform pg_temp.sign_all(103);
end $d$;
select set_config('t.j3', pg_temp.pclose(103, 7301, 'month', '2025-01'), false);
select set_config('t.a3', pg_temp.arch(103, current_setting('t.j3'))::text, false);
select is(pg_temp.shape(current_setting('t.a3')::jsonb) || '|' || pg_temp.faults(current_setting('t.a3')::jsonb),
  'B1,B2,T2|0', 'January holds December''s close made in January and its own sale, chained whole');
select is(pg_temp.totals(current_setting('t.j3')), 'EUR:600/0/1', 'January''s totals leave December''s sale out');
select is((select string_agg(t ->> 'sales_minor', ',') from jsonb_array_elements(current_setting('t.j3')::jsonb #> '{body,grand_totals_as_of}') t),
  '1400', 'its totals as of its end carry December''s sale on');

-- ── 104: a fiscal year from July to June ──
insert into public.setting_values (scope, workspace_id, key, value) values ('workspace', pg_temp.u(104), 'counter.fiscal_year_start_month', '7'::jsonb);
do $d$ begin
  perform pg_temp.sale(104, current_setting('t.t'), 'receipt', 100, '2024-06-20 10:00+02');
  perform pg_temp.sale(104, current_setting('t.t'), 'receipt', 2000, '2024-07-01 00:30+02');
  perform pg_temp.sale(104, current_setting('t.t'), 'receipt', 3000, '2025-06-30 18:00+02');
  perform pg_temp.sale(104, current_setting('t.t'), 'receipt', 50, '2025-07-01 09:00+02');
  perform pg_temp.sign_all(104);
end $d$;
select is(pg_temp.pclose(104, 7401, 'year', '2024'), 'ERR DKL14 {"months": 12, "reason": "months_open"}',
  'a fiscal year waits for each of its twelve months');
do $d$
declare m date;
begin
  for m in select generate_series(date '2024-07-01', date '2025-06-01', interval '1 month')::date loop
    perform pg_temp.put(104, 'business', 'month_close', jsonb_build_object('period', to_char(m, 'YYYY-MM')), '2025-07-02 09:00+02');
  end loop;
  perform pg_temp.sign_all(104);
end $d$;
select set_config('t.y', pg_temp.pclose(104, 7402, 'year', '2024'), false);
select is((current_setting('t.y')::jsonb #>> '{body,from}') || '/' || (current_setting('t.y')::jsonb #>> '{body,to}')
          || '/' || (current_setting('t.y')::jsonb #>> '{body,fiscal_year_start_month}'),
  '2024-07-01/2025-07-01/7', 'the year runs from its configured month for twelve months, and says so');
select is(pg_temp.totals(current_setting('t.y')), 'EUR:5000/0/2', 'with the sales of those twelve months only');
select is(pg_temp.faults(pg_temp.arch(104, current_setting('t.y'))), 0::bigint, 'and its archive chains whole');
update public.setting_values set valid_to = now() where workspace_id = pg_temp.u(104) and key = 'counter.fiscal_year_start_month' and valid_to is null;
insert into public.setting_values (scope, workspace_id, key, value) values ('workspace', pg_temp.u(104), 'counter.fiscal_year_start_month', '1'::jsonb);
select is(pg_temp.pclose(104, 7403, 'year', '2025'), 'ERR DKL14 {"reason": "year_overlap"}',
  'once the setting moves, a year overlapping one already closed is refused');
select is(pg_temp.pclose(104, 7404, 'year', '2030'), 'ERR DKL14 {"reason": "future"}', 'a year is closed after it ended');

-- ── 105: a till payment of an invoice, journalled as a payment ──
insert into public.invoices (id, workspace_id, member_id, issuer_member_id, number, title, lines, total_cents, currency, member_name,
                             workspace_name, issuer_name, signature, voided_at) values
  (pg_temp.u(501), pg_temp.u(105), pg_temp.u(305), pg_temp.u(205), 'F-1', 'Cours', '[]', 3000, 'EUR', 'C', 'P', 'O', 'sig', null),
  (pg_temp.u(502), pg_temp.u(106), pg_temp.u(306), pg_temp.u(206), 'F-1', 'Cours', '[]', 3000, 'EUR', 'C', 'P', 'O', 'sig', null);
select is((select adapter || ':' || outcome from public.counter_country_operations
            where country_code = 'FR' and operation = 'settle_invoice' and regime = 'register_required'),
  'isca_fr_v1:supported', 'France offers the payment of an invoice at the till under the register obligation, with the journal');
do $d$
declare v_till text;
begin
  v_till := pg_temp.f(pg_temp.run_as(pg_temp.u(1), format('select public.counter_till_save_v1(%L, %L, null, %L, null, true)::text', pg_temp.u(105), pg_temp.u(7501), 'Caisse')), 'till_id');
  perform set_config('t.pt', 'till:' || v_till, false);
  perform set_config('t.ps', pg_temp.f(pg_temp.run_as(pg_temp.u(1), format('select public.counter_session_open_v1(%L, %L, %L, 1000, null)::text', pg_temp.u(105), pg_temp.u(7502), v_till)), 'session_id'), false);
end $d$;
select set_config('t.pay', pg_temp.run_as(pg_temp.u(1), format('select public.counter_invoice_payment_v1(%L, %L, %L, %L, 1200, %L::jsonb)::text',
  pg_temp.u(105), pg_temp.u(7503), current_setting('t.ps'), pg_temp.u(501), '[{"kind": "cash", "amount_minor": 1200}]')), false);
select is(pg_temp.f(current_setting('t.pay'), 'due_after_minor'), '1800', 'a journalled till takes the payment of an invoice');
select is((select e.kind || ':' || (e.body::jsonb ->> 'total_minor') || ':' || (e.body::jsonb ->> 'kind') from public.counter_journal_entries e
            where e.workspace_id = pg_temp.u(105) and e.ref_id = pg_temp.f(current_setting('t.pay'), 'receipt_id')::uuid),
  'payment:1200:payment', 'it is an entry of its own kind, payment, with its amount');
select is((select e.stream from public.counter_journal_entries e
            where e.workspace_id = pg_temp.u(105) and e.ref_id = pg_temp.f(current_setting('t.pay'), 'receipt_id')::uuid),
  current_setting('t.pt'), 'on its till''s stream');
select is((select count(*) from (
    select e.hash, e.previous_hash, e.position, e.kind, e.body, lag(e.hash) over (order by e.position) prev, lag(e.position) over (order by e.position) prev_pos
      from public.counter_journal_entries e where e.workspace_id = pg_temp.u(105) and e.stream = current_setting('t.pt')) x
   where x.hash <> public.counter_journal_hash(x.position, x.previous_hash, x.kind, x.body)
      or x.previous_hash <> coalesce(x.prev, repeat('0', 64)) or x.position <> coalesce(x.prev_pos, 0) + 1), 0::bigint,
  'chained like every entry');
select is((select e.signature from public.counter_journal_entries e
            where e.workspace_id = pg_temp.u(105) and e.ref_id = pg_temp.f(current_setting('t.pay'), 'receipt_id')::uuid),
  '', 'and waiting for its signature like every entry');
select is((select count(*) from public.counter_grand_totals g where g.workspace_id = pg_temp.u(105)), 0::bigint,
  'never in the sales grand totals');
select is(public.counter_journal_period_totals(pg_temp.u(105), public.counter_journal_bounds(pg_temp.u(105), now() - interval '1 day', now() + interval '1 day'))::text
          || public.counter_journal_totals_as_of(pg_temp.u(105), public.counter_journal_bounds(pg_temp.u(105), now() - interval '1 day', now() + interval '1 day'))::text,
  '[][]', 'nor in a period''s revenue or its totals as of its end');
select set_config('t.pay2', pg_temp.run_as(pg_temp.u(1), format('select public.counter_invoice_payment_v1(%L, %L, %L, %L, 1200, %L::jsonb)::text',
  pg_temp.u(105), pg_temp.u(7503), current_setting('t.ps'), pg_temp.u(501), '[{"kind": "cash", "amount_minor": 1200}]')), false);
select is(pg_temp.f(current_setting('t.pay2'), 'replayed') || ':' || (select count(*) from public.counter_journal_entries e
            where e.workspace_id = pg_temp.u(105) and e.kind = 'payment')::text, 'true:1', 'the same request again journals nothing twice');
-- its reversal is a payment entry of its own on the same stream, naming the payment, and moves no total either
select set_config('t.rev', pg_temp.run_as(pg_temp.u(1), format('select public.counter_invoice_payment_reverse_v1(%L, %L, %L, %L)::text',
  pg_temp.u(105), pg_temp.u(7504), current_setting('t.ps'), pg_temp.f(current_setting('t.pay'), 'receipt_id'))), false);
select is(pg_temp.f(current_setting('t.rev'), 'due_after_minor'), '3000', 'a journalled till takes the payment back: the whole invoice is due again');
select is((select e.kind || ' ' || (e.stream = current_setting('t.pt'))::text || ' ' || (r.corrects_receipt_id = pg_temp.f(current_setting('t.pay'), 'receipt_id')::uuid)::text
             from public.counter_journal_entries e join public.counter_receipts r on r.id = e.ref_id
            where e.workspace_id = pg_temp.u(105) and e.ref_id = pg_temp.f(current_setting('t.rev'), 'receipt_id')::uuid),
  'payment true true', 'journalled as a payment on its till, its receipt naming the one taken back');
select is((select count(*) from (
    select e.position, e.previous_hash, e.hash, e.kind, e.body, coalesce(lag(e.position) over w, 0) want_pos, coalesce(lag(e.hash) over w, repeat('0', 64)) want_hash
      from public.counter_journal_entries e where e.workspace_id = pg_temp.u(105) and e.stream = current_setting('t.pt')
    window w as (order by e.position)) x
   where x.position <> x.want_pos + 1 or x.previous_hash <> x.want_hash or x.hash <> public.counter_journal_hash(x.position, x.previous_hash, x.kind, x.body)),
  0::bigint, 'the chain is whole after it');
select is((select count(*) from public.counter_grand_totals g where g.workspace_id = pg_temp.u(105))::text
          || public.counter_journal_period_totals(pg_temp.u(105), public.counter_journal_bounds(pg_temp.u(105), now() - interval '1 day', now() + interval '1 day'))::text,
  '0[]', 'and neither the grand totals nor the revenue of the period move');

-- ── 106: France without the journal refuses it ──
select is((select left(v, 9) || ' ' || (v like '%"adapter_off"%')::text from (select pg_temp.run_as(pg_temp.u(1), format(
    'select public.counter_invoice_payment_v1(%L, %L, null, %L, 1000, %L::jsonb)::text', pg_temp.u(106), pg_temp.u(7601), pg_temp.u(502),
    '[{"kind": "cash", "amount_minor": 1000}]')) v) x),
  'ERR DKL01 true', 'without the journal, France refuses it under the register obligation, as every operation');
select is((select count(*) from public.counter_receipts r where r.workspace_id = pg_temp.u(106)), 0::bigint, 'and writes no receipt');

-- ── readiness reads the same answer ──
select is((select o ->> 'outcome' from jsonb_array_elements((pg_temp.run_as(pg_temp.u(1), format('select public.counter_readiness_v1(%L)::text', pg_temp.u(105))))::jsonb -> 'operations') o
            where o ->> 'operation' = 'settle_invoice'),
  'supported', 'a journalled French business is shown ready to take the payment of an invoice');

select * from finish();
rollback;
