-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.till_sales_left_out_v1(p_workspace_id uuid, p_from date, p_to date, p_issuer_site_id uuid DEFAULT NULL::uuid)
 RETURNS TABLE(currency text, sale_count bigint, sale_minor bigint, correction_count bigint, correction_minor bigint)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.command_actor(p_workspace_id,
    case when public.has_permission(p_workspace_id, 'exportData') then 'exportData' else 'viewFinances' end,
    null, 'you may not read the books');
  if p_issuer_site_id is null and p_from = date_trunc('month', p_from)::date and p_to = (p_from + make_interval(months => 1))::date - 1
     and exists (select 1 from public.workspaces w where w.id = p_workspace_id and upper(btrim(w.country_code)) = 'FR')
     and exists (select 1 from public.till_return_receipts(p_workspace_id, p_from, p_to) r where not r.left_out) then
    raise exception 'update the app first: its French sales report does not hold the sales at the till' using errcode = 'DKN02', detail = 'app_outdated';
  end if;
  return query select * from public.till_sales_not_in_returns_v1(p_workspace_id, p_from, p_to, p_issuer_site_id);
end;
$function$
