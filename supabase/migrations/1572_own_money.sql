-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: transforming
-- apps: additive
-- (book_bank_line_v1 takes one more parameter with a default; one new function for apps, own_money_account_v1;
--  bank_line_booked_cents, bank_lines_standing, bank_line_entries_json, bank_line_last_time_v1, book_role_account_type,
--  book_role_takes, compute_postings and kpi_bank_movements patched; two checks widened)
-- An app of the last release sends no p_own_money and books costs and incomes as before. It does not know the kind "own" of
-- an entry nor the entries of the books it makes: it shows such a movement as explained without naming what it is, and it
-- refuses the export of a period that holds one and names the document, until it is updated.
--
-- Money the owner puts into the business or takes out of it is one more kind of entry of a movement of the bank.
--   * The bank stands against the own account (role own_money, with the qualifier in or out where a book has two): capital, or
--     a debt to the partners. Never an account of income or cost: own money is no result and has no VAT.
--   * Which account it is depends on the legal form and is chosen on the page of the books. While none is, the entry stops the
--     books and is named, as every role without an account; nothing goes to another one.
--   * The figures of the bank name it apart and do not count it as money that came in or went out.
--   * A movement set aside as "Private" can be given this end in one step: its old end stays as history. No other row changes
--     here, and nothing is booked by this file.
--   * A transfer between two own accounts of the business stays what it was: two movements set aside, and no entry.

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language plpgsql as $f$
begin
  if p_def is null or (length(p_def) - length(replace(p_def, p_old, ''))) <> length(p_old) then
    raise exception 'anchor not found once: %', left(p_old, 80) using errcode = 'DKN02';
  end if;
  return replace(p_def, p_old, p_new);
end;
$f$;

-- ── the entry ─────────────────────────────────────────────────────────────
alter table public.bank_line_entries drop constraint bank_line_entries_direction_check;
alter table public.bank_line_entries add constraint bank_line_entries_direction_check check (direction in ('cost', 'income', 'own'));
comment on column public.bank_line_entries.direction is
  'What was booked: a cost, an income, or the owner''s own money. A cost of money in is the fee the bank kept; own money goes the way of its movement.';

-- Own money always takes its amount from the movement, whichever way it goes.
do $patch$
begin
  execute pg_temp.anchor_replace(pg_get_functiondef('public.bank_line_booked_cents(public.bank_statement_lines)'::regprocedure),
    $a$case when (e.direction = 'income') = (l.amount_cents > 0) then$a$,
    $n$case when e.direction = 'own' or (e.direction = 'income') = (l.amount_cents > 0) then$n$);
  execute pg_temp.anchor_replace(pg_get_functiondef('public.bank_lines_standing(uuid, date, date)'::regprocedure),
    $a$    -- the entries that stand: an income of money in and a cost of money out take their amount, a fee gives it
    select e.line_id, 'entry', case when (e.direction = 'income') = (m.amount_cents > 0) then$a$,
    $n$    -- the entries that stand: an income of money in, a cost of money out and own money take their amount, a fee gives it
    select e.line_id, 'entry', case when e.direction = 'own' or (e.direction = 'income') = (m.amount_cents > 0) then$n$);
  execute pg_temp.anchor_replace(pg_get_functiondef('public.bank_line_entries_json(uuid)'::regprocedure),
    $a$case when e.direction = 'income' then 'income' when$a$, $n$case when e.direction in ('income', 'own') then e.direction when$n$);
  execute pg_temp.anchor_replace(pg_get_functiondef('public.bank_line_last_time_v1(uuid)'::regprocedure),
    $a$and (e.direction = 'income') = (l.amount_cents > 0)$a$, $n$and (e.direction = 'own' or (e.direction = 'income') = (l.amount_cents > 0))$n$);
end
$patch$;

-- ── the account ───────────────────────────────────────────────────────────
alter table public.book_mappings drop constraint book_mappings_role_check;
alter table public.book_mappings add constraint book_mappings_role_check check (role ~
  '^(customers|suppliers|revenue|revenue_goods|other_income|bank|cash|card_receipts|cash_difference|vat_output|vat_input|vat_pending|expenses|purchases_goods|write_off|cash_discount|clearing|fees|fixed_assets|stock|prepayments|deposits)(:[A-Za-z0-9_.-]{1,40})?$'
  or role ~ '^own_money(:(in|out))?$'
  or role ~ '^cash_reason:[A-Za-z0-9_.-]{1,40}$');
