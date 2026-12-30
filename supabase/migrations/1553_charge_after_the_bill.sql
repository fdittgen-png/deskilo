-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- A charge taken after the bill of its month goes onto the next bill, once.
--   * Every way that writes a charge with a month asks member_open_charge_period, under the lock a bill is made under: a charge that is accepted
--     while the bill goes out stands on that bill or on the next.
--   * Only a bill with the use of the month closes it for a charge (kinds usage and full). A month with only its fee billed is still open.
--   * On the bill of another month the line says its day, and its VAT rate stays the one of that day.
--   * Nothing old is moved here. charges_without_bill_v1 lists what stands on no bill although its month is billed, and
--     charges_to_next_bill_v1 puts it onto the next one: a ledger entry is never edited, so the old one is taken back and written anew.
-- An app of the last release records as before and gets the right month from the server.

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language plpgsql as $f$
begin
  if p_def is null or (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) <> 1 then return null; end if;
  return replace(p_def, p_old, p_new);
end;
$f$;

-- ── 1. the month whose bill takes a charge ───────────────────────────────
-- The first month from p_period on whose bill for the use this person does not have yet. member_first_open_period and member_period_invoiced ask
-- for the bill of the FEE: a month may have its fee billed in advance and its use later, so they give the wrong answer for a charge.
-- The same bills count that create_invoice refuses a second one for; a bill that is being replaced (deskilo.invoice_unseen) and a voided one do not.
-- Somebody who gets no bill for that later month keeps the month asked for: the list below names the charge.
create function public.member_open_charge_period(p_member_id uuid, p_period text)
returns text language sql stable security definer set search_path = public as $fn$
  with recursive months(first) as (
    select to_date(p_period || '-01', 'YYYY-MM-DD') where p_period ~ '^[0-9]{4}-(0[1-9]|1[0-2])$'
    union all
    select (m.first + make_interval(months => 1))::date from months m
     where exists (select 1 from public.invoices i
                    where i.member_id = p_member_id and i.period = to_char(m.first, 'YYYY-MM')
                      and i.kind in ('usage', 'full') and i.voided_at is null
                      and position(i.id::text in coalesce(current_setting('deskilo.invoice_unseen', true), '')) = 0)
  ), open_month as (select to_char(max(first), 'YYYY-MM') as period from months)
  select case when o.period is null or o.period = p_period then p_period
              when public.member_billable_in(p_member_id, o.period, 'usage') then o.period
              else p_period end
    from open_month o
$fn$;
revoke execute on function public.member_open_charge_period(uuid, text) from public, anon, authenticated;

-- What a line says of its day, in the facts a line with a day already has (room_day): every app prints them in the language of the document.
create function public.charge_day_facts(p_what text, p_day date)
returns jsonb language sql immutable set search_path = public as $fn$
  select jsonb_build_object('kind', 'room_day', 'version', 1, 'values', jsonb_build_object('room', p_what, 'day', p_day::text))
$fn$;
revoke execute on function public.charge_day_facts(text, date) from public, anon, authenticated;

-- ── 2. what was put onto the next bill ───────────────────────────────────
-- One row for each charge that was moved: the old entry, what took it back, the new entry, and who did it when.
create table public.ledger_charge_moves (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  member_id uuid not null,
  charge_id uuid not null,
  reversal_ledger_id uuid not null,
  to_charge_id uuid not null,
  from_period text not null,
  to_period text not null,
  actor_member_id uuid not null,
  moved_at timestamptz not null,
  foreign key (workspace_id, charge_id) references public.ledger_entries (workspace_id, id) on delete cascade,
  foreign key (workspace_id, reversal_ledger_id) references public.ledger_entries (workspace_id, id) on delete cascade,
  foreign key (workspace_id, to_charge_id) references public.ledger_entries (workspace_id, id) on delete cascade,
  foreign key (workspace_id, member_id) references public.members (workspace_id, id) on delete cascade,
  foreign key (workspace_id, actor_member_id) references public.members (workspace_id, id) on delete cascade,
  constraint ledger_charge_moves_once unique (charge_id)
);
select public.ensure_system_columns('ledger_charge_moves');
create index ledger_charge_moves_back on public.ledger_charge_moves (reversal_ledger_id);
create index ledger_charge_moves_charge on public.ledger_charge_moves (workspace_id, charge_id);
create index ledger_charge_moves_reversal on public.ledger_charge_moves (workspace_id, reversal_ledger_id);
create index ledger_charge_moves_to on public.ledger_charge_moves (workspace_id, to_charge_id);
create index ledger_charge_moves_workspace on public.ledger_charge_moves (workspace_id, member_id);
create index ledger_charge_moves_actor on public.ledger_charge_moves (workspace_id, actor_member_id);
select public.ensure_table_guards('public.ledger_charge_moves', array['viewFinances', 'issueInvoices'], null);

insert into public.member_column_decisions (table_name, column_name, decision, new_row_when, reason) values
('ledger_charge_moves', 'member_id', 'stays', null, 'the person of the entry it moved, which stays where it is'),
('ledger_charge_moves', 'actor_member_id', 'stays', null, 'says who did it, not whose it is');
select public.member_column_guards_set();

-- ── 3. the ways that write a charge ──────────────────────────────────────
-- restates 1428
CREATE OR REPLACE FUNCTION public.event_ledger_entry(p_event events)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  -- the business's month, for a request that names none
  v_month text := to_char(public.workspace_today(p_event.workspace_id), 'YYYY-MM');
  v_wanted text;
  v_bill text;
  v_day date;
  v_what text;
begin
  if p_event.type in ('payment','expense') then
    insert into public.ledger_entries
      (workspace_id, member_id, kind, category, amount_cents, description,
       period, event_id, occurred_on)
    values (
      p_event.workspace_id, p_event.subject_member_id, 'credit',
      case when p_event.type = 'payment' then 'payment' else 'expense' end,
      (p_event.payload->>'amount_cents')::int,
      coalesce(p_event.payload->>'note', ''),
      coalesce(p_event.payload->>'period', v_month),
      p_event.id,
      (p_event.payload->>'paid_on')::date
    );
  elsif p_event.type = 'service_charge' then
    -- the lock a bill is made under: a bill being made is waited for and then seen, so the charge stands on it or on the next
    perform pg_advisory_xact_lock(hashtext(p_event.workspace_id::text));
    v_wanted := coalesce(p_event.payload->>'wanted_period', p_event.payload->>'period', v_month);
    v_bill := public.member_open_charge_period(p_event.subject_member_id, coalesce(p_event.payload->>'period', v_month));
    v_day := coalesce((p_event.payload->>'day')::date, public.book_local_day(p_event.workspace_id, p_event.created_at));
    v_what := (p_event.payload->>'name') || ' x' || (p_event.payload->>'quantity');
    insert into public.ledger_entries
      (workspace_id, member_id, kind, category, amount_cents, description,
       period, event_id, vat_percent, occurred_on, text_facts)
    values (
      p_event.workspace_id, p_event.subject_member_id, 'charge', 'service',
      (p_event.payload->>'amount_cents')::int,
      v_what,
      v_bill,
      p_event.id,
      (p_event.payload->>'vat_percent')::numeric,
      -- on the bill of another month the line says its day; on its own month it reads as it always did
      case when v_bill <> v_wanted then v_day end,
      case when v_bill <> v_wanted then public.charge_day_facts(v_what, v_day) end
    );
    -- the request says the month that bills it: the bill of a month is read from there too
    if v_bill is distinct from p_event.payload->>'period' then
      update public.events
         set payload = payload || jsonb_build_object('period', v_bill, 'wanted_period', v_wanted, 'day', v_day)
       where id = p_event.id;
    end if;
  end if;
end;
$function$;

