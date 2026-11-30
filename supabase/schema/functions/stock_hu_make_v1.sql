-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_hu_make_v1(p_workspace_id uuid, p_request_id uuid, p_unit jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid := public.stock_ops_actor(p_workspace_id);
  v_digest text;
  v_done jsonb;
  v_loc uuid;
  v_parent uuid;
  v_id uuid;
  v_kind text;
  e jsonb;
begin
  perform public.stock_hu_require(p_workspace_id);
  if p_request_id is null or coalesce(jsonb_typeof(p_unit), '') <> 'object'
     or coalesce(jsonb_typeof(p_unit -> 'lines'), '') <> 'array' or jsonb_array_length(p_unit -> 'lines') not between 1 and 200 then
    perform public.refuse('DKG07', null, 'a unit has a request id and 1 to 200 lines');
  end if;
  v_digest := md5('hu_make|' || p_unit::text);
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'stock_hu_make', v_digest);
  if v_done is not null then return v_done; end if;
  perform public.stock_hu_lock_items(p_workspace_id, p_unit -> 'lines');
  v_loc := public.stock_hu_uuid(p_unit ->> 'location_id', 'location_id');
  if not exists (select 1 from public.stock_locations where id = v_loc and workspace_id = p_workspace_id and active) then
    perform public.refuse('DKG28', jsonb_build_object('reason', 'place'), 'a unit is at an active place of this business');
  end if;
  v_kind := coalesce(nullif(p_unit ->> 'kind', ''), 'other');
  v_parent := public.stock_hu_uuid(p_unit ->> 'parent_unit_id', 'parent_unit_id');
  if v_parent is not null then
    -- the parent locked, as a move or an unpack of it would lock it: they queue behind this one
    if (public.stock_hu_lock(p_workspace_id, v_parent, null)).parent_unit_id is not null
       or (select location_id from public.stock_handling_units where id = v_parent) <> v_loc then
      perform public.refuse('DKG28', jsonb_build_object('reason', 'parent'), 'a unit nests in an open top-level unit at the same place');
    end if;
    update public.stock_handling_units set revision = revision + 1 where id = v_parent;
  end if;
  begin
    insert into public.stock_handling_units (workspace_id, code, label_code, kind, location_id, parent_unit_id, receipt_line_id)
    values (p_workspace_id, btrim(coalesce(p_unit ->> 'code', '')), nullif(btrim(coalesce(p_unit ->> 'label_code', '')), ''), v_kind, v_loc, v_parent,
            public.stock_hu_uuid(p_unit ->> 'receipt_line_id', 'receipt_line_id'))
    returning id into v_id;
  exception
    when unique_violation then
      perform public.refuse('DKG29', jsonb_build_object('code', p_unit ->> 'code'), 'this unit code is taken');
    when check_violation then
      perform public.refuse('DKG28', jsonb_build_object('reason', 'unit'), 'a unit needs a code and a known kind');
  end;
  for e in select value from jsonb_array_elements(p_unit -> 'lines') loop
    perform public.stock_hu_add_line(p_workspace_id, v_id, v_loc, e);
  end loop;
  return public.purchase_request_end(p_workspace_id, p_request_id, 'stock_hu_make', v_digest,
    jsonb_build_object('request_id', p_request_id, 'unit', public.stock_hu_json(p_workspace_id, v_id)));
end;
$function$
