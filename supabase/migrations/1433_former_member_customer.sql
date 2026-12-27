-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
--
-- Who leaves as a member can stay a customer, on the same record.
--
-- That somebody is a customer was read from the status of their membership alone, so whoever left could be sent no invoice
-- any more, and the way out was a second record of the same person. The billing record beside the membership says it now:
--   * former_member_stays_customer_v1 gives the record of somebody who left its billing party, or brings the archived one
--     back. The status stays 'exited' and keeps its one meaning. A leaving that a validator still has to decide carries
--     the choice, and the decision carries it out.
--   * billing_customer_ok, customer_record_kept and those that ask them take such a person for a customer: invoice, order,
--     room, contact, address, payment method, group, prices, money received, access to the invoices.
--   * What asks for a present member (a desk, a class, a badge, a role, a plan, a door, a login) asks as before.
--   * An erased person is no customer. The erasure archives the billing record and ends the access to the invoices.
--   * An access to the invoices given to somebody who left ends when they are a member again.
--
-- An app of the last release goes on working: it lists these customers as members with a billing record.

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language plpgsql as $f$
begin
  if p_def is null or (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) <> 1 then return null; end if;
  return replace(p_def, p_old, p_new);
end;
$f$;

-- ── 1. what is known of somebody who left ────────────────────────────────────────────────────────────────────────────

-- The day the membership of [p_member] last ended, or null for a record that never was a member: a class guest, an applicant
-- who was refused. An erasure writes no such day.
create or replace function public.member_left_on(p_member uuid)
returns date language sql stable security definer set search_path = public as $fn$
  select max(c.applied_on) from public.member_term_changes c
   where c.member_id = p_member and c.kind = 'status' and c.state = 'applied'
     and c.to_status = 'exited' and c.from_status in ('active', 'paused')
$fn$;
revoke execute on function public.member_left_on(uuid) from public, anon, authenticated;
comment on function public.member_left_on(uuid) is
  'The day a membership last ended, null for a record that never was a member. Read by the customers who were members.';

-- Whether the data of [p_member] were erased with their last leaving. Somebody who was a member again afterwards and then left
-- without erasing is judged by that later leaving; one who asked to come back and was refused never was a member again.
create or replace function public.member_erased(p_member uuid)
returns boolean language sql stable security definer set search_path = public as $fn$
  select exists (
    select 1 from public.client_record_disposals d
     where d.member_id = p_member and d.record_id is null and d.cause = 'membership_erasure'
       and not exists (select 1 from public.member_term_changes c
                        where c.member_id = d.member_id and c.kind = 'status' and c.state = 'applied'
                          and c.to_status = 'exited' and c.from_status in ('active', 'paused')
                          and c.created_datetime > d.disposed_at))
$fn$;
revoke execute on function public.member_erased(uuid) from public, anon, authenticated;
comment on function public.member_erased(uuid) is
  'Whether a membership ended with the erasure of its data. Such a person is never offered as a customer.';

-- Whether somebody who left is a customer today: a billing record that is not archived, and no erasure.
create or replace function public.former_member_is_customer(p_member public.members)
returns boolean language sql stable security definer set search_path = public as $fn$
  select p_member.status = 'exited' and not p_member.is_kiosk
     and exists (select 1 from public.billing_parties b
                  where b.member_id = p_member.id and b.workspace_id = p_member.workspace_id and b.archived_at is null)
     and not public.member_erased(p_member.id)
$fn$;
revoke execute on function public.former_member_is_customer(public.members) from public, anon, authenticated;
comment on function public.former_member_is_customer(public.members) is
  'Whether somebody who left as a member is a customer of the business today.';

-- ── 2. who is a customer ─────────────────────────────────────────────────────────────────────────────────────────────
-- Who is invoiced, ordered for, hired a room or given a payment method: a member, a customer, and somebody who left and stays one.
-- restates 0821
create or replace function public.billing_customer_ok(p_workspace uuid, p_subject uuid)
returns boolean language sql stable security definer set search_path = public as $fn$
  select exists (select 1 from public.members m
                  where m.id = p_subject and m.workspace_id = p_workspace and not m.is_kiosk
                    and (m.status in ('active', 'paused', 'customer') or public.former_member_is_customer(m)
                         -- who left and asks to come back is the customer they were until it is decided
                         or (m.status = 'pending' and public.member_left_on(m.id) is not null and not public.member_erased(m.id)
                             and exists (select 1 from public.billing_parties b
                                          where b.member_id = m.id and b.workspace_id = m.workspace_id and b.archived_at is null))));
$fn$;
revoke execute on function public.billing_customer_ok(uuid, uuid) from public, anon, authenticated;

-- Whose customer's record is read and written. An archived one of somebody who left still is, like any archived customer's:
-- it is archived and brought back over the revision read. An erased person's is not.
-- restates 1410
create or replace function public.customer_record_kept(p_member public.members)
returns boolean language sql stable set search_path = public as $fn$
  select p_member.status = 'customer'
      or (p_member.status in ('active', 'paused', 'exited')
          and exists (select 1 from public.billing_parties b
                       where b.member_id = p_member.id and b.workspace_id = p_member.workspace_id)
          and not (p_member.status = 'exited' and public.member_erased(p_member.id)));
$fn$;
revoke execute on function public.customer_record_kept(public.members) from public, anon, authenticated;

