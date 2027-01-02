-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.customer_statement_moves(p_workspace_id uuid, p_member_id uuid, p_prev jsonb, p_next jsonb, p_at timestamp with time zone, p_tz text)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with keys as (
    select k from jsonb_object_keys(p_prev) k union select k from jsonb_object_keys(p_next) k
  ),
  ch as (
    select coalesce(p_next -> k, p_prev -> k) as it,
           coalesce((p_prev -> k ->> 'amount_cents')::bigint, 0) as pa,
           coalesce((p_next -> k ->> 'amount_cents')::bigint, 0) as na
      from keys
  ),
  moved as (
    select ch.*, it ->> 'currency' as currency, it ->> 'kind' as kind, (it ->> 'item_id')::uuid as id
      from ch where ch.pa <> ch.na
  ),
  named as (
    select m.*,
      case m.kind
        when 'invoice' then
          case
            when m.pa = 0 and i.issued_at = p_at then case when i.total_cents < 0 then 'credit_note' else 'invoice' end
            when m.na = 0 and i.voided_at = p_at then 'voided'
            when m.na = 0 and exists (select 1 from public.invoices s
                                       where s.id = i.settled_by_invoice_id and s.issued_at = p_at) then 'settled'
            when abs(m.na) > abs(m.pa) then 'reopened'
            when exists (select 1 from public.invoice_members_matches_at(p_workspace_id, public.member_records(p_member_id), p_at + interval '1 microsecond') x
                          where x.invoice_id = m.id and x.writeoff_at is not null)
             and not exists (select 1 from public.invoice_members_matches_at(p_workspace_id, public.member_records(p_member_id), p_at) x
                              where x.invoice_id = m.id and x.writeoff_at is not null) then 'written_off'
            else 'paid'
          end
        else
          case
            when m.pa = 0 and le.created_at = p_at then case le.category when 'payment' then 'payment' else 'credit' end
            when exists (select 1 from public.ledger_credit_moves cm
                          where (cm.from_credit_id = m.id or cm.reversal_ledger_id = m.id) and cm.moved_at = p_at) then 'moved'
            when exists (select 1 from public.invoices x
                          where x.id = public.credit_held_by(le.id, p_at + make_interval(secs => 0.000001)) and x.issued_at = p_at) then 'applied'
            when abs(m.na) < abs(m.pa) and public.purchase_credit_paid(m.id, p_at + make_interval(secs => 0.000001))
                                            <> public.purchase_credit_paid(m.id, p_at) then 'refunded'
            when abs(m.na) > abs(m.pa) then 'freed'
            else 'allocated'
          end
      end as what,
      case m.kind
        when 'invoice' then
          coalesce(case when m.na < m.pa and i.total_cents > 0 then (
                     select max(coalesce(pl.occurred_on, (pl.created_at at time zone p_tz)::date))
                       from public.invoice_members_counted_payments_at(p_workspace_id, public.member_records(p_member_id), p_at + interval '1 microsecond') pt
                       join public.ledger_entries pl on pl.id = pt.payment_ledger_id
                      where pt.invoice_id = m.id) end,
                   (i.issued_at at time zone p_tz)::date)
        else coalesce(le.occurred_on, (le.created_at at time zone p_tz)::date)
      end as own_on,
      coalesce(m.it -> 'line' ->> 'number', m.it -> 'line' ->> 'description', '') as label
      from moved m
      left join public.invoices i on m.kind = 'invoice' and i.id = m.id
      left join public.ledger_entries le on m.kind = 'credit' and le.id = m.id
  ),
  -- the credit notes used up by an invoice written off at this moment: part of its line, not a line of their own
  used_up as (
    select x.id, w.id as invoice_id, x.na - x.pa as cents
      from named x
      join public.invoices c on x.kind = 'invoice' and x.what = 'paid' and c.id = x.id and c.total_cents < 0
      join named w on w.kind = 'invoice' and w.what = 'written_off' and w.id = c.credit_of_invoice_id
  )
  select coalesce(jsonb_agg(jsonb_build_object(
           'at', p_at, 'decided_on', (p_at at time zone p_tz)::date, 'own_on', n.own_on,
           'currency', n.currency, 'kind', n.kind, 'item_id', n.id, 'label', n.label,
           'what', n.what, 'amount_cents', n.na - n.pa + coalesce((select sum(u.cents) from used_up u where u.invoice_id = n.id), 0))
           order by n.kind desc, n.label, n.id), '[]'::jsonb)
    from named n where not exists (select 1 from used_up u where u.id = n.id);
$function$
