-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_sale_places(p_workspace_id uuid, p_source text, p_invoice_id uuid, p_bookings uuid[], p_basis text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_before int := cardinality(p_bookings);
  v_booking uuid;
  v_left bigint;
  v_currency text;
begin
  perform pg_advisory_xact_lock(hashtextextended('session_sale:' || p_invoice_id::text, 0));
  if exists (select 1 from public.session_sale_allocations a where a.workspace_id = p_workspace_id and a.invoice_id = p_invoice_id) then
    return;
  end if;
  foreach v_booking in array p_bookings loop
    begin
      select s.left_minor, s.currency into v_left, v_currency from public.session_sale_state(p_workspace_id, null, p_invoice_id) s;
      perform public.session_sale_row(p_workspace_id, p_source, null, p_invoice_id, null, v_booking, 'use',
                                      case when v_left is null then 0 else greatest(v_left, 0) / v_before end, v_currency,
                                      case when v_left is null then 'open' else p_basis end);
    exception when raise_exception or integrity_constraint_violation or data_exception then
      perform public.session_sale_row(p_workspace_id, p_source, null, p_invoice_id, null, v_booking, 'use', 0, null, 'open');
    end;
    v_before := v_before - 1;
  end loop;
end
$function$
