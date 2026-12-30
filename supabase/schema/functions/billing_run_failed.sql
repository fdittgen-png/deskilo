-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.billing_run_failed(p_workspace_id uuid, p_kind text, p_sqlstate text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if public.billing_run_collided(p_sqlstate) then
    raise warning 'the run % of the business % met another one and is left to the next (%)', p_kind, p_workspace_id, p_sqlstate;
    return;
  end if;
  perform public.billing_refusal_keep(p_workspace_id, null, p_kind, p_workspace_id,
                                      to_char(public.business_now(p_workspace_id) at time zone 'UTC', 'YYYY-MM'), p_sqlstate, null);
end;
$function$
