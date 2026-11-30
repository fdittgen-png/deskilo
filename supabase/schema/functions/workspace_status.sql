-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.workspace_status(p_workspace_id uuid, p_from text, p_to text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_out jsonb; v_currency text;
begin
  if not public.has_permission(p_workspace_id, 'viewFinances') then raise exception 'admins only' using errcode = 'DKN01'; end if;
  if p_from !~ '^[0-9]{4}-[0-9]{2}$' or p_to !~ '^[0-9]{4}-[0-9]{2}$' or p_from > p_to then
    raise exception 'periods must be YYYY-MM, from <= to';
  end if;
  select currency_code into v_currency from public.workspaces where id = p_workspace_id;
  select jsonb_build_object(
    'from', p_from, 'to', p_to, 'currency', v_currency,
    'revenue', jsonb_build_object(
      'invoiced_cents', coalesce((select sum(total_cents) from public.invoices i
         where i.workspace_id = p_workspace_id and i.voided_at is null and i.kind <> 'settlement'
           and i.period between p_from and p_to and i.total_cents > 0), 0),
      'credit_notes_cents', coalesce((select -sum(total_cents) from public.invoices i
         where i.workspace_id = p_workspace_id and i.voided_at is null and i.kind <> 'settlement'
           and i.period between p_from and p_to and i.total_cents < 0), 0),
      'by_kind', coalesce((select jsonb_object_agg(k, t) from (select i.kind k, sum(i.total_cents) t from public.invoices i
         where i.workspace_id = p_workspace_id and i.voided_at is null and i.kind <> 'settlement'
           and i.period between p_from and p_to group by i.kind) q), '{}'::jsonb),
      'repartition_charges_cents', coalesce((select sum(amount_cents) from public.ledger_entries l
         where l.workspace_id = p_workspace_id and l.kind = 'charge' and l.category = 'adjustment'
           and l.period between p_from and p_to
           and exists (select 1 from public.expense_repartitions r where r.event_id = l.event_id)), 0)),
    'payments', jsonb_build_object(
      'matched_cents', coalesce((select sum(mp.amount_cents) from public.invoice_match_payments mp
         where mp.workspace_id = p_workspace_id
           and to_char(mp.matched_at at time zone coalesce((select timezone from public.workspaces where id = p_workspace_id), 'UTC'), 'YYYY-MM') between p_from and p_to), 0),
      'received_cents', coalesce((select sum(amount_cents) from public.ledger_entries l
         where l.workspace_id = p_workspace_id and l.kind = 'credit' and l.category = 'payment'
           and l.period between p_from and p_to), 0)),
    'expenses', jsonb_build_object(
      'reimbursed_cents', coalesce((select sum(amount_cents) from public.ledger_entries l
         where l.workspace_id = p_workspace_id and l.kind = 'credit' and l.category = 'expense'
           and l.period between p_from and p_to), 0),
      'repartitioned_cents', coalesce((select sum(amount_cents) from public.expense_repartitions r
         where r.workspace_id = p_workspace_id and r.status = 'confirmed' and r.period between p_from and p_to), 0),
      'awaiting_cents', coalesce((select sum(o.amount_cents) from public.expense_occurrences o
         where o.workspace_id = p_workspace_id and o.status in ('awaiting_member','pending_validation')
           and to_char(o.due_on, 'YYYY-MM') between p_from and p_to), 0),
      'credits_granted_cents', coalesce((select sum(amount_cents) from public.ledger_entries l
         where l.workspace_id = p_workspace_id and l.kind = 'credit' and l.category = 'adjustment'
           and l.period between p_from and p_to), 0)),
    'members', coalesce((select jsonb_agg(jsonb_build_object(
        'member_id', m.id, 'member_number', m.member_number,
        'name', coalesce(nullif(m.managed_name, ''), nullif(public.profile_full_name(p), ''), p.display_name, ''),
        'subscription_pct', coalesce(m.subscription_pct, 100),
        'invoiced_cents', coalesce((select sum(total_cents) from public.invoices i where i.member_id = m.id and i.voided_at is null and i.kind <> 'settlement' and i.period between p_from and p_to), 0),
        'paid_cents', coalesce((select sum(amount_cents) from public.ledger_entries l where l.member_id = m.id and l.kind = 'credit' and l.category = 'payment' and l.period between p_from and p_to), 0),
        'reimbursed_cents', coalesce((select sum(amount_cents) from public.ledger_entries l where l.member_id = m.id and l.kind = 'credit' and l.category = 'expense' and l.period between p_from and p_to), 0),
        'credits_cents', coalesce((select sum(amount_cents) from public.ledger_entries l where l.member_id = m.id and l.kind = 'credit' and l.category = 'adjustment' and l.period between p_from and p_to), 0),
        'charged_cents', coalesce((select sum(amount_cents) from public.ledger_entries l where l.member_id = m.id and l.kind = 'charge' and l.period between p_from and p_to), 0)
      ) order by m.member_number)
      from public.members m left join public.profiles p on p.id = m.user_id
      where m.workspace_id = p_workspace_id and m.status = 'active' and not m.is_kiosk), '[]'::jsonb)
  ) into v_out;
  return v_out;
end;
$function$