-- restates 1428: 7 of 84 lines change
CREATE OR REPLACE FUNCTION public.record_service_charge(p_workspace_id uuid, p_subject_member_id uuid, p_service_id uuid, p_quantity integer, p_period text DEFAULT NULL::text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_actor public.members;
  v_service public.services;
  v_unit int;
  v_period text;
  v_bill text;
  v_event_id uuid;
  v_vat numeric;
  -- the business's day, read once: month and rate are of the same one
  v_day date := public.workspace_today(p_workspace_id);
begin
  select * into v_actor from public.members
    where workspace_id = p_workspace_id and user_id = auth.uid() and status = 'active';
  if v_actor.id is null then raise exception 'not an active member' using errcode = 'DKN01'; end if;
  -- #2137 -- or whoever holds manageServices, through a role.
  if v_actor.id <> p_subject_member_id and not (v_actor.is_admin or v_actor.is_owner
       or public.has_permission(p_workspace_id, 'manageServices')) then
    raise exception 'only admins may add services for other members' using errcode = 'DKN01';
  end if;
  perform public.require_feature(p_workspace_id, 'services');
  if not exists (
    select 1 from public.members
    where id = p_subject_member_id and workspace_id = p_workspace_id and status = 'active'
  ) then raise exception 'unknown subject member' using errcode = 'DKN04'; end if;

  select * into v_service from public.services
    where id = p_service_id and workspace_id = p_workspace_id;
  if v_service.id is null then
    perform public.refuse('DKG11', '{"field": "service", "reason": "unknown"}'::jsonb, 'unknown service');
  end if;
  if not v_service.active then
    perform public.refuse('DKG11', '{"field": "service", "reason": "archived"}'::jsonb, 'service is inactive');
  end if;
  if v_service.stock is not null and v_service.stock < p_quantity then
    perform public.refuse('DKG03', public.stock_short_facts(v_service.id, null, v_service.stock, p_quantity),
      format('out of stock: %s left', v_service.stock));
  end if;
  if p_quantity is null or p_quantity < 1 or p_quantity > 999 then
    perform public.refuse('DKG11', '{"field": "quantity", "reason": "out_of_range"}'::jsonb, 'quantity must be between 1 and 999');
  end if;
  v_unit := coalesce(public.negotiated_item_price(p_subject_member_id, 'services', v_service.id), v_service.price_cents);
  v_period := coalesce(p_period, to_char(v_day, 'YYYY-MM'));
  if v_period !~ '^\d{4}-\d{2}$' then
    perform public.refuse('DKG11', '{"field": "period", "reason": "not_a_month"}'::jsonb, 'period must be YYYY-MM');
  end if;

  if public.workspace_charges_vat(p_workspace_id) then
    select coalesce(
        public.vat_rate_percent_at(coalesce(v_service.vat_rate_id, public.item_rate_in_force(p_workspace_id, v_service.id, 'vat_rate_id')), v_day),
        public.workspace_default_vat_percent(p_workspace_id, v_day))
      into v_vat;
  else
    v_vat := 0;
  end if;

  -- the month whose bill will take it; the acceptance asks again
  v_bill := public.member_open_charge_period(p_subject_member_id, v_period);

  insert into public.events
    (workspace_id, type, action, actor_member_id, subject_member_id, payload, status)
  values (
    p_workspace_id, 'service_charge', 'submitted', v_actor.id, p_subject_member_id,
    jsonb_build_object(
      'service_id', v_service.id,
      'name', v_service.name,
      'price_cents', v_unit,
      'catalogue_price_cents', v_service.price_cents,
      'quantity', p_quantity,
      'amount_cents', v_unit * p_quantity,
      'vat_percent', v_vat,
      'period', v_bill,
      'day', v_day
    ) || case when v_bill <> v_period then jsonb_build_object('wanted_period', v_period) else '{}'::jsonb end,
    'pending'
  ) returning id into v_event_id;
  return v_event_id;
end;
$function$;

-- restates 0236
CREATE OR REPLACE FUNCTION public.sell_credit(p_workspace_id uuid, p_member_id uuid, p_product_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_member public.members;
  v_product public.credit_products;
  v_day date;
  v_period text;
  v_vat numeric;
  v_bill text;
  v_ledger uuid;
  v_credit uuid;
begin
  if auth.uid() is null or not public.has_permission(p_workspace_id, 'issueInvoices') then
    raise exception 'only someone who issues invoices sells a carnet' using errcode = 'DKN01';
  end if;
  if not public.feature_effective(p_workspace_id, 'placeBooking') then
    raise exception 'place booking is off in this workspace' using errcode = '55000';
  end if;
  if not public.feature_effective(p_workspace_id, 'carnets') then
    raise exception 'carnets are off in this workspace' using errcode = 'DKN02';
  end if;
  select * into v_member from public.members
   where id = p_member_id and workspace_id = p_workspace_id and status = 'active';
  if v_member.id is null then
    raise exception 'not an active member of this workspace' using errcode = 'DKN02';
  end if;
  select * into v_product from public.credit_products
   where id = p_product_id and workspace_id = p_workspace_id and active;
  if v_product.id is null then
    raise exception 'unknown or inactive carnet' using errcode = 'DKN02';
  end if;

  v_day := public.workspace_today(p_workspace_id);
  v_period := to_char(v_day, 'YYYY-MM');
  if public.workspace_charges_vat(p_workspace_id) then
    select coalesce(public.vat_rate_percent_at(v_product.vat_rate_id, v_day),
                    public.workspace_default_vat_percent(p_workspace_id, v_day))
      into v_vat;
  else
    v_vat := 0;
  end if;

  -- a carnet at 0.00 leaves no charge on the account
  if v_product.price_cents > 0 then
    -- a bill being made is waited for: this stands on it or on the next
    perform pg_advisory_xact_lock(hashtext(p_workspace_id::text));
    v_bill := public.member_open_charge_period(p_member_id, v_period);
    insert into public.ledger_entries
      (workspace_id, member_id, kind, category, amount_cents, description, period, vat_percent, occurred_on, text_facts)
    values (p_workspace_id, p_member_id, 'charge', 'package', v_product.price_cents,
            v_product.name, v_bill, v_vat,
            case when v_bill <> v_period then v_day end,
            case when v_bill <> v_period then public.charge_day_facts(v_product.name, v_day) end)
    returning id into v_ledger;
  end if;

  insert into public.member_credits
    (workspace_id, member_id, product_id, half_days, purchased_at, expires_at,
     source, price_cents, vat_rate_id, ledger_entry_id)
  values (p_workspace_id, p_member_id, v_product.id, v_product.half_days, public.business_now(p_workspace_id),
          case when v_product.validity_months is null then null
               else public.business_now(p_workspace_id) + make_interval(months => v_product.validity_months) end,
          'carnet', v_product.price_cents, v_product.vat_rate_id, v_ledger)
  returning id into v_credit;
  return v_credit;
end $function$;

-- restates 0095
CREATE OR REPLACE FUNCTION public.buy_package(p_workspace_id uuid, p_package_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_member public.members;
  v_pkg public.packages;
  v_day date;
  v_period text;
  v_ext_id uuid;
  v_vat numeric;
  v_bill text;
  v_unit int;
begin
  if auth.uid() is null then raise exception 'not authenticated' using errcode = 'DKN01'; end if;
  select * into v_member from public.members
    where workspace_id = p_workspace_id and user_id = auth.uid() and status = 'active';
  if v_member.id is null then raise exception 'not an active member' using errcode = 'DKN01'; end if;
  if coalesce(v_member.overage_policy, 'blocked') <> 'package' then
    raise exception 'member is not on the package plan' using errcode = 'DKN02';
  end if;

  select * into v_pkg from public.packages
    where id = p_package_id and workspace_id = p_workspace_id and active;
  if v_pkg.id is null then raise exception 'unknown or inactive package' using errcode = 'DKN02'; end if;

  -- #744 — the member's negotiated package price, the catalogue otherwise.
  v_unit := coalesce(public.negotiated_item_price(v_member.id, 'packages', v_pkg.id),
                     v_pkg.price_cents);
  v_day := public.workspace_today(p_workspace_id);
  v_period := to_char(v_day, 'YYYY-MM');

  if v_unit <= 0 then
    perform public.refuse('DKG11', '{"field": "price", "reason": "package_no_price"}'::jsonb,
                          'a package without a price is not bought');
  end if;
  insert into public.quota_extensions
    (workspace_id, member_id, period, half_days)
  values (p_workspace_id, v_member.id, v_period, v_pkg.days * 2)
  returning id into v_ext_id;

  if public.workspace_charges_vat(p_workspace_id) then
    select coalesce(
        public.vat_rate_percent_at(v_pkg.vat_rate_id, v_day),
        public.workspace_default_vat_percent(p_workspace_id, v_day))
      into v_vat;
  else
    v_vat := 0;
  end if;

  -- the half-days are of this month; what they cost goes onto the first bill that is still to come
  perform pg_advisory_xact_lock(hashtext(p_workspace_id::text));
  v_bill := public.member_open_charge_period(v_member.id, v_period);
  insert into public.ledger_entries
    (workspace_id, member_id, kind, category, amount_cents, description,
     period, vat_percent, occurred_on, text_facts)
  values (
    p_workspace_id, v_member.id, 'charge', 'package', v_unit,
    v_pkg.name || ' (' || v_pkg.days || 'd)', v_bill, v_vat,
    case when v_bill <> v_period then v_day end,
    case when v_bill <> v_period then public.charge_day_facts(v_pkg.name || ' (' || v_pkg.days || 'd)', v_day) end
  );

  return v_ext_id;
end;
$function$;

-- restates 0147
CREATE OR REPLACE FUNCTION public.apply_expense_repartition(p_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_r public.expense_repartitions; v_share jsonb; v_bill text;
begin
  select * into v_r from public.expense_repartitions where id = p_id for update;
  if v_r.id is null or v_r.applied_at is not null then return; end if;
  -- a bill being made is waited for: a share stands on it or on the next
  perform pg_advisory_xact_lock(hashtext(v_r.workspace_id::text));
  for v_share in select * from jsonb_array_elements(v_r.shares) loop
    -- a share that is given back is a credit on the account and needs no bill
    v_bill := case when v_r.amount_cents > 0 then public.member_open_charge_period((v_share->>'member_id')::uuid, v_r.period)
                   else v_r.period end;
    insert into public.ledger_entries
      (workspace_id, member_id, kind, category, amount_cents, description,
       period, event_id, vat_percent)
    values
      (v_r.workspace_id,
       (v_share->>'member_id')::uuid,
       case when v_r.amount_cents > 0 then 'charge' else 'credit' end,
       'adjustment',
       abs((v_share->>'amount_cents')::int),
       -- a shared cost has a month and no day
       v_r.title || case when v_bill <> v_r.period then ' · ' || v_r.period else '' end,
       v_bill,
       v_r.event_id,
       public.workspace_default_vat_percent(v_r.workspace_id));
  end loop;
  update public.expense_repartitions
     set applied_at = public.business_now(v_r.workspace_id), status = 'confirmed',
         decided_at = coalesce(decided_at, public.business_now(v_r.workspace_id))
   where id = p_id;
end;
$function$;

-- a room charge of a month that is billed: a rented place and a customer's booking have a bill of their own and keep their month
do $patch$
declare
  k record;
  v text;
begin
  for k in select * from (values
    (1, $o$    select * into v_open from public.reservation_charges c where c.id = v_open.id for update;$o$, $n$    -- the lock of a bill before the lock of the charge, in the order a bill takes them
    perform pg_advisory_xact_lock(hashtext(new.workspace_id::text));
    select * into v_open from public.reservation_charges c where c.id = v_open.id for update;$n$),
    (2, $o$  v_period := to_char(v_day, 'YYYY-MM');
$o$, $n$  v_period := to_char(v_day, 'YYYY-MM');
  if not new.rented then
    perform pg_advisory_xact_lock(hashtext(new.workspace_id::text));
    v_period := public.member_open_charge_period(new.member_id, v_period);
  end if;
$n$)
  ) as t(place, old_text, new_text) order by place loop
    v := pg_temp.anchor_replace(pg_get_functiondef('public.reservation_room_charge()'::regprocedure), k.old_text, k.new_text);
    if v is null then
      raise exception '1553: place % of reservation_room_charge is not there, or not once', k.place using errcode = 'P0001';
    end if;
    execute v;
  end loop;
end $patch$;

-- ── 4. a charge that was moved counts once ───────────────────────────────
-- The old entry and what took it back are left out together, wherever the month or the account is summed.
-- restates 1174
CREATE OR REPLACE FUNCTION public.payment_used_cents(p_ledger uuid)
 RETURNS bigint
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select case
           when exists (select 1 from public.counter_payment_reversals r where r.payment_ledger_id = p_ledger)
             or exists (select 1 from public.bank_line_payment_reversals b where b.payment_ledger_id = p_ledger)
             -- what took a charge out of a billed month pays nothing: the charge stands on the next bill
             or exists (select 1 from public.ledger_charge_moves c where c.reversal_ledger_id = p_ledger)
             then (select le.amount_cents from public.ledger_entries le where le.id = p_ledger)::bigint
           else (select coalesce(sum(amount_cents), 0)::bigint
                   from public.invoice_match_payments where payment_ledger_id = p_ledger)
         end;
$function$;

-- restates 1551: 1 of 385 lines change
CREATE OR REPLACE FUNCTION public.member_statement(p_member_id uuid, p_period text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_member public.members;
  v_caller_is_admin boolean;
  v_band public.fee_bands;
  v_tz text;
  v_open int[];
  v_period_start timestamptz;
  v_period_end timestamptz;
  v_month_first date;
  v_open_days int;
  v_pct int;
  v_included int;
  v_used int;
  v_base int := 0;
  v_overage int := 0;
  v_overage_rate int := 0;
  v_negotiated jsonb := '{}'::jsonb;
  v_discount numeric := 0;
  v_credits int;
  v_extra_half_days int := 0;
  v_supp_on boolean := false;
  v_supp_since timestamptz;
  v_supplement int := 0;
  -- #542: the same supplement broken down by VAT percent — accessories
  -- may carry different rates, and the invoice must tax each slice at
  -- its own rate.
  v_supp_by_rate jsonb := '[]'::jsonb;
  v_acc_default numeric;
  v_tax_point date;
  v_granted int := 0;
  v_cap int := 0;
  v_remaining int := 0;
  v_level_supplement int := 0;
  v_office_supplement int := 0;
  -- #desk (0059)
  v_desk_supplement int := 0;
  -- #446 working hours
  v_rules jsonb;
  v_gran text;
  v_half_minutes numeric;
  -- the first day that is counted by the time booked on it
  v_two_from date;
  -- #1154 — the month's counting reservations, fetched once.
  v_month public.reservations[];
begin
  select * into v_member from public.members where id = p_member_id;
  if v_member.id is null then raise exception 'unknown member' using errcode = 'DKN01'; end if;
  v_caller_is_admin := public.is_admin_of(v_member.workspace_id);
  if not public.may_view_member_finances(p_member_id) then
    raise exception 'not your statement' using errcode = 'DKN01';
  end if;

  select timezone,
         coalesce((select array_agg(x::int)
                     from jsonb_array_elements_text(booking_rules->'open_weekdays') x),
                  array[1,2,3,4,5]),
         public.feature_effective_in(feature_flags, 'accessorySupplements'),
         accessory_supplements_since,
         booking_rules, whole_day_counts_two_from
    into v_tz, v_open, v_supp_on, v_supp_since, v_rules, v_two_from
    from public.workspaces where id = v_member.workspace_id;
  -- #446: the half-day boundary and the hours-mode billing equivalents
  -- come from booking_rules; inconsistent values fall back to the
  -- defaults exactly like the client (WorkHours.fromRules).
  v_gran := v_rules->>'granularity';
  v_half_minutes := greatest(1, coalesce((v_rules->>'half_day_hours')::int, 4)) * 60.0;
  v_month_first := to_date(p_period || '-01', 'YYYY-MM-DD');

  -- #512 — a month fully before the membership begins owes NOTHING:
  -- no subscription, no entitlement. The workspace started when it
  -- started; earlier months must not read outstanding.
  if p_period < to_char(v_member.joined_at at time zone v_tz, 'YYYY-MM') then
    return jsonb_build_object(
      'period', p_period,
      'subscription_pct', coalesce(v_member.subscription_pct, 100),
      'fee_cents', 0, 'included_half_days', 0, 'open_days', 0,
      'used_half_days', 0, 'extra_half_days', 0, 'overage_cents', 0,
      'accessory_supplement_cents', 0, 'level_supplement_cents', 0,
      'office_supplement_cents', 0, 'desk_supplement_cents', 0,
      'credits_cents', 0, 'balance_cents', 0,
      'overage_policy', coalesce(v_member.overage_policy, 'blocked'),
      'overage_rate_cents', 0, 'granted_half_days', 0,
      'remaining_half_days', 0
    );
  end if;

  -- #3858: the share of the period
  v_pct := public.member_pct_in(v_member.id, v_month_first, coalesce(v_member.subscription_pct, 100));
  select * into v_band from public.fee_bands
    where workspace_id = v_member.workspace_id
      and from_pct < v_pct and v_pct <= to_pct;
  if v_band.id is not null then
    v_base := v_band.fee_cents;
    v_overage_rate := v_band.overage_fee_cents;
  end if;
  -- #739 — the member's own deal, when active for this month.
  declare
    v_neg public.price_negotiations;
    v_default_fee int := v_base;
    v_default_overage int := v_overage_rate;
  begin
    v_neg := public.member_deal_in(p_member_id, v_month_first);
    -- #5248: the deal is applied only while Price negotiations is on; off, it is reported, not applied
    v_negotiated := jsonb_build_object(
      'default_fee_cents', v_default_fee,
      'default_overage_fee_cents', v_default_overage,
      'fee_cents', v_neg.fee_cents,
      'overage_fee_cents', v_neg.overage_fee_cents,
      'discount_percent', v_neg.discount_percent,
      'valid_from', v_neg.valid_from,
      'active', v_neg.id is not null,
      'applied', v_neg.id is not null and public.feature_effective(v_member.workspace_id, 'priceNegotiations'));
    if (v_negotiated ->> 'applied')::boolean then
      if v_neg.fee_cents is not null then v_base := v_neg.fee_cents; end if;
      if v_neg.overage_fee_cents is not null then v_overage_rate := v_neg.overage_fee_cents; end if;
      v_discount := coalesce(v_neg.discount_percent, 0);
    end if;
  end;

  -- #5157: the open days and the units used, included and extended (granted) of the month come from one calculation,
  -- the one the booking guard and the shortfall read
  select q.period_start, q.period_end, q.open_days, q.included_units, q.used_units, q.extended_units
    into v_period_start, v_period_end, v_open_days, v_included, v_used, v_granted
    from public.member_month_units(p_member_id, p_period) q;
  -- #3858: the fee of the period
  if public.member_period_invoiced(v_member.id, v_month_first) then
    if (public.member_frozen_terms(v_member.id, v_month_first)).id is not null then
      v_base := (public.member_frozen_terms(v_member.id, v_month_first)).fee_cents;
    end if;
  elsif public.member_paused_on(v_member.id, v_month_first, v_member.status)
        -- nobody owes a fee for a month that began after they left
        or (v_member.status not in ('active', 'paused') and public.member_gone_in_month(v_member.id, v_month_first)) then
    v_base := 0;
  end if;

  select coalesce(array_agg(r), '{}') into v_month
    from public.reservations r
   where r.member_id = p_member_id
     and r.status in ('reserved','checked_in','completed')
     -- by halves a booking belongs to the months of its days, by the hour to the one it begins in
     and r.starts_at < v_period_end
     and (r.starts_at >= v_period_start or (v_gran is distinct from 'hours' and r.ends_at > v_period_start))
     -- #624: outside-only bookings may be free or exempt
     and public.reservation_counts_for_usage(r, v_rules, v_tz);

  -- #5157: v_used is member_month_units' (above)

  v_extra_half_days := public.member_units_charged(p_member_id, p_period,
    v_used - v_included - public.member_credit_uses_in_period(p_member_id, v_period_start, v_period_end));
  v_overage := v_extra_half_days * v_overage_rate;

  -- #5157: v_granted is member_month_units' extended units (above)
  v_cap := v_included + v_granted;
  v_remaining := greatest(0, v_cap - v_used);

  if v_supp_on and v_supp_since is not null then
    -- The workspace's day, the tax point create_invoice takes for the same period: on the database's day (UTC) a
    -- workspace far from UTC priced its accessories, near midnight, at another day's rate than its invoice's.
    v_tax_point := public.workspace_vat_tax_point(v_member.workspace_id, p_period);
    v_acc_default := public.workspace_default_vat_percent(v_member.workspace_id, v_tax_point);
    if v_gran = 'hours' then
      -- #446: half-day-equivalent units per seat and day. #542: seat
      -- totals split by each accessory's VAT percent (its own active
      -- rate, else the workspace default — the services resolution).
      select coalesce(jsonb_agg(jsonb_build_object(
               'percent', pr.percent, 'cents', pr.cents)
               order by pr.percent), '[]'::jsonb),
             coalesce(sum(pr.cents), 0)
      into v_supp_by_rate, v_supplement
      from (
        select rate.percent, sum(rate.unit_cents * hd.units)::int as cents
        from (
          select r.seat_id,
                 least(2, greatest(1, ceil(
                   sum(extract(epoch from (r.ends_at - r.starts_at)) / 60.0)
                     / v_half_minutes)::int)) as units
          from unnest(v_month) r
      where true
        and r.seat_id is not null
            and r.starts_at >= greatest(v_period_start, v_supp_since)
          group by r.seat_id,
                   date_trunc('day', r.starts_at at time zone v_tz)::date
        ) hd
        join (
          select sa.seat_id,
                 coalesce(public.vat_rate_percent_at(a.vat_rate_id, v_tax_point),
                          v_acc_default) as percent,
                 sum(a.supplement_cents)::int as unit_cents
          from public.seat_accessories sa
          join public.accessories a on a.id = sa.accessory_id
          where a.active and a.supplement_cents > 0
          group by sa.seat_id, 2
        ) rate on rate.seat_id = hd.seat_id
        group by rate.percent
      ) pr;
    else
      select coalesce(jsonb_agg(jsonb_build_object(
               'percent', pr.percent, 'cents', pr.cents)
               order by pr.percent), '[]'::jsonb),
             coalesce(sum(pr.cents), 0)
      into v_supp_by_rate, v_supplement
      from (
        select rate.percent, sum(rate.unit_cents * hd.units)::int as cents
        from (
          select r.seat_id, public.day_half_days(d.day, v_two_from, v_rules, min(d.begins), max(d.begins), max(d.ends), sum(d.ends - d.begins)) as units
          from unnest(v_month) r
          cross join lateral public.booking_days(r.starts_at, r.ends_at, v_tz, v_two_from) d
          where r.seat_id is not null
            and d.day >= v_month_first and d.day < v_month_first + make_interval(months => 1)
            and r.starts_at >= v_supp_since
          group by r.seat_id, d.day
        ) hd
        join (
          select sa.seat_id,
                 coalesce(public.vat_rate_percent_at(a.vat_rate_id, v_tax_point),
                          v_acc_default) as percent,
                 sum(a.supplement_cents)::int as unit_cents
          from public.seat_accessories sa
          join public.accessories a on a.id = sa.accessory_id
          where a.active and a.supplement_cents > 0
          group by sa.seat_id, 2
        ) rate on rate.seat_id = hd.seat_id
        group by rate.percent
      ) pr;
    end if;
  end if;

  if v_gran = 'hours' then
    select coalesce(sum(l.price_cents * hx.units), 0) into v_level_supplement
    from (
      select r.level_id,
             least(2, greatest(1, ceil(
               sum(extract(epoch from (r.ends_at - r.starts_at)) / 60.0)
                 / v_half_minutes)::int)) as units
      from unnest(v_month) r
      where true
        and r.level_id is not null
        and r.starts_at >= v_period_start
      group by r.level_id,
               date_trunc('day', r.starts_at at time zone v_tz)::date
    ) hx
    join public.levels l on l.id = hx.level_id;
  else
    select coalesce(sum(l.price_cents * lh.units), 0) into v_level_supplement
    from (
      select r.level_id, public.day_half_days(d.day, v_two_from, v_rules, min(d.begins), max(d.begins), max(d.ends), sum(d.ends - d.begins)) as units
      from unnest(v_month) r
      cross join lateral public.booking_days(r.starts_at, r.ends_at, v_tz, v_two_from) d
      where r.level_id is not null
        and d.day >= v_month_first and d.day < v_month_first + make_interval(months => 1)
      group by r.level_id, d.day
    ) lh
    join public.levels l on l.id = lh.level_id;
  end if;

  -- #office: price × distinct half-days per reserved office.
  if v_gran = 'hours' then
    select coalesce(sum(o.price_cents * hx.units), 0) into v_office_supplement
    from (
      select r.office_id,
             least(2, greatest(1, ceil(
               sum(extract(epoch from (r.ends_at - r.starts_at)) / 60.0)
                 / v_half_minutes)::int)) as units
      from unnest(v_month) r
      where true
        and r.office_id is not null
        and r.starts_at >= v_period_start
      group by r.office_id,
               date_trunc('day', r.starts_at at time zone v_tz)::date
    ) hx
    join public.offices o on o.id = hx.office_id;
  else
    select coalesce(sum(o.price_cents * oh.units), 0) into v_office_supplement
    from (
      select r.office_id, public.day_half_days(d.day, v_two_from, v_rules, min(d.begins), max(d.begins), max(d.ends), sum(d.ends - d.begins)) as units
      from unnest(v_month) r
      cross join lateral public.booking_days(r.starts_at, r.ends_at, v_tz, v_two_from) d
      where r.office_id is not null
        and d.day >= v_month_first and d.day < v_month_first + make_interval(months => 1)
      group by r.office_id, d.day
    ) oh
    join public.offices o on o.id = oh.office_id;
  end if;

  -- #desk: price × distinct half-days per reserved desk (0059).
  if v_gran = 'hours' then
    select coalesce(sum(d.price_cents * hx.units), 0) into v_desk_supplement
    from (
      select r.desk_id,
             least(2, greatest(1, ceil(
               sum(extract(epoch from (r.ends_at - r.starts_at)) / 60.0)
                 / v_half_minutes)::int)) as units
      from unnest(v_month) r
      where true
        and r.desk_id is not null
        and r.starts_at >= v_period_start
      group by r.desk_id,
               date_trunc('day', r.starts_at at time zone v_tz)::date
    ) hx
    join public.desks d on d.id = hx.desk_id;
  else
    select coalesce(sum(d.price_cents * dh.units), 0) into v_desk_supplement
    from (
      select r.desk_id, public.day_half_days(d.day, v_two_from, v_rules, min(d.begins), max(d.begins), max(d.ends), sum(d.ends - d.begins)) as units
      from unnest(v_month) r
      cross join lateral public.booking_days(r.starts_at, r.ends_at, v_tz, v_two_from) d
      where r.desk_id is not null
        and d.day >= v_month_first and d.day < v_month_first + make_interval(months => 1)
      group by r.desk_id, d.day
    ) dh
    join public.desks d on d.id = dh.desk_id;
  end if;

  -- #512 — a credit CONSUMED by an invoice match settled that invoice;
  -- it must not ALSO improve its declared month's balance. Charges and
  -- unconsumed credits stay.
  select coalesce(sum(case when kind = 'credit' then amount_cents - public.payment_used_cents(le.id) else -amount_cents end), 0)
  into v_credits
  from public.ledger_entries le
  where le.member_id = p_member_id and le.period = p_period
    and (le.kind <> 'credit' or le.amount_cents > public.payment_used_cents(le.id))
    and (le.kind <> 'charge' or public.ledger_charge_own_invoice(le.id) is null)
    and not exists (select 1 from public.ledger_charge_moves cm where cm.charge_id = le.id)
    and le.allocation_mode = 'legacy';

  if v_discount > 0 then
    -- by rate first: the invoice lines read the parts, and their sum is the supplement of the statement
    select coalesce(jsonb_agg(jsonb_build_object('percent', x.percent, 'cents', x.cents) order by x.o), '[]'::jsonb),
           coalesce(sum(x.cents), 0)
      into v_supp_by_rate, v_supplement
      from (select e.o, e.value -> 'percent' as percent,
                   round((e.value ->> 'cents')::int * (100 - v_discount) / 100)::int as cents
              from jsonb_array_elements(v_supp_by_rate) with ordinality e(value, o)) x;
    v_level_supplement := round(v_level_supplement * (100 - v_discount) / 100)::int;
    v_office_supplement := round(v_office_supplement * (100 - v_discount) / 100)::int;
    v_desk_supplement := round(v_desk_supplement * (100 - v_discount) / 100)::int;
  end if;
  return jsonb_build_object(
    'period', p_period,
    'subscription_pct', v_pct,
    'fee_cents', v_base,
    'included_half_days', v_included,
    'open_days', v_open_days,
    'used_half_days', v_used,
    'extra_half_days', v_extra_half_days,
    'overage_cents', v_overage,
    'accessory_supplement_cents', v_supplement,
    'accessory_supplement_by_rate', v_supp_by_rate,
    'level_supplement_cents', v_level_supplement,
    -- #office
    'office_supplement_cents', v_office_supplement,
    'desk_supplement_cents', v_desk_supplement,
    'credits_cents', v_credits,
    'balance_cents',
      v_credits - v_base - v_overage - v_supplement - v_level_supplement
        - v_office_supplement - v_desk_supplement,
    'discount_percent', v_discount,
    'negotiated', v_negotiated,
    'overage_policy', coalesce(v_member.overage_policy, 'blocked'),
    'overage_rate_cents', v_overage_rate,
    'granted_half_days', v_granted,
    'remaining_half_days', v_remaining
  );
end;
$function$;

do $patch$
declare
  k record;
  v text;
begin
  for k in select * from (values
    (1, $o$       and (le.kind <> 'charge' or public.ledger_charge_own_invoice(le.id) is null)
$o$, $n$       and (le.kind <> 'charge' or public.ledger_charge_own_invoice(le.id) is null)
       and not exists (select 1 from public.ledger_charge_moves cm where cm.charge_id = le.id)
$n$)
  ) as t(place, old_text, new_text) order by place loop
    v := pg_temp.anchor_replace(pg_get_functiondef('public.invoice_lines_for(uuid, text)'::regprocedure), k.old_text, k.new_text);
    if v is null then
      raise exception '1553: place % of invoice_lines_for is not there, or not once', k.place using errcode = 'P0001';
    end if;
    execute v;
  end loop;
end $patch$;

do $patch$
declare
  k record;
  v text;
begin
  for k in select * from (values
    (1, $o$       and le.kind = 'credit' and le.category in ('payment', 'adjustment')
       and le.created_at < p_cutoff
$o$, $n$       and le.kind = 'credit' and le.category in ('payment', 'adjustment')
       and le.created_at < p_cutoff
       and not exists (select 1 from public.ledger_charge_moves cm where cm.reversal_ledger_id = le.id)
$n$)
  ) as t(place, old_text, new_text) order by place loop
    v := pg_temp.anchor_replace(pg_get_functiondef('public.customer_statement_items_of(uuid, uuid[], timestamp with time zone)'::regprocedure), k.old_text, k.new_text);
    if v is null then
      raise exception '1553: place % of customer_statement_items_of is not there, or not once', k.place using errcode = 'P0001';
    end if;
    execute v;
  end loop;
end $patch$;

-- restates 1307: 1 of 140 lines change
CREATE OR REPLACE FUNCTION public.period_check_moves(p_workspace_id uuid, p_a timestamp with time zone, p_b timestamp with time zone)
 RETURNS TABLE(member_id uuid, currency text, kind text, item_id uuid, what text, amount_cents bigint)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with docs as materialized (
    select i.id, i.member_id, i.currency, i.total_cents::bigint as total, i.issued_at, i.voided_at, coalesce(i.kind, '') = 'settlement' as grouping,
           s.issued_at as grouped_at
      from public.invoices i left join public.invoices s on s.id = i.settled_by_invoice_id
     where i.workspace_id = p_workspace_id and i.total_cents <> 0
  ), money as materialized (
    select le.id, le.member_id, le.amount_cents::bigint as amount, le.created_at, le.period, le.allocation_mode, le.category
      from public.ledger_entries le
     where le.workspace_id = p_workspace_id and le.kind = 'credit' and le.category in ('payment', 'adjustment')
       and not exists (select 1 from public.ledger_charge_moves cm where cm.reversal_ledger_id = le.id)
  ), used as materialized (
    -- one use of a payment: taken from it at taken_at, paying the invoice from pays_at (null while it waits for approval,
    -- or was refused), given back at back_at
    select p.invoice_id, p.payment_ledger_id as money_id, p.amount_cents::bigint as amount, p.credit_ledger_id as kept_id, p.resolution,
           case when p.booked_at is not null then greatest(p.matched_at, (select y.created_at from money y where y.id = p.payment_ledger_id))
                else p.matched_at end as taken_at,
           case when e.status = 'pending' then null when p.booked_at is not null then p.matched_at else coalesce(e.decided_at, p.matched_at) end as pays_at, null::timestamptz as back_at
      from public.invoice_match_payments p left join public.events e on e.id = p.event_id
     where p.workspace_id = p_workspace_id
    union all
    -- undone from its bank line: the part is gone, its record tells when it was applied and when it was undone
    select u.invoice_id, u.payment_ledger_id, u.amount_cents, null, u.resolution, coalesce(e.created_at, u.matched_at),
           coalesce(e.decided_at, u.matched_at), coalesce(u.happened_at, u.created_datetime)
      from public.bank_line_unmatches u left join public.events e on e.id = u.original_event_id
     where u.workspace_id = p_workspace_id
    union all
    -- reversed at the till: the event of the reversal holds the amount of the part and names the event that applied it
    select r.invoice_id, r.payment_ledger_id, coalesce((v.payload ->> 'amount_cents')::bigint, r.amount_minor), null, v.payload ->> 'resolution',
           coalesce(e.created_at, m.created_at), coalesce(e.decided_at, m.created_at), r.reversed_at
      from public.counter_payment_reversals r
      join money m on m.id = r.payment_ledger_id
      join public.events v on v.id = r.reversal_event_id
      left join public.events e on e.id = (v.payload ->> 'original_event_id')::uuid
     where r.workspace_id = p_workspace_id
    union all
    -- refused: the payment was reserved until the decision and never paid the invoice
    select (e.payload ->> 'invoice_id')::uuid, (e.payload ->> 'payment_ledger_id')::uuid, (e.payload ->> 'paid_cents')::bigint, null, null,
           e.created_at, null, e.decided_at
      from public.events e
     where e.workspace_id = p_workspace_id and e.type = 'invoice_payment' and e.status not in ('pending', 'confirmed')
       and e.payload ->> 'payment_ledger_id' is not null and e.decided_at is not null
       and not exists (select 1 from public.invoice_match_payments p where p.event_id = e.id)
  ), backed as materialized (
    -- what is kept of a payment as a new credit does not pay the invoice
    select u.*, k.amount as kept, case when exists (select 1 from public.invoice_match_payments q
                                           where q.invoice_id = u.invoice_id and q.payment_ledger_id = u.money_id and q.booked_at is not null) then u.pays_at
                             when u.pays_at is not null then greatest(k.created_at, u.pays_at) end as kept_at
      from used u join money m on m.id = u.money_id left join money k on k.id = u.kept_id
  ), matches as (
    select m.invoice_id, d.total, m.paid_cents::bigint as paid, m.writeoff_at, m.resolution,
           case when e.status = 'pending' then null else coalesce(e.decided_at, m.matched_at) end as at,
           exists (select 1 from money y where y.id = coalesce(m.payment_ledger_id, m.credit_ledger_id)) as has_payment,
           exists (select 1 from public.invoice_match_payments p where p.invoice_id = m.invoice_id) as has_parts
      from public.invoice_matches m join docs d on d.id = m.invoice_id left join public.events e on e.id = m.event_id
     where m.workspace_id = p_workspace_id and m.status = 'confirmed'
  ), over as (
    -- More than the invoice asked for, accepted with a note: the invoice is paid, it does not turn negative. Only where
    -- a part says so, otherwise the excess is a mistake and must show.
    select d.id, x.at_a, x.at_b
      from docs d
      cross join lateral (
        select greatest(coalesce(sum(b.amount - coalesce(b.kept, 0)) filter (where b.pays_at < p_a and (b.back_at is null or b.back_at >= p_a)), 0) - d.total, 0) as at_a,
               greatest(coalesce(sum(b.amount - coalesce(b.kept, 0)) filter (where b.pays_at < p_b and (b.back_at is null or b.back_at >= p_b)), 0) - d.total, 0) as at_b
          from backed b where b.invoice_id = d.id) x
     where d.total > 0 and d.id in (select b.invoice_id from backed b where b.resolution = 'over_forced')
  ), used_up as (
    -- the part of a credit note its written-off invoice used up; a credit note cancelled or grouped later gives it back
    select d.id, greatest(d.issued_at, m.writeoff_at) as at, case when d.voided_at is not null then 'voided' else 'grouped' end as gone,
           coalesce(d.voided_at, d.grouped_at) as gone_at,
           public.credit_note_used_up_cents(d.id, coalesce(d.voided_at, d.grouped_at, 'infinity')) as cents
      from docs d join public.invoices c on c.id = d.id join matches m on m.invoice_id = c.credit_of_invoice_id
     where d.total < 0 and m.writeoff_at is not null
  ), on_docs (id, what, at, amount) as (
    -- a grouping replaces its invoices by one of the same amount: both sides are 'grouped' and add up to nothing
    select d.id, case when d.grouping then 'grouped' when d.total < 0 then 'credited' else 'invoiced' end, d.issued_at, d.total from docs d
    union all select d.id, case when d.grouping then 'grouped' else 'voided' end, d.voided_at, -d.total from docs d
    union all select d.id, 'grouped', d.grouped_at, -d.total from docs d
    union all select b.invoice_id, 'paid', b.pays_at, -b.amount from backed b
    union all select b.invoice_id, 'paid', b.kept_at, b.kept from backed b
    union all select b.invoice_id, 'reopened', b.back_at, b.amount from backed b where b.pays_at is not null
    -- a match older than its parts says itself what was paid, and named the payment as its credit
    union all select m.invoice_id, 'paid', m.at, -least(m.paid, m.total) from matches m where m.total > 0 and not m.has_parts and m.has_payment
    union all select m.invoice_id, 'written_off', m.writeoff_at, -greatest(m.total - m.paid, 0) from matches m where m.total > 0
    union all select u.id, 'written_off', u.at, u.cents from used_up u
    union all select u.id, u.gone, u.gone_at, -u.cents from used_up u
    -- a credit note is used up by what was paid back on it; one settled in another way is used up whole
    union all select m.invoice_id, 'refunded', m.at, -m.total from matches m where m.total < 0 and m.resolution <> 'refunded'
    union all select r.invoice_id, 'refunded', coalesce(e.decided_at, r.paid_at), least(r.amount_cents, -d.total)
                from public.credit_note_refunds r join docs d on d.id = r.invoice_id left join public.events e on e.id = r.event_id
               where r.workspace_id = p_workspace_id and r.status = 'confirmed' and d.total < 0
                 and exists (select 1 from public.ledger_entries l where l.id = r.ledger_id)
  ), rests as (
    -- What is left of a customer's money at both instants, and whether it left the account as a whole by then: moved to
    -- another customer, reversed, or deducted on an invoice of its period (as payments were before they were assigned).
    select m.*, r.rest_a, r.rest_b, g.gone_at, g.what, coalesce(g.gone_at < p_a, false) or coalesce(x.at_a, false) as gone_a,
           coalesce(g.gone_at < p_b, false) or coalesce(x.at_b, false) as gone_b
      from money m
      cross join lateral (
        select m.amount - coalesce(sum(b.amount) filter (where b.taken_at < p_a and (b.back_at is null or b.back_at >= p_a)), 0) as rest_a,
               m.amount - coalesce(sum(b.amount) filter (where b.taken_at < p_b and (b.back_at is null or b.back_at >= p_b)), 0) as rest_b
          from backed b where b.money_id = m.id) r
      left join lateral (
        select y.at as gone_at, y.what from (
          select c.moved_at as at, 'moved' as what from public.ledger_credit_moves c where m.id in (c.from_credit_id, c.reversal_ledger_id)
          union all select c.reversed_at, 'reversed' from public.counter_payment_reversals c where c.payment_ledger_id = m.id
          union all select coalesce(c.happened_at, c.created_datetime), 'reversed' from public.bank_line_payment_reversals c where c.payment_ledger_id = m.id) y
         order by y.at limit 1) g on true
      left join lateral (
        select bool_or(i.issued_at < p_a and (i.voided_at is null or i.voided_at >= p_a)) as at_a,
               bool_or(i.issued_at < p_b and (i.voided_at is null or i.voided_at >= p_b)) as at_b
          from public.invoices i
         where m.allocation_mode = 'legacy' and i.workspace_id = p_workspace_id and i.member_id = m.member_id and i.period = m.period
           and i.issued_at > m.created_at) x on true
     where m.created_at < p_b
  ), on_money (id, what, at, amount) as (
    select m.id, case when m.id in (select b.kept_id from backed b)
                        or exists (select 1 from public.credit_note_refunds r where r.ledger_id = m.id and r.way = 'credit') then 'credited' else 'received' end, m.created_at, m.amount from money m
    union all select b.money_id, 'applied', b.taken_at, -b.amount from backed b
    union all select b.money_id, 'freed', b.back_at, b.amount from backed b
  )
  select d.member_id, d.currency, 'invoice', d.id, o.what, o.amount
    from on_docs o join docs d on d.id = o.id where o.at >= p_a and o.at < p_b and o.amount <> 0
  union all
  select d.member_id, d.currency, 'invoice', d.id, 'overpaid', o.at_b - o.at_a from over o join docs d on d.id = o.id where o.at_b <> o.at_a
  union all
  select m.member_id, w.currency_code, 'credit', m.id, o.what, o.amount
    from on_money o join money m on m.id = o.id join public.workspaces w on w.id = p_workspace_id
   where o.at >= p_a and o.at < p_b and o.amount <> 0
  union all
  select r.member_id, w.currency_code, 'credit', r.id, coalesce(r.what, 'deducted'),
         case when r.gone_a and r.created_at < p_a then r.rest_a else 0 end - case when r.gone_b then r.rest_b else 0 end
    from rests r join public.workspaces w on w.id = p_workspace_id
   where case when r.gone_a and r.created_at < p_a then r.rest_a else 0 end <> case when r.gone_b then r.rest_b else 0 end;
$function$;

do $patch$
declare
  k record;
  v text;
begin
  for k in select * from (values
    (1, $o$            join public.ledger_entries le on le.event_id = e.id and le.kind = 'charge'
$o$, $n$            join public.ledger_entries le on le.event_id = e.id and le.kind = 'charge'
             and not exists (select 1 from public.ledger_charge_moves cm where cm.charge_id = le.id)
$n$)
  ) as t(place, old_text, new_text) order by place loop
    v := pg_temp.anchor_replace(pg_get_functiondef('public.kpi_item_margins(uuid, text, text)'::regprocedure), k.old_text, k.new_text);
    if v is null then
      raise exception '1553: place % of kpi_item_margins is not there, or not once', k.place using errcode = 'P0001';
    end if;
    execute v;
  end loop;
end $patch$;

-- the kept commands learn this one, whatever else they list by now
do $commands$
declare
  v_def text := (select pg_get_constraintdef(c.oid) from pg_constraint c
                  where c.conrelid = 'public.command_request'::regclass and c.conname = 'command_request_command_check');
  v_new text := regexp_replace(v_def, $p$'project_create'(::text)?$p$, $n$'project_create'\1, 'charges_to_next_bill'\1$n$);
begin
  if v_new is null or v_new = v_def then
    raise exception '1553: the list of the kept commands is not found' using errcode = 'P0001';
  end if;
  alter table public.command_request drop constraint command_request_command_check;
  execute 'alter table public.command_request add constraint command_request_command_check ' || v_new;
end
$commands$;

-- ── 5. the list and its action ───────────────────────────────────────────
-- The accepted charges of a business that stand on no bill although their month is billed, or that no bill will come for.
-- How a bill says what it took: it has no list of entries. It took what was booked before it was issued, each as a line of the same kind with
-- the same words. So a charge booked after every bill of its month is surely on none (ready). One booked before is on the bill when the bill has as
-- many such lines as there were such charges; where it has fewer, the later ones are to be checked by a person (check).
-- left: the person gets no bill for a later month. closed: the books of that day are closed.
create function public.charges_without_bill(p_workspace_id uuid)
returns table(charge_id uuid, member_id uuid, day date, what text, amount_cents integer, period text, to_period text, state text)
language sql stable security definer set search_path = public as $fn$
  with charges as (
    select le.*, m.status as member_status, coalesce(le.occurred_on, public.book_local_day(le.workspace_id, le.created_at)) as day_of,
           b.id as bill_id, b.issued_at, b.lines
      from public.ledger_entries le
      join public.members m on m.id = le.member_id
      -- one bill with the use of a month at a time: the one that stands
      left join lateral (select i.id, i.issued_at, i.lines from public.invoices i
                          where i.member_id = le.member_id and i.period = le.period and i.kind in ('usage', 'full') and i.voided_at is null
                          order by i.issued_at desc, i.id limit 1) b on true
     where le.workspace_id = p_workspace_id and le.kind = 'charge' and le.category in ('service', 'package', 'adjustment')
       and le.amount_cents > 0
       and not exists (select 1 from public.ledger_charge_moves cm where cm.charge_id = le.id)
       and not exists (select 1 from public.ledger_credit_moves mv where mv.reversal_ledger_id = le.id)
       -- a rental that was cancelled, that has its own bill, or that gets one of its own
       and not exists (select 1 from public.reservation_charges rc
                        where rc.ledger_charge_id = le.id
                          and (rc.reversed_at is not null or rc.invoice_id is not null or public.reservation_charge_by_itself(rc)))
  ), judged as (
    select c.*, case when c.bill_id is null then 'none' when c.issued_at < c.created_at then 'after' else 'before' end as booked,
           row_number() over (partition by c.member_id, c.period, c.category, c.description, c.issued_at < c.created_at order by c.created_at, c.id) as nth
      from charges c
  ), loose as (
    select j.*, public.member_open_charge_period(j.member_id,
                  greatest(j.period, to_char(public.workspace_today(p_workspace_id), 'YYYY-MM'))) as next_period
      from judged j
     where j.booked = 'after'
        or j.booked = 'before' and j.nth > (select count(*) from jsonb_array_elements(j.lines) l
                                             where l ->> 'kind' = j.category and l ->> 'label' = j.description)
        or j.booked = 'none' and j.member_status = 'exited' and not public.member_billable_in(j.member_id, j.period, 'usage')
  )
  select l.id, l.member_id, l.day_of, l.description, l.amount_cents, l.period, l.next_period,
         -- somebody without a later bill keeps the month asked for, and that one may have its bill already
         case when not public.member_billable_in(l.member_id, l.next_period, 'usage')
                or exists (select 1 from public.invoices i where i.member_id = l.member_id and i.period = l.next_period
                              and i.kind in ('usage', 'full') and i.voided_at is null) then 'left'
              when public.book_period_closed(p_workspace_id, l.day_of) then 'closed'
              when l.booked = 'after' then 'ready' else 'check' end
    from loose l
$fn$;
revoke execute on function public.charges_without_bill(uuid) from public, anon, authenticated;

-- The list for whoever may issue bills, oldest day first.
create function public.charges_without_bill_v1(p_workspace_id uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
begin
  if auth.uid() is null or not public.has_permission(p_workspace_id, 'issueInvoices') then
    raise exception 'only someone who issues bills reads what stands on none' using errcode = 'DKN01';
  end if;
  return jsonb_build_object('charges', coalesce((
    select jsonb_agg(jsonb_build_object('charge_id', c.charge_id, 'member_id', c.member_id,
             'member', coalesce(nullif(public.billing_party_display_name(c.member_id), ''),
                                (select public.session_person_name(m) from public.members m where m.id = c.member_id), ''),
             'day', c.day, 'what', c.what, 'amount_cents', c.amount_cents,
             'period', c.period, 'to_period', c.to_period, 'state', c.state) order by c.day, c.charge_id)
      from public.charges_without_bill(p_workspace_id) c), '[]'::jsonb));
end
$fn$;
revoke execute on function public.charges_without_bill_v1(uuid) from public, anon;
grant execute on function public.charges_without_bill_v1(uuid) to authenticated;

-- Puts the named charges of the list onto the next bill of their person. What is no longer in the list, or cannot go onto a bill, stays as it is
-- and is counted as stayed; so the same action twice moves a charge once.
create function public.charges_to_next_bill_v1(p_workspace_id uuid, p_request_id uuid, p_charge_ids uuid[])
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_me uuid;
  v_done jsonb;
  c record;
  le public.ledger_entries;
  v_facts jsonb;
  v_back uuid;
  v_new uuid;
  v_moved integer := 0;
begin
  perform public.mcp_require_native();
  select m.id into v_me from public.members m where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active';
  if v_me is null or not public.has_permission(p_workspace_id, 'issueInvoices') then
    raise exception 'only someone who issues bills puts a charge onto the next one' using errcode = 'DKN01';
  end if;
  if coalesce(cardinality(p_charge_ids), 0) not between 1 and 1000 then
    raise exception 'name the charges to move' using errcode = 'DKN02';
  end if;
  v_done := public.command_request_begin(p_workspace_id, p_request_id, 'charges_to_next_bill',
    md5(jsonb_build_array(auth.uid(), p_charge_ids)::text));
  if v_done is not null then return v_done; end if;
  -- no bill is made, and nobody else moves a charge, while this one looks
  perform pg_advisory_xact_lock(hashtext(p_workspace_id::text));
  for c in select x.* from public.charges_without_bill(p_workspace_id) x
            where x.charge_id = any (p_charge_ids) and x.state in ('ready', 'check') order by x.day, x.charge_id loop
    select * into le from public.ledger_entries where id = c.charge_id;
    v_facts := coalesce(le.text_facts, public.charge_day_facts(le.description, c.day));
    insert into public.ledger_entries
      (workspace_id, member_id, kind, category, amount_cents, description, period, occurred_on, vat_percent, text_facts)
    values (le.workspace_id, le.member_id, 'credit', 'adjustment', le.amount_cents, 'Cancelled: ' || le.description, le.period, c.day, le.vat_percent,
            jsonb_build_object('kind', 'cancelled', 'version', 1, 'values', jsonb_build_object('of', v_facts)))
    returning id into v_back;
    insert into public.ledger_entries
      (workspace_id, member_id, kind, category, amount_cents, description, period, event_id, occurred_on, vat_percent, text_facts)
    values (le.workspace_id, le.member_id, 'charge', le.category, le.amount_cents, le.description, c.to_period, le.event_id, c.day,
            -- an entry without a rate would take the one of the new month
            coalesce(le.vat_percent, public.workspace_default_vat_percent(p_workspace_id, public.workspace_vat_tax_point(p_workspace_id, le.period))),
            v_facts)
    returning id into v_new;
    insert into public.ledger_charge_moves
      (workspace_id, member_id, charge_id, reversal_ledger_id, to_charge_id, from_period, to_period, actor_member_id, moved_at)
    values (p_workspace_id, le.member_id, le.id, v_back, v_new, le.period, c.to_period, v_me, public.business_now(p_workspace_id));
    -- and the request it came from says the month that bills it
    update public.events set payload = payload || jsonb_build_object('period', c.to_period, 'wanted_period', le.period, 'day', c.day)
     where id = le.event_id and type = 'service_charge';
    -- the booking of a room names the entry that is billed
    update public.reservation_charges set ledger_charge_id = v_new, period = c.to_period where ledger_charge_id = le.id;
    v_moved := v_moved + 1;
  end loop;
  return public.command_request_end(p_workspace_id, p_request_id,
    jsonb_build_object('moved', v_moved, 'stayed', (select count(distinct x) from unnest(p_charge_ids) x) - v_moved));
end
$fn$;
revoke execute on function public.charges_to_next_bill_v1(uuid, uuid, uuid[]) from public, anon;
grant execute on function public.charges_to_next_bill_v1(uuid, uuid, uuid[]) to authenticated;

-- ── 6. what the form says beforehand ─────────────────────────────────────
-- The month asked for, and the month whose bill will take a charge of it; for whoever may record a service for this person.
create function public.member_charge_month_v1(p_workspace_id uuid, p_member_id uuid, p_period text)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_actor public.members;
begin
  select * into v_actor from public.members where workspace_id = p_workspace_id and user_id = auth.uid() and status = 'active';
  if v_actor.id is null or not exists (select 1 from public.members m where m.id = p_member_id and m.workspace_id = p_workspace_id)
     or (v_actor.id <> p_member_id and not (v_actor.is_admin or v_actor.is_owner or public.has_permission(p_workspace_id, 'manageServices'))) then
    raise exception 'not allowed to record a service for this person' using errcode = 'DKN01';
  end if;
  if p_period is null or p_period !~ '^[0-9]{4}-(0[1-9]|1[0-2])$' then
    raise exception 'period must be a month YYYY-MM' using errcode = 'DKN02';
  end if;
  return jsonb_build_object('period', p_period, 'bill_period', public.member_open_charge_period(p_member_id, p_period));
end
$fn$;
revoke execute on function public.member_charge_month_v1(uuid, uuid, text) from public, anon;
grant execute on function public.member_charge_month_v1(uuid, uuid, text) to authenticated;

-- ── 7. what is still to pay, apart from what is paid ─────────────────────
-- What is left to pay of one purchase, as the bill itself says it, and once nothing is left the day that settled it: the last payment, offset or
-- credit note that still stands, or the invoice that carried the claim. Null while something is left.
create function public.purchase_obligation_standing(p_ob public.purchase_obligations)
returns table (left_cents bigint, settled_on date) language plpgsql stable security definer set search_path = public as $$
declare
  v_inv jsonb := public.purchase_obligation_invoice(p_ob);
begin
  if v_inv is null then
    select p_ob.amount_cents - coalesce(sum(a.amount_cents), 0) into left_cents
      from public.purchase_settlement_allocations a
     where a.workspace_id = p_ob.workspace_id and a.obligation_id = p_ob.id;
  else
    left_cents := 0;
  end if;
  if left_cents = 0 then
    -- the day of each part is the one its bill shows
    select greatest(max(coalesce(p.reported_paid_on, (coalesce(a.happened_at, a.created_datetime) at time zone 'UTC')::date)),
                    ((v_inv ->> 'issued_at')::timestamptz at time zone public.workspace_zone(p_ob.workspace_id))::date)
      into settled_on
      from public.purchase_settlement_allocations a
      left join public.outgoing_payments p on p.workspace_id = a.workspace_id and p.id = a.payment_id
     where a.workspace_id = p_ob.workspace_id and a.obligation_id = p_ob.id and a.amount_cents > 0
       and not exists (select 1 from public.purchase_settlement_allocations r where r.original_allocation_id = a.id);
  end if;
  return next;
end;
$$;
revoke execute on function public.purchase_obligation_standing(public.purchase_obligations) from public, anon, authenticated;

-- One of the two lists of what the space owes for its purchases, for whom purchase_payables_page_v1 answers, which stays as it is for released
-- apps. open: the oldest due date first, those without one after them. paid: the last paid first, each with its day. A held purchase is open: it
-- is owed, only not payable yet. A cancelled one is in neither. The cursor holds the three values the list is sorted by, so what is paid between
-- two pages moves no other row. The open list also says what all of them together leave, each kind of creditor and each currency apart.
create function public.purchase_payables_page_v2(
  p_workspace_id uuid, p_list text default 'open', p_creditor_kind text default null, p_supplier_id uuid default null, p_limit integer default 50,
  p_after_day date default null, p_after_created timestamptz default null, p_after_id uuid default null)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  v_wide boolean;
  v_me uuid;
  v_paid boolean := p_list = 'paid';
  v_limit int := least(greatest(coalesce(p_limit, 50), 1), 200);
  v_rows jsonb;
  v_next jsonb;
  v_totals jsonb;
begin
  if p_list is null or p_list not in ('open', 'paid') then
    raise exception 'unknown list' using errcode = 'DKN02', detail = 'list';
  end if;
  if p_creditor_kind is not null and p_creditor_kind not in ('member', 'supplier') then
    raise exception 'unknown creditor kind' using errcode = 'DKN02', detail = 'creditor_kind';
  end if;
  if (p_after_created is null) <> (p_after_id is null) or (p_after_day is not null and p_after_id is null) then
    raise exception 'a cursor names its moment and its id' using errcode = 'DKN02', detail = 'cursor';
  end if;
  v_wide := public.has_permission(p_workspace_id, 'viewFinances')
         or public.has_permission(p_workspace_id, 'managePurchases');
  select m.id into v_me from public.members m
   where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active';
  if v_wide is not true and v_me is null then
    raise exception 'unknown workspace' using errcode = 'DKN02', detail = 'workspace';
  end if;
  with owed as materialized (
    select o.id, o.creditor_kind, o.currency, o.state, s.left_cents,
           o.created_datetime as c, -- real time: the order among equal days and the mark of a page, never shown
           case when v_paid then s.settled_on else o.due_on end as day
      from public.purchase_obligations o
      cross join lateral public.purchase_obligation_standing(o) s
     where o.workspace_id = p_workspace_id
       and (v_wide or o.creditor_member_id = v_me)
       and (p_creditor_kind is null or o.creditor_kind = p_creditor_kind)
       and (p_supplier_id is null or o.creditor_supplier_id = p_supplier_id)
       and o.state <> 'cancelled'
       and (s.left_cents is not distinct from 0) = v_paid
  ), page as (
    select w.*, row_number() over (order by
             case when not v_paid then w.day end asc nulls last, case when v_paid then w.day end desc nulls last,
             case when not v_paid then w.c end asc, case when v_paid then w.c end desc,
             case when not v_paid then w.id end asc, case when v_paid then w.id end desc) as rn
      from owed w
     where p_after_id is null
        or (p_after_day is not null and w.day is null)
        or (w.day is not distinct from p_after_day and case when v_paid then (w.c, w.id) < (p_after_created, p_after_id) else (w.c, w.id) > (p_after_created, p_after_id) end)
        or (case when v_paid then w.day < p_after_day else w.day > p_after_day end)
  ), shown as (
    select g.rn, g.day, g.c, g.id, jsonb_build_object(
             'obligation', public.purchase_obligation_json(o),
             'paid_on', case when v_paid then g.day end,
             'purchase', jsonb_build_object(
               'kind', d.kind, 'state', d.state, 'category', d.category,
               'original_reference', d.original_reference, 'received_on', d.received_on,
               'legacy', d.legacy_qualification <> 'none')) as j
      from page g
      join public.purchase_obligations o on o.id = g.id
      join public.purchase_documents d on d.workspace_id = o.workspace_id and d.id = o.purchase_id
     where g.rn <= v_limit
  )
  select coalesce((select jsonb_agg(j order by rn) from shown), '[]'::jsonb),
         (select jsonb_build_object('day', s.day, 'created', s.c, 'id', s.id) from shown s
           where s.rn = v_limit and exists (select 1 from page g where g.rn > v_limit)),
         case when not v_paid then coalesce((
           select jsonb_agg(jsonb_build_object('creditor_kind', t.creditor_kind, 'currency', t.currency, 'count', t.n,
                    'remaining_cents', t.remaining, 'held_cents', t.held) order by t.creditor_kind collate "C", t.currency collate "C")
             -- a sum with an unknown part is unknown, not the sum of the rest
             from (select w.creditor_kind, w.currency, count(*) as n,
                          case when count(*) = count(w.left_cents) then sum(w.left_cents) end as remaining,
                          case when count(*) = count(w.left_cents) then coalesce(sum(w.left_cents) filter (where w.state = 'held'), 0) end as held
                     from owed w group by w.creditor_kind, w.currency) t), '[]'::jsonb) end
    into v_rows, v_next, v_totals;
  return jsonb_build_object('rows', v_rows, 'next', v_next, 'totals', v_totals);
end;
$$;
revoke execute on function public.purchase_payables_page_v2(uuid, text, text, uuid, integer, date, timestamptz, uuid) from public, anon;
grant execute on function public.purchase_payables_page_v2(uuid, text, text, uuid, integer, date, timestamptz, uuid) to authenticated;

-- the rights of the functions stated again above, as they were
revoke execute on function public.event_ledger_entry(public.events) from public, anon, authenticated;
revoke execute on function public.record_service_charge(uuid, uuid, uuid, integer, text) from public, anon;
revoke execute on function public.sell_credit(uuid, uuid, uuid) from public, anon;
revoke execute on function public.buy_package(uuid, uuid) from public, anon;
revoke execute on function public.apply_expense_repartition(uuid) from public, anon, authenticated;
revoke execute on function public.payment_used_cents(uuid) from public, anon;
revoke execute on function public.member_statement(uuid, text) from public, anon;
revoke execute on function public.period_check_moves(uuid, timestamptz, timestamptz) from public, anon, authenticated;

select public.set_deskilo_schema_version(1553);
