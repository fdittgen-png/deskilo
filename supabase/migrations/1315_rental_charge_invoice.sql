-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (no signature an app calls changes. An app of the last release writes no draft line with a rental on it, and shows its
--  general message when a rental that is on an invoice is moved.)
--
-- A rental charge of a customer knows the invoice it is on.
--
--   * reservation_charges.invoice_id names it. No row is changed here: a charge written before has none.
--   * rental_charges_open_v1 lists what customers still owe for rented places, rental_charges_invoiced_v1 what is on an
--     invoice, and whether that line is credited.
--   * A line of an invoice draft may carry reservation_charge_id. Its amount, rate and text come from the charge. Issuing
--     the draft puts the charge on the invoice; a charge that is on one is refused, with the number.
--   * A voided invoice frees its charges. A rental cancelled while its invoice stood is then reversed, never offered again.
--   * Cancelling a rental that is on an invoice frees the place and writes no credit: the invoice's line is credited instead.
--     Moving it to another time, place or customer is refused.
--   * The customer's statement leaves out the credit of a cancelled rental whose charge was on no invoice.
--   * The month of somebody who was a customer and is a member now leaves out a rental that is on an invoice of its own, on
--     the invoice and in the balance. Is that invoice voided after the month was invoiced, the rental is offered again.

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language plpgsql as $f$
begin
  if p_def is null or (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) <> 1 then return null; end if;
  return replace(p_def, p_old, p_new);
end;
$f$;
revoke execute on function pg_temp.anchor_replace(text, text, text) from public, anon;

-- ── 1. the charge and its invoice ───────────────────────────────────────────────────────────────────────────────────
-- audience: all row readers (who reads a charge, its member or a finance reader, reads the invoice that bills it)
alter table public.reservation_charges add column if not exists invoice_id uuid references public.invoices(id);
-- a charge on an invoice is given back by the invoice, never by a reversal beside it
alter table public.reservation_charges add constraint reservation_charges_invoiced_not_reversed
  check (invoice_id is null or reversed_at is null);
create index if not exists reservation_charges_invoice on public.reservation_charges (invoice_id) where invoice_id is not null;
-- the month's invoice asks this of every charge in the ledger
create index if not exists reservation_charges_ledger_charge on public.reservation_charges (ledger_charge_id);
create index if not exists reservation_charges_reversal on public.reservation_charges (ledger_reversal_id)
  where ledger_reversal_id is not null;

-- The invoice of its own that the ledger charge [p_ledger] is on: a rental invoiced for itself. Null when it is on none, and
-- then the month counts it. The month's lines and the month's balance both ask here, so that they cannot differ.
create or replace function public.ledger_charge_own_invoice(p_ledger uuid)
returns uuid language sql stable security definer set search_path = public as $fn$
  select c.invoice_id from public.reservation_charges c where c.ledger_charge_id = p_ledger and c.invoice_id is not null;
$fn$;
revoke execute on function public.ledger_charge_own_invoice(uuid) from public, anon, authenticated;

-- Whether the charge [p_charge] is or ever was on an invoice of its own. The voided invoices are asked too: their lines
-- still name the charge.
create or replace function public.reservation_charge_had_own_invoice(p_charge public.reservation_charges)
returns boolean language sql stable security definer set search_path = public as $fn$
  select exists (select 1 from public.invoices x
                  where x.workspace_id = p_charge.workspace_id and x.member_id = p_charge.member_id
                    and x.credit_of_invoice_id is null
                    and x.lines @> jsonb_build_array(jsonb_build_object('commercial',
                          jsonb_build_object('reservation_charge_id', p_charge.id))));
$fn$;
revoke execute on function public.reservation_charge_had_own_invoice(public.reservation_charges) from public, anon, authenticated;

-- The month's invoice that took the charge [p_charge] from the ledger, as it stood at [p_at]; null when none did. An
-- invoice of the subscription alone takes no service, and a credit note takes nothing. A month's line names the rental it
-- bills; a month written before lines did so took the charge, unless the charge had an invoice of its own. No time is
-- compared: a void and a month's invoice at the same moment are told apart by what the lines say.
create or replace function public.reservation_charge_month_invoice(p_charge public.reservation_charges,
                                                                   p_at timestamptz default 'infinity')
