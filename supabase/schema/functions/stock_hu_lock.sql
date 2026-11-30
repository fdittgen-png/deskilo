-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_hu_lock(p_workspace_id uuid, p_unit uuid, p_revision integer)
 RETURNS stock_handling_units
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_u public.stock_handling_units;
begin
  select * into v_u from public.stock_handling_units where id = p_unit and workspace_id = p_workspace_id for update;
  if v_u.id is null then
    perform public.refuse('DKG28', jsonb_build_object('reason', 'unit_unknown', 'unit_id', p_unit), 'not a handling unit of this business');
  end if;
  if v_u.state <> 'open' or (p_revision is not null and v_u.revision <> p_revision) then
    perform public.refuse('DKG27', jsonb_build_object('unit_id', v_u.id, 'state', v_u.state, 'location_id', v_u.location_id,
      'revision', v_u.revision), 'the unit changed since it was read');
  end if;
  return v_u;
end;
$function$
