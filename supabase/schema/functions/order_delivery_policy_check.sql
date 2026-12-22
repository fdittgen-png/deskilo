-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.order_delivery_policy_check(p_order_id uuid, p_lines jsonb)
 RETURNS void
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_due jsonb;
  v_part text;
  v_missing text;
begin
  select public.customer_order_delivery(o) -> 'lines' into v_due from public.customer_orders o where o.id = p_order_id;
  with due as (
    select d.line_id, d."left", d.allowed, d.together, w.quantity
      from jsonb_to_recordset(coalesce(v_due, '[]'::jsonb))
             as d (line_id text, "left" numeric, allowed boolean, together boolean)
      left join (select nullif(e ->> 'line_id', '')::uuid::text as line_id, nullif(e ->> 'quantity', '')::numeric as quantity
                   from jsonb_array_elements(p_lines) e) w on w.line_id = d.line_id
     where d."left" > 0
  )
  select min(due.line_id || ':' || trim_scale(due."left")::text)
           filter (where not due.allowed and due.quantity > 0 and due.quantity < due."left"),
         string_agg(due.line_id || ':' || trim_scale(due."left")::text, ',' order by due.line_id)
           filter (where due.together and due.quantity is null)
    into v_part, v_missing
    from due;
  if v_part is not null then
    raise exception 'a line without partial delivery leaves whole' using errcode = 'DKJ05', detail = v_part;
  end if;
  if v_missing is not null then
    raise exception 'an order without partial delivery leaves in one delivery' using errcode = 'DKJ06', detail = v_missing;
  end if;
end;
$function$
