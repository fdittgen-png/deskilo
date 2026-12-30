-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: transforming
-- apps: additive
-- (no key is added or renamed: paid_cents of a service stays what was paid of its invoice, and is right for one in a collective invoice)
--
-- A customer pays several invoices with one collective invoice. A pass, the deposit of an appointment, a bought place in a class, the
-- work of a service and the VAT rate of a deposit asked only the payments of their own invoice, which never gets any once it was taken
-- into another one. They now ask one answer, and money that comes, goes or is given up on the collective invoice asks for each invoice
-- in it. An invoice paid alone is answered as before.

create or replace function pg_temp.patch(p_function text, p_pairs text[]) returns void language plpgsql as $fn$
declare
  v text := pg_get_functiondef(p_function::regprocedure);
begin
  for i in 1 .. array_length(p_pairs, 1) loop
    if (length(v) - length(replace(v, p_pairs[i][1], ''))) <> length(p_pairs[i][1]) then
      raise exception '%: anchor % is not there exactly once', p_function, i using errcode = 'DK409';
    end if;
    v := replace(v, p_pairs[i][1], p_pairs[i][2]);
  end loop;
  execute v;
end
$fn$;

-- ── 1. the one answer ────────────────────────────────────────────────────
-- Where payments are approved, making a collective invoice asks for a yes too. One that owes nothing, an invoice with its credit, is
-- settled by that yes alone: until it comes, and after a no, the state is unpaid, a word every app reads. With a total above 0 the
-- confirmed payment decides, as for every invoice.
select pg_temp.patch('public.invoice_standing(uuid)', array[
  array[$a$select c.id, c.number, c.member_id, c.voided_at is not null as voided, w.step > 0 as other,$a$,
        $n$select c.id, c.number, c.member_id, c.voided_at is not null as voided, w.step > 0 as other,
           c.kind = 'settlement' and c.total_cents <= 0 and exists (
             select 1 from public.events e where e.workspace_id = c.workspace_id and e.type = 'invoice_payment'
                and e.payload ->> 'kind' = 'settlement' and e.payload ->> 'invoice_id' = c.id::text and e.status in ('pending', 'rejected')) as unapproved,$n$],
  array[$a$when c.open > 0 then case when c.paid > 0 then 'partly' else 'unpaid' end$a$,
        $n$when c.open > 0 then case when c.paid > 0 then 'partly' else 'unpaid' end
                     when c.unapproved then 'unpaid'$n$]]);

-- What the money of an invoice means for the thing it was written for: whether it is paid whole, whether its rest was given up, and how
-- much came in for it. Of an invoice in a collective one invoice_standing says it: nothing is divided, so a part payment is no money of
-- any single one, and paid whole each counts with its own total. completed_on is the day of the payment that completed the collective
-- invoice; null where no payment did, or where the invoice stands alone and has payments of its own.
-- An invoice that its own credit notes cover was called off: the money of the others never pays for it.
create function public.invoice_paid_answer(p_invoice_id uuid)
returns table (collected boolean, whole boolean, given_up boolean, cents bigint, completed_on date)
language sql stable security definer set search_path = public as $fn$
  select s.collector_id is not null,
         case when s.collector_id is not null then s.state = 'paid' and n.credited < i.total_cents
              -- credited after it was paid, it stays paid: what is paid back is a matter of the credit note
              else coalesce(m.status = 'confirmed' and (s.state = 'paid' or m.paid_cents >= i.total_cents), false) end,
         case when s.collector_id is not null then s.state = 'given_up' and n.credited < i.total_cents
              else coalesce(m.status = 'confirmed' and m.writeoff_at is not null, false) end,
         -- a credit note in a collective invoice was taken off what the customer paid there
         case when s.collector_id is not null then case when s.state = 'paid' then greatest(i.total_cents - n.taken_off, 0) else 0 end
              when m.status = 'confirmed' then coalesce(m.paid_cents, 0) else 0 end::bigint,
         case when s.state = 'paid' then (
           select max(coalesce(l.occurred_on, (p.matched_at at time zone coalesce(nullif(w.timezone, ''), 'UTC'))::date))
             from (select x.matched_at, x.payment_ledger_id, x.event_id from public.invoice_match_payments x where x.invoice_id = s.collector_id
                   union all
                   select y.matched_at, y.payment_ledger_id, y.event_id from public.invoice_matches y
                    where y.invoice_id = s.collector_id
                      and not exists (select 1 from public.invoice_match_payments x where x.invoice_id = s.collector_id)) p
             left join public.ledger_entries l on l.id = p.payment_ledger_id
             left join public.events e on e.id = p.event_id
            where e.status is distinct from 'pending') end
    from public.invoices i
    join public.workspaces w on w.id = i.workspace_id
   cross join lateral public.invoice_standing(i.id) s
    left join public.invoice_matches m on m.invoice_id = i.id and s.collector_id is null
   cross join lateral (
     select coalesce(-sum(c.total_cents), 0) as credited,
            coalesce(-sum(c.total_cents) filter (where c.settled_by_invoice_id is not null), 0) as taken_off
       from public.invoices c
      where c.workspace_id = i.workspace_id and c.credit_of_invoice_id = i.id and c.total_cents < 0 and c.voided_at is null) n
   where i.id = p_invoice_id
