-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.save_item_dimension_v1(p_workspace_id uuid, p_dimension_id uuid, p_expected_revision integer, p_request_id uuid, p_dimension jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_digest text;
  v_done public.purchase_requests;
  v_old public.item_dimensions;
  v_name text;
  v_active boolean;
  v_values jsonb := coalesce(p_dimension -> 'values', '[]'::jsonb);
  v_labels text[] := array[]::text[];
  e jsonb;
  i int := 0;
  v_label text;
  v_vid uuid;
  v_id uuid;
  v_rev int;
  v_result jsonb;
begin
  perform public.stock_config_actor(p_workspace_id);
  if p_request_id is null or coalesce(jsonb_typeof(p_dimension), '') <> 'object'
     or jsonb_typeof(v_values) <> 'array' or jsonb_array_length(v_values) > 200
     or (p_dimension_id is null) <> (p_expected_revision is null) then
    perform public.stock_config_refuse('request', 'malformed');
  end if;
  v_digest := md5('item_dimension_save|' || coalesce(p_dimension_id::text, '') || '|'
                  || coalesce(p_expected_revision::text, '') || '|' || p_dimension::text);
  perform pg_advisory_xact_lock(
    hashtextextended('purchase_request:' || p_workspace_id::text || p_request_id::text, 0));
  select * into v_done from public.purchase_requests
   where workspace_id = p_workspace_id and request_id = p_request_id;
  if v_done.id is not null then
    if v_done.operation <> 'item_dimension_save' or v_done.digest <> v_digest then
      raise exception 'this request id was already used for a different request' using errcode = 'DKG07';
    end if;
    return v_done.result || jsonb_build_object('replayed', true);
  end if;
  if p_dimension_id is not null then
    select * into v_old from public.item_dimensions
     where id = p_dimension_id and workspace_id = p_workspace_id for update;
    if v_old.id is null then raise exception 'not a dimension of this business' using errcode = 'DKG04'; end if;
    if v_old.revision <> p_expected_revision then
      raise exception 'this dimension changed since it was read' using errcode = 'DKG10';
    end if;
  end if;
  v_name := btrim(coalesce(p_dimension ->> 'name', v_old.name, ''));
  v_active := coalesce((p_dimension ->> 'active')::boolean, v_old.active, true);
  if char_length(v_name) not between 1 and 60 then perform public.stock_config_refuse('name', 'name_malformed'); end if;
  if exists (select 1 from public.item_dimensions d where d.workspace_id = p_workspace_id and d.name = v_name
              and d.id is distinct from p_dimension_id) then
    perform public.stock_config_refuse('name', 'name_duplicate');
  end if;
  for e in select value from jsonb_array_elements(v_values) loop
    i := i + 1;
    v_label := btrim(coalesce(e ->> 'label', ''));
    if char_length(v_label) not between 1 and 60 then
      perform public.stock_config_refuse(format('values[%s].label', i - 1), 'name_malformed');
    end if;
    if v_label = any (v_labels) then
      perform public.stock_config_refuse(format('values[%s].label', i - 1), 'name_duplicate');
    end if;
    v_labels := v_labels || v_label;
    v_vid := nullif(e ->> 'id', '')::uuid;
    if v_vid is not null and not exists (select 1 from public.item_dimension_values x
         where x.id = v_vid and x.dimension_id = p_dimension_id and x.workspace_id = p_workspace_id) then
      perform public.stock_config_refuse(format('values[%s].id', i - 1), 'value_foreign');
    end if;
    -- a value left out of the list is deactivated and keeps its label
    if p_dimension_id is not null and exists (select 1 from public.item_dimension_values x
         where x.dimension_id = p_dimension_id and x.label = v_label and x.id is distinct from v_vid) then
      perform public.stock_config_refuse(format('values[%s].label', i - 1), 'name_duplicate');
    end if;
  end loop;

  if p_dimension_id is null then
    insert into public.item_dimensions (workspace_id, name, active) values (p_workspace_id, v_name, v_active)
    returning id, revision into v_id, v_rev;
  else
    update public.item_dimensions set name = v_name, active = v_active, revision = revision + 1
     where id = p_dimension_id returning id, revision into v_id, v_rev;
    update public.item_dimension_values set active = false
     where dimension_id = v_id
       and id not in (select nullif(x ->> 'id', '')::uuid from jsonb_array_elements(v_values) x
                       where nullif(x ->> 'id', '') is not null);
  end if;
  for e in select value from jsonb_array_elements(v_values) loop
    v_vid := nullif(e ->> 'id', '')::uuid;
    if v_vid is null then
      insert into public.item_dimension_values (workspace_id, dimension_id, label, active)
      values (p_workspace_id, v_id, btrim(e ->> 'label'), coalesce((e ->> 'active')::boolean, true));
    else
      update public.item_dimension_values
         set label = btrim(e ->> 'label'), active = coalesce((e ->> 'active')::boolean, true)
       where id = v_vid;
    end if;
  end loop;
  v_result := jsonb_build_object('dimension_id', v_id, 'revision', v_rev, 'replayed', false);
  insert into public.purchase_requests (workspace_id, request_id, operation, digest, result)
  values (p_workspace_id, p_request_id, 'item_dimension_save', v_digest, v_result);
  return v_result;
end;
$function$
