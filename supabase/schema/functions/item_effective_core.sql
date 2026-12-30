-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.item_effective_core(p_item_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  s public.services;
  n public.item_groups;
  q public.item_groups;
  v_item jsonb;
  v_levels jsonb[] := array[]::jsonb[];
  v_names text[] := array[]::text[];
  v_srcs text[] := array[]::text[];
  v_ids uuid[] := array[]::uuid[];
  v_out jsonb := '{}'::jsonb;
  v_param text;
  v_kind text;
  v_val jsonb;
  v_src text;
  v_name text;
  v_gid uuid;
  v_i int;
  v_since timestamptz;
  v_problems jsonb := '[]'::jsonb;
begin
  select * into s from public.services where id = p_item_id;
  if s.id is null then
    return null;
  end if;
  v_item := to_jsonb(s);
  if s.group_id is not null then
    select * into n from public.item_groups where id = s.group_id;
    if n.parent_id is not null then
      select * into q from public.item_groups where id = n.parent_id;
      v_levels := array[to_jsonb(n), to_jsonb(q)];
      v_names := array[n.name, q.name];
      v_srcs := array['subgroup', 'group'];
      v_ids := array[n.id, q.id];
    else
      v_levels := array[to_jsonb(n)];
      v_names := array[n.name];
      v_srcs := array['group'];
      v_ids := array[n.id];
    end if;
  end if;
  foreach v_param in array public.item_group_params() loop
    v_kind := public.item_group_param_kind(v_param);
    v_val := null; v_src := null; v_name := null; v_gid := null;
    if v_kind = 'stored' then
      if v_param = any (s.group_overrides) or s.group_id is null then
        v_val := v_item -> v_param; v_src := 'item';
      else
        for v_i in 1 .. coalesce(array_length(v_levels, 1), 0) loop
          if v_levels[v_i] -> v_param is not null and v_levels[v_i] -> v_param <> 'null'::jsonb then
            v_val := v_levels[v_i] -> v_param; v_src := v_srcs[v_i]; v_name := v_names[v_i]; v_gid := v_ids[v_i];
            exit;
          end if;
        end loop;
        if v_src is null then
          v_val := v_item -> v_param; v_src := 'item';
        elsif v_item -> v_param is distinct from v_val then
          -- the group's value could not be written to this item: what is in force is the item's
          v_problems := v_problems || to_jsonb(v_param || '_not_applied');
          v_val := v_item -> v_param; v_src := 'item'; v_name := null; v_gid := null;
        end if;
      end if;
    elsif v_kind = 'item' then
      if v_item -> v_param is not null and v_item -> v_param <> 'null'::jsonb then
        v_val := v_item -> v_param; v_src := 'item';
      else
        for v_i in 1 .. coalesce(array_length(v_levels, 1), 0) loop
          if v_levels[v_i] -> v_param is not null and v_levels[v_i] -> v_param <> 'null'::jsonb then
            v_val := v_levels[v_i] -> v_param; v_src := v_srcs[v_i]; v_name := v_names[v_i]; v_gid := v_ids[v_i];
            exit;
          end if;
        end loop;
        if v_src is null then
          v_val := public.item_group_business_default(s.workspace_id, v_param);
          if v_val is not null then v_src := 'business'; end if;
        end if;
      end if;
    else
      -- a proposal: the group's, else the business's
      for v_i in 1 .. coalesce(array_length(v_levels, 1), 0) loop
        if v_levels[v_i] -> v_param is not null and v_levels[v_i] -> v_param <> 'null'::jsonb then
          v_val := v_levels[v_i] -> v_param; v_src := v_srcs[v_i]; v_name := v_names[v_i]; v_gid := v_ids[v_i];
          exit;
        end if;
      end loop;
      if v_src is null then
        v_val := public.item_group_business_default(s.workspace_id, v_param);
        if v_val is not null then v_src := 'business'; end if;
      end if;
    end if;
    v_since := null;
    if v_src in ('group', 'subgroup') then
      select max(coalesce(h.happened_at, h.created_datetime)) into v_since from public.item_group_history h
       where h.workspace_id = s.workspace_id and h.group_id = v_gid and h.parameter = v_param;
    elsif v_src = 'item' and (v_param = any (s.group_overrides) or v_kind = 'item') then
      select max(coalesce(h.happened_at, h.created_datetime)) into v_since from public.item_group_history h
       where h.workspace_id = s.workspace_id and h.item_id = s.id and h.parameter = v_param;
    end if;
    v_out := v_out || jsonb_build_object(v_param, jsonb_build_object(
      'value', coalesce(v_val, 'null'::jsonb), 'source', coalesce(v_src, 'none'),
      'group', v_name, 'since', v_since));
  end loop;
  if v_out #>> '{tag_mode,value}' = 'per_unit' and s.tracking <> 'serial' then
    v_problems := v_problems || to_jsonb('per_unit_needs_serial'::text);
  end if;
  return jsonb_build_object('item_id', s.id, 'group_id', s.group_id, 'parameters', v_out, 'problems', v_problems);
end;
$function$
