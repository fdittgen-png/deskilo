-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (two tables, one kind of reference value and the commands around them are new; the purchase offer names one more fact
--  per pass; the credit note command answers as before)
--
-- A person who bought a pass or a membership online sends a notice that they withdraw from it.
--   * The notice is kept as it was received and never changed: the pass, its invoice, what was sent, when and how. One
--     per purchase, however often it is sent.
--   * Until when it can be sent is a dated row per market in the reference data (withdrawal_period), with who confirmed
--     it and when. None is written here: a market without a confirmed row says so before the sale, and a notice sent
--     there is kept and left to a person.
--   * What follows is written beside it, step by step: the places still to come are given back under the business's
--     cancellation rule, the pass ends, and a credit note covers what was not used. A step that fails leaves the notice
--     standing and the rest open for whoever manages the billing.
--   * No feature switch and no setting is asked: a notice never depends on one.
-- An app of the last release shows neither the terms nor the notices; its purchases and credit notes are answered as before.
-- Refusals: DKN01 a purchase that is not the caller's, a list or an action without its right; DKO10 a request id used for
-- another purchase; DKO08 withdraw_closed (the last day is over), withdraw_dated_class, withdraw_ended (the purchase ended
-- unpaid), message_too_long, not_allowed.

-- 0227's: patches a definition at one anchor; null when the anchor is not there exactly once.
create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language plpgsql as $fn$
begin
  if p_def is null or (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) <> 1 then return null; end if;
  return replace(p_def, p_old, p_new);
end $fn$;

-- ── 1. the rule of a market ─────────────────────────────────────────────────────────────────────────────────────────
-- A new kind of reference value, withdrawal_period (key online_pass): for how many days after the purchase a notice can
-- be sent, whether a class of a fixed date bought singly is left out, and who confirmed both and when. Who confirmed it is
-- part of the value, so a row cannot be written without saying so.
do $patch$
declare
  v_def text := pg_get_functiondef('public.tax_reference_valid(text, jsonb)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, $a$    when 'taxability' then
$a$, $b$    when 'withdrawal_period' then
      -- For how many days after an online purchase a notice can be sent, and who confirmed it and when.
      if exists (select 1 from jsonb_object_keys(p_value) k
                  where k <> all (array['days', 'dated_class_excepted', 'confirmed_by', 'confirmed_on'])) then return false; end if;
      if jsonb_typeof(p_value -> 'days') is distinct from 'number'
         or (p_value ->> 'days') !~ '^[1-9][0-9]{0,2}$' then return false; end if;
      if jsonb_typeof(p_value -> 'dated_class_excepted') is distinct from 'boolean' then return false; end if;
      if jsonb_typeof(p_value -> 'confirmed_by') is distinct from 'string'
         or btrim(p_value ->> 'confirmed_by') = '' then return false; end if;
      begin
        return coalesce(jsonb_typeof(p_value -> 'confirmed_on') = 'string'
           and to_char((p_value ->> 'confirmed_on')::date, 'YYYY-MM-DD') = (p_value ->> 'confirmed_on'), false);
      exception when invalid_datetime_format or datetime_field_overflow or invalid_text_representation then
        return false;
      end;
    when 'taxability' then
$b$);
  -- a moved anchor leaves null, and execute refuses null: the migration stops here
  execute v_def;
end $patch$;

-- What applies to a purchase made on [p_day] in the market [p_country] of a pass of [p_sessions] sessions (null: a
-- membership): state open with the last day a notice can be sent (the day of the purchase is not counted), excepted for a
-- class of a fixed date bought singly, or none where the market has no confirmed row for that day.
create or replace function public.class_withdrawal_terms(p_country text, p_day date, p_sessions int)
returns jsonb language sql stable security definer set search_path = public as $fn$
  select coalesce((
    select case when p_sessions = 1 and (t.value ->> 'dated_class_excepted')::boolean
                then jsonb_build_object('state', 'excepted')
                else jsonb_build_object('state', 'open', 'days', (t.value ->> 'days')::int,
                                        'until', p_day + (t.value ->> 'days')::int) end
           || jsonb_build_object('rule_id', t.id)
      from public.tax_reference t
     where t.domain = 'withdrawal_period' and t.key = 'online_pass' and t.country = upper(btrim(p_country)) and t.confirmed
       and t.valid_from <= p_day and (t.valid_to is null or t.valid_to > p_day)), jsonb_build_object('state', 'none'))
$fn$;
revoke execute on function public.class_withdrawal_terms(text, date, int) from public, anon, authenticated;

-- ── 2. the notices and what followed ────────────────────────────────────────────────────────────────────────────────
-- One notice per purchase, as it was received: who sent it, the pass and its invoice, their words, when and how, and what
-- applied that day (rule none: no confirmed row, so a person decides). Never changed.
create table public.session_withdrawal_notices (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  purchase_id uuid not null,
  entitlement_id uuid not null,
  invoice_id uuid not null,
  -- the signed-in account that bought and sent it, for that person's own export
  account_id uuid not null,
  request_id uuid not null,
  pass_name text not null,
  statement text not null default '' check (char_length(statement) <= 1000),
  channel text not null default 'app' check (channel in ('app')),
  received_at timestamptz not null default now(),
  purchased_on date not null,
  market text not null,
  rule text not null check (rule in ('open', 'none')),
  rule_id uuid references public.tax_reference (id),
  until_on date,
  check ((rule = 'open') = (rule_id is not null and until_on is not null)),
  unique (workspace_id, id),
  unique (purchase_id),
  unique (workspace_id, request_id),
  foreign key (workspace_id, purchase_id) references public.session_place_purchases (workspace_id, id),
  foreign key (workspace_id, entitlement_id) references public.session_entitlements (workspace_id, id),
  foreign key (workspace_id, invoice_id) references public.invoices (workspace_id, id)
);
select public.ensure_system_columns('session_withdrawal_notices');
-- read by whoever reads the invoices of the business's customers; the person reads their own through class_passes_v1
select public.ensure_table_guards('public.session_withdrawal_notices', array['viewFinances', 'issueInvoices']);

