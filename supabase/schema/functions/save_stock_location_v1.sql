-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.save_stock_location_v1(p_workspace_id uuid, p_place_id uuid, p_expected_revision integer, p_request_id uuid, p_place jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_digest text;
  v_done public.purchase_requests;
  v_old public.stock_locations;
  v_kind text;
  v_code text;
  v_name text;
  v_barcode text;
  v_parent uuid;
  v_active boolean;
  v_receives boolean;
  v_pick text;
  v_level int;
  v_plevel int;
  v_walk uuid;
  v_hops int := 0;
  v_id uuid;
  v_rev int;
  v_result jsonb;
begin
  perform public.stock_config_actor(p_workspace_id);
  if p_request_id is null or coalesce(jsonb_typeof(p_place), '') <> 'object'
     or (p_place_id is null) <> (p_expected_revision is null) then
    perform public.stock_config_refuse('request', 'malformed');
  end if;
  v_digest := md5('stock_location_save|' || coalesce(p_place_id::text, '') || '|'
                  || coalesce(p_expected_revision::text, '') || '|' || p_place::text);
  perform pg_advisory_xact_lock(
    hashtextextended('purchase_request:' || p_workspace_id::text || p_request_id::text, 0));
  select * into v_done from public.purchase_requests
   where workspace_id = p_workspace_id and request_id = p_request_id;
  if v_done.id is not null then
    if v_done.operation <> 'stock_location_save' or v_done.digest <> v_digest then
      raise exception 'this request id was already used for a different request' using errcode = 'DKG07';
    end if;
    return v_done.result || jsonb_build_object('replayed', true);
  end if;

  if p_place_id is not null then
    select * into v_old from public.stock_locations
     where id = p_place_id and workspace_id = p_workspace_id for update;
    if v_old.id is null then
      raise exception 'not a place of this business' using errcode = 'DKG05';
    end if;
    if v_old.kind = 'in_transit' or exists (select 1 from public.stock_location_kinds k where k.key = v_old.kind and k.virtual) then
      perform public.stock_config_refuse('place', 'location_virtual');
    end if;
    if v_old.revision <> p_expected_revision then
      raise exception 'this place changed since it was read' using errcode = 'DKG10';
    end if;
  end if;

  v_kind := coalesce(nullif(p_place ->> 'kind', ''), v_old.kind);
  v_code := btrim(coalesce(p_place ->> 'code', v_old.code, ''));
  v_name := coalesce(p_place ->> 'name', v_old.name, '');
  v_barcode := case when p_place ? 'barcode' then nullif(btrim(coalesce(p_place ->> 'barcode', '')), '')
                    else v_old.barcode end;
  v_parent := case when p_place ? 'parent_id' then public.stock_config_uuid(p_place, 'parent_id', 'parent_id')
                   else v_old.parent_id end;
  v_active := public.stock_config_bool(p_place, 'active', 'active', coalesce(v_old.active, true));
  v_receives := public.stock_config_bool(p_place, 'receives_from_suppliers', 'receives_from_suppliers',
                                         coalesce(v_old.receives_from_suppliers, true));
  v_pick := case when p_place ? 'pick_role' then nullif(btrim(coalesce(p_place ->> 'pick_role', '')), '')
                 else v_old.pick_role end;
  if v_pick is not null and v_pick not in ('picking', 'reserve') then
    perform public.stock_config_refuse('pick_role', 'pick_role_unknown');
  end if;

  if v_kind is null or not exists (select 1 from public.stock_location_kinds k where k.key = v_kind) then
    perform public.stock_config_refuse('kind', 'kind_unknown');
  end if;
  if v_kind = 'in_transit' or exists (select 1 from public.stock_location_kinds k where k.key = v_kind and k.virtual) then
    perform public.stock_config_refuse('kind', 'location_virtual');
  end if;
  if v_code !~ '^[0-9A-Za-z._/-]{1,40}$' then
    perform public.stock_config_refuse('code', 'code_malformed');
  end if;
  if char_length(v_name) > 120 then perform public.stock_config_refuse('name', 'too_long'); end if;
  if v_barcode is not null and v_barcode !~ '^[0-9A-Za-z._/-]{1,64}$' then
    perform public.stock_config_refuse('barcode', 'code_malformed');
  end if;
  -- a code is unique among the places under the same parent (the address makes the whole unique)
  if exists (select 1 from public.stock_locations l where l.workspace_id = p_workspace_id and l.code = v_code
              and l.parent_id is not distinct from v_parent and l.id is distinct from p_place_id) then
    perform public.stock_config_refuse('code', 'code_duplicate');
  end if;
  if v_barcode is not null and exists (select 1 from public.stock_locations l
       where l.workspace_id = p_workspace_id and l.barcode = v_barcode and l.id is distinct from p_place_id) then
    perform public.stock_config_refuse('barcode', 'code_duplicate');
  end if;

  if v_parent is not null then
    if v_parent = p_place_id then perform public.stock_config_refuse('parent_id', 'location_cycle'); end if;
    if not exists (select 1 from public.stock_locations l where l.id = v_parent and l.workspace_id = p_workspace_id) then
      perform public.stock_config_refuse('parent_id', 'location_parent_foreign');
    end if;
    if exists (select 1 from public.stock_locations l join public.stock_location_kinds k on k.key = l.kind
                where l.id = v_parent and (k.virtual or l.kind = 'in_transit')) then
      perform public.stock_config_refuse('parent_id', 'location_virtual');
    end if;
    if v_active and not exists (select 1 from public.stock_locations l where l.id = v_parent and l.active) then
      perform public.stock_config_refuse('parent_id', 'parent_inactive');
    end if;
    v_walk := v_parent;
    while v_walk is not null and v_hops < 1000 loop
      if v_walk = p_place_id then perform public.stock_config_refuse('parent_id', 'location_cycle'); end if;
      select parent_id into v_walk from public.stock_locations where id = v_walk;
      v_hops := v_hops + 1;
    end loop;
  end if;

  -- the level rule (#4293): a place of a level sits only under the level directly above it, a
  -- site (or the legacy warehouse) at the root. Checked when a place is made or its kind or
  -- parent changes, so a place made before the levels stays editable.
  select k.level into v_level from public.stock_location_kinds k where k.key = v_kind;
  if v_level is not null
     and (p_place_id is null or v_kind is distinct from v_old.kind or v_parent is distinct from v_old.parent_id) then
    if v_parent is null then
      if v_level <> 1 then perform public.stock_config_refuse('parent_id', 'level_parent_missing'); end if;
    else
      select k.level into v_plevel from public.stock_locations l
        join public.stock_location_kinds k on k.key = l.kind where l.id = v_parent
       for share of l;
      -- (the parent is read under a share lock: a concurrent change of its kind holds it for
      -- update, so a child made meanwhile waits and reads the new kind)
      if v_plevel is distinct from v_level - 1 then
        perform public.stock_config_refuse('parent_id', 'level_parent_wrong');
      end if;
    end if;
  end if;
  if p_place_id is not null and v_kind is distinct from v_old.kind
     and exists (select 1 from public.stock_locations c join public.stock_location_kinds ck on ck.key = c.kind
                  where c.parent_id = p_place_id and ck.level is not null and ck.level is distinct from v_level + 1) then
    perform public.stock_config_refuse('kind', 'level_children_wrong');
  end if;
  -- only a site says whether it receives from suppliers, only a place below it is picking or reserve
  if v_level is distinct from 1 then v_receives := true; end if;
  if v_level = 1 then v_pick := null; end if;
  if p_place_id is not null
     and p_place_id = public.stock_place(p_workspace_id, 'warehouse')
     and (not v_active or v_kind <> v_old.kind) then
    perform public.stock_config_refuse('active', 'location_default');
  end if;

  if p_place_id is not null and v_old.active and not v_active then
    if exists (select 1 from public.stock_balances b where b.location_id = p_place_id and b.quantity <> 0) then
      perform public.stock_config_refuse('active', 'location_occupied');
    end if;
    if exists (select 1 from public.stock_locations c where c.parent_id = p_place_id and c.active) then
      perform public.stock_config_refuse('active', 'location_has_children');
    end if;
  end if;
  if p_place_id is null then
    insert into public.stock_locations (workspace_id, parent_id, kind, code, name, barcode, active,
                                        receives_from_suppliers, pick_role)
    values (p_workspace_id, v_parent, v_kind, v_code, v_name, v_barcode, v_active, v_receives, v_pick)
    returning id, revision into v_id, v_rev;
  else
    update public.stock_locations
       set parent_id = v_parent, kind = v_kind, code = v_code, name = v_name, barcode = v_barcode,
           active = v_active, receives_from_suppliers = v_receives, pick_role = v_pick,
           revision = revision + 1
     where id = p_place_id
    returning id, revision into v_id, v_rev;
  end if;
  v_result := jsonb_build_object('place_id', v_id, 'revision', v_rev, 'replayed', false);
  insert into public.purchase_requests (workspace_id, request_id, operation, digest, result)
  values (p_workspace_id, p_request_id, 'stock_location_save', v_digest, v_result);
  return v_result;
end;
$function$