do $patch$
begin
  execute pg_temp.anchor_replace(pg_get_functiondef('public.book_role_account_type(text)'::regprocedure),
    $a$      when 'suppliers' then 'liability'
$a$, $n$      when 'own_money' then 'equity'
      when 'suppliers' then 'liability'
$n$);
  execute pg_temp.anchor_replace(pg_get_functiondef('public.book_role_takes(text, text)'::regprocedure),
    $a$then p_type <> 'income' else$a$, $n$then p_type <> 'income'
              -- capital, or what the business owes its partners; ':-' is how the books ask for the role itself
              when p_role ~ '^own_money(:(in|out|-))?$' then p_type in ('equity', 'liability') else$n$);
end
$patch$;

-- ── booking it ────────────────────────────────────────────────────────────
-- One more parameter: the old signature goes, or a call without it would fit two functions. A call without it does what it
-- did, and a request sent before this file is still found by its digest.
drop function public.book_bank_line_v1(uuid, uuid, uuid, text, uuid, bigint);
create function public.book_bank_line_v1(p_line_id uuid, p_category_id uuid, p_vat_rate_id uuid, p_note text, p_request_id uuid,
  p_fee_cents bigint default null, p_own_money boolean default false) returns jsonb
language plpgsql security definer set search_path to 'public' as $function$
declare
  v_ws uuid;
  v_in bigint;
  v_me uuid;
  v_line public.bank_statement_lines;
  v_done public.purchase_requests;
  v_digest text;
  v_note text := btrim(coalesce(p_note, ''));
  v_own boolean := coalesce(p_own_money, false);
  v_cost boolean;
  v_amount bigint;
  v_costs bigint;
  -- plain variables, not a record: the insert below names them for an income too, which never reads a category
  v_category_id uuid;
  v_category text := '';
  v_vat jsonb;
  v_net bigint;
  v_deductible bigint := 0;
  v_entry uuid;
