-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.member_account(p_member_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_member public.members;
  v_credit int;
  v_refunds int;
  v_open jsonb;
  v_open_total int;
  -- the month that runs in the member's business
  v_month text;
begin
  select * into v_member from public.members where id = p_member_id;
  if v_member.id is null then raise exception 'unknown member' using errcode = 'DKN01'; end if;
  if not public.may_view_member_finances(p_member_id) then
    raise exception 'not your account' using errcode = 'DKN01';
  end if;
  v_month := to_char(public.workspace_today(v_member.workspace_id), 'YYYY-MM');

  -- Credit on account: unconsumed, not baked into an issued invoice,
  -- and genuinely SPARE — an avoir (adjustment) of any month, or a
  -- payment left over from a PAST month. A payment declared for the
  -- running month is not spare: it offsets that month's upcoming
  -- invoice and stays an ordinary payment on the bill.
  -- An approved expense waits in the same way and counts with what is not paid back.
  select coalesce(sum(le.amount_cents - public.payment_used_cents(le.id)
                      - case when le.category = 'expense' then public.purchase_credit_paid(le.id) else 0 end), 0) into v_credit
  from public.ledger_entries le
  where le.member_id = any (public.member_records(p_member_id))
    and le.kind = 'credit' and le.category in ('payment', 'adjustment', 'expense')
    and (le.category = 'adjustment' or le.allocation_mode = 'explicit'
         or le.period < v_month)
    and le.amount_cents > public.payment_used_cents(le.id)
    -- a payment that went to another customer is theirs
    and not exists (select 1 from public.ledger_credit_moves cm where le.id in (cm.from_credit_id, cm.reversal_ledger_id))
    and public.credit_held_by(le.id) is null;

  -- Open POSITIVE invoices (not voided, not replaced) at their
  -- remaining value; pending matches settle nothing yet. A settled
  -- invoice keeps what its payments did not cover: its credit note,
  -- counted below, covers that.
  select coalesce(jsonb_agg(jsonb_build_object(
           'invoice_id', o.id, 'number', o.number, 'period', o.period,
           'total_cents', o.total_cents, 'paid_cents', o.paid,
           'remaining_cents', o.remaining) order by o.issued_at),
         '[]'::jsonb),
         coalesce(sum(o.remaining), 0)
    into v_open, v_open_total
  from (
    select i.id, i.number, i.period, i.total_cents, i.issued_at,
           coalesce(m.paid_cents, 0) as paid,
           case when m.status = 'confirmed'
                then greatest(i.total_cents - m.paid_cents
                       -- what of the payments was kept as a credit on the account paid nothing here
                       + coalesce((select sum(le.amount_cents) from public.invoice_match_payments p
                                     join public.ledger_entries le on le.id = p.credit_ledger_id
                                    where p.invoice_id = i.id and le.kind = 'credit' and le.category = 'adjustment'
                                      and public.invoice_match_event_status_at(p.event_id, 'infinity')
                                          is distinct from 'pending'), 0), 0)
                else i.total_cents end as remaining
    from public.invoices i
    left join public.invoice_matches m on m.invoice_id = i.id
    where i.member_id = any (public.member_records(p_member_id))
      and i.total_cents > 0
      and i.voided_at is null and i.settled_by_invoice_id is null
      and not exists (select 1 from public.invoices r
                       where r.replaces_invoice_id = i.id
                         and r.voided_at is null)
      and m.writeoff_at is null
  ) o where o.remaining > 0;

  -- Refunds due: what of each live credit note is not paid back.
  select coalesce(sum(greatest(-i.total_cents - case when m.invoice_id is null then 0
                                                     when m.resolution = 'refunded' then abs(m.paid_cents)
                                                     else -i.total_cents end, 0)), 0) into v_refunds
  from public.invoices i
  left join public.invoice_matches m on m.invoice_id = i.id
  where i.member_id = any (public.member_records(p_member_id))
    and i.total_cents < 0
    and i.voided_at is null and i.settled_by_invoice_id is null;

  return jsonb_build_object(
    'credit_cents', v_credit,
    'open_invoices', v_open,
    'open_total_cents', v_open_total,
    'refunds_due_cents', v_refunds,
    'net_position_cents', v_credit + v_refunds - v_open_total
  );
end;
$function$