$fn$;
revoke execute on function public.invoice_paid_answer(uuid) from public, anon, authenticated;

-- The invoice itself and every invoice it collects, also through a collective invoice inside another, in the order of their ids: whoever
-- follows several of them takes their locks in one order, so two people at once never wait for each other. An id met before is not
-- followed again, so a circle ends.
create function public.invoices_collected_by(p_invoice_id uuid) returns setof uuid
language sql stable security definer set search_path = public as $fn$
  with recursive inside(id) as (
    select i.id from public.invoices i where i.id = p_invoice_id
    union
    select i.id from inside x join public.invoices i on i.settled_by_invoice_id = x.id
  )
  select id from inside order by id
$fn$;
revoke execute on function public.invoices_collected_by(uuid) from public, anon, authenticated;

-- ── 2. what follows the answer ───────────────────────────────────────────
-- A pass counts, and a billed month too, once its invoice is paid or its rest given up; unused, it waits again when the money is taken back.
-- restates 1236
create or replace function public.session_entitlements_follow_settlement(p_workspace_id uuid, p_invoice_id uuid) returns void
language plpgsql security definer set search_path = public as $fn$
declare
  v_today date;
begin
  if p_invoice_id is null
     or not exists (select 1 from public.session_entitlements e where e.source_invoice_id = p_invoice_id)
     or not public.feature_effective(p_workspace_id, 'sessionPasses') then
    return;
  end if;
  if exists (select 1 from public.invoice_paid_answer(p_invoice_id) a where a.whole or a.given_up) then
    v_today := public.workspace_today(p_workspace_id);
    -- a billed month keeps its month; a pass is valid from its activation for its days
    update public.session_entitlements e
       set state = 'active',
           valid_from = case when e.product ->> 'validity_days' is null then e.valid_from else v_today end,
           valid_until = case when e.product ->> 'validity_days' is null then e.valid_until
                              else v_today + (e.product ->> 'validity_days')::int - 1 end,
           revision = e.revision + 1
     where e.source_invoice_id = p_invoice_id and e.state = 'pending'
       -- a pass sold for a class place counts only once that place is paid: money after its hold ended activates nothing
       and not exists (select 1 from public.session_place_purchases pp where pp.entitlement_id = e.id and pp.state <> 'paid');
  else
    update public.session_entitlements e
       set state = 'pending', revision = e.revision + 1
     where e.source_invoice_id = p_invoice_id and e.state = 'active' and e.credit_by_member_id is null
       and not exists (select 1 from public.session_entitlement_uses u where u.entitlement_id = e.id and u.state = 'used');
  end if;
end;
$fn$;
revoke execute on function public.session_entitlements_follow_settlement(uuid, uuid) from public, anon, authenticated;

-- What a lapsed hold already lists as money of its invoice. In a collective invoice the same amount is not written again: every payment
-- there would ask anew for what a person settled long ago.
create function public.session_late_known(p_sources jsonb, p_invoice_id uuid) returns bigint
language sql immutable set search_path = public as $fn$
  select coalesce(sum((e ->> 'amount_minor')::bigint), 0)::bigint from jsonb_array_elements(coalesce(p_sources, '[]'::jsonb)) e
   where e ->> 'kind' = 'match' and e ->> 'ref' = p_invoice_id::text
