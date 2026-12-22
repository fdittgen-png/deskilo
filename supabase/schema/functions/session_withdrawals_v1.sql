-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_withdrawals_v1(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if public.mcp_is_delegated() or not (public.has_permission(p_workspace_id, 'viewFinances')
                                       or public.has_permission(p_workspace_id, 'issueInvoices')) then
    perform public.refuse('DKN01', null, 'the notices are read by whoever reads the invoices');
  end if;
  return coalesce((
    select jsonb_agg(public.session_withdrawal_answer(n)
                     order by public.session_withdrawal_state(n.id) in ('settled', 'declined'), n.received_at desc, n.id)
      from public.session_withdrawal_notices n where n.workspace_id = p_workspace_id), '[]'::jsonb);
end;
$function$
