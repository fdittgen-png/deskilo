-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoices_paid_follow(p_ids uuid[])
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_id uuid;
begin
  for v_id in select x from unnest(p_ids) x order by x loop
    perform public.session_deposits_follow_settlement(v_id);
  end loop;
  for v_id in select x from unnest(p_ids) x order by x loop
    perform public.session_entitlements_follow_settlement((select i.workspace_id from public.invoices i where i.id = v_id), v_id);
  end loop;
  for v_id in select x from unnest(p_ids) x order by x loop
    perform public.session_place_purchases_follow(v_id);
  end loop;
end;
$function$