begin
  -- Authorised first, locked after. The right follows the line: money in is the biller's, money out the payer's.
  select workspace_id, amount_cents into v_ws, v_in from public.bank_statement_lines where id = p_line_id;
  v_me := public.bank_import_actor(v_ws, case when v_in < 0 then 'recordOutgoingPayments' else 'issueInvoices' end);
  if p_request_id is null then
    raise exception 'a request id is required' using errcode = 'DKB02';
  end if;
  v_digest := md5((jsonb_build_object('line_id', p_line_id, 'category_id', p_category_id, 'vat_rate_id', p_vat_rate_id,
                                      'note', v_note, 'fee_cents', p_fee_cents)
                    || case when v_own then '{"own_money": true}'::jsonb else '{}'::jsonb end)::text);
  select * into v_line from public.bank_statement_lines where id = p_line_id for update;
  v_done := public.request_stored(v_ws, p_request_id);
  if v_done.id is not null then
    if v_done.operation <> 'book_bank_line_v1' or v_done.digest <> v_digest then
      raise exception 'this request id was already used for a different request' using errcode = 'DKG30';
    end if;
    return v_done.result || jsonb_build_object('replayed', true);
  end if;
  if char_length(v_note) > 300 then
    raise exception 'a note has at most 300 characters' using errcode = 'DKB02';
  end if;
  if v_own and (p_category_id is not null or p_vat_rate_id is not null or p_fee_cents is not null) then
    raise exception 'own money is no cost and no income: it has no category, no VAT and no fee' using errcode = 'DKB02';
  end if;
  -- A movement set aside as "Private" takes this end in one step; the record of the old one stays.
  if v_own and v_line.state = 'set_aside' and v_line.paired_line_id is null and exists (
       select 1 from public.bank_line_closures c where c.id = v_line.closure_id and c.ending = 'set_aside' and c.kind = 'private') then
    insert into public.bank_line_reopenings (workspace_id, line_id, closure_id, reason, request_id, actor_member_id)
    values (v_ws, v_line.id, v_line.closure_id, coalesce(nullif(v_note, ''), 'booked as own money'), p_request_id, v_me);
    update public.bank_statement_lines set state = 'open', closure_id = null where id = v_line.id returning * into v_line;
  end if;
  if v_line.state in ('review', 'duplicate') then
    raise exception 'this movement is to review, or a duplicate: nothing is booked from it' using errcode = 'DKB02';
  end if;
  if v_line.state <> 'open' then
    raise exception 'this movement was decided meanwhile: reopen it first' using errcode = 'DKB01';
  end if;
  if public.bank_line_status(v_line) = 'pending' then
    raise exception 'a match of this movement awaits its validation: decide it there first' using errcode = 'DKB01';
  end if;
  if public.bank_line_refunded_cents(v_line.id) > 0 then
    raise exception 'this movement carries the refund of a supplier: undo that first' using errcode = 'DKB01';
  end if;
  if v_line.currency is distinct from (select upper(w.currency_code) from public.workspaces w where w.id = v_ws) then
    raise exception 'the movement is in another currency than the business' using errcode = 'DKB02';
  end if;

  v_costs := coalesce((select sum(e.amount_cents) from public.bank_line_entries_of(v_line.id) e where e.direction = 'cost'), 0);
  if p_fee_cents is not null then
    if v_line.amount_cents < 0 then
      raise exception 'the bank keeps a fee of money in only' using errcode = 'DKB02';
    end if;
    if p_fee_cents <= 0 or v_costs + p_fee_cents > v_line.amount_cents then
      raise exception 'the fee is more than nothing and at most what the movement brought' using errcode = 'DKB02';
    end if;
    v_cost := true;
    v_amount := p_fee_cents;
  else
    v_cost := v_line.amount_cents < 0 and not v_own;
    v_amount := public.bank_line_left_cents(v_line);
    if v_amount <= 0 or (v_line.amount_cents < 0 and v_line.invoice_id is not null) then
      raise exception 'nothing is left of this movement' using errcode = 'DKB01';
    end if;
  end if;
  if public.book_period_closed(v_ws, v_line.value_date) then
    perform public.refuse('DKB08', jsonb_build_object('day', v_line.value_date, 'what', 'entry'),
      'this movement is dated inside a closed period of the books');
  end if;

  v_net := v_amount;
  if v_cost then
    select c.category_id, c.snapshot into v_category_id, v_category from public.expense_category_resolve(v_ws, p_category_id, null, null) c;
    if p_vat_rate_id is not null then
      v_vat := public.expense_vat_payload(v_ws, jsonb_build_object('vat_rate_id', p_vat_rate_id));
      select s.net_cents, s.deductible_cents into v_net, v_deductible
        from public.vat_input_split(v_amount, (v_vat ->> 'percent')::numeric, (v_vat ->> 'deductible_pct')::numeric) s;
    end if;
    -- The rule for a bill the person approves alone holds for the costs of the movement together.
    -- Below the limit of the business the right for the movement is enough. The charge of a
    -- bank and the fee it kept are no exception: whoever books chooses the category and the fee.
    if v_costs + v_amount >= public.workspace_limit_minor(v_ws, 'purchase.single_approval_below_units')
       and public.may_decide_own(v_ws, 'approveExpenses', v_me, v_costs + v_amount) is null then
      perform public.refuse_own_decision(v_ws, 'approveExpenses', v_me,
        'another person must approve this cost: the limit in the settings decides from which amount. A bill of the supplier can wait for that approval');
    end if;
  else
    if p_vat_rate_id is not null then
      raise exception 'an income with VAT needs an invoice' using errcode = 'DKB02';
    end if;
    if p_category_id is not null then
      raise exception 'an income names no category of costs' using errcode = 'DKB02';
    end if;
  end if;

  insert into public.bank_line_entries (workspace_id, line_id, direction, amount_cents, category_id, category, vat_rate_id,
    vat_percent, net_cents, tax_cents, deductible_cents, entry_day, note, request_id, actor_member_id)
  values (v_ws, v_line.id, case when v_own then 'own' when v_cost then 'cost' else 'income' end, v_amount, v_category_id, v_category, p_vat_rate_id, (v_vat ->> 'percent')::numeric, v_net, v_amount - v_net,
    v_deductible, v_line.value_date, v_note, p_request_id, v_me)
  returning id into v_entry;
  return public.request_finish(v_ws, p_request_id, 'book_bank_line_v1', v_digest, jsonb_build_object(
    'id', v_line.id, 'entry_id', v_entry, 'entries', public.bank_line_entries_json(v_line.id),
    'left_cents', public.bank_line_left_cents(v_line), 'status', public.bank_line_status(v_line), 'replayed', false));
