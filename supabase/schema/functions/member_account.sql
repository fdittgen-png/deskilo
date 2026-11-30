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
begin
  select * into v_member from public.members where id = p_member_id;
  if v_member.id is null then raise exception 'unknown member'; end if;
  if not public.may_view_member_finances(p_member_id) then
    raise exception 'not your account';
  end if;

  -- Credit on account: unconsumed, not baked into an issued invoice,
  -- and genuinely SPARE — an avoir (adjustment) of any month, or a
  -- payment left over from a PAST month. A payment declared for the
  -- running month is not spare: it offsets that month's upcoming
  -- invoice and stays an ordinary payment on the bill.
  select coalesce(sum(le.amount_cents - public.payment_used_cents(le.id)), 0) into v_credit
  from public.ledger_entries le
  where le.member_id = p_member_id
    and le.kind = 'credit' and le.category in ('payment', 'adjustment')
    and (le.category = 'adjustment' or le.allocation_mode = 'explicit'
         or le.period < to_char(now(), 'YYYY-MM'))
    and le.amount_cents > public.payment_used_cents(le.id)
    and not exists (
      select 1 from public.invoices i
      where le.allocation_mode = 'legacy' and i.member_id = p_member_id
        and i.period = le.period
        and i.voided_at is null
        and i.issued_at > le.created_at);

  -- Open POSITIVE invoices (not voided, not replaced) at their
  -- remaining value; pending matches settle nothing yet.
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
           i.total_cents - case
             when m.invoice_id is not null and m.status = 'confirmed'
                  and m.resolution = 'under_accepted'
                  and m.writeoff_at is null then m.paid_cents
             else 0 end as remaining
    from public.invoices i
    left join public.invoice_matches m on m.invoice_id = i.id
    where i.member_id = p_member_id
      and i.total_cents > 0
      and i.voided_at is null
      and not exists (select 1 from public.invoices r
                       where r.replaces_invoice_id = i.id
                         and r.voided_at is null)
      and (m.invoice_id is null
           or m.status = 'pending'
           or (m.resolution = 'under_accepted' and m.writeoff_at is null))
  ) o;

  -- Refunds due: open credit notes (negative, unmatched).
  select coalesce(sum(-i.total_cents), 0) into v_refunds
  from public.invoices i
  where i.member_id = p_member_id
    and i.total_cents < 0
    and i.voided_at is null
    and not exists (select 1 from public.invoice_matches m
                     where m.invoice_id = i.id);

  return jsonb_build_object(
    'credit_cents', v_credit,
    'open_invoices', v_open,
    'open_total_cents', v_open_total,
    'refunds_due_cents', v_refunds,
    'net_position_cents', v_credit + v_refunds - v_open_total
  );
end;
$function$
