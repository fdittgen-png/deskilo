-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_sale_credited(p_workspace_id uuid, p_invoice_id uuid, p_put_back boolean DEFAULT false, p_until timestamp with time zone DEFAULT 'infinity'::timestamp with time zone)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_id uuid;
begin
  for v_id in select e.id from public.session_entitlements e
               where e.workspace_id = p_workspace_id and e.source_invoice_id = p_invoice_id order by e.id for update loop
    if p_put_back then
      perform public.session_sale_put_back(p_workspace_id, v_id, null);
    else
      perform public.session_sale_take_back(p_workspace_id, v_id, null, p_until);
    end if;
  end loop;
  perform pg_advisory_xact_lock(hashtextextended('session_sale:' || p_invoice_id::text, 0));
  if exists (select 1 from public.session_sale_allocations a
              where a.workspace_id = p_workspace_id and a.invoice_id = p_invoice_id and a.entitlement_id is null) then
    if p_put_back then
      perform public.session_sale_put_back(p_workspace_id, null, p_invoice_id);
    else
      perform public.session_sale_take_back(p_workspace_id, null, p_invoice_id, p_until);
    end if;
  end if;
end
$function$
