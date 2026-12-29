-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.sweep_billing_invoices(p_workspace_id uuid DEFAULT NULL::uuid)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_ws uuid;
  v_total int := 0;
begin
  if auth.uid() is not null then
    if p_workspace_id is null then
      raise exception 'workspace required' using errcode = 'DKX13', detail = 'request';
    end if;
    if not public.has_permission(p_workspace_id, 'issueInvoices') then
      raise exception 'not an admin of this workspace' using errcode = 'DKN01';
    end if;
  end if;
  -- every business, also one that issues nothing by itself: its day moves on; in the order of their ids, as every run locks them
  for v_ws in
    select w.id from public.workspaces w where (p_workspace_id is null and not public.business_at_rest(w.id)) or w.id = p_workspace_id order by w.id
  loop
    begin
      v_total := v_total + public.billing_business_run(v_ws);
      perform public.billing_run_went_through(v_ws, 'invoice_run');
    exception when others then
      -- nothing of this business stays, its day neither: the next run makes it up
      perform public.billing_run_failed(v_ws, 'invoice_run', sqlstate);
    end;
  end loop;
  return v_total;
end;
$function$
