-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.billing_invoice_try(p_workspace_id uuid, p_member_id uuid, p_period text, p_kind text, p_allow_zero boolean)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_state text;
  v_detail text;
begin
  -- nothing to say: invoiced already, not there in the month, or paused when it began
  if public.billing_month_done(p_member_id, p_period, p_kind)
     or not public.billing_month_owed(p_member_id, p_period, p_kind) then
    return false;
  end if;
  if not p_allow_zero and jsonb_array_length(public.invoice_lines_for(p_member_id, p_period, p_kind)) = 0 then
    delete from public.billing_refusals r
     where r.workspace_id = p_workspace_id and r.kind = p_kind and r.subject_id = p_member_id and r.period = p_period;
    return false;
  end if;
  perform public.create_invoice(p_workspace_id, p_member_id, p_period, null, false, p_kind, p_allow_zero);
  return true;
exception when others then
  if public.billing_run_collided(sqlstate) then raise; end if;
  get stacked diagnostics v_state = returned_sqlstate, v_detail = pg_exception_detail;
  perform public.billing_refusal_keep(p_workspace_id, p_member_id, p_kind, p_member_id, p_period, v_state, v_detail);
  return false;
end;
$function$