-- The customers of a business, with those who were members and since when they are not.
-- restates 1253
CREATE OR REPLACE FUNCTION public.billing_customers_v1(p_workspace uuid, p_include_one_time boolean DEFAULT false)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not public.billing_customers_readable(p_workspace) then
    raise exception 'reading billing customers needs its right' using errcode = 'DKN01';
  end if;
  return coalesce((
    select jsonb_agg(public.billing_party_json(b)
                     || jsonb_build_object('status', m.status, 'capacity', m.customer_capacity,
                                           'customer_only', m.status = 'customer',
                                           -- a customer who was a member, and until when
                                           'former_member', m.status = 'exited',
                                           'left_on', case when m.status = 'exited' then public.member_left_on(m.id) end,
                                           'payment_method', m.default_payment_method,
                                           'archived', b.archived_at is not null,
                                           'one_time', m.one_time,
                                           'group', (select public.customer_group_json(g) from public.customer_groups g
                                                      where g.id = m.customer_group_id))
                     order by lower(b.company), lower(b.last_name), b.member_id)
      from public.billing_parties b join public.members m on m.id = b.member_id
     where b.workspace_id = p_workspace
       and not (m.status = 'exited' and public.member_erased(m.id))
       -- a customer met once is not one to choose again until the seller keeps it
       and (coalesce(p_include_one_time, false) or not m.one_time)), '[]'::jsonb);
end
$function$;
revoke execute on function public.billing_customers_v1(uuid, boolean) from public, anon;

-- A customer is archived and brought back, and so is somebody who left as a member and stayed a customer.
-- restates 1102
CREATE OR REPLACE FUNCTION public.billing_customer_archive_v1(p_workspace uuid, p_subject uuid, p_archived boolean, p_expected_revision integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_party public.billing_parties;
begin
  perform public.billing_manage_guard(p_workspace);
  select b.* into v_party
    from public.billing_parties b join public.members m on m.id = b.member_id
   where b.member_id = p_subject and b.workspace_id = p_workspace 
     and (m.status = 'customer' or (m.status = 'exited' and public.customer_record_kept(m)))
   for update of b;
  if v_party.member_id is null then raise exception 'unknown billing subject' using errcode = 'DKU04'; end if;
  if v_party.revision is distinct from p_expected_revision then
    raise exception 'the billing identity changed since it was read' using errcode = 'DKU05', detail = v_party.revision::text;
  end if;
  update public.billing_parties
     set archived_at = case when p_archived then coalesce(archived_at, now()) end,
         revision = revision + 1
   where member_id = p_subject
  returning * into v_party;
  return jsonb_build_object('subject_id', v_party.member_id, 'revision', v_party.revision,
                            'archived', v_party.archived_at is not null);
end;
$function$;
revoke execute on function public.billing_customer_archive_v1(uuid, uuid, boolean, integer) from public, anon;

-- The group of a customer stays with their billing record when they leave as a member: the table lets it.
alter table public.members
  drop constraint members_group_only_on_customer,
  add constraint members_group_only_on_customer check (customer_group_id is null or status in ('customer', 'active', 'paused', 'exited'));

-- Who may be in a group: a customer, and whoever has the billing record of one.
-- restates 1410
CREATE OR REPLACE FUNCTION public.members_customer_group_rules()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  if new.status = 'customer' or old.customer_group_id is not null then
    if current_user in ('authenticated', 'anon') and new.customer_group_id is distinct from old.customer_group_id then
      raise exception 'the group of a customer changes through its command' using errcode = 'DKN01';
    end if;
  end if;
  -- judged by the row as it will be: the table still holds the status of before
  if new.customer_group_id is not null and new.status <> 'customer'
     and (current_user in ('authenticated', 'anon') and old.customer_group_id is null
          or not (new.status in ('active', 'paused', 'exited')
                  and exists (select 1 from public.billing_parties b where b.member_id = new.id))) then
    new.customer_group_id := null;
  end if;
  return new;
end;
$function$;
revoke execute on function public.members_customer_group_rules() from public, anon, authenticated;

-- The access to the invoices is given to a customer who is no member, also to one who was: a member reads and pays their
-- documents through the membership, which whoever left does no more.
do $patch$
declare
  v_def text := pg_get_functiondef('public.billing_access_invite_v1(uuid, uuid, uuid)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, $o$m.status = 'customer') then$o$,
    $n$(m.status = 'customer' or public.former_member_is_customer(m))) then$n$);
  if v_def is null then
    raise exception '1433: a place of billing_access_invite_v1 is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;
revoke execute on function public.billing_access_invite_v1(uuid, uuid, uuid) from public, anon;

