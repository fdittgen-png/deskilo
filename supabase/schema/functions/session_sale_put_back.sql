-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_sale_put_back(p_workspace_id uuid, p_entitlement_id uuid, p_invoice_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_left bigint;
  a record;
begin
  select s.left_minor into v_left from public.session_sale_state(p_workspace_id, p_entitlement_id, p_invoice_id) s;
  for a in
    select x.source, x.use_id, x.booking_id, x.invoice_id, x.currency, max(x.basis) as basis,
           -sum(x.amount_minor) filter (where x.kind = 'refund')::bigint as taken
      from public.session_sale_allocations x
     where x.workspace_id = p_workspace_id
       and case when p_entitlement_id is not null then x.entitlement_id = p_entitlement_id
                else x.entitlement_id is null and x.invoice_id = p_invoice_id end
     group by x.source, x.use_id, x.booking_id, x.invoice_id, x.currency
    having sum(x.amount_minor) filter (where x.kind = 'refund') < 0 and not bool_or(x.kind = 'given_back')
     order by max(x.ord) filter (where x.kind = 'refund') desc
  loop
    exit when coalesce(v_left, 0) <= 0;
    perform public.session_sale_row(p_workspace_id, a.source, p_entitlement_id, a.invoice_id, a.use_id, a.booking_id, 'refund',
                                    least(a.taken, v_left), a.currency, a.basis);
    v_left := v_left - least(a.taken, v_left);
  end loop;
end
$function$
