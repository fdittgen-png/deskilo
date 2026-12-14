-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_deposit_reconciliations_v1(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not (public.has_permission(p_workspace_id, 'viewFinances') or public.has_permission(p_workspace_id, 'manageBilling')) then
    perform public.refuse('DKN01', null, 'the deposits are read by whoever reads the finances');
  end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object(
             'deposit_id', d.id, 'member_id', b.member_id, 'member_name', i.member_name,
             'service_name', sv.name, 'starts_at', s.starts_at,
             'invoice_id', d.invoice_id, 'number', i.number, 'credit_note_id', d.credit_note_id,
             'amount_minor', d.amount_minor, 'late_minor', d.late_minor, 'currency', d.currency,
             'sources', d.late_sources, 'state', d.reconcile_state, 'reconciled_at', d.reconciled_at,
             'note', d.reconcile_note)
           order by (d.reconcile_state = 'open') desc, d.lapsed_at desc, d.id)
      from public.session_deposits d
      join public.session_bookings b on b.id = d.booking_id
      join public.sessions s on s.id = d.session_id
      join public.services sv on sv.id = s.service_id
      join public.invoices i on i.id = d.invoice_id
     where d.workspace_id = p_workspace_id and d.reconcile_state is not null), '[]'::jsonb);
end;
$function$