-- What followed a notice, one row per step and never changed; the last one says where it stands.
--   credited      a credit note covers what was not used; the money is still to be settled
--   credit_open   no credit note yet, reason says why
--   nothing_due   every session was used; released: the unpaid place was let go
--   accepted, declined, refunded, kept_as_credit, by_hand   what a person of the business decided
create table public.session_withdrawal_steps (
  id uuid primary key default gen_random_uuid(),
  ord bigint generated always as identity,
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  notice_id uuid not null,
  account_id uuid not null,
  step text not null check (step in ('credited', 'credit_open', 'nothing_due', 'released', 'accepted', 'declined', 'refunded',
                                     'kept_as_credit', 'by_hand')),
  reason text check (reason in ('failed', 'membership_used', 'credited_before')),
  given_back int not null default 0 check (given_back >= 0),
  used int not null default 0 check (used >= 0),
  credit_note_id uuid,
  credit_minor bigint check (credit_minor >= 0),
  note text not null default '' check (char_length(note) <= 200),
  by_member_id uuid,
  check ((step = 'credit_open') = (reason is not null)),
  unique (workspace_id, id),
  foreign key (workspace_id, notice_id) references public.session_withdrawal_notices (workspace_id, id),
  foreign key (workspace_id, credit_note_id) references public.invoices (workspace_id, id),
  foreign key (workspace_id, by_member_id) references public.members (workspace_id, id)
);
select public.ensure_system_columns('session_withdrawal_steps');
select public.ensure_table_guards('public.session_withdrawal_steps', array['viewFinances', 'issueInvoices']);
create index session_withdrawal_steps_of on public.session_withdrawal_steps (notice_id, ord);

-- A notice and its steps are never edited or deleted, but with their business.
create or replace function public.session_withdrawal_append_only()
returns trigger language plpgsql set search_path = public as $fn$
begin
  if tg_op = 'DELETE' and not exists (select 1 from public.workspaces w where w.id = old.workspace_id) then
    return old;
  end if;
  raise exception 'a withdrawal notice and its steps are never changed' using errcode = 'DKO08', detail = '{"reason": "not_allowed"}';
end $fn$;
revoke execute on function public.session_withdrawal_append_only() from public, anon, authenticated;
create trigger session_withdrawal_notices_append_only before update or delete on public.session_withdrawal_notices
  for each row execute function public.session_withdrawal_append_only();
create trigger session_withdrawal_steps_append_only before update or delete on public.session_withdrawal_steps
  for each row execute function public.session_withdrawal_append_only();

-- BEGIN EXPORT TABLE ROWS (one row per table the export writes whole; a new table is appended)
insert into public.export_tables (table_name, required_permission) values
('session_withdrawal_notices', 'viewFinances'),
('session_withdrawal_steps', 'viewFinances');
-- END EXPORT TABLE ROWS
-- BEGIN PERSONAL EXPORT ROWS (one row per table the personal export reads whole; a new table is appended)
insert into public.personal_export_tables (export_key, table_name, person_column, scope) values
('session_withdrawal_notices', 'session_withdrawal_notices', 'account_id', 'account_in_workspace'),
('session_withdrawal_steps', 'session_withdrawal_steps', 'account_id', 'account_in_workspace');
-- END PERSONAL EXPORT ROWS

-- ── 3. the credit note, for a command that asks its own right ───────────────────────────────────────────────────────
-- The credit note of [p_lines] of an invoice, issued on the action of [p_actor]: the caller has asked the right and the
-- request id. An actor without a profile (a guest record) issues it in the business's name.
create or replace function public.invoice_credit_note_lines_core(p_workspace_id uuid, p_invoice_id uuid, p_request_id uuid,
                                                                 p_lines jsonb, p_actor public.members)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_digest text;
  v_id uuid;
  v_number text;
  v_inv public.invoices;
  v_ws public.workspaces;
  v_missing text[] := '{}';
  v_seen text[] := '{}';
  v_idx integer := 0;
  v_req jsonb;
  v_orig jsonb;
  v_line text;
  v_qty numeric;
  v_orig_qty numeric;
  v_before numeric;
  v_out jsonb;
  v_new jsonb;
  v_prev record;
  v_net bigint;
  v_tax bigint;
  v_gross bigint;
  v_lines jsonb := '[]'::jsonb;
  v_total bigint := 0;
  v_seller_country text;
  v_vat_totals jsonb;
  v_issuer_name text;
  v_today date;
  v_signature text;
  v_issued timestamptz := now();
  v_dec constant text := '^[0-9]{1,12}(\.[0-9]{1,6})?$';
