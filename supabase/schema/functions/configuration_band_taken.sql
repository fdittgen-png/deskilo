-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.configuration_band_taken(p_workspace_id uuid, p_spec jsonb, p_row jsonb, p_taken uuid[])
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (
    select 1 from public.price_rule_lines l, (select public.configuration_list_columns(p_workspace_id, p_spec, p_row) as c) x
     where l.workspace_id = p_workspace_id and l.active and l.practitioner_id is null and l.id <> all (p_taken) and l.unit = p_row->>'unit'
       and coalesce(l.product_id, l.level_id, l.office_id, l.desk_id, l.seat_id, l.session_room_id)::text
         = coalesce(x.c->>'product_id', x.c->>'level_id', x.c->>'office_id', x.c->>'desk_id', x.c->>'seat_id', x.c->>'session_room_id')
       and l.from_units <= coalesce((p_row->>'to_units')::int, 2147483647) and coalesce(l.to_units, 2147483647) >= (p_row->>'from_units')::int);
$function$
