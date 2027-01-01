-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.workspace_status(p_workspace_id uuid, p_from text, p_to text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_out jsonb; v_currency text; v_invoiced jsonb; v_of_member jsonb;
begin
  if not public.has_permission(p_workspace_id, 'viewFinances') then raise exception 'admins only' using errcode = 'DKN01'; end if;
  if p_from !~ '^[0-9]{4}-(0[1-9]|1[0-2])$' or p_to !~ '^[0-9]{4}-(0[1-9]|1[0-2])$' or p_from > p_to then
    raise exception 'periods must be YYYY-MM, from <= to' using errcode = 'DKN02', detail = 'period';
  end if;
  select currency_code into v_currency from public.workspaces where id = p_workspace_id;
  -- read once: the invoices of the months, their kinds, and what each member was invoiced
  with counted as (
    select i.member_id, i.kind, i.total_cents from public.invoiced_in(p_workspace_id, p_from, p_to) i
  )
  select (select jsonb_build_object('invoiced', coalesce(sum(c.total_cents) filter (where c.total_cents > 0), 0),
                                    'credited', coalesce(-sum(c.total_cents) filter (where c.total_cents < 0), 0)) from counted c)
           || jsonb_build_object('by_kind', (select jsonb_object_agg(k.kind, k.total)
                from (select c.kind, sum(c.total_cents) as total from counted c group by c.kind) k)),
         (select jsonb_object_agg(k.member_id, k.total)
            from (select c.member_id, sum(c.total_cents) as total from counted c where c.member_id is not null group by c.member_id) k)
    into v_invoiced, v_of_member;
  select jsonb_build_object(
    'from', p_from, 'to', p_to, 'currency', v_currency,
    'revenue', jsonb_build_object(
      'invoiced_cents', v_invoiced -> 'invoiced',
      'credit_notes_cents', v_invoiced -> 'credited',
      'by_kind', coalesce(nullif(v_invoiced -> 'by_kind', 'null'::jsonb), '{}'::jsonb),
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
        'invoiced_cents', coalesce(v_of_member -> m.id::text, '0'::jsonb),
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