end;
$function$;
revoke execute on function public.book_bank_line_v1(uuid, uuid, uuid, text, uuid, bigint, boolean) from public, anon;
grant execute on function public.book_bank_line_v1(uuid, uuid, uuid, text, uuid, bigint, boolean) to authenticated;

-- The account a movement booked as own money goes to, for whoever reads the movements: the books themselves need another
-- right. asked is false where the business keeps no books here.
create or replace function public.own_money_account_v1(p_line_id uuid) returns jsonb
language plpgsql stable security definer set search_path to 'public' as $fn$
declare
  l public.bank_statement_lines;
  v_site uuid;
  v_code text;
begin
  select * into l from public.bank_statement_lines where id = p_line_id;
  perform public.bank_import_actor(l.workspace_id, 'read');
  v_site := (public.default_site(l.workspace_id)).id;
  if v_site is null or not public.feature_effective(l.workspace_id, 'accountingBook')
     or (select p.authority_mode from public.book_profiles p where p.issuer_site_id = v_site and p.effective_from <= l.value_date
          order by p.effective_from desc limit 1) = 'external_book' then
    return '{"asked": false, "code": null, "name": null}'::jsonb;
  end if;
  select a.code into v_code
    from public.posting_account(v_site, 'own_money', case when l.amount_cents > 0 then 'in' else 'out' end, l.value_date) a
   where a.problem is null;
  return jsonb_build_object('asked', true, 'code', v_code,
    'name', (select b.name from public.book_accounts b where b.issuer_site_id = v_site and b.code = v_code));
end;
$fn$;
revoke execute on function public.own_money_account_v1(uuid) from public, anon;
grant execute on function public.own_money_account_v1(uuid) to authenticated;
comment on function public.own_money_account_v1(uuid) is
  'Which account of the books own money of this movement goes to, code and name, or none while nobody chose one; asked is false where the business keeps no books here.';

-- ── in the books ──────────────────────────────────────────────────────────
do $patch$
declare
  v_def text := pg_get_functiondef('public.compute_postings(uuid, uuid, date, date)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, $a$    -- ── a cost or an income booked from a movement, and its taking-back ──
    for pay in
      select e.id, e.direction, e.entry_day as paid_on,$a$, $n$    -- ── a cost, an income or own money booked from a movement, and its taking-back ──
    for pay in
      select e.id, e.direction, bl.amount_cents > 0 as money_in, e.entry_day as paid_on,$n$);
  v_def := pg_temp.anchor_replace(v_def, $a$      if pay.direction = 'income' then
        v_lines := public.posting_line(p_issuer_site_id, 'bank', null, pay.paid_on, pay.amount, true)$a$,
$n$      if pay.direction = 'own' then
        -- the bank against the account of the owner, no income and no cost
        v_lines := case when pay.money_in
          then public.posting_line(p_issuer_site_id, 'bank', null, pay.paid_on, pay.amount, true)
            || public.posting_line(p_issuer_site_id, 'own_money', 'in', pay.paid_on, pay.amount, false)
          else public.posting_line(p_issuer_site_id, 'own_money', 'out', pay.paid_on, pay.amount, true)
            || public.posting_line(p_issuer_site_id, 'bank', null, pay.paid_on, pay.amount, false) end;
      elsif pay.direction = 'income' then
        v_lines := public.posting_line(p_issuer_site_id, 'bank', null, pay.paid_on, pay.amount, true)$n$);
  v_def := pg_temp.anchor_replace(v_def, $a$case when pay.direction = 'income' then 'bank_income' else 'bank_cost' end$a$,
    $n$case when pay.direction = 'own' then case when pay.money_in then 'own_money_in' else 'own_money_out' end
          when pay.direction = 'income' then 'bank_income' else 'bank_cost' end$n$);
  execute v_def;
end
$patch$;

