-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_sale_take_back(p_workspace_id uuid, p_entitlement_id uuid, p_invoice_id uuid, p_until timestamp with time zone DEFAULT 'infinity'::timestamp with time zone)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_over bigint;
  a record;
begin
  select -s.left_minor into v_over from public.session_sale_state(p_workspace_id, p_entitlement_id, p_invoice_id, p_until) s;
  if coalesce(v_over, 0) <= 0 then
    return;
  end if;
  for a in
    select x.source, x.use_id, x.booking_id, x.invoice_id, x.currency, max(x.basis) as basis, sum(x.amount_minor)::bigint as worth
      from public.session_sale_allocations x
     where x.workspace_id = p_workspace_id
       and case when p_entitlement_id is not null then x.entitlement_id = p_entitlement_id
                else x.entitlement_id is null and x.invoice_id = p_invoice_id end
     group by x.source, x.use_id, x.booking_id, x.invoice_id, x.currency having sum(x.amount_minor) > 0
     order by max(x.ord) filter (where x.kind in ('use', 'moved')) desc
  loop
    exit when v_over <= 0;
    perform public.session_sale_row(p_workspace_id, a.source, p_entitlement_id, a.invoice_id, a.use_id, a.booking_id, 'refund',
                                    -least(a.worth, v_over), a.currency, a.basis, least(p_until, public.business_now(p_workspace_id)));
    v_over := v_over - least(a.worth, v_over);
  end loop;
end
$function$
