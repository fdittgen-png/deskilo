-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.rental_charge_lines(p_workspace_id uuid, p_member_id uuid, p_lines jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_uuid constant text := '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$';
  v_ids uuid[];
  v_seen uuid[] := '{}';
  v_missing text[] := '{}';
  v_out jsonb := '[]'::jsonb;
  v_line jsonb;
  v_idx integer := 0;
  v_ref text;
  v_charge public.reservation_charges;
  v_invoice uuid;
begin
  select array_agg(case when e ->> 'reservation_charge_id' ~ v_uuid then (e ->> 'reservation_charge_id')::uuid end)
    into v_ids from jsonb_array_elements(p_lines) e
   where jsonb_typeof(e) = 'object' and nullif(e ->> 'reservation_charge_id', '') is not null;
  if v_ids is null then return jsonb_build_object('lines', p_lines, 'missing', '[]'::jsonb); end if;
  perform 1 from public.reservation_charges c
    where c.workspace_id = p_workspace_id and c.id = any(v_ids) order by c.id for update;
  for v_line in select e from jsonb_array_elements(p_lines) with ordinality t(e, o) order by o loop
    v_idx := v_idx + 1;
    v_ref := case when jsonb_typeof(v_line) = 'object' then nullif(v_line ->> 'reservation_charge_id', '') end;
    if v_ref is not null then
      v_charge := null;
      if v_ref ~ v_uuid then
        select c.* into v_charge from public.reservation_charges c
         where c.id = v_ref::uuid and c.workspace_id = p_workspace_id and c.member_id = p_member_id
           and (c.invoice_id is not null or public.reservation_charge_by_itself(c));
      end if;
      if v_charge.id is null then
        v_missing := v_missing || ('line_' || v_idx || '_rental');
      elsif v_charge.id = any(v_seen) then
        v_missing := v_missing || ('line_' || v_idx || '_rental_twice');
      else
        v_invoice := coalesce(v_charge.invoice_id, public.reservation_charge_month_invoice(v_charge));
        if v_invoice is not null then perform public.rental_charge_invoiced_refuse(v_charge, v_invoice); end if;
        if v_charge.reversed_at is not null or not public.reservation_charge_counts(v_charge) then
          v_missing := v_missing || ('line_' || v_idx || '_rental_cancelled');
        else
          v_line := public.rental_charge_line(v_line, v_charge);
        end if;
        v_seen := v_seen || v_charge.id;
      end if;
    end if;
    v_out := v_out || jsonb_build_array(v_line);
  end loop;
  return jsonb_build_object('lines', v_out, 'missing', to_jsonb(v_missing));
end
$function$