returns uuid language sql stable security definer set search_path = public as $fn$
  select i.id
    from public.invoices i
    join public.ledger_entries le on le.id = p_charge.ledger_charge_id
   where i.workspace_id = p_charge.workspace_id and i.member_id = p_charge.member_id and i.period = p_charge.period
     and i.kind in ('full', 'usage') and i.credit_of_invoice_id is null
     and i.issued_at >= le.created_at and i.issued_at < p_at
     and (i.voided_at is null or i.voided_at >= p_at)
     and (i.lines @> jsonb_build_array(jsonb_build_object('reservation_charge_id', p_charge.id))
          or not public.reservation_charge_had_own_invoice(p_charge))
   order by i.issued_at desc, i.id limit 1;
$fn$;
revoke execute on function public.reservation_charge_month_invoice(public.reservation_charges, timestamptz) from public, anon, authenticated;

-- Whether the charge [p_charge] is invoiced by itself: that of a customer is, and that of a member whose month was invoiced
-- without it, while it was on an invoice voided since. No month would take that one any more.
create or replace function public.reservation_charge_by_itself(p_charge public.reservation_charges)
returns boolean language sql stable security definer set search_path = public as $fn$
  select exists (select 1 from public.members m where m.id = p_charge.member_id and m.status = 'customer')
      or exists (select 1 from public.invoices i
                  where i.workspace_id = p_charge.workspace_id and i.member_id = p_charge.member_id and i.period = p_charge.period
                    and i.kind in ('full', 'usage') and i.credit_of_invoice_id is null and i.voided_at is null
                    and not i.lines @> jsonb_build_array(jsonb_build_object('reservation_charge_id', p_charge.id))
                    and public.reservation_charge_had_own_invoice(p_charge));
$fn$;
revoke execute on function public.reservation_charge_by_itself(public.reservation_charges) from public, anon, authenticated;

-- Whether the booking of the charge [p_charge] still counts: not cancelled, not deleted.
create or replace function public.reservation_charge_counts(p_charge public.reservation_charges)
returns boolean language sql stable security definer set search_path = public as $fn$
  select exists (select 1 from public.reservations r
                  where r.id = p_charge.reservation_id and r.status in ('reserved', 'checked_in', 'completed'));
$fn$;
revoke execute on function public.reservation_charge_counts(public.reservation_charges) from public, anon, authenticated;

