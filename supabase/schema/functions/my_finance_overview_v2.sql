-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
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
           mem.id as financial_subject_id, i.credit_of_invoice_id is not null as credits_invoice,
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
                then (select b.to_pay_back from public.invoice_balance(i.id) b) end as refund_due_cents,
           case when i.total_cents < 0
                then (select b.payout_waiting from public.invoice_balance(i.id) b) end as refund_waiting_cents,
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
      join public.members mem on mem.id = public.member_record_kept(i.member_id)
      join public.workspaces w on w.id = i.workspace_id
      left join lateral (
        select x.* from public.invoice_matches x
         where x.invoice_id = i.id order by x.matched_at desc limit 1
      ) m on true
      cross join lateral (select public.invoice_payment_received(i.id) as received) pr
      left join lateral (
        select pi.* from public.payment_intents pi
         where pi.workspace_id = i.workspace_id and pi.member_id = any (public.member_records(mem.id))
           and i.id = any (pi.claimed_invoice_ids)
           and public.payment_intent_claim_open(pi)
         order by pi.created_at desc, pi.id
         limit 1
      ) oc on true
      left join lateral (
        select pi.* from public.payment_intents pi
         where pi.workspace_id = i.workspace_id and pi.member_id = any (public.member_records(mem.id))
           and i.id = any (pi.claimed_invoice_ids)
         order by pi.created_at desc, pi.id
         limit 1
      ) latest_payment on true
      left join lateral (
        select e.id from public.events e
         where e.workspace_id = i.workspace_id and e.subject_member_id = any (public.member_records(mem.id))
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
           'still_due_cents', a.still_due_cents, 'refund_due_cents', a.refund_due_cents, 'refund_waiting_cents', a.refund_waiting_cents, 'awaiting_cents', a.awaiting_cents,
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
$function$
