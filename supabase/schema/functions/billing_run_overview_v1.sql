-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.billing_run_overview_v1(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_rows jsonb;
begin
  if public.mcp_is_delegated() or not coalesce(public.has_permission(p_workspace_id, 'issueInvoices'), false) then
    perform public.refuse('DKN01', null, 'what was not issued is read by whoever issues invoices');
  end if;
  select coalesce(jsonb_agg(jsonb_build_object(
           'member_id', r.member_id, 'name', public.billing_customer_name(r.member_id), 'kind', r.kind, 'subject_id', r.subject_id,
           'period', r.period, 'code', r.code, 'detail', to_jsonb(array_remove(string_to_array(r.detail, ','), '')),
           'first_at', r.first_at, 'last_at', r.last_at)
           order by r.period, r.first_at, r.id), '[]'::jsonb)
    into v_rows
    from public.billing_refusals r
   where r.workspace_id = p_workspace_id and public.billing_refusal_open(r);
  return jsonb_build_object(
    'last_run', (select jsonb_build_object('looked_through', b.looked_through, 'ran_at', b.ran_at, 'issued', b.issued,
                                           'not_issued', b.not_issued)
                   from public.billing_runs b where b.workspace_id = p_workspace_id and b.ran_at is not null),
    'not_issued', jsonb_path_query_array(v_rows, '$[*] ? (@.member_id != null && @.kind != "expense_schedule")'),
    -- a planned expense is read by whoever reads the expenses
    'expenses', case when public.has_permission(p_workspace_id, 'approveExpenses')
                       or public.has_permission(p_workspace_id, 'viewFinances')
                     then jsonb_path_query_array(v_rows, '$[*] ? (@.member_id != null && @.kind == "expense_schedule")')
                     else '[]'::jsonb end,
    'failed_runs', jsonb_path_query_array(v_rows, '$[*] ? (@.member_id == null)'));
end;
$function$