-- ── in the figures of the bank ────────────────────────────────────────────
-- What entered and left the account is said without own money, which stands beside it.
do $patch$
declare
  v_def text := pg_get_functiondef('public.kpi_bank_movements(uuid, text, text)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, $a$  ), lines as (
$a$, $n$  ), owned as materialized (
    -- the own money that stands on a movement
    select e.line_id, sum(e.amount_cents)::bigint as cents
      from public.bank_line_entries e
     where e.workspace_id = p_workspace_id and e.direction = 'own' and e.undoes_entry_id is null
       and not exists (select 1 from public.bank_line_entries u where u.undoes_entry_id = e.id)
     group by e.line_id
  ), lines as (
$n$);
  v_def := pg_temp.anchor_replace(v_def, $a$           least(x.left_cents, abs(l.amount_cents)) as left_cents
      from public.bank_lines_standing(p_workspace_id, v_start, v_cut) x
      join public.bank_statement_lines l on l.id = x.line_id
$a$, $n$           least(x.left_cents, abs(l.amount_cents)) as left_cents,
           least(coalesce(o.cents, 0), abs(l.amount_cents)) as own_cents
      from public.bank_lines_standing(p_workspace_id, v_start, v_cut) x
      join public.bank_statement_lines l on l.id = x.line_id
      left join owned o on o.line_id = l.id
$n$);
  v_def := pg_temp.anchor_replace(v_def, $a$           coalesce(sum(x.amount) filter (where x.amount > 0), 0) as in_c,
           coalesce(-sum(x.amount) filter (where x.amount < 0), 0) as out_c,
$a$, $n$           coalesce(sum(x.amount - x.own_cents) filter (where x.amount > 0), 0) as in_c,
           coalesce(-sum(x.amount + x.own_cents) filter (where x.amount < 0), 0) as out_c,
           coalesce(sum(x.own_cents) filter (where x.amount > 0), 0) as om_in,
           coalesce(sum(x.own_cents) filter (where x.amount < 0), 0) as om_out,
$n$);
  v_def := pg_temp.anchor_replace(v_def, $a$sum(x.amount - x.left_cents) filter$a$, $n$sum(x.amount - x.left_cents - x.own_cents) filter$n$);
  v_def := pg_temp.anchor_replace(v_def, $a$           sum(m.own_in) as own_in, sum(m.own_out) as own_out,
           sum(m.n) as n$a$, $n$           sum(m.own_in) as own_in, sum(m.own_out) as own_out, sum(m.om_in) as om_in, sum(m.om_out) as om_out,
           sum(m.n) as n$n$);
  v_def := pg_temp.anchor_replace(v_def, $a$           coalesce(a.own_in, 0) as own_in, coalesce(a.own_out, 0) as own_out
$a$, $n$           coalesce(a.own_in, 0) as own_in, coalesce(a.own_out, 0) as own_out,
           coalesce(a.om_in, 0) as om_in, coalesce(a.om_out, 0) as om_out
$n$);
  v_def := pg_temp.anchor_replace(v_def, $a$           'own_transfer_in_minor', a.own_in::text, 'own_transfer_out_minor', a.own_out::text,
$a$, $n$           'own_transfer_in_minor', a.own_in::text, 'own_transfer_out_minor', a.own_out::text,
           'own_money_in_minor', a.om_in::text, 'own_money_out_minor', a.om_out::text,
$n$);
  execute v_def;
end
$patch$;

-- ── the account suggested for it ─────────────────────────────────────────
-- Which account it is depends on the legal form: a sole trader has a private account in the equity, a company owes its
-- partner what they put in. A row of the suggested chart may therefore name the forms it is for, and the type of its account
-- where the role takes more than one. Every row below is a suggestion nobody confirmed: it becomes an account of the books when
-- a person adds it there.
do $patch$
declare
  v_def text := pg_get_functiondef('public.tax_reference_valid(text,jsonb)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, $a$array['format', 'role', 'account', 'tax_code', 'label'])) then return false; end if;
$a$, $n$array['format', 'role', 'account', 'tax_code', 'label', 'legal_forms', 'account_type'])) then return false; end if;
      if p_value ? 'legal_forms' and (jsonb_typeof(p_value -> 'legal_forms') <> 'array'
         or jsonb_path_exists(p_value, '$.legal_forms[*] ? (@.type() != "string" || @ == "")')) then return false; end if;
      if p_value ? 'account_type' and coalesce(p_value ->> 'account_type', '') <> all (array['asset', 'liability', 'equity', 'income', 'expense']) then return false; end if;