-- A supplier is linked to a person who is here, also to one who left as a member and stays a customer.
-- restates 1107
CREATE OR REPLACE FUNCTION public.supplier_party_link_v1(p_supplier_id uuid, p_financial_subject_id uuid, p_expected_person_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_supplier public.suppliers;
  v_person uuid;
  v_actor uuid;
begin
  select * into v_supplier from public.suppliers where id = p_supplier_id for update;
  if v_supplier.id is null then
    raise exception 'no such supplier' using errcode = 'DKU08', detail = jsonb_build_object('reason', 'supplier')::text;
  end if;
  perform public.supplier_party_link_allowed(v_supplier.workspace_id);
  -- a present subject only: a member who left keeps their person (members.person_id never changes), so the link
  -- must not reach them, unless they are still here as a customer
  select public.directory_person_canonical(m.person_id) into v_person from public.members m
   where m.id = p_financial_subject_id and m.workspace_id = v_supplier.workspace_id
     and (m.status in ('active', 'paused', 'pending', 'customer') or public.former_member_is_customer(m));
  if v_person is null then
    raise exception 'no such member here' using errcode = 'DKU08', detail = jsonb_build_object('reason', 'subject')::text;
  end if;
  if public.directory_person_canonical(v_supplier.person_id) is not distinct from v_person then
    return jsonb_build_object('changed', false, 'person_id', v_supplier.person_id);
  end if;
  if v_supplier.person_id is distinct from p_expected_person_id then
    raise exception 'the supplier''s link changed meanwhile' using errcode = 'DKU09',
      detail = jsonb_build_object('reason', 'changed')::text;
  end if;
  perform set_config('deskilo.party_link', 'on', true);
  update public.suppliers set person_id = v_person where id = v_supplier.id;
  perform set_config('deskilo.party_link', '', true);
  select m.id into v_actor from public.members m
   where m.workspace_id = v_supplier.workspace_id and m.user_id = auth.uid() and m.status = 'active';
  insert into public.events (workspace_id, type, action, actor_member_id, subject_member_id, payload, status)
  values (v_supplier.workspace_id, 'supplier_party_link', 'modified', v_actor, p_financial_subject_id,
          jsonb_build_object('supplier', v_supplier.id, 'linked', true), 'applied');
  return jsonb_build_object('changed', true, 'person_id', v_person);
end;
$function$;
revoke execute on function public.supplier_party_link_v1(uuid, uuid, uuid) from public, anon;

-- Who a supplier also is, with the customers who were members for those who may read the customers.
-- restates 1279
CREATE OR REPLACE FUNCTION public.supplier_party_members_v1(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_customers boolean;
begin
  if public.mcp_is_delegated() or p_workspace_id not in
     (select public.workspaces_permitting(array['viewFinances', 'manageBilling', 'managePurchases'])) then
    raise exception 'the suppliers are not yours to read' using errcode = 'DKN01';
  end if;
  v_customers := public.billing_customers_readable(p_workspace_id);
  return coalesce((
    select jsonb_agg(jsonb_build_object('supplier', s.id, 'person', s.person_id, 'member', m.id)
                     order by s.id, m.status <> 'active', m.joined_at, m.id)
      from public.suppliers s
      -- the statuses supplier_party_link_v1 accepts
      left join public.members m on m.workspace_id = s.workspace_id
        and (m.status in ('active', 'paused', 'pending', 'customer') or public.former_member_is_customer(m))
        and public.directory_person_canonical(m.person_id) = public.directory_person_canonical(s.person_id)
     where s.workspace_id = p_workspace_id and s.person_id is not null
       -- after the join, so that a customer the reader may not read drops its row instead of emptying it
       and (coalesce(m.status, '') not in ('customer', 'exited') or v_customers)), '[]'::jsonb);
end;
$function$;
revoke execute on function public.supplier_party_members_v1(uuid) from public, anon;

-- Whether a room may be hired to a customer; the switch of the customers counts for one who was a member too.
-- restates 1408
CREATE OR REPLACE FUNCTION public.space_rental_customer_check(p_workspace_id uuid, p_customer_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if public.session_room_hire_customer_ok(p_workspace_id, p_customer_id) is not true then
    raise exception 'the customer is archived or not on record here' using errcode = 'DKK39',
      detail = 'space_rental_customer_unknown';
  end if;
  if not public.feature_effective(p_workspace_id, 'billingCustomers')
     and exists (select 1 from public.members m where m.id = p_customer_id and m.status in ('customer', 'exited')) then
    raise exception 'customers for invoices are not switched on' using errcode = 'DKK40';
  end if;
end $function$;
revoke execute on function public.space_rental_customer_check(uuid, uuid) from public, anon, authenticated;

-- A room of somebody else that is open to customers is rented to one who was a member too.
do $patch$
declare
  v_def text := pg_get_functiondef('public.reservation_rental_guard()'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, $o$(m.status = 'customer' or (v_booked and public.customer_record_kept(m)))$o$,
    $n$(m.status = 'customer' or public.former_member_is_customer(m) or (v_booked and public.customer_record_kept(m)))$n$);
  if v_def is null then
    raise exception '1433: a place of reservation_rental_guard is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- The money of a customer is taken for them, whether or not they were a member.
do $patch$
declare
  v_def text := pg_get_functiondef('public.take_bank_line_payment_v1(uuid, uuid, uuid)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, $o$v_member.id is null or v_member.status = 'exited' then$o$,
    $n$v_member.id is null or (v_member.status = 'exited' and not public.former_member_is_customer(v_member)) then$n$);
  if v_def is null then
    raise exception '1433: a place of take_bank_line_payment_v1 is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- A payment is moved to a customer who was a member as to any other.
do $patch$
declare
  v_def text := pg_get_functiondef('public.move_payment_credit_v1(uuid, uuid, text, uuid)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, $o$v_to.id is null or v_to.status = 'exited' then$o$,
    $n$v_to.id is null or (v_to.status = 'exited' and not public.former_member_is_customer(v_to)) then$n$);
  if v_def is null then
    raise exception '1433: a place of move_payment_credit_v1 is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- A payment begun through the access to the invoices is gone on with as resume_payment_claim allows it: a membership that
-- ended pays no more, the access of a customer does.
-- restates 1203: 4 of 168 lines change
CREATE OR REPLACE FUNCTION public.my_finance_overview_v2()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_invoices jsonb;
  v_cut boolean;
begin
  perform public.mcp_require_native();
  if auth.uid() is null then raise exception 'not authenticated' using errcode = 'DKN01'; end if;
  with claimed as (
    -- #3556 — the open claims of each of the person's businesses, read once.
    select o.invoice_id
      from (select distinct i.workspace_id from public.invoices i
              join public.members mem on mem.id = i.member_id
             where i.member_id in (select public.my_finance_subjects())) ws
     cross join lateral public.open_claim_invoices(ws.workspace_id) o
  ),
  mine as (
    select i.id, i.workspace_id, w.name as workspace_name, w.timezone as workspace_timezone,
           -- #4164 -- whose debt it is, and how this account reaches it.
           i.member_id as financial_subject_id, i.credit_of_invoice_id is not null as credits_invoice,
           case when mem.user_id = auth.uid() then 'member' else 'billing_grant' end as access,
           -- #4950 -- whose debt a row read through a grant is, as the seller names the debtor.
           case when mem.user_id = auth.uid() then null
                else (select nullif(btrim(concat_ws(' ', nullif(b.company, ''),
                                    nullif(btrim(concat_ws(' ', b.first_name, b.last_name)), ''))), '')
                        from public.billing_parties b where b.member_id = i.member_id) end as billed_as,
           i.number, i.issued_at, i.period,
           (select max(mat.due_on) from public.invoice_maturities mat where mat.invoice_id = i.id) as due_on,
           i.total_cents, i.currency, coalesce(m.paid_cents, 0) as paid_cents,
           -- #5212 -- the reference the invoice asks its payer to quote, frozen at issue (0677, this file).
           public.invoice_payment_reference(i.legal_snapshot, w.payment_instructions ->> 'qr_iban') as payment_reference,
           case when m.id is null then 'open'
                when m.status = 'pending' then 'awaiting_validation'
                when m.resolution = 'refunded' then 'refunded'
                when m.resolution = 'under_accepted'
                     then case when m.writeoff_at is null then 'partially_paid' else 'closed' end
                else 'paid' end as state,
           public.invoice_still_due_cents(i.id) as still_due_cents,
           case when i.total_cents < 0 or (i.total_cents = 0 and i.credit_of_invoice_id is not null)
                then public.credit_note_refund_due_cents(i.id) end as refund_due_cents,
           -- #3556 — the invoice is in a payment being processed (an online
           -- payment or a declared one that names it): not for another.
           exists (select 1 from claimed c where c.invoice_id = i.id) as in_payment,
           -- #3556 (1b) — the online payment whose open claim names it: the
           -- one its member may withdraw. Null for a declared payment.
           oc.id as claim_payment_id,
           coalesce((mem.status in ('active', 'customer') or (public.former_member_is_customer(mem)
                      and public.billing_grant_live(i.workspace_id, i.member_id))) and public.payment_claim_resume_state(oc) = 'ready', false)
             as claim_can_continue,
           case when mem.status not in ('active', 'customer') and not (public.former_member_is_customer(mem)
                     and public.billing_grant_live(i.workspace_id, i.member_id)) then 'unavailable'
                else public.payment_claim_resume_state(latest_payment) end as claim_payment_state,
           -- #4140 — the declared payment waiting for the business whose
           -- claim names it: the one its member may take back
           -- (withdraw_payment_declaration). Null for an online one.
           od.id as claim_event_id,
           oc.handed_at as claim_handed_at,
           coalesce(oc.handed_at > now() - public.payment_read_after(oc.provider), false)
             as claim_settling,
           -- Its money arrived and waits for a person to match it (6c).
           pr.received as payment_received,
           -- What a payment may name: the invoice takes a match now (the
           -- rule its settlement follows), is in the business's currency
           -- (a payment is taken in it), is in no open claim and has no
           -- payment waiting to be matched to it.
           public.invoice_match_blocker(i.id) is null
             and upper(i.currency) = upper(w.currency_code)
             and not exists (select 1 from claimed c where c.invoice_id = i.id)
             and not pr.received as payable,
           coalesce((select sum(p.amount_cents) from public.invoice_match_payments p
                       join public.events e on e.id = p.event_id
                      where p.invoice_id = i.id and e.status = 'pending'), 0)
             + case when m.status = 'pending'
                     and not exists (select 1 from public.invoice_match_payments p
                                      where p.invoice_id = i.id and p.event_id = m.event_id)
                    then coalesce(m.paid_cents, 0) else 0 end as awaiting_cents,
           (select count(*) from public.invoice_reminders r where r.invoice_id = i.id) as reminder_count,
           (select max(r.sent_at) from public.invoice_reminders r where r.invoice_id = i.id) as last_reminder_at
      from public.invoices i
      join public.members mem on mem.id = i.member_id
      join public.workspaces w on w.id = i.workspace_id
      left join lateral (
        select x.* from public.invoice_matches x
         where x.invoice_id = i.id order by x.matched_at desc limit 1
      ) m on true
      cross join lateral (select public.invoice_payment_received(i.id) as received) pr
      left join lateral (
        select pi.* from public.payment_intents pi
         where pi.workspace_id = i.workspace_id and pi.member_id = i.member_id
           and i.id = any (pi.claimed_invoice_ids)
           and public.payment_intent_claim_open(pi)
         order by pi.created_at desc, pi.id
         limit 1
      ) oc on true
      left join lateral (
        select pi.* from public.payment_intents pi
         where pi.workspace_id = i.workspace_id and pi.member_id = i.member_id
           and i.id = any (pi.claimed_invoice_ids)
         order by pi.created_at desc, pi.id
         limit 1
      ) latest_payment on true
      left join lateral (
        select e.id from public.events e
         where e.workspace_id = i.workspace_id and e.subject_member_id = i.member_id
           and e.type = 'payment' and e.status = 'pending'
           and jsonb_typeof(e.payload -> 'claim') = 'array'
           and e.payload -> 'claim' @> jsonb_build_array(jsonb_build_object('invoice_id', i.id))
         order by e.created_at desc, e.id
         limit 1
      ) od on true
     where i.member_id in (select public.my_finance_subjects())
       and i.voided_at is null and i.settled_by_invoice_id is null
  ),
  owed as (
    select * from mine where state in ('open', 'awaiting_validation', 'partially_paid') or refund_due_cents > 0
  ),
  settled as (
    select * from mine where state not in ('open', 'awaiting_validation', 'partially_paid') and coalesce(refund_due_cents, 0) = 0
     order by issued_at desc, id desc
     limit 301
  ),
  answered as (
    select * from owed
    union all
    select * from (select * from settled order by issued_at desc, id desc limit 300) s
  )
  select coalesce(jsonb_agg(jsonb_build_object(
           'id', a.id, 'workspace_id', a.workspace_id, 'workspace_name', a.workspace_name,
           'financial_subject_id', a.financial_subject_id, 'credits_invoice', a.credits_invoice, 'access', a.access, 'billed_as', a.billed_as,
           'workspace_timezone', a.workspace_timezone, 'number', a.number,
           'issued_at', a.issued_at, 'period', a.period, 'due_on', a.due_on, 'total_cents', a.total_cents,
           'currency', a.currency, 'paid_cents', a.paid_cents, 'state', a.state,
           'still_due_cents', a.still_due_cents, 'refund_due_cents', a.refund_due_cents, 'awaiting_cents', a.awaiting_cents,
           'in_payment', a.in_payment, 'claim_payment_id', a.claim_payment_id,
           'claim_can_continue', a.claim_can_continue, 'claim_payment_state', a.claim_payment_state,
           'claim_event_id', a.claim_event_id,
           'claim_handed_at', a.claim_handed_at, 'claim_settling', a.claim_settling,
           'payment_received', a.payment_received,
           'payable', a.payable,
           -- #5212 -- only while something is still to pay on it.
           'payment_reference', case when a.state in ('open', 'partially_paid') and a.total_cents > 0
                                          and a.still_due_cents > 0 then a.payment_reference end,
           'reminder_count', a.reminder_count, 'last_reminder_at', a.last_reminder_at)
         order by a.issued_at desc, a.id desc), '[]'::jsonb),
         (select count(*) from settled) > 300
    into v_invoices, v_cut
    from answered a;
  return jsonb_build_object(
    'invoices', v_invoices,
    'settled_cut', v_cut,
    'reminders', coalesce((
      select jsonb_agg(q2 order by q2.sent_at desc, q2.id desc) from (
        select r.id, r.invoice_id, i.number as invoice_number, w.name as workspace_name,
               r.sent_at, r.level, r.automatic
          from public.invoice_reminders r
          join public.invoices i on i.id = r.invoice_id
          join public.members mem on mem.id = i.member_id
          join public.workspaces w on w.id = i.workspace_id
         where i.member_id in (select public.my_finance_subjects()) and i.voided_at is null
         order by r.sent_at desc, r.id desc
         limit 100
      ) q2), '[]'::jsonb));
end;
$function$;
revoke execute on function public.my_finance_overview_v2() from public, anon;

-- ── 3. nothing of the membership ─────────────────────────────────────────────────────────────────────────────────────

-- A customer holds no booking, badge or role; one who was a member is given no booking, badge, pass or login again.
-- restates 1110
CREATE OR REPLACE FUNCTION public.reject_customer_subject()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_member uuid := (to_jsonb(new) ->> tg_argv[0])::uuid;
begin
  if tg_table_name = 'reservations' and coalesce((to_jsonb(new) ->> 'rented')::boolean, false) then
    return new;
  end if;
  if v_member is not null and exists (
       select 1 from public.members m where m.id = v_member
          and (m.status = 'customer'
               -- employment and what was agreed as a member are not taken away: these places alone would let them in again
               or (tg_table_name in ('reservations', 'reservation_requests', 'member_badges', 'guest_passes', 'invitations')
                   and public.former_member_is_customer(m)))) then
    raise exception 'a billing customer holds no booking, badge, role or community place'
      using errcode = 'DKU01';
  end if;
  return new;
end
$function$;
revoke execute on function public.reject_customer_subject() from public, anon, authenticated;

-- The record of a customer who was a member takes on no login, role, door, plan or share while the membership is ended. Coming
-- back as a member changes the status and is not judged here, and what is taken away is not either.
create or replace function public.former_member_customer_frozen()
returns trigger language plpgsql security definer set search_path = public as $fn$
begin
  if old.status = 'exited' and new.status = 'exited'
     and ((new.user_id is not null and new.user_id is distinct from old.user_id)
          or (new.is_admin and not old.is_admin) or (new.is_owner and not old.is_owner) or (new.is_kiosk and not old.is_kiosk)
          or (new.co_owner <> 'none' and new.co_owner is distinct from old.co_owner)
          or (new.plan_id is not null and new.plan_id is distinct from old.plan_id)
          or coalesce(new.subscription_pct, 0) > coalesce(old.subscription_pct, 0))
     and public.former_member_is_customer(old) then
    raise exception 'a customer who left as a member holds no login, role, door or plan' using errcode = 'DKU01';
  end if;
  return new;
end
$fn$;
revoke execute on function public.former_member_customer_frozen() from public, anon, authenticated;
comment on function public.former_member_customer_frozen() is
  'Refuses a login, a role, a door, a plan or a share on the record of a customer whose membership has ended.';
drop trigger if exists members_former_customer_frozen on public.members;
create trigger members_former_customer_frozen before update on public.members
  for each row execute function public.former_member_customer_frozen();

-- Ends every access to the invoices of [p_member] and every invitation to them that nobody took, with [p_reason]. Whoever
-- brings it about need not manage the customers: it follows from what they were allowed to do with the membership.
create or replace function public.billing_access_end_all(p_member uuid, p_reason text)
returns void language sql security definer set search_path = public as $fn$
  update public.billing_access_grants
     set revoked_at = now(), revoked_by_user_id = auth.uid(), revoke_reason = p_reason
   where financial_subject_id = p_member and revoked_at is null
$fn$;
revoke execute on function public.billing_access_end_all(uuid, text) from public, anon, authenticated;
comment on function public.billing_access_end_all(uuid, text) is
  'Ends the accesses to the invoices of a person and the open invitations to them, when a membership begins again or is erased.';

-- Whoever left and is a member again reads the invoices as a member. The accesses given meanwhile end with the return, which
-- takes effect here whichever way it was asked for: the status goes from 'exited' or 'pending' to 'active'. A customer who
-- becomes a member comes from 'customer' and is asked by that command instead.
create or replace function public.member_return_ends_access()
returns trigger language plpgsql security definer set search_path = public as $fn$
begin
  perform public.billing_access_end_all(new.id, 'became a member again');
  return new;
end
$fn$;
revoke execute on function public.member_return_ends_access() from public, anon, authenticated;
comment on function public.member_return_ends_access() is
  'Ends the accesses to the invoices given while somebody was no member, at the moment they are one again.';
drop trigger if exists members_return_ends_access on public.members;
create trigger members_return_ends_access after update of status on public.members
  for each row when (old.status in ('exited', 'pending') and new.status = 'active')
  execute function public.member_return_ends_access();

-- An erased membership archives its billing record, so that it makes nobody a customer by itself later, and ends the access to
-- the invoices. The record keeps what it says: the invoices stand on it.
do $patch$
declare
  v_def text := pg_get_functiondef('public.erase_my_membership(uuid)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, $o$  perform set_config('deskilo.term_change_applying', '', true);$o$,
    $n$  perform set_config('deskilo.term_change_applying', '', true);
  update public.billing_parties set archived_at = now(), revision = revision + 1
   where member_id = v_me.id and archived_at is null;
  perform public.billing_access_end_all(v_me.id, 'the membership was erased');$n$);
  if v_def is null then
    raise exception '1433: a place of erase_my_membership is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

revoke execute on function public.erase_my_membership(uuid) from public, anon;

-- ── 4. staying a customer ────────────────────────────────────────────────────────────────────────────────────────────

-- What the business knows of [p_member] for a billing record. On the day of leaving that is what the member's invoices are
-- written with. Later the account may say what was never told to this business, so the address is then the one of their
-- last invoice, and the name alone comes from the account.
create or replace function public.former_member_known(p_member public.members)
returns jsonb language sql stable security definer set search_path = public as $fn$
  select public.managed_identity_clean(case
    when p_member.user_id is null then
      (select mi.identity from public.managed_identities mi where mi.member_id = p_member.id)
    else
      (select jsonb_build_object('courtesy', p.courtesy, 'first_name', p.first_name, 'last_name',
                case when btrim(p.first_name || p.last_name) = '' then p.display_name else p.last_name end)
              || case when p_member.status <> 'exited'
                        or public.member_left_on(p_member.id) >= public.workspace_today(p_member.workspace_id)
                   then jsonb_build_object('company', p.company, 'street', coalesce(nullif(p.street, ''), p.address), 'postal_code', p.postal_code,
                          'city', p.city, 'subdivision', p.subdivision, 'country_code', p.country_code, 'vat_id', p.vat_id,
                          'legal_id', p.legal_id, 'email', p.email, 'phone', p.phone)
                   else coalesce((select jsonb_build_object('company', i.parties #>> '{buyer,company}', 'street', i.parties #>> '{buyer,street}',
                                           'postal_code', i.parties #>> '{buyer,postal_code}', 'city', i.parties #>> '{buyer,city}',
                                           'country_code', i.parties #>> '{buyer,country}', 'vat_id', i.parties #>> '{buyer,vat_id}',
                                           'legal_id', i.parties #>> '{buyer,legal_id}', 'email', i.parties #>> '{buyer,email}',
                                           'phone', i.parties #>> '{buyer,phone}')
                                    from public.invoices i
                                   where i.workspace_id = p_member.workspace_id and i.member_id = p_member.id and i.voided_at is null
                                   order by i.issued_at desc, i.id desc limit 1), '{}'::jsonb) end
         from public.profiles p where p.id = p_member.user_id) end)
$fn$;
revoke execute on function public.former_member_known(public.members) from public, anon, authenticated;
comment on function public.former_member_known(public.members) is
  'Name, address and contact the business knows of a member, for the billing record they keep as a customer.';

-- Gives [p_member], whose row the caller holds, the billing record of a customer, or brings the archived one back as it was
-- written. Null where nothing names the person.
create or replace function public.former_member_party_make(p_member public.members)
returns public.billing_parties language plpgsql security definer set search_path = public as $fn$
declare
  v_party public.billing_parties;
  v_known jsonb;
begin
  select * into v_party from public.billing_parties b where b.member_id = p_member.id for update;
  if v_party.member_id is not null then
    if v_party.archived_at is not null then
      update public.billing_parties set archived_at = null, revision = revision + 1
       where member_id = p_member.id returning * into v_party;
    end if;
    return v_party;
  end if;
  v_known := public.former_member_known(p_member);
  if coalesce(v_known ->> 'first_name', v_known ->> 'last_name', v_known ->> 'company', '') = '' then return null; end if;
  insert into public.billing_parties (member_id, workspace_id, courtesy, first_name, last_name, company, street, postal_code,
                                      city, subdivision, country_code, vat_id, legal_id, email, phone)
  select p_member.id, p_member.workspace_id, coalesce(v_known ->> 'courtesy', ''), coalesce(v_known ->> 'first_name', ''),
         coalesce(v_known ->> 'last_name', ''), coalesce(v_known ->> 'company', ''), coalesce(v_known ->> 'street', ''),
         coalesce(v_known ->> 'postal_code', ''), coalesce(v_known ->> 'city', ''), coalesce(v_known ->> 'subdivision', ''),
         upper(coalesce(v_known ->> 'country_code', '')), coalesce(v_known ->> 'vat_id', ''), coalesce(v_known ->> 'legal_id', ''),
         coalesce(v_known ->> 'email', ''), coalesce(v_known ->> 'phone', '')
  returning * into v_party;
  return v_party;
end
$fn$;
revoke execute on function public.former_member_party_make(public.members) from public, anon, authenticated;
comment on function public.former_member_party_make(public.members) is
  'Writes the billing record with which somebody who left stays a customer, or brings the archived one back.';

-- The right to keep somebody who left as a customer: the customers and the members are both the caller's to manage.
create or replace function public.former_member_customer_guard(p_workspace uuid)
returns void language plpgsql stable security definer set search_path = public as $fn$
begin
  perform public.billing_manage_guard(p_workspace);
  if not public.has_permission(p_workspace, 'manageMembers') then
    raise exception 'a member who leaves is kept as a customer by whoever manages the members too' using errcode = 'DKN01';
  end if;
  perform public.require_feature(p_workspace, 'billingCustomers');
end
$fn$;
revoke execute on function public.former_member_customer_guard(uuid) from public, anon, authenticated;
comment on function public.former_member_customer_guard(uuid) is
  'Lets those pass who manage both the customers and the members of a business that has customers switched on.';

-- What the step of leaving asks before it asks "Still a customer?": the billing record there is and its revision, whether
-- something is still open, and whether this person can be kept at all.
create or replace function public.former_member_customer_facts_v1(p_workspace uuid, p_member uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_member public.members;
  v_party public.billing_parties;
begin
  perform public.former_member_customer_guard(p_workspace);
  select * into v_member from public.members m where m.id = p_member and m.workspace_id = p_workspace;
  if v_member.id is null then raise exception 'unknown billing subject' using errcode = 'DKU04'; end if;
  select * into v_party from public.billing_parties b where b.member_id = v_member.id;
  return jsonb_build_object(
    'state', case when v_party.member_id is null then 'none' when v_party.archived_at is null then 'live' else 'archived' end,
    'revision', coalesce(v_party.revision, 0),
    'left_on', case when v_member.status = 'exited' then public.member_left_on(v_member.id) end,
    'possible', not v_member.is_kiosk
                and (v_member.status in ('active', 'paused')
                     or (v_member.status = 'exited' and public.member_left_on(v_member.id) is not null
                         and not public.member_erased(v_member.id))),
    'open_invoice', exists (select 1 from public.invoices i
                             where i.workspace_id = p_workspace and i.member_id = v_member.id and i.voided_at is null
                               and i.credit_of_invoice_id is null and public.invoice_still_due_cents(i.id) > 0),
    'running_order', exists (select 1 from public.customer_orders o
                              where o.workspace_id = p_workspace and o.subject_member_id = v_member.id and o.status = 'confirmed'));
end
$fn$;
revoke execute on function public.former_member_customer_facts_v1(uuid, uuid) from public, anon;
grant execute on function public.former_member_customer_facts_v1(uuid, uuid) to authenticated;
comment on function public.former_member_customer_facts_v1(uuid, uuid) is
  'What decides whether a member who leaves is proposed as a customer: billing record, open invoice, running order.';

-- The commands whose request is kept: the list as it is, with one more.
do $$
declare
  v_def text := (select pg_get_constraintdef(c.oid) from pg_constraint c
                  where c.conrelid = 'public.command_request'::regclass and c.conname = 'command_request_command_check');
  v_new text := pg_temp.anchor_replace(v_def, '''billing_customer_becomes_member''',
                                       '''former_member_stays_customer'', ''billing_customer_becomes_member''');
begin
  if v_new is null then
    raise exception '1433: the list of the kept commands is not found' using errcode = 'P0001';
  end if;
  alter table public.command_request drop constraint command_request_command_check;
  execute 'alter table public.command_request add constraint command_request_command_check ' || v_new;
end
$$;

-- Keeps [p_member], who left, as a customer on the same record; [p_expected_revision] is the revision of the billing record
-- the person read, 0 where there was none. While a validator still has to decide the leaving, the choice is written on that
-- request and 'waits' is true: the decision carries it out, and a refusal drops it.
create or replace function public.former_member_stays_customer_v1(p_workspace uuid, p_member uuid, p_expected_revision integer, p_request_id uuid)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_done jsonb;
  v_event uuid;
  v_member public.members;
  v_party public.billing_parties;
  v_known jsonb;
begin
  perform public.former_member_customer_guard(p_workspace);
  v_done := public.command_request_begin(p_workspace, p_request_id, 'former_member_stays_customer',
    md5(jsonb_build_array(p_member, p_expected_revision)::text));
  if v_done is not null then return v_done; end if;
  -- the request before the member's row, as its decision takes them, and the member's row before the billing record, as
  -- billing_party_save_v1 does: none of them waits for another
  select e.id into v_event from public.events e
   where e.workspace_id = p_workspace and e.subject_member_id = p_member and e.type = 'member_status_change'
     and e.status = 'pending' and e.payload ->> 'after' = 'exited'
   order by e.created_at desc limit 1 for update;
  select * into v_member from public.members m
   where m.id = p_member and m.workspace_id = p_workspace and not m.is_kiosk
   for update;
  if v_member.id is null then raise exception 'unknown billing subject' using errcode = 'DKU04'; end if;
  if v_member.status = 'exited' then
    if public.member_erased(v_member.id) then
      raise exception 'whoever had their data erased is not made a customer' using errcode = 'DKU21';
    end if;
    -- a class guest and an applicant who was refused never were members: answered as an unknown id
    if public.member_left_on(v_member.id) is null then
      raise exception 'unknown billing subject' using errcode = 'DKU04';
    end if;
  elsif v_event is null or v_member.status not in ('active', 'paused') then
    raise exception 'somebody who has not left is not kept as a former member' using errcode = 'DKU20';
  end if;
  select * into v_party from public.billing_parties b where b.member_id = v_member.id for update;
  if coalesce(v_party.revision, 0) is distinct from coalesce(p_expected_revision, 0) then
    raise exception 'the billing identity changed since it was read' using errcode = 'DKU05', detail = coalesce(v_party.revision, 0)::text;
  end if;
  -- asked before a decision too, so that the decision finds a name
  if v_party.member_id is null then
    v_known := public.former_member_known(v_member);
    if coalesce(v_known ->> 'first_name', v_known ->> 'last_name', v_known ->> 'company', '') = '' then
      raise exception 'a billing customer needs a name or a company' using errcode = 'DKU03';
    end if;
  end if;
  if v_member.status <> 'exited' then
    update public.events set payload = payload || '{"stays_customer": true}'::jsonb where id = v_event;
    return public.command_request_end(p_workspace, p_request_id,
      jsonb_build_object('subject_id', v_member.id, 'revision', coalesce(v_party.revision, 0), 'waits', true));
  end if;
  v_party := public.former_member_party_make(v_member);
  return public.command_request_end(p_workspace, p_request_id,
    jsonb_build_object('subject_id', v_member.id, 'revision', v_party.revision, 'waits', false));
end;
$fn$;
revoke execute on function public.former_member_stays_customer_v1(uuid, uuid, integer, uuid) from public, anon;
grant execute on function public.former_member_stays_customer_v1(uuid, uuid, integer, uuid) to authenticated;
comment on function public.former_member_stays_customer_v1(uuid, uuid, integer, uuid) is
  'Keeps somebody who left as a member as a customer on the same record. The membership stays ended.';

-- A decided leaving that carries the choice makes the customer. It runs after the decision was applied (triggers of one event
-- run by name, and events_apply_validated_0181 comes first) and never stops the decision.
create or replace function public.former_member_customer_decided()
returns trigger language plpgsql security definer set search_path = public as $fn$
declare
  v_member public.members;
begin
  if new.status is not distinct from old.status or new.status <> 'confirmed' or new.type <> 'member_status_change'
     or new.payload ->> 'after' is distinct from 'exited' or new.payload -> 'stays_customer' is distinct from 'true'::jsonb then
    return new;
  end if;
  select * into v_member from public.members m
   where m.id = new.subject_member_id and m.workspace_id = new.workspace_id and m.status = 'exited' for update;
  if v_member.id is not null and not public.member_erased(v_member.id) then
    perform public.former_member_party_make(v_member);
  end if;
  return new;
end
$fn$;
revoke execute on function public.former_member_customer_decided() from public, anon, authenticated;
comment on function public.former_member_customer_decided() is
  'Carries out the choice to stay a customer when the leaving it was made with is decided.';
drop trigger if exists former_member_customer_decided on public.events;
create trigger former_member_customer_decided after update of status on public.events
  for each row execute function public.former_member_customer_decided();

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1433);