$fn$;
revoke execute on function public.session_late_known(jsonb, uuid) from public, anon, authenticated;

-- The deposit of an appointment: paid whole in time it confirms the appointment, a given-up rest does not; after the hold it is late money.
-- restates 1186
create or replace function public.session_deposits_follow_settlement(p_invoice_id uuid) returns void
language plpgsql security definer set search_path = public as $fn$
declare
  v_d public.session_deposits;
  v_a record;
begin
  select * into v_d from public.session_deposits d where d.invoice_id = p_invoice_id for update;
  if v_d.id is null then
    return;
  end if;
  select * into v_a from public.invoice_paid_answer(p_invoice_id);
  if v_d.state = 'held' and v_a.whole then
    perform 1 from public.sessions s where s.id = v_d.session_id and s.state = 'held_for_payment' for update;
    if found and exists (select 1 from public.session_bookings b where b.id = v_d.booking_id and b.state = 'held') then
      update public.sessions set state = 'scheduled', hold_until = null where id = v_d.session_id;
      update public.session_bookings set state = 'booked', held_until = null where id = v_d.booking_id;
      update public.session_deposits set state = 'paid', settled_at = public.business_now(v_d.workspace_id) where id = v_d.id;
    end if;
  elsif v_d.state = 'lapsed' and not (v_a.collected and public.session_late_known(v_d.late_sources, p_invoice_id) = v_a.cents) then
    perform public.session_deposit_late(v_d.id, 'match', p_invoice_id, v_a.cents, null);
  end if;
end;
$fn$;
revoke execute on function public.session_deposits_follow_settlement(uuid) from public, anon, authenticated;

-- A bought place in a class: paid, or its rest given up, while the hold runs it is booked with its pass; after the hold it is late money.
-- restates 1236
create or replace function public.session_place_purchases_follow(p_invoice_id uuid) returns void
language plpgsql security definer set search_path = public as $fn$
declare
  v_pp public.session_place_purchases;
  v_a record;
  v_b public.session_bookings;
begin
  select * into v_pp from public.session_place_purchases d where d.invoice_id = p_invoice_id for update;
  if v_pp.id is null then
    return;
  end if;
  select * into v_a from public.invoice_paid_answer(p_invoice_id);
  if v_pp.state = 'held' and v_pp.hold_until > now() -- real time: the hold is written and ended by the server's clock, and all three move together
     and (v_a.whole or v_a.given_up) then
    select * into v_b from public.session_bookings b where b.id = v_pp.booking_id and b.state = 'held' for update;
    if v_b.id is not null then
      begin
        update public.session_bookings set state = 'booked', held_until = null where id = v_b.id;
        -- paid first: the pass counts only once its purchase is paid, so it is activated now and then used here
        update public.session_place_purchases set state = 'paid', settled_at = public.business_now(v_pp.workspace_id) where id = v_pp.id;
        perform public.session_entitlements_follow_settlement(v_pp.workspace_id, p_invoice_id);
        perform public.session_entitlement_take(v_pp.workspace_id, v_b.id);
      exception when sqlstate 'DKO03' then
        -- nothing pays for it after all (the pass was revoked or the passes turned off meanwhile): the place stays held,
        -- its hold lapses as unpaid and the money becomes late money -- never a place nobody paid for
        null;
      end;
    end if;
  elsif v_pp.state = 'lapsed' and not (v_a.collected and public.session_late_known(v_pp.late_sources, p_invoice_id) = v_a.cents) then
    perform public.session_place_purchase_late(v_pp.id, 'match', p_invoice_id, v_a.cents, null);
  end if;
end;
$fn$;
revoke execute on function public.session_place_purchases_follow(uuid) from public, anon, authenticated;