$n$);
  execute v_def;
end
$patch$;
revoke execute on function public.tax_reference_valid(text, jsonb) from public, anon, authenticated;

-- BEGIN GENERATED SEED (dart run tool/build_tax_reference_seed.dart)
insert into public.tax_reference
  (domain, country, key, valid_from, value, source, confirmed)
values
('account_map', 'CH', 'coa/40-own_money', '1900-01-01', '{"format":"coa","role":"own_money","account":"2850","label":"Privat","legal_forms":["sole"]}'::jsonb, 'Schweizer Kontenrahmen KMU, 2850 Privat, of the equity of a sole proprietorship: the suggested chart names an account for the owner''s own money; not yet confirmed by an accountant', false),
('account_map', 'DE', 'coa/40-own_money_in', '1900-01-01', '{"format":"coa","role":"own_money:in","account":"1890","label":"Privateinlagen","legal_forms":["ek","gbr","ohg"]}'::jsonb, 'DATEV SKR03 2020, 1890 Privateinlagen, of the private accounts of a sole trader and of a partner who is fully liable: the suggested chart names an account for the owner''s own money; not yet confirmed by an accountant', false),
('account_map', 'DE', 'coa/41-own_money_out', '1900-01-01', '{"format":"coa","role":"own_money:out","account":"1800","label":"Privatentnahmen allgemein","legal_forms":["ek","gbr","ohg"]}'::jsonb, 'DATEV SKR03 2020, 1800 Privatentnahmen allgemein, of the private accounts of a sole trader and of a partner who is fully liable: the suggested chart names an account for the owner''s own money; not yet confirmed by an accountant', false),
('account_map', 'DE', 'coa/42-own_money', '1900-01-01', '{"format":"coa","role":"own_money","account":"0730","label":"Verbindlichkeiten gegenüber Gesellschaftern","legal_forms":["gmbh","ug"],"account_type":"liability"}'::jsonb, 'DATEV SKR03 2020, 0730 Verbindlichkeiten gegenüber Gesellschaftern: what a partner of a company puts in without raising its capital is owed to them: the suggested chart names an account for the owner''s own money; not yet confirmed by an accountant', false),
('account_map', 'ES', 'coa/40-own_money', '1900-01-01', '{"format":"coa","role":"own_money","account":"550","label":"Titular de la explotación","legal_forms":["autonomo"]}'::jsonb, 'PGC, Real Decreto 1514/2007, 550 Titular de la explotación, as a commentary of the chart describes it: the suggested chart names an account for the owner''s own money; not yet confirmed by an accountant', false),
('account_map', 'ES', 'coa/41-own_money_company', '1900-01-01', '{"format":"coa","role":"own_money","account":"551","label":"Cuenta corriente con socios y administradores","legal_forms":["sl","sa"],"account_type":"liability"}'::jsonb, 'PGC, Real Decreto 1514/2007, 551 Cuenta corriente con socios y administradores, as a commentary of the chart describes it: the suggested chart names an account for the owner''s own money; not yet confirmed by an accountant', false),
('account_map', 'FR', 'coa/40-own_money', '1900-01-01', '{"format":"coa","role":"own_money","account":"108000","label":"Compte de l''exploitant","legal_forms":["ei"]}'::jsonb, 'Plan comptable général 2025 (ANC), 108 Compte de l''exploitant: the suggested chart names an account for the owner''s own money; not yet confirmed by an accountant', false),
('account_map', 'FR', 'coa/41-own_money_company', '1900-01-01', '{"format":"coa","role":"own_money","account":"455000","label":"Associés - Comptes courants","legal_forms":["eurl","sarl","sas","sasu","sa","snc","sci"],"account_type":"liability"}'::jsonb, 'Plan comptable général 2025 (ANC), 455 Associés - Comptes courants: what a partner of a company puts in without raising its capital is owed to them: the suggested chart names an account for the owner''s own money; not yet confirmed by an accountant', false)
on conflict (domain, country, key, valid_from) do nothing;
-- END GENERATED SEED

select public.set_deskilo_schema_version(1572);