begin
  v_digest := encode(sha256(convert_to(jsonb_build_object(
    'invoice_id', p_invoice_id, 'lines', coalesce(p_lines, 'null'::jsonb))::text, 'UTF8')), 'hex');
  v_id := public.financial_receipt_replay_v1(p_workspace_id, p_actor.id, p_request_id, 'invoice_credit_note', v_digest);
  if v_id is not null then
    select number into v_number from public.invoices where id = v_id;
    return jsonb_build_object('invoice_id', v_id, 'number', v_number, 'replayed', true);
  end if;
  perform pg_advisory_xact_lock(hashtext(p_workspace_id::text));
  select * into v_inv from public.invoices i
   where i.id = p_invoice_id and i.workspace_id = p_workspace_id for update;
  if v_inv.id is null or v_inv.source <> 'standalone' or v_inv.total_cents <= 0 or v_inv.credit_of_invoice_id is not null then
    raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = 'not_creditable';
  end if;
  if v_inv.voided_at is not null then
    raise exception 'invoice already voided' using errcode = 'DKI03', detail = '{"reason": "voided"}';
  end if;
  if jsonb_typeof(p_lines) is distinct from 'array' or jsonb_array_length(p_lines) = 0 then
    raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = 'lines';
  end if;
  if jsonb_array_length(p_lines) > 100 then
    raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = 'lines_too_many';
  end if;
  select * into v_ws from public.workspaces where id = p_workspace_id;
  v_seller_country := coalesce(nullif(v_inv.parties #>> '{seller,country}', ''), v_ws.country_code, '');

  for v_req in select e from jsonb_array_elements(p_lines) e loop
    v_idx := v_idx + 1;
    v_line := case when jsonb_typeof(v_req) = 'object' then v_req ->> 'line_id' end;
    select l into v_orig from jsonb_array_elements(v_inv.lines) l where l #>> '{commercial,line_id}' = v_line;
    if v_orig is null or v_line = any (v_seen) then
      v_missing := v_missing || ('line_' || v_idx || '_unknown');
      continue;
    end if;
    v_seen := v_seen || v_line;
    if coalesce(btrim(v_req ->> 'quantity'), '') !~ v_dec or (v_req ->> 'quantity')::numeric <= 0 then
      v_missing := v_missing || ('line_' || v_idx || '_quantity');
      continue;
    end if;
    v_qty := (v_req ->> 'quantity')::numeric;
    v_orig_qty := (v_orig #>> '{commercial,quantity}')::numeric;
    -- what the live credit notes of this invoice took from the line before, quantity and amounts
    select coalesce(sum((cl #>> '{commercial,quantity}')::numeric), 0) as qty,
           coalesce(sum((cl #>> '{commercial,amounts,net_minor}')::bigint), 0) as net,
           coalesce(sum((cl #>> '{commercial,amounts,tax_minor}')::bigint), 0) as tax,
           coalesce(sum((cl #>> '{commercial,amounts,gross_minor}')::bigint), 0) as gross
      into v_prev
      from public.invoices ci, jsonb_array_elements(ci.lines) cl
     where ci.workspace_id = p_workspace_id and ci.credit_of_invoice_id = p_invoice_id and ci.voided_at is null
       and cl #>> '{commercial,credits_line_id}' = v_line;
    v_before := v_prev.qty;
    if v_qty > v_orig_qty - v_before then
      v_missing := v_missing || ('line_' || v_idx || '_quantity_over');
      continue;
    end if;
    if v_qty = v_orig_qty - v_before then
      -- the last of the line: exactly what is left of its amounts (the credits are negative)
      v_net := (v_orig #>> '{commercial,amounts,net_minor}')::bigint + v_prev.net;
      v_tax := (v_orig #>> '{commercial,amounts,tax_minor}')::bigint + v_prev.tax;
      v_gross := (v_orig #>> '{commercial,amounts,gross_minor}')::bigint + v_prev.gross;
    else
      -- the same line rule as the issue, at the credited quantity, with the invoice's price, basis, rate and category
      v_out := public.standalone_invoice_line_v1(jsonb_build_object(
          'description', v_orig ->> 'label',
          'quantity', trim_scale(v_qty)::text,
          'unit_price', v_orig #>> '{commercial,unit_price,amount}',
          'base_quantity', v_orig #>> '{commercial,unit_price,base_quantity}',
          'basis', v_orig #>> '{commercial,unit_price,basis}',
          'supply', case when v_orig ->> 'supply' = 'property' then 'property' else 'general' end,
          'unit', v_orig #> '{commercial,unit}',
          'line_id', v_line),
        v_idx, v_inv.currency, (v_orig ->> 'vat_percent')::numeric, v_orig ->> 'vat_category',
        (v_orig #>> '{commercial,tax_facts,tax_point}')::date);
      if jsonb_array_length(v_out -> 'missing') > 0 then
        v_missing := v_missing || ('line_' || v_idx || '_quantity');
        continue;
      end if;
      v_net := (v_out #>> '{line,commercial,amounts,net_minor}')::bigint;
      v_tax := (v_out #>> '{line,commercial,amounts,tax_minor}')::bigint;
      v_gross := (v_out #>> '{line,commercial,amounts,gross_minor}')::bigint;
    end if;
    -- the credit line: the invoice's line at the credited quantity, negated, naming the line it credits
    v_new := v_orig
      || jsonb_build_object('amount_cents', -v_gross)
      || jsonb_build_object('commercial', (v_orig -> 'commercial')
           || jsonb_build_object(
                'line_id', md5('invoice_credit_line:' || p_request_id::text || ':' || v_line)::uuid,
                'credits_line_id', v_line,
                'quantity', trim_scale(v_qty)::text,
                'amounts', (v_orig #> '{commercial,amounts}') || jsonb_build_object(
                  'net_minor', (-v_net)::text, 'tax_minor', (-v_tax)::text, 'gross_minor', (-v_gross)::text)));
    v_lines := v_lines || jsonb_build_array(v_new);
    v_total := v_total - v_gross;
  end loop;
  if cardinality(v_missing) > 0 then
    raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = array_to_string(v_missing, ',');
  end if;

  -- the breakdown is the sum of the credit's lines per rate and category, with the invoice's own exemption wording
  select coalesce(jsonb_agg(jsonb_build_object(
           'percent', g.pct, 'category', g.cat,
           'gross_cents', g.gross, 'net_cents', g.net, 'vat_cents', g.gross - g.net)
         || public.vat_components_entry(v_seller_country, g.pct, g.net, g.gross - g.net,
           coalesce((v_inv.lines #>> '{0,commercial,tax_facts,tax_point}')::date, v_inv.service_date))
         || coalesce((select jsonb_build_object('exemption_reason', t ->> 'exemption_reason')
                        from jsonb_array_elements(v_inv.vat_totals) t
                       where (t ->> 'percent')::numeric = g.pct and t ->> 'category' = g.cat
                         and coalesce(t ->> 'exemption_reason', '') <> '' limit 1), '{}'::jsonb)
         order by g.pct desc, g.cat), '[]'::jsonb)
    into v_vat_totals
    from (
      select (l ->> 'vat_percent')::numeric as pct, l ->> 'vat_category' as cat,
             sum((l #>> '{commercial,amounts,gross_minor}')::bigint)::int as gross,
             sum((l #>> '{commercial,amounts,net_minor}')::bigint)::int as net
        from jsonb_array_elements(v_lines) l group by 1, 2) g;

  select coalesce(display_name, '') into v_issuer_name from public.profiles where id = p_actor.user_id;
  -- no profile behind the acting record (a guest's purchase): the business's name as the corrected invoice froze it
  if not found then
    v_issuer_name := v_inv.workspace_name;
  end if;
  -- #2356's rule: a credit note takes the series the owner set up for it
  v_number := public.next_document_number(p_workspace_id,
    case when public.feature_effective(p_workspace_id, 'numberSequences')
              and exists (select 1 from public.number_sequences s
                           where s.workspace_id = p_workspace_id and s.journal = 'credit_note')
         then 'credit_note' else 'invoice' end);
  v_id := gen_random_uuid();
  v_today := public.workspace_today(p_workspace_id);
  -- #4162: each credit line's legacy label states its own measure, in the credit note's own frozen locale (0753)
  v_lines := public.invoice_legacy_line_labels(v_lines,
    public.invoice_issue_format_locale(p_workspace_id, v_inv.member_id, v_inv.parties, v_issued));
  -- algorithm 7, over the facts verify_invoice_signature reads back
  v_signature := encode(extensions.digest(convert_to(concat_ws('|',
      v_id::text, v_number, p_workspace_id::text, v_inv.member_id::text,
      v_inv.member_name, v_inv.member_address, v_inv.workspace_name,
      coalesce(v_inv.workspace_address, ''), v_issuer_name,
      null::text, v_lines::text, v_total::text, v_inv.currency,
      v_issued::date::text, '', '', '',
      v_inv.parties::text, v_vat_totals::text, 'full'),
      'UTF8'), 'sha256'), 'hex');

  insert into public.invoices
    (id, workspace_id, member_id, issuer_member_id, number, period, title,
     lines, total_cents, currency, member_name, member_address,
     workspace_name, workspace_address, issuer_name, signature,
     replaces_invoice_id, replaces_number, details, parties, vat_totals,
     kind, signature_algo, source, service_date, due_on, credit_of_invoice_id, issued_at)
  values
    (v_id, p_workspace_id, v_inv.member_id, p_actor.id, v_number, null,
     v_inv.title, v_lines, v_total::int, v_inv.currency,
     v_inv.member_name, v_inv.member_address, v_inv.workspace_name,
     v_inv.workspace_address, v_issuer_name, v_signature,
     null, '', null, v_inv.parties, v_vat_totals,
     'full', 7, 'standalone', v_inv.service_date, v_today, p_invoice_id, v_issued);

  perform public.invoice_credit_goods_return(p_workspace_id, p_actor.id, p_invoice_id, v_id);

  insert into public.financial_command_receipts
    (workspace_id, actor_member_id, request_id, command_kind, payload_digest, state, invoice_id, subject_invoice_id)
  values (p_workspace_id, p_actor.id, p_request_id, 'invoice_credit_note', v_digest, 'applied', v_id, p_invoice_id);
  return jsonb_build_object('invoice_id', v_id, 'number', v_number, 'replayed', false);
end;
$fn$;
revoke execute on function public.invoice_credit_note_lines_core(uuid, uuid, uuid, jsonb, public.members)
  from public, anon, authenticated;

-- A credit note of [p_lines] of an invoice, by a member who may issue invoices, where credit notes are on.
-- The live body, with every later change patched into it, moved whole into the function above.
-- restates 1050
create or replace function public.issue_invoice_credit_note_v1(p_workspace_id uuid, p_invoice_id uuid, p_request_id uuid, p_lines jsonb)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_actor public.members;
begin
  v_actor := public.issuing_member(p_workspace_id);
  if not public.feature_effective(p_workspace_id, 'invoiceCreditNotes') then
    raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = 'invoice_feature_disabled';
  end if;
  if p_request_id is null then
    raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = 'request_id_required';
  end if;
  return public.invoice_credit_note_lines_core(p_workspace_id, p_invoice_id, p_request_id, p_lines, v_actor);
end
$fn$;
revoke execute on function public.issue_invoice_credit_note_v1(uuid, uuid, uuid, jsonb) from public, anon;
grant execute on function public.issue_invoice_credit_note_v1(uuid, uuid, uuid, jsonb) to authenticated;

-- ── 4. before the sale ──────────────────────────────────────────────────────────────────────────────────────────────
-- The offer names, for each pass, what would apply to a purchase made today.
do $patch$
declare
  v_def text := pg_get_functiondef('public.class_buy_offer_v1(uuid, uuid)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, $a$'currency', p.currency)$a$, $b$'currency', p.currency,
                                           'withdrawal', public.class_withdrawal_terms(
                                             public.member_issuer_country(p_workspace, v_who),
                                             public.workspace_today(p_workspace), p.sessions) - 'rule_id')$b$);
  -- a moved anchor leaves null, and execute refuses null: the migration stops here
  execute v_def;
end $patch$;

-- ── 5. reading a notice ─────────────────────────────────────────────────────────────────────────────────────────────
-- Whether [p_account] made the purchase [p_pp]: as the member who booked, whatever became of the membership since, or
-- through the guest record keyed to the account.
create or replace function public.class_purchase_of_account(p_pp public.session_place_purchases, p_account uuid)
returns boolean language sql stable security definer set search_path = public as $fn$
  select p_account is not null and exists (
    select 1 from public.session_bookings b join public.members m on m.id = b.member_id
     where b.id = p_pp.booking_id
       and (m.user_id = p_account
            or exists (select 1 from public.class_guest_keys g
                        where g.workspace_id = p_pp.workspace_id and g.member_id = m.id and g.account_id = p_account)))
$fn$;
revoke execute on function public.class_purchase_of_account(public.session_place_purchases, uuid) from public, anon, authenticated;

-- What applies to the purchase [p_pp]: its day on the business's clock, in the market its invoice was issued from.
create or replace function public.class_purchase_terms(p_pp public.session_place_purchases)
returns jsonb language sql stable security definer set search_path = public as $fn$
  select public.class_withdrawal_terms(x.market, x.day, (e.product ->> 'sessions')::int)
         || jsonb_build_object('market', x.market, 'purchased_on', x.day)
    from public.session_entitlements e,
         lateral (select upper(coalesce(nullif(i.parties #>> '{seller,country}', ''), w.country_code, '')) as market,
                         (p_pp.created_datetime at time zone coalesce(nullif(w.timezone, ''), 'UTC'))::date as day
                    from public.invoices i join public.workspaces w on w.id = i.workspace_id
                   where i.id = p_pp.invoice_id) x
   where e.id = p_pp.entitlement_id
$fn$;
revoke execute on function public.class_purchase_terms(public.session_place_purchases) from public, anon, authenticated;

-- Where the notice [p_notice] stands, from its last step: to_decide (no rule, nobody decided), credit_open, refund_open,
-- settled or declined.
create or replace function public.session_withdrawal_state(p_notice uuid)
returns text language sql stable security definer set search_path = public as $fn$
  select coalesce((
    select case s.step when 'credited' then 'refund_open' when 'credit_open' then 'credit_open' when 'declined' then 'declined'
                       when 'accepted' then 'credit_open' else 'settled' end
      from public.session_withdrawal_steps s where s.notice_id = p_notice order by s.ord desc limit 1), 'to_decide')
$fn$;
revoke execute on function public.session_withdrawal_state(uuid) from public, anon, authenticated;

-- The notice [p_n] as both sides read it: what was received and when, what went back (sessions and money) and what is open.
create or replace function public.session_withdrawal_answer(p_n public.session_withdrawal_notices)
returns jsonb language sql stable security definer set search_path = public as $fn$
  select jsonb_build_object(
    'id', p_n.id, 'purchase_id', p_n.purchase_id, 'invoice_id', p_n.invoice_id, 'pass', p_n.pass_name,
    'number', i.number, 'member_name', i.member_name, 'seller', w.name, 'statement', p_n.statement,
    'received_at', p_n.received_at, 'until', p_n.until_on, 'state', public.session_withdrawal_state(p_n.id),
    'given_back', (select coalesce(sum(s.given_back), 0) from public.session_withdrawal_steps s where s.notice_id = p_n.id),
    'used', (select coalesce(max(s.used), 0) from public.session_withdrawal_steps s where s.notice_id = p_n.id),
    'credit_number', c.number, 'credit_minor', c.credit_minor, 'currency', i.currency,
    'last_step', l.step, 'reason', l.reason, 'note', coalesce(l.note, ''), 'last_step_at', l.at)
    from public.invoices i join public.workspaces w on w.id = i.workspace_id
    left join lateral (select s.step, s.reason, s.note, s.created_datetime as at from public.session_withdrawal_steps s
                        where s.notice_id = p_n.id order by s.ord desc limit 1) l on true
    left join lateral (select ci.number, s.credit_minor from public.session_withdrawal_steps s
                         join public.invoices ci on ci.id = s.credit_note_id
                        where s.notice_id = p_n.id order by s.ord desc limit 1) c on true
   where i.id = p_n.invoice_id
$fn$;
revoke execute on function public.session_withdrawal_answer(public.session_withdrawal_notices) from public, anon, authenticated;

-- ── 6. what follows a notice ────────────────────────────────────────────────────────────────────────────────────────
-- Carries the notice [p_notice] out: an unpaid place is let go as a release does; a paid pass gives back the places still
-- to come (session_cancel_core, so a late cancellation keeps its session under the business's rule), ends, and is credited
-- for the sessions not used. Each part is tried on its own: a failure is written as credit_open and never undoes the
-- notice. The credit note is issued by [p_by], the member of the business who decided it, or (null) on the person's own
-- action as the end of a hold does. The caller holds the purchase's lock and has asked the right to issue.
create or replace function public.session_withdrawal_follow(p_notice uuid, p_by public.members default null)
returns void language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_n public.session_withdrawal_notices;
  v_pp public.session_place_purchases;
  v_e public.session_entitlements;
  v_inv public.invoices;
  v_actor public.members;
  v_booking uuid;
  v_deadline timestamptz;
  v_back int := 0;
  v_used int := 0;
  v_total int;
  v_credit jsonb;
begin
  select * into strict v_n from public.session_withdrawal_notices n where n.id = p_notice;
  select * into strict v_pp from public.session_place_purchases d where d.id = v_n.purchase_id;
  begin
    if v_pp.state = 'held' then
      perform public.session_place_purchase_lapse(v_pp.id, true);
      select * into strict v_pp from public.session_place_purchases d where d.id = v_n.purchase_id;
    end if;
    if v_pp.state = 'lapsed' then
      insert into public.session_withdrawal_steps (workspace_id, notice_id, account_id, step, credit_note_id, credit_minor)
      values (v_n.workspace_id, v_n.id, v_n.account_id, 'released', v_pp.credit_note_id,
              case when v_pp.credit_note_id is not null then v_pp.amount_minor end);
      return;
    end if;
    -- the person's own lock, taken by every booking of theirs: none is paid with this pass between here and its end
    perform pg_advisory_xact_lock(hashtextextended('session_member:' || b.member_id::text, 0))
      from public.session_bookings b where b.id = v_pp.booking_id;
    -- the places still to come that this pass pays for, the next one first
    for v_booking, v_deadline in
      select b.id, b.cancel_deadline from public.session_entitlement_uses u join public.session_bookings b on b.id = u.booking_id
        join public.sessions s on s.id = b.session_id
       where u.entitlement_id = v_n.entitlement_id and u.state = 'used' and b.state = 'booked' and s.starts_at > now()
       order by s.starts_at, b.id
    loop
      perform public.session_cancel_core(v_n.workspace_id, md5('session_withdrawal:' || v_booking::text)::uuid, v_booking);
      -- late is judged by when the notice came, not by when the business got to it: in time, the session goes back
      if v_deadline is null or v_n.received_at <= v_deadline then
        perform public.session_entitlement_give_back(v_n.workspace_id, v_booking);
      end if;
      -- given back unless the cancellation was late and costs the session here
      if not exists (select 1 from public.session_entitlement_uses u where u.booking_id = v_booking and u.state = 'used') then
        v_back := v_back + 1;
      end if;
    end loop;
    update public.session_entitlements e set state = 'revoked', revision = e.revision + 1
     where e.id = v_n.entitlement_id and e.state <> 'revoked';
  exception when raise_exception or integrity_constraint_violation or data_exception or sqlstate 'DKI01' or sqlstate 'DKI03'
              or sqlstate 'DKN01' or sqlstate 'DKO03' or sqlstate 'DKO08' or sqlstate 'DKO10' then
    insert into public.session_withdrawal_steps (workspace_id, notice_id, account_id, step, reason)
    values (v_n.workspace_id, v_n.id, v_n.account_id, 'credit_open', 'failed');
    return;
  end;

  select * into strict v_e from public.session_entitlements e where e.id = v_n.entitlement_id;
  select coalesce(sum(u.units), 0)::int into v_used from public.session_entitlement_uses u
   where u.entitlement_id = v_e.id and u.state = 'used';
  v_total := (v_e.product ->> 'sessions')::int;
  if exists (select 1 from public.invoices c where c.credit_of_invoice_id = v_n.invoice_id and c.voided_at is null) then
    -- somebody credited part of it before, for a reason only they know: never credited twice by the app
    insert into public.session_withdrawal_steps (workspace_id, notice_id, account_id, step, reason, given_back, used)
    values (v_n.workspace_id, v_n.id, v_n.account_id, 'credit_open', 'credited_before', v_back, v_used);
    return;
  elsif v_used > 0 and v_total is null then
    -- a membership has no price per visit, so what a used one is worth is a person's decision
    insert into public.session_withdrawal_steps (workspace_id, notice_id, account_id, step, reason, given_back, used)
    values (v_n.workspace_id, v_n.id, v_n.account_id, 'credit_open', 'membership_used', v_back, v_used);
    return;
  elsif v_used > 0 and v_used >= v_total then
    insert into public.session_withdrawal_steps (workspace_id, notice_id, account_id, step, given_back, used)
    values (v_n.workspace_id, v_n.id, v_n.account_id, 'nothing_due', v_back, v_used);
    return;
  end if;
  select * into strict v_inv from public.invoices i where i.id = v_n.invoice_id;
  if p_by.id is not null then
    v_actor := p_by;
  else
    select * into v_actor from public.members m where m.id = v_inv.issuer_member_id;
  end if;
  begin
    -- the invoice has one line, one pass: the share not used is a quantity of it
    v_credit := public.invoice_credit_note_lines_core(v_n.workspace_id, v_n.invoice_id,
      md5('session_withdrawal_credit:' || v_n.id::text)::uuid,
      jsonb_build_array(jsonb_build_object('line_id', v_inv.lines #>> '{0,commercial,line_id}', 'quantity',
        case when v_used = 0 then '1' else trim_scale(round((v_total - v_used)::numeric / v_total, 6))::text end)), v_actor);
  exception when raise_exception or integrity_constraint_violation or data_exception or sqlstate 'DKI01' or sqlstate 'DKI03' then
    insert into public.session_withdrawal_steps (workspace_id, notice_id, account_id, step, reason, given_back, used)
    values (v_n.workspace_id, v_n.id, v_n.account_id, 'credit_open', 'failed', v_back, v_used);
    return;
  end;
  insert into public.session_withdrawal_steps (workspace_id, notice_id, account_id, step, given_back, used, credit_note_id, credit_minor)
  select v_n.workspace_id, v_n.id, v_n.account_id, 'credited', v_back, v_used, c.id, -c.total_cents
    from public.invoices c where c.id = (v_credit ->> 'invoice_id')::uuid;
end;
$fn$;
revoke execute on function public.session_withdrawal_follow(uuid, public.members) from public, anon, authenticated;

-- ── 7. the person ───────────────────────────────────────────────────────────────────────────────────────────────────
-- The signed-in person withdraws from their purchase [p_purchase], in their own words or none: the notice is kept with
-- its time and answered with what followed. The same purchase or the same request again answers the notice it has. Where
-- the market has no confirmed row the notice is kept and nothing moves until the business decides.
create or replace function public.class_withdraw_v1(p_workspace uuid, p_request_id uuid, p_purchase uuid, p_statement text default '')
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  actor uuid := public.class_account_v1();
  v_pp public.session_place_purchases;
  v_n public.session_withdrawal_notices;
  v_terms jsonb;
begin
  if p_request_id is null or p_purchase is null then
    perform public.refuse('DKO08', '{"reason": "not_allowed"}'::jsonb, 'a notice names its request and its purchase');
  end if;
  if char_length(btrim(coalesce(p_statement, ''))) > 1000 then
    perform public.refuse('DKO08', '{"reason": "message_too_long", "max": 1000}'::jsonb, 'the notice is too long');
  end if;
  -- two notices of one purchase at once: the second waits here, then finds the first
  perform pg_advisory_xact_lock(hashtextextended('session_withdrawal:' || p_purchase::text, 0));
  select * into v_pp from public.session_place_purchases d where d.workspace_id = p_workspace and d.id = p_purchase;
  if v_pp.id is null or not public.class_purchase_of_account(v_pp, actor) then
    perform public.refuse('DKN01', null, 'no purchase of yours');
  end if;
  select * into v_n from public.session_withdrawal_notices n where n.workspace_id = p_workspace and n.request_id = p_request_id;
  if v_n.purchase_id is distinct from p_purchase and v_n.id is not null then
    perform public.refuse('DKO10', null, 'this request id already holds another request');
  end if;
  select * into v_n from public.session_withdrawal_notices n where n.purchase_id = p_purchase;
  if v_n.id is not null then
    return public.session_withdrawal_answer(v_n) || jsonb_build_object('replayed', true);
  end if;
  if v_pp.state = 'lapsed' then
    perform public.refuse('DKO08', '{"reason": "withdraw_ended"}'::jsonb, 'this purchase ended unpaid');
  end if;
  v_terms := public.class_purchase_terms(v_pp);
  if v_terms ->> 'state' = 'excepted' then
    perform public.refuse('DKO08', '{"reason": "withdraw_dated_class"}'::jsonb, 'a class of a fixed date is left out');
  end if;
  if (v_terms ->> 'until')::date < public.workspace_today(p_workspace) then
    perform public.refuse('DKO08', jsonb_build_object('reason', 'withdraw_closed', 'until', v_terms ->> 'until'),
                          'the last day to send a notice is over');
  end if;
  insert into public.session_withdrawal_notices (workspace_id, purchase_id, entitlement_id, invoice_id, account_id, request_id,
                                                 pass_name, statement, purchased_on, market, rule, rule_id, until_on)
  select p_workspace, v_pp.id, v_pp.entitlement_id, v_pp.invoice_id, actor, p_request_id, e.product ->> 'name',
         btrim(coalesce(p_statement, '')), (v_terms ->> 'purchased_on')::date, v_terms ->> 'market', v_terms ->> 'state',
         (v_terms ->> 'rule_id')::uuid, (v_terms ->> 'until')::date
    from public.session_entitlements e where e.id = v_pp.entitlement_id
  returning * into v_n;
  -- an unpaid place is let go whatever the market says: the person may release it at any time
  if v_n.rule = 'open' or v_pp.state = 'held' then
    perform public.session_withdrawal_follow(v_n.id);
  end if;
  return public.session_withdrawal_answer(v_n) || jsonb_build_object('replayed', false);
end;
$fn$;
revoke execute on function public.class_withdraw_v1(uuid, uuid, uuid, text) from public, anon;
grant execute on function public.class_withdraw_v1(uuid, uuid, uuid, text) to authenticated;

-- The passes the signed-in person bought online, in [p_workspace] or (null) everywhere, newest first: what applies to
-- each, whether a notice can still be sent, how many places still to come it pays for, and the notice once sent. A pass
-- that is over is listed only for its notice, which stays readable.
create or replace function public.class_passes_v1(p_workspace uuid default null)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  actor uuid := public.class_account_v1();
begin
  return coalesce((
    select jsonb_agg(jsonb_build_object(
             'purchase_id', pp.id, 'workspace', pp.workspace_id, 'seller', w.name, 'pass', e.product ->> 'name',
             'number', i.number, 'price_minor', pp.amount_minor, 'currency', pp.currency,
             'terms', t.terms - 'rule_id' - 'market',
             'can_send', n.id is null and (t.terms ->> 'state' = 'none' or (t.terms ->> 'state' = 'open'
                                           and (t.terms ->> 'until')::date >= public.workspace_today(pp.workspace_id))),
             'upcoming', (select count(*) from public.session_entitlement_uses u join public.session_bookings b on b.id = u.booking_id
                            join public.sessions s on s.id = b.session_id
                           where u.entitlement_id = e.id and u.state = 'used' and b.state = 'booked' and s.starts_at > now()),
             'notice', case when n.id is not null then public.session_withdrawal_answer(n) end)
             order by pp.created_datetime desc, pp.id)
      from public.session_place_purchases pp
      join public.session_bookings bk on bk.id = pp.booking_id
      join public.session_entitlements e on e.id = pp.entitlement_id
      join public.invoices i on i.id = pp.invoice_id
      join public.workspaces w on w.id = pp.workspace_id
      left join public.session_withdrawal_notices n on n.purchase_id = pp.id
      cross join lateral (select public.class_purchase_terms(pp) as terms) t
     -- the caller's own records first, so no other purchase is ever looked at
     where bk.member_id in (select m.id from public.members m where m.user_id = actor
                            union all select g.member_id from public.class_guest_keys g where g.account_id = actor)
       and (p_workspace is null or pp.workspace_id = p_workspace)
       and (n.id is not null or (pp.state = 'paid' and e.state <> 'revoked'
                                 and (e.valid_until is null or e.valid_until >= public.workspace_today(pp.workspace_id))))
  ), '[]'::jsonb);
end;
$fn$;
revoke execute on function public.class_passes_v1(uuid) from public, anon;
grant execute on function public.class_passes_v1(uuid) to authenticated;

-- ── 8. the business ─────────────────────────────────────────────────────────────────────────────────────────────────
-- The notices the business received, those still open first, for whoever reads its customers' invoices.
create or replace function public.session_withdrawals_v1(p_workspace_id uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
begin
  if public.mcp_is_delegated() or not (public.has_permission(p_workspace_id, 'viewFinances')
                                       or public.has_permission(p_workspace_id, 'issueInvoices')) then
    perform public.refuse('DKN01', null, 'the notices are read by whoever reads the invoices');
  end if;
  return coalesce((
    select jsonb_agg(public.session_withdrawal_answer(n)
                     order by public.session_withdrawal_state(n.id) in ('settled', 'declined'), n.received_at desc, n.id)
      from public.session_withdrawal_notices n where n.workspace_id = p_workspace_id), '[]'::jsonb);
end;
$fn$;
revoke execute on function public.session_withdrawals_v1(uuid) from public, anon;
grant execute on function public.session_withdrawals_v1(uuid) to authenticated;

-- What whoever manages the billing does with a notice, each only where it stands:
--   to_decide    accept (carried out as a notice in time is) or decline, saying why
--   credit_open  retry, or by_hand once they settled it themselves, saying how
--   refund_open  refunded or kept_as_credit, once the money went that way; the app moves no money
-- accept and retry can issue a credit note, so they also ask the right to issue invoices, and that member is its issuer.
-- The action a notice already ended with, sent again, answers the same.
create or replace function public.session_withdrawal_settle_v1(p_workspace_id uuid, p_notice_id uuid, p_action text, p_note text default '')
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_n public.session_withdrawal_notices;
  v_state text;
  v_note text := btrim(coalesce(p_note, ''));
  v_step text;
  v_me public.members;
begin
  if public.mcp_is_delegated() or not public.has_permission(p_workspace_id, 'manageBilling') then
    perform public.refuse('DKN01', null, 'a notice is settled by whoever manages the billing');
  end if;
  if p_action in ('accept', 'retry') and not public.has_permission(p_workspace_id, 'issueInvoices') then
    perform public.refuse('DKN01', null, 'a credit note is issued by whoever may issue invoices');
  end if;
  select * into v_me from public.members m where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active';
  select * into v_n from public.session_withdrawal_notices n where n.workspace_id = p_workspace_id and n.id = p_notice_id;
  if v_n.id is null then
    perform public.refuse('DKO08', '{"reason": "not_allowed"}'::jsonb, 'no such notice');
  end if;
  perform pg_advisory_xact_lock(hashtextextended('session_withdrawal:' || v_n.purchase_id::text, 0));
  v_state := public.session_withdrawal_state(v_n.id);
  select s.step into v_step from public.session_withdrawal_steps s where s.notice_id = v_n.id order by s.ord desc limit 1;
  if v_state in ('settled', 'declined') and (v_step = p_action or (v_step = 'declined' and p_action = 'decline')) then
    return jsonb_build_object('id', v_n.id, 'state', v_state);
  end if;
  if not coalesce((v_state = 'to_decide' and p_action in ('accept', 'decline'))
                  or (v_state = 'credit_open' and p_action in ('retry', 'by_hand'))
                  or (v_state = 'refund_open' and p_action in ('refunded', 'kept_as_credit')), false)
     or char_length(v_note) > 200 or (p_action in ('decline', 'by_hand') and v_note = '') then
    perform public.refuse('DKO08', '{"reason": "not_allowed"}'::jsonb, 'the notice does not stand where this action applies');
  end if;
  if p_action <> 'retry' then
    insert into public.session_withdrawal_steps (workspace_id, notice_id, account_id, step, note, by_member_id)
    values (v_n.workspace_id, v_n.id, v_n.account_id,
            case p_action when 'accept' then 'accepted' when 'decline' then 'declined' else p_action end, v_note, v_me.id);
  end if;
  if p_action in ('accept', 'retry') then
    perform public.session_withdrawal_follow(v_n.id, v_me);
  end if;
  return jsonb_build_object('id', v_n.id, 'state', public.session_withdrawal_state(v_n.id));
end;
$fn$;
revoke execute on function public.session_withdrawal_settle_v1(uuid, uuid, text, text) from public, anon;
grant execute on function public.session_withdrawal_settle_v1(uuid, uuid, text, text) to authenticated;

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1268);