-- The place and the day of the charge [p_charge], as they were frozen with it.
create or replace function public.reservation_charge_place_day(p_charge public.reservation_charges)
returns jsonb language sql stable security definer set search_path = public as $fn$
  select jsonb_build_object('place', coalesce(le.text_facts #>> '{values,room}', p_charge.description),
                            'day', coalesce(le.text_facts #>> '{values,day}', le.occurred_on::text))
    from public.ledger_entries le where le.id = p_charge.ledger_charge_id;
$fn$;
revoke execute on function public.reservation_charge_place_day(public.reservation_charges) from public, anon, authenticated;

-- Refuses what cannot be done with the charge [p_charge] because it is on the invoice [p_invoice]: the detail names the
-- place, the day and the invoice, so that the app can open it.
create or replace function public.rental_charge_invoiced_refuse(p_charge public.reservation_charges, p_invoice uuid)
returns void language plpgsql stable security definer set search_path = public as $fn$
begin
  raise exception 'the rental is on an invoice' using errcode = 'DKI04',
    detail = (jsonb_build_object('reason', 'rental_invoiced', 'invoice_id', p_invoice,
                'number', (select i.number from public.invoices i where i.id = p_invoice))
              || public.reservation_charge_place_day(p_charge))::text;
end
$fn$;
revoke execute on function public.rental_charge_invoiced_refuse(public.reservation_charges, uuid) from public, anon, authenticated;

-- ── 2. what is open, and what is on an invoice ──────────────────────────────────────────────────────────────────────
-- The rental charges of customers that are on no invoice yet, the earliest first; of [p_member_id] alone when named. A
-- member of the business has the month's invoice and is not listed, but for a rental that the invoiced month left out.
create or replace function public.rental_charges_open_v1(p_workspace_id uuid, p_member_id uuid default null)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
begin
  if auth.uid() is null or not public.has_permission(p_workspace_id, 'manageBilling') then
    raise exception 'only someone who manages billing reads what is to be invoiced' using errcode = 'DKN01';
  end if;
  return jsonb_build_object('charges', coalesce((
    select jsonb_agg(jsonb_build_object(
             'charge_id', c.id, 'reservation_id', c.reservation_id, 'member_id', c.member_id,
             'customer', public.billing_party_display_name(c.member_id),
             'place', public.reservation_charge_place_day(c) ->> 'place',
             'starts_at', r.starts_at, 'ends_at', r.ends_at,
             'unit', c.unit, 'units', c.units, 'unit_fee_cents', c.unit_fee_cents, 'amount_cents', c.amount_cents,
             'vat_percent', trim_scale(c.vat_percent), 'currency', w.currency_code)
             order by r.starts_at, c.id)
      from public.reservation_charges c
      join public.reservations r on r.id = c.reservation_id and r.status in ('reserved', 'checked_in', 'completed')
      join public.workspaces w on w.id = c.workspace_id
     where c.workspace_id = p_workspace_id and (p_member_id is null or c.member_id = p_member_id)
       and c.reversed_at is null and c.invoice_id is null and public.reservation_charge_by_itself(c)
       and public.reservation_charge_month_invoice(c) is null), '[]'::jsonb));
end
$fn$;
revoke execute on function public.rental_charges_open_v1(uuid, uuid) from public, anon;
grant execute on function public.rental_charges_open_v1(uuid, uuid) to authenticated;

-- The rentals that are on an invoice, the earliest first; the one of [p_reservation_id] alone when named. Each says whether
-- it was cancelled since, which line of the invoice bills it, and whether credit notes took that whole line back.
create or replace function public.rental_charges_invoiced_v1(p_workspace_id uuid, p_reservation_id uuid default null)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
begin
  if auth.uid() is null or not public.has_permission(p_workspace_id, 'manageBilling') then
    raise exception 'only someone who manages billing reads what is on an invoice' using errcode = 'DKN01';
  end if;
  return jsonb_build_object('charges', coalesce((
    select jsonb_agg(jsonb_build_object(
             'charge_id', c.id, 'reservation_id', c.reservation_id, 'member_id', c.member_id,
             'place', public.reservation_charge_place_day(c) ->> 'place',
             'starts_at', r.starts_at, 'ends_at', r.ends_at, 'amount_cents', c.amount_cents,
             'cancelled', not public.reservation_charge_counts(c),
             'invoice_id', i.id, 'invoice_number', i.number, 'line_id', l.line #>> '{commercial,line_id}',
             'credited', (l.line #>> '{commercial,amounts,gross_minor}')::bigint + coalesce((
                select sum((cl #>> '{commercial,amounts,gross_minor}')::bigint)
                  from public.invoices ci, jsonb_array_elements(ci.lines) cl
                 where ci.workspace_id = p_workspace_id and ci.credit_of_invoice_id = i.id and ci.voided_at is null
                   and cl #>> '{commercial,credits_line_id}' = l.line #>> '{commercial,line_id}'), 0) <= 0)
             order by r.starts_at nulls first, c.id)
      from public.reservation_charges c
      join public.invoices i on i.id = c.invoice_id
      cross join lateral (select x as line from jsonb_array_elements(i.lines) x
                           where x #>> '{commercial,reservation_charge_id}' = c.id::text limit 1) l
      left join public.reservations r on r.id = c.reservation_id
     where c.workspace_id = p_workspace_id and (p_reservation_id is null or c.reservation_id = p_reservation_id)), '[]'::jsonb));
end
$fn$;
revoke execute on function public.rental_charges_invoiced_v1(uuid, uuid) from public, anon;
grant execute on function public.rental_charges_invoiced_v1(uuid, uuid) to authenticated;

-- ── 3. a rental on a draft line ─────────────────────────────────────────────────────────────────────────────────────
-- The draft line [p_line] as the charge [p_charge] says it: only its line_id is the caller's. The text facts are what the
-- document prints in its own language; the description, with the plain date, is what a reader without them shows.
create or replace function public.rental_charge_line(p_line jsonb, p_charge public.reservation_charges)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_ws public.workspaces;
  v_place text := left(public.reservation_charge_place_day(p_charge) ->> 'place', 200);
  v_digits integer;
  v_from timestamp;
  v_until timestamp;
begin
  select * into v_ws from public.workspaces where id = p_charge.workspace_id;
  v_digits := coalesce(public.currency_minor_digits(v_ws.currency_code), 2);
  select r.starts_at at time zone v_ws.timezone, r.ends_at at time zone v_ws.timezone into v_from, v_until
    from public.reservations r where r.id = p_charge.reservation_id;
  return jsonb_strip_nulls(jsonb_build_object('line_id', p_line -> 'line_id')) || jsonb_build_object(
    'reservation_charge_id', p_charge.id,
    'description', concat_ws(', ', nullif(v_place, ''), to_char(v_from, 'YYYY-MM-DD'),
      to_char(v_from, 'HH24:MI') || '–' || case when v_until::date = v_from::date then '' else to_char(v_until, 'YYYY-MM-DD ') end
        || to_char(v_until, 'HH24:MI')),
    'quantity', p_charge.units::text,
    'unit', case when p_charge.unit = 'half_day' then '{"code": "half_day", "label": "half day", "un_ece_code": ""}'::jsonb
                 else public.session_room_hire_line_unit(p_charge.unit) end,
    'unit_price', round(p_charge.unit_fee_cents / 10::numeric ^ v_digits, v_digits)::text,
    'base_quantity', '1',
    -- a rental is charged with its VAT inside
    'basis', 'gross', 'supply', 'property', 'vat_percent', trim_scale(p_charge.vat_percent),
    'text', jsonb_build_object('kind', 'rental', 'version', 1, 'values', jsonb_build_object(
      'place', coalesce(v_place, ''), 'from', to_char(v_from, 'YYYY-MM-DD"T"HH24:MI'), 'until', to_char(v_until, 'YYYY-MM-DD"T"HH24:MI'))));
end
$fn$;
revoke execute on function public.rental_charge_line(jsonb, public.reservation_charges) from public, anon, authenticated;

-- The lines [p_lines] of a draft for the customer [p_member_id], each line with a rental written anew from its charge, and
-- what is missing: a charge that is not this customer's, one that was cancelled, one named twice. A charge that is on an
-- invoice is refused at once. The charges are locked by id, so that two callers wait for each other instead of blocking.
create or replace function public.rental_charge_lines(p_workspace_id uuid, p_member_id uuid, p_lines jsonb)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_uuid constant text := '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$';
  v_ids uuid[];
  v_seen uuid[] := '{}';
  v_missing text[] := '{}';
  v_out jsonb := '[]'::jsonb;
  v_line jsonb;
  v_idx integer := 0;
  v_ref text;
  v_charge public.reservation_charges;
  v_invoice uuid;
begin
  select array_agg(case when e ->> 'reservation_charge_id' ~ v_uuid then (e ->> 'reservation_charge_id')::uuid end)
    into v_ids from jsonb_array_elements(p_lines) e
   where jsonb_typeof(e) = 'object' and nullif(e ->> 'reservation_charge_id', '') is not null;
  if v_ids is null then return jsonb_build_object('lines', p_lines, 'missing', '[]'::jsonb); end if;
  perform 1 from public.reservation_charges c
    where c.workspace_id = p_workspace_id and c.id = any(v_ids) order by c.id for update;
  for v_line in select e from jsonb_array_elements(p_lines) with ordinality t(e, o) order by o loop
    v_idx := v_idx + 1;
    v_ref := case when jsonb_typeof(v_line) = 'object' then nullif(v_line ->> 'reservation_charge_id', '') end;
    if v_ref is not null then
      v_charge := null;
      if v_ref ~ v_uuid then
        select c.* into v_charge from public.reservation_charges c
         where c.id = v_ref::uuid and c.workspace_id = p_workspace_id and c.member_id = p_member_id
           and (c.invoice_id is not null or public.reservation_charge_by_itself(c));
      end if;
      if v_charge.id is null then
        v_missing := v_missing || ('line_' || v_idx || '_rental');
      elsif v_charge.id = any(v_seen) then
        v_missing := v_missing || ('line_' || v_idx || '_rental_twice');
      else
        v_invoice := coalesce(v_charge.invoice_id, public.reservation_charge_month_invoice(v_charge));
        if v_invoice is not null then perform public.rental_charge_invoiced_refuse(v_charge, v_invoice); end if;
        if v_charge.reversed_at is not null or not public.reservation_charge_counts(v_charge) then
          v_missing := v_missing || ('line_' || v_idx || '_rental_cancelled');
        else
          v_line := public.rental_charge_line(v_line, v_charge);
        end if;
        v_seen := v_seen || v_charge.id;
      end if;
    end if;
    v_out := v_out || jsonb_build_array(v_line);
  end loop;
  return jsonb_build_object('lines', v_out, 'missing', to_jsonb(v_missing));
end
$fn$;
revoke execute on function public.rental_charge_lines(uuid, uuid, jsonb) from public, anon, authenticated;

-- saving a draft writes its rental lines anew
-- restates 0996: 6 lines are new
do $do$
declare v_def text;
begin
  v_def := pg_get_functiondef('public.save_standalone_invoice_draft_v1(uuid, uuid, integer, uuid, date, date, text, text, jsonb)'::regprocedure);
  v_def := pg_temp.anchor_replace(v_def, $a$  v_chk text[];
$a$, $b$  v_chk text[];
  v_rentals jsonb;
$b$);
  v_def := pg_temp.anchor_replace(v_def, $a$  perform pg_advisory_xact_lock(hashtext(p_workspace_id::text));
$a$, $b$  perform pg_advisory_xact_lock(hashtext(p_workspace_id::text));
  -- a line of a rental says what its charge says, whatever the caller sent
  v_rentals := public.rental_charge_lines(p_workspace_id, p_subject, v_lines);
  if jsonb_array_length(v_rentals -> 'missing') > 0 then
    raise exception 'invoice_essentials_missing' using errcode = 'DKI01',
      detail = array_to_string(array(select jsonb_array_elements_text(v_rentals -> 'missing')), ',');
  end if;
  v_lines := v_rentals -> 'lines';
$b$);
  if v_def is null then raise exception '1315: a save_standalone_invoice_draft_v1 anchor is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;
end
$do$;

-- ── 4. issuing puts the charge on the invoice ───────────────────────────────────────────────────────────────────────
-- the charges are read again and locked, the line keeps the charge and its facts, and the invoice stamps them
-- restates 1265: 20 lines are new
do $do$
declare v_def text;
begin
  v_def := pg_get_functiondef('public.standalone_invoice_issue_core(uuid, public.members, public.standalone_invoice_drafts)'::regprocedure);
  v_def := pg_temp.anchor_replace(v_def, $a$  v_goods jsonb;
begin$a$, $b$  v_goods jsonb;
  v_rentals jsonb;
begin$b$);
  v_def := pg_temp.anchor_replace(v_def, $a$  for v_in in select e from jsonb_array_elements(p_draft.lines) e loop$a$,
    $b$  v_rentals := public.rental_charge_lines(p_workspace_id, v_subject.id, p_draft.lines);
  if jsonb_array_length(v_rentals -> 'missing') > 0 then
    raise exception 'invoice_essentials_missing' using errcode = 'DKI01',
      detail = array_to_string(array(select jsonb_array_elements_text(v_rentals -> 'missing')), ',');
  end if;
  for v_in in select e from jsonb_array_elements(v_rentals -> 'lines') e loop$b$);
  v_def := pg_temp.anchor_replace(v_def, $a$    if v_regime <> 'not_subject' then
      begin$a$, $b$    if v_regime <> 'not_subject' and nullif(v_in ->> 'reservation_charge_id', '') is not null then
      -- a rental keeps the rate it was charged with
      v_pct := (v_in ->> 'vat_percent')::numeric;
    elsif v_regime <> 'not_subject' then
      begin$b$);
  v_def := pg_temp.anchor_replace(v_def, $a$      v_lines := v_lines || jsonb_build_array(v_out -> 'line');$a$,
    $b$      if nullif(v_in ->> 'reservation_charge_id', '') is not null then
        v_out := jsonb_set(jsonb_set(v_out, '{line,commercial,reservation_charge_id}', v_in -> 'reservation_charge_id'),
                           '{line,text}', v_in -> 'text');
      end if;
      v_lines := v_lines || jsonb_build_array(v_out -> 'line');$b$);
  v_def := pg_temp.anchor_replace(v_def, $a$  perform set_config('deskilo.document_terms', '', true);
$a$, $b$  perform set_config('deskilo.document_terms', '', true);
  update public.reservation_charges c set invoice_id = v_id
   where c.workspace_id = p_workspace_id
     and c.id in (select (l #>> '{commercial,reservation_charge_id}')::uuid from jsonb_array_elements(v_lines) l);
$b$);
  if v_def is null then raise exception '1315: a standalone_invoice_issue_core anchor is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;
end
$do$;

-- ── 5. cancelling, moving, voiding ──────────────────────────────────────────────────────────────────────────────────
-- Gives the charge [p_charge] back as a credit in the ledger. One that is on an invoice is not given back here: the
-- invoice's line is credited, or the invoice voided.
-- restates 0738: 3 lines change
create or replace function public.reservation_charge_reverse(p_charge uuid)
returns void language plpgsql security definer set search_path = public as $fn$
declare
  c public.reservation_charges;
  v_day date;
  v_credit uuid;
  v_facts jsonb;
begin
  -- the row is read under its lock: an invoice issued meanwhile is seen
  select * into c from public.reservation_charges where id = p_charge and reversed_at is null for update;
  if c.id is null or c.invoice_id is not null then return; end if;
  select le.occurred_on, le.text_facts into v_day, v_facts
    from public.ledger_entries le where le.id = c.ledger_charge_id;
  insert into public.ledger_entries
    (workspace_id, member_id, kind, category, amount_cents, description, period, occurred_on, vat_percent,
     text_facts)
  values (c.workspace_id, c.member_id, 'credit', 'adjustment', c.amount_cents,
          'Cancelled: ' || c.description, c.period, v_day, c.vat_percent,
          -- the cancelled charge, as its own facts said it
          case when v_facts is null then null
               else jsonb_build_object('kind', 'cancelled', 'version', 1,
                                       'values', jsonb_build_object('of', v_facts)) end)
  returning id into v_credit;
  update public.reservation_charges
     set ledger_reversal_id = v_credit, reversed_at = now()
   where id = c.id;
end;
$fn$;
revoke execute on function public.reservation_charge_reverse(uuid) from public, anon, authenticated;

-- a rental that is on an invoice is not moved: the invoice names its time, its place and its customer
-- restates 1118: 7 lines are new
do $do$
declare v_def text;
begin
  v_def := pg_get_functiondef('public.reservation_room_charge()'::regprocedure);
  v_def := pg_temp.anchor_replace(v_def, $a$    return new;
  end if;

  if v_counts then
    v_desk :=$a$, $b$    return new;
  end if;
  if v_counts and v_open.id is not null then
    -- under the lock of the charge: an invoice being issued is waited for, and seen
    select * into v_open from public.reservation_charges c where c.id = v_open.id for update;
    if v_open.invoice_id is not null then
      perform public.rental_charge_invoiced_refuse(v_open, v_open.invoice_id);
    end if;
  end if;

  if v_counts then
    v_desk :=$b$);
  if v_def is null then raise exception '1315: a reservation_room_charge anchor is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;
end
$do$;

-- Frees the rental charges of an invoice that is voided, by whatever way it is voided. A rental cancelled while the invoice
-- stood is reversed now, so that it is never offered for another one.
create or replace function public.invoice_void_frees_rentals()
returns trigger language plpgsql security definer set search_path = public as $fn$
declare c public.reservation_charges;
begin
  for c in select x.* from public.reservation_charges x where x.invoice_id = new.id order by x.id for update loop
    update public.reservation_charges set invoice_id = null where id = c.id;
    if not public.reservation_charge_counts(c) then perform public.reservation_charge_reverse(c.id); end if;
  end loop;
  return null;
end
$fn$;
revoke execute on function public.invoice_void_frees_rentals() from public, anon, authenticated;
create trigger invoice_void_frees_rentals after update of voided_at on public.invoices
  for each row when (old.voided_at is null and new.voided_at is not null)
  execute function public.invoice_void_frees_rentals();

-- ── 6. the customer's statement ─────────────────────────────────────────────────────────────────────────────────────
-- A cancelled rental gives money back only where an invoice asked for it. A reversed charge is on no rental invoice (the
-- table says so), so the month's invoice that stood on the day of the statement decides. customer_statement_items_keyed reads
-- these items and follows.
-- restates 1299: 5 lines are new
do $do$
declare v_def text;
begin
  v_def := pg_get_functiondef('public.customer_statement_items(uuid, uuid, timestamptz)'::regprocedure);
  v_def := pg_temp.anchor_replace(v_def, $a$         and le.created_at < p_cutoff
         and not exists (select 1 from public.ledger_credit_moves cm$a$, $b$         and le.created_at < p_cutoff
         -- the credit of a cancelled rental whose charge no invoice took: the customer never owed it
         and not exists (select 1 from public.reservation_charges rc
                          where rc.ledger_reversal_id = le.id
                            and public.reservation_charge_month_invoice(rc, p_cutoff) is null)
         and not exists (select 1 from public.ledger_credit_moves cm$b$);
  if v_def is null then raise exception '1315: a customer_statement_items anchor is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;
end
$do$;

-- ── 7. the month of somebody who was a customer ─────────────────────────────────────────────────────────────────────
-- a charge that is on an invoice of its own is on no month's invoice, and a line of a rental names the charge it bills
-- restates 1235: 4 lines are new
do $do$
declare v_def text;
begin
  v_def := pg_get_functiondef('public.invoice_lines_for(uuid, text)'::regprocedure);
  v_def := pg_temp.anchor_replace(v_def, $a$       and (le.kind <> 'credit' or le.allocation_mode = 'legacy')
$a$, $b$       and (le.kind <> 'credit' or le.allocation_mode = 'legacy')
       and (le.kind <> 'charge' or public.ledger_charge_own_invoice(le.id) is null)
$b$);
  v_def := pg_temp.anchor_replace(v_def, $a$    select kind, category, description, text_facts,
$a$, $b$    select kind, category, description, text_facts,
           (select rc.id from public.reservation_charges rc where rc.ledger_charge_id = le.id limit 1) as rental_charge,
$b$);
  v_def := pg_temp.anchor_replace(v_def, $a$              else jsonb_build_object('text', v_row.text_facts) end);
$a$, $b$              else jsonb_build_object('text', v_row.text_facts) end
      || case when v_row.rental_charge is null then '{}'::jsonb
              else jsonb_build_object('reservation_charge_id', v_row.rental_charge) end);
$b$);
  if v_def is null then raise exception '1315: an invoice_lines_for anchor is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;
end
$do$;

-- nor does the month's balance count it
-- restates 1237: 1 line is new
do $do$
declare v_def text;
begin
  v_def := pg_get_functiondef('public.member_statement(uuid, text)'::regprocedure);
  v_def := pg_temp.anchor_replace(v_def, $a$  where le.member_id = p_member_id and le.period = p_period
    and (le.kind <> 'credit' or le.amount_cents > public.payment_used_cents(le.id))
$a$, $b$  where le.member_id = p_member_id and le.period = p_period
    and (le.kind <> 'credit' or le.amount_cents > public.payment_used_cents(le.id))
    and (le.kind <> 'charge' or public.ledger_charge_own_invoice(le.id) is null)
$b$);
  if v_def is null then raise exception '1315: the member_statement anchor is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;
end
$do$;

select public.set_deskilo_schema_version(1315);
