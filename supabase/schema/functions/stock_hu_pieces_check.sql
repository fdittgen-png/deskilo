-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_hu_pieces_check()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_unit text;
begin
  select u.code into v_unit
    from public.stock_handling_unit_pieces p
    join public.stock_handling_unit_lines l on l.workspace_id = p.workspace_id and l.id = p.unit_line_id
    join public.stock_handling_units u on u.workspace_id = l.workspace_id and u.id = l.unit_id
   where p.piece_id = new.id and u.state = 'open' and (new.state <> 'in_stock' or new.location_id <> u.location_id);
  if v_unit is not null then
    perform public.refuse('DKG03', jsonb_build_object('piece_id', new.id, 'location_id', new.location_id, 'units', v_unit),
      'this piece is packed in a unit: move or unpack the unit');
  end if;
  return null;
end;
$function$