-- ── 3. money on a collective invoice asks for each invoice in it ─────────
select pg_temp.patch('public.session_entitlements_on_settlement()', array[
  array[$a$perform public.session_entitlements_follow_settlement(old.workspace_id, old.invoice_id);$a$,
        $n$for v_id in select x from public.invoices_collected_by(old.invoice_id) x loop
      perform public.session_entitlements_follow_settlement(old.workspace_id, v_id);
    end loop;$n$],
  array[$a$perform public.session_entitlements_follow_settlement(new.workspace_id, new.invoice_id);$a$,
        $n$for v_id in select x from public.invoices_collected_by(new.invoice_id) x loop
      perform public.session_entitlements_follow_settlement(new.workspace_id, v_id);
    end loop;$n$],
  array[$a$AS $function$
begin$a$, $n$AS $function$
declare
  v_id uuid;
begin$n$]]);
select pg_temp.patch('public.session_deposits_on_settlement()', array[
  array[$a$perform public.session_deposits_follow_settlement(old.invoice_id);$a$,
        $n$for v_id in select x from public.invoices_collected_by(old.invoice_id) x loop
      perform public.session_deposits_follow_settlement(v_id);
    end loop;$n$],
  array[$a$perform public.session_deposits_follow_settlement(new.invoice_id);$a$,
        $n$for v_id in select x from public.invoices_collected_by(new.invoice_id) x loop
      perform public.session_deposits_follow_settlement(v_id);
    end loop;$n$],
  array[$a$AS $function$
begin$a$, $n$AS $function$
declare
  v_id uuid;
begin$n$]]);
select pg_temp.patch('public.session_place_purchases_on_settlement()', array[
  array[$a$perform public.session_place_purchases_follow(old.invoice_id);$a$,
        $n$for v_id in select x from public.invoices_collected_by(old.invoice_id) x loop
      perform public.session_place_purchases_follow(v_id);
    end loop;$n$],
  array[$a$perform public.session_place_purchases_follow(new.invoice_id);$a$,
        $n$for v_id in select x from public.invoices_collected_by(new.invoice_id) x loop
      perform public.session_place_purchases_follow(v_id);
    end loop;$n$],
  array[$a$AS $function$
begin$a$, $n$AS $function$
declare
  v_id uuid;
begin$n$]]);

-- Asks for each of these invoices what a payment asks: each kind for all of them in the order of their ids, the kinds in the order of
-- the triggers on a payment.
create function public.invoices_paid_follow(p_ids uuid[]) returns void
language plpgsql security definer set search_path = public as $fn$
declare
  v_id uuid;
begin
  for v_id in select x from unnest(p_ids) x order by x loop
    perform public.session_deposits_follow_settlement(v_id);
  end loop;
  for v_id in select x from unnest(p_ids) x order by x loop
    perform public.session_entitlements_follow_settlement((select i.workspace_id from public.invoices i where i.id = v_id), v_id);
  end loop;
  for v_id in select x from unnest(p_ids) x order by x loop
    perform public.session_place_purchases_follow(v_id);
  end loop;
end;
$fn$;
revoke execute on function public.invoices_paid_follow(uuid[]) from public, anon, authenticated;

-- An invoice let go of a collective one. Only an unpaid collective invoice is voided, so nearly always nothing changes and nobody is
-- asked. Two cases do change it: a collective invoice that owed nothing, and one whose request is refused after money came. One that is
-- taken in was unpaid and stays so: what a collective invoice that owes nothing settles is asked with its request, below.
create function public.invoices_collected_follow() returns trigger
language plpgsql security definer set search_path = public as $fn$
declare
  v_ids uuid[];
begin
  select array_agg(distinct x) into v_ids
    from old_rows o join new_rows n on n.id = o.id
    join public.invoices c on c.id = o.settled_by_invoice_id
   cross join lateral public.invoices_collected_by(n.id) x
   where n.settled_by_invoice_id is distinct from o.settled_by_invoice_id
     and (c.total_cents <= 0 or exists (select 1 from public.invoice_matches m where m.invoice_id = c.id));
  perform public.invoices_paid_follow(v_ids);
  return null;
end;
$fn$;
revoke execute on function public.invoices_collected_follow() from public, anon, authenticated;
create trigger invoices_collected_follow after update on public.invoices
  referencing old table as old_rows new table as new_rows
  for each statement execute function public.invoices_collected_follow();

