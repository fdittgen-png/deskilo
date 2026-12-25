-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_sale_places(p_workspace_id uuid, p_source text, p_invoice_id uuid, p_bookings uuid[], p_basis text, p_until timestamp with time zone DEFAULT 'infinity'::timestamp with time zone)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_before int := cardinality(p_bookings);
  v_there uuid[];
  v_booking uuid;
  v_left bigint;
  v_currency text;
begin
  perform pg_advisory_xact_lock(hashtextextended('session_sale:' || p_invoice_id::text, 0));
  select array_agg(distinct a.booking_id) into v_there from public.session_sale_allocations a
   where a.workspace_id = p_workspace_id and a.invoice_id = p_invoice_id and a.entitlement_id is null;
  foreach v_booking in array p_bookings loop
    if v_there is null or v_booking <> all (v_there) then
      begin
        select s.left_minor, s.currency into v_left, v_currency from public.session_sale_state(p_workspace_id, null, p_invoice_id, p_until) s;
        perform public.session_sale_row(p_workspace_id, p_source, null, p_invoice_id, null, v_booking, 'use',
                                        case when v_left is null or v_there is not null then 0 else greatest(v_left, 0) / v_before end, v_currency,
                                        case when v_left is null or v_there is not null then 'open' else p_basis end);
      exception when raise_exception or integrity_constraint_violation or data_exception then
        perform public.session_sale_row(p_workspace_id, p_source, null, p_invoice_id, null, v_booking, 'use', 0, null, 'open');
      end;
    end if;
    v_before := v_before - 1;
  end loop;
end
$function$
