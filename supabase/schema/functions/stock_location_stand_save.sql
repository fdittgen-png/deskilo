-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_location_stand_save(p_workspace_id uuid, p_location_id uuid, p_place jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_kind text;
  v_id uuid;
  v_parent uuid;
begin
  select l.stands_kind, l.stands_id, l.parent_id into v_kind, v_id, v_parent
    from public.stock_locations l where l.id = p_location_id and l.workspace_id = p_workspace_id;
  if p_place ? 'stands_kind' or p_place ? 'stands_id' then
    v_kind := nullif(p_place ->> 'stands_kind', '');
    v_id := public.stock_config_uuid(p_place, 'stands_id', 'stands_id');
    if v_kind is null and v_id is not null then perform public.stock_config_refuse('stands_kind', 'stands_half'); end if;
    if v_kind is not null and v_id is null then perform public.stock_config_refuse('stands_id', 'stands_half'); end if;
    if v_kind not in ('site', 'level', 'office', 'desk', 'seat') then
      perform public.stock_config_refuse('stands_kind', 'stands_kind_unknown');
    end if;
    if v_id is not null and not exists (select 1 from public.place_path(p_workspace_id, v_kind, v_id, null) p where p.id = v_id) then
      perform public.stock_config_refuse('stands_id', 'stands_unknown');
    end if;
  end if;
  if v_kind = 'site' and v_parent is not null then
    perform public.stock_config_refuse('stands_id', 'stands_site_inside');
  end if;
  update public.stock_locations l set stands_kind = v_kind, stands_id = v_id
   where l.id = p_location_id and (l.stands_kind, l.stands_id) is distinct from (v_kind, v_id);
end;
$function$
