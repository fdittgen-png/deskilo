-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_sale_called_off(p_session_id uuid, p_at timestamp with time zone DEFAULT NULL::timestamp with time zone)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  a record;
begin
  for a in select x.workspace_id, x.booking_id, x.invoice_id, x.currency, max(x.basis) as basis, sum(x.amount_minor)::bigint as worth
             from public.session_sale_allocations x join public.sessions s on s.workspace_id = x.workspace_id and s.id = x.session_id
            where s.id = p_session_id and x.source = 'course'
            group by x.workspace_id, x.booking_id, x.invoice_id, x.currency having sum(x.amount_minor) > 0 order by x.booking_id loop
    perform public.session_sale_row(a.workspace_id, 'course', null, a.invoice_id, null, a.booking_id, 'given_back', -a.worth, a.currency, a.basis, p_at);
  end loop;
end
$function$