-- The request of a collective invoice that owes nothing: made where nobody approves payments it is confirmed at once, else the yes comes
-- later. It is written after the invoices were taken in, so only here is known whether they count.
create function public.invoices_collected_approved() returns trigger
language plpgsql security definer set search_path = public as $fn$
begin
  perform public.invoices_paid_follow(array(select public.invoices_collected_by(c.id)))
     from public.invoices c
    where c.id::text = new.payload ->> 'invoice_id' and c.workspace_id = new.workspace_id and c.kind = 'settlement' and c.total_cents <= 0;
  return null;
end;
$fn$;
revoke execute on function public.invoices_collected_approved() from public, anon, authenticated;
create trigger invoices_collected_approved after insert or update of status on public.events
  for each row when (new.type = 'invoice_payment' and new.payload ->> 'kind' = 'settlement' and new.status = 'confirmed')
  execute function public.invoices_collected_approved();

-- A hold that ends holds the collecting invoice too, as a payment on it does: whoever comes second sees what the first one left.
select pg_temp.patch('public.session_deposit_lapse(uuid)', array[array[
  $a$  select * into v_inv from public.invoices i where i.id = v_d.invoice_id for update;$a$,
  $n$  perform 1 from public.invoices i
   where i.id in (v_d.invoice_id, (select s.collector_id from public.invoice_standing(v_d.invoice_id) s)) order by i.id for update;
  select * into v_inv from public.invoices i where i.id = v_d.invoice_id for update;$n$]]);
select pg_temp.patch('public.session_place_purchase_lapse(uuid,boolean)', array[array[
  $a$  select * into v_inv from public.invoices i where i.id = v_pp.invoice_id for update;$a$,
  $n$  perform 1 from public.invoices i
   where i.id in (v_pp.invoice_id, (select s.collector_id from public.invoice_standing(v_pp.invoice_id) s)) order by i.id for update;
  select * into v_inv from public.invoices i where i.id = v_pp.invoice_id for update;$n$]]);

-- money of a card that comes after the hold ended is shared by what is not paid yet, in a collective invoice too
select pg_temp.patch('public.session_deposits_on_capture()', array[array[
  $a$coalesce((select m.paid_cents from public.invoice_matches m where m.invoice_id = i.id), 0)$a$,
  $n$case when i.settled_by_invoice_id is not null then (select a.cents from public.invoice_paid_answer(i.id) a)
                                   else coalesce((select m.paid_cents from public.invoice_matches m where m.invoice_id = i.id), 0) end$n$]]);
select pg_temp.patch('public.session_place_purchases_on_capture()', array[array[
  $a$coalesce((select m.paid_cents from public.invoice_matches m where m.invoice_id = i.id), 0)$a$,
  $n$case when i.settled_by_invoice_id is not null then (select a.cents from public.invoice_paid_answer(i.id) a)
                                   else coalesce((select m.paid_cents from public.invoice_matches m where m.invoice_id = i.id), 0) end$n$]]);

-- ── 4. the work of a service, and the VAT rate of a deposit ──────────────
select pg_temp.patch('public.service_fulfilment_json(public.service_fulfilments)', array[array[
  $a$'paid_cents', coalesce((select m.paid_cents from public.invoice_matches m
                                 where m.invoice_id = i.id order by m.matched_at desc limit 1), 0),$a$,
  $n$'paid_cents', case when i.settled_by_invoice_id is not null then (select a.cents from public.invoice_paid_answer(i.id) a)
                           else coalesce((select m.paid_cents from public.invoice_matches m
                                 where m.invoice_id = i.id order by m.matched_at desc limit 1), 0) end,$n$]]);

-- in a collective invoice the money came with the payment that completed it
select pg_temp.patch('public.deposit_paid_at_another_rate(uuid,uuid,date,numeric)', array[array[
  $a$         left join public.ledger_entries le on le.id = m.payment_ledger_id) paid$a$,
  $n$         left join public.ledger_entries le on le.id = m.payment_ledger_id
       union all
       select a.completed_on from public.invoice_paid_answer(i.id) a where a.collected) paid$n$]]);
