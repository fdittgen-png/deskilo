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
    select (m.first + interval '1 month')::date from months m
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
    raise exception 'only someone who issues invoices sells a carnet';
  end if;
  if not public.feature_effective(p_workspace_id, 'placeBooking') then
    raise exception 'place booking is off in this workspace' using errcode = '55000';
  end if;
  if not public.feature_effective(p_workspace_id, 'carnets') then
    raise exception 'carnets are off in this workspace';
  end if;
  select * into v_member from public.members
   where id = p_member_id and workspace_id = p_workspace_id and status = 'active';
  if v_member.id is null then
    raise exception 'not an active member of this workspace';
  end if;
  select * into v_product from public.credit_products
   where id = p_product_id and workspace_id = p_workspace_id and active;
  if v_product.id is null then
    raise exception 'unknown or inactive carnet';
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
  if auth.uid() is null then raise exception 'not authenticated'; end if;
  select * into v_member from public.members
    where workspace_id = p_workspace_id and user_id = auth.uid() and status = 'active';
  if v_member.id is null then raise exception 'not an active member'; end if;
  if coalesce(v_member.overage_policy, 'blocked') <> 'package' then
    raise exception 'member is not on the package plan';
  end if;

  select * into v_pkg from public.packages
    where id = p_package_id and workspace_id = p_workspace_id and active;
  if v_pkg.id is null then raise exception 'unknown or inactive package'; end if;

  -- #744 — the member's negotiated package price, the catalogue otherwise.
  v_unit := coalesce(public.negotiated_item_price(v_member.id, 'packages', v_pkg.id),
                     v_pkg.price_cents);
  v_day := public.workspace_today(p_workspace_id);
  v_period := to_char(v_day, 'YYYY-MM');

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
      raise exception '1550: place % of reservation_room_charge is not there, or not once', k.place using errcode = 'P0001';
    end if;
    execute v;
  end loop;
end $patch$;

-- ── 4. a charge that was moved counts once ───────────────────────────────
-- The old entry and what took it back are left out together, wherever the month or the account is summed.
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

do $patch$
declare
  k record;
  v text;
begin
  for k in select * from (values
    (1, $o$    and (le.kind <> 'charge' or public.ledger_charge_own_invoice(le.id) is null)
$o$, $n$    and (le.kind <> 'charge' or public.ledger_charge_own_invoice(le.id) is null)
    and not exists (select 1 from public.ledger_charge_moves cm where cm.charge_id = le.id)
$n$)
  ) as t(place, old_text, new_text) order by place loop
    v := pg_temp.anchor_replace(pg_get_functiondef('public.member_statement(uuid, text)'::regprocedure), k.old_text, k.new_text);
    if v is null then
      raise exception '1550: place % of member_statement is not there, or not once', k.place using errcode = 'P0001';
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
    (1, $o$       and (le.kind <> 'charge' or public.ledger_charge_own_invoice(le.id) is null)
$o$, $n$       and (le.kind <> 'charge' or public.ledger_charge_own_invoice(le.id) is null)
       and not exists (select 1 from public.ledger_charge_moves cm where cm.charge_id = le.id)
$n$)
  ) as t(place, old_text, new_text) order by place loop
    v := pg_temp.anchor_replace(pg_get_functiondef('public.invoice_lines_for(uuid, text)'::regprocedure), k.old_text, k.new_text);
    if v is null then
      raise exception '1550: place % of invoice_lines_for is not there, or not once', k.place using errcode = 'P0001';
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
      raise exception '1550: place % of customer_statement_items_of is not there, or not once', k.place using errcode = 'P0001';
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
    (1, $o$     where le.workspace_id = p_workspace_id and le.kind = 'credit' and le.category in ('payment', 'adjustment')
$o$, $n$     where le.workspace_id = p_workspace_id and le.kind = 'credit' and le.category in ('payment', 'adjustment')
       and not exists (select 1 from public.ledger_charge_moves cm where cm.reversal_ledger_id = le.id)
$n$)
  ) as t(place, old_text, new_text) order by place loop
    v := pg_temp.anchor_replace(pg_get_functiondef('public.period_check_moves(uuid, timestamp with time zone, timestamp with time zone)'::regprocedure), k.old_text, k.new_text);
    if v is null then
      raise exception '1550: place % of period_check_moves is not there, or not once', k.place using errcode = 'P0001';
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
    (1, $o$            join public.ledger_entries le on le.event_id = e.id and le.kind = 'charge'
$o$, $n$            join public.ledger_entries le on le.event_id = e.id and le.kind = 'charge'
             and not exists (select 1 from public.ledger_charge_moves cm where cm.charge_id = le.id)
$n$)
  ) as t(place, old_text, new_text) order by place loop
    v := pg_temp.anchor_replace(pg_get_functiondef('public.kpi_item_margins(uuid, text, text)'::regprocedure), k.old_text, k.new_text);
    if v is null then
      raise exception '1550: place % of kpi_item_margins is not there, or not once', k.place using errcode = 'P0001';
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
    raise exception '1550: the list of the kept commands is not found' using errcode = 'P0001';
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

select public.set_deskilo_schema_version(1550);
