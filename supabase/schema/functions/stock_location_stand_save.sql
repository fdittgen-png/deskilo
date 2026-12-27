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
  v_old_kind text;
  v_old_id uuid;
  v_parent uuid;
begin
  select l.stands_kind, l.stands_id, l.parent_id into v_old_kind, v_old_id, v_parent
    from public.stock_locations l where l.id = p_location_id and l.workspace_id = p_workspace_id;
  v_kind := v_old_kind;
  v_id := v_old_id;
  if p_place ? 'stands_kind' or p_place ? 'stands_id' then
    v_kind := nullif(p_place ->> 'stands_kind', '');
    v_id := public.stock_config_uuid(p_place, 'stands_id', 'stands_id');
    if v_kind is null and v_id is not null then perform public.stock_config_refuse('stands_kind', 'stands_half'); end if;
    if v_kind is not null and v_id is null then perform public.stock_config_refuse('stands_id', 'stands_half'); end if;
    if v_kind not in ('site', 'level', 'office', 'desk', 'seat') then
      perform public.stock_config_refuse('stands_kind', 'stands_kind_unknown');
    end if;
    if v_id is not null and (v_kind, v_id) is distinct from (v_old_kind, v_old_id) and not exists (
         select 1 from public.place_path_seen(p_workspace_id, (select m.id from public.members m
                  where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active'), v_kind, v_id) p
          where p.seen) then
      perform public.stock_config_refuse('stands_id', 'stands_unknown');
    end if;
  end if;
  if v_kind = 'site' and v_parent is not null then
    perform public.stock_config_refuse('stands_id', 'stands_site_inside');
  end if;
  update public.stock_locations l set stands_kind = v_kind, stands_id = v_id
   where l.id = p_location_id and (v_kind, v_id) is distinct from (v_old_kind, v_old_id);
end;
$function$