-- the words on the final invoice name that day; where no payment is known they name the day of the deposit, as they do for one alone
select pg_temp.patch('public.deposit_rate_pairs(public.standalone_invoice_drafts,jsonb,jsonb,text)', array[array[
  $a$    select coalesce((select max((m.matched_at at time zone$a$,
  $n$    select coalesce((select a.completed_on from public.customer_quote_deposits q
                      cross join lateral public.invoice_paid_answer(q.invoice_id) a
                     where q.invoice_id = (v_d #>> '{l,commercial,deposit,invoice_id}')::uuid and q.payment_ledger_id is null and a.collected),
                    (select max((m.matched_at at time zone$n$]]);

-- The account of a customer: an invoice in a collective one is owed there and nowhere else, and a credit note in it was taken off what
-- the customer paid there, so neither stands beside the collective invoice any more.
select pg_temp.patch('public.member_account(uuid)', array[
  array[$a$      and i.total_cents > 0
      and i.voided_at is null$a$, $n$      and i.total_cents > 0
      and i.voided_at is null and i.settled_by_invoice_id is null$n$],
  array[$a$    and i.total_cents < 0
    and i.voided_at is null;$a$, $n$    and i.total_cents < 0
    and i.voided_at is null and i.settled_by_invoice_id is null;$n$]]);

-- ── 5. what was paid that way before ─────────────────────────────────────
-- Brought up to date once, by the same functions, and only what has not run out since: a pass whose days would be over, or a hold that
-- ended, stays as it is. Nobody is told: the only notice of these changes is written by the trigger that is off meanwhile.
do $do$
declare
  v record;
  v_quiet boolean := false;
  v_done int := 0;
  v_left int;
begin
  for v in
    select x.id, x.workspace_id, x.pass, x.place from (
      select i.id, i.workspace_id,
             exists (select 1 from public.session_entitlements e where e.source_invoice_id = i.id and e.state = 'pending')
               and not exists (select 1 from public.session_entitlements e where e.source_invoice_id = i.id and e.state = 'pending'
                 and case when e.product ->> 'validity_days' is null then e.valid_until
                          else coalesce(a.completed_on + (e.product ->> 'validity_days')::int - 1, e.valid_until) end
                     < public.workspace_today(i.workspace_id)) as pass,
             exists (select 1 from public.session_deposits d where d.invoice_id = i.id and d.state = 'held' and d.hold_until > now())
               or exists (select 1 from public.session_place_purchases d where d.invoice_id = i.id and d.state = 'held' and d.hold_until > now()) as place
        from public.invoices i cross join lateral public.invoice_paid_answer(i.id) a
       where i.settled_by_invoice_id is not null and (a.whole or a.given_up)
         and (exists (select 1 from public.session_entitlements e where e.source_invoice_id = i.id)
              or exists (select 1 from public.session_deposits d where d.invoice_id = i.id)
              or exists (select 1 from public.session_place_purchases d where d.invoice_id = i.id))) x
     where x.pass or x.place order by x.id
  loop
    if v.place then
      if not v_quiet then
        execute 'alter table public.session_bookings disable trigger session_bookings_notices';
        v_quiet := true;
      end if;
      perform public.session_deposits_follow_settlement(v.id);
      perform public.session_place_purchases_follow(v.id);
    end if;
    if v.pass then
      perform public.session_entitlements_follow_settlement(v.workspace_id, v.id);
    end if;
    v_done := v_done + 1;
  end loop;
  if v_quiet then
    set constraints all immediate;
    execute 'alter table public.session_bookings enable trigger session_bookings_notices';
  end if;
  select count(*) into v_left
    from (select e.source_invoice_id as id from public.session_entitlements e where e.state = 'pending'
          union select d.invoice_id from public.session_deposits d where d.state = 'lapsed'
          union select d.invoice_id from public.session_place_purchases d where d.state = 'lapsed') x
    join public.invoices i on i.id = x.id and i.settled_by_invoice_id is not null
   cross join lateral public.invoice_paid_answer(i.id) a where a.whole or a.given_up or a.cents > 0;
  raise notice 'paid through a collective invoice: % brought up to date, % ran out and are left as they are', v_done, v_left;
end
$do$;

select public.set_deskilo_schema_version(1539);
