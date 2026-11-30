-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_count_tag_read_v1(p_workspace_id uuid, p_request_id uuid, p_task_id uuid, p_codes text[])
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_limit int;
  v_d record;
  v_digest text;
  v_done jsonb;
  v_task public.stock_count_tasks;
  v_code text;
  v_key text;
  v_t public.stock_tags;
  v_u public.stock_tagged_units;
  v_read uuid[] := array[]::uuid[];
  v_left jsonb;
  v_lines jsonb := '[]'::jsonb;
  v_missing jsonb := '[]'::jsonb;
  v_sees boolean;
  v_n int;
  v_line public.stock_count_task_lines;
  v_res jsonb;
  v_state text;
  v_result jsonb;
begin
  v_me := public.stock_blind_actor(p_workspace_id);
  if not (public.feature_effective(p_workspace_id, 'stockTags') and public.feature_effective(p_workspace_id, 'stockTagReads')) then
    raise exception 'reading tags in bulk is off in this business' using errcode = 'DKG01';
  end if;
  if p_request_id is null or p_task_id is null or p_codes is null then
    raise exception 'a read is sent with a request id, a task and its codes' using errcode = 'DKG07';
  end if;
  -- the replay first: a lowered limit never refuses the retry of a lost answer; the caller is in the digest, so another
  -- member's retry is not this answer
  v_digest := md5(p_task_id::text || '|' || v_me::text || '|' || array_to_string(p_codes, E'\u001f'));
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'stock_count_tag_read', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
  v_limit := coalesce((public.setting_value(p_workspace_id, 'stock.tag_read_max_tags') #>> '{}')::int, 500);
  if coalesce(array_length(p_codes, 1), 0) > v_limit * 5 then
    raise exception 'a read sends at most % codes', v_limit * 5 using errcode = 'DKG07';
  end if;
  select * into v_d from public.stock_read_distinct(p_codes, v_limit);
  if v_d.p_more then
    raise exception 'a read keeps at most % different tags', v_limit using errcode = 'DKG07';
  end if;
  select * into v_task from public.stock_count_tasks t where t.id = p_task_id and t.workspace_id = p_workspace_id;
  if v_task.id is null then
    raise exception 'not a task of this business' using errcode = 'DKG04';
  end if;
  if v_task.state <> 'open' then
    raise exception 'this task is no longer open' using errcode = 'DKG19';
  end if;
  v_sees := public.has_permission(p_workspace_id, 'manageStock') or public.has_permission(p_workspace_id, 'approveStockAdjustments');
  v_left := public.stock_read_invalid(p_codes);

  -- each code to its piece: read (a pending line of its own item, variant, lot and place), already counted, or left out
  foreach v_code in array v_d.p_distinct loop
    v_key := public.stock_tag_normalize(v_code);
    select g.* into v_t from public.stock_tags g
     where v_key is not null and g.workspace_id = p_workspace_id and g.code = v_key and g.state = 'active' and g.owner_kind = 'piece';
    if v_t.id is null then
      v_left := v_left || jsonb_build_array(jsonb_build_object('code', coalesce(v_key, v_code), 'reason', 'not_a_piece'));
      continue;
    end if;
    select * into v_u from public.stock_tagged_units u where u.id = v_t.piece_id and u.workspace_id = p_workspace_id;
    if v_u.state <> 'in_stock' then
      v_left := v_left || jsonb_build_array(case when v_sees then jsonb_build_object('code', v_t.code, 'reason', 'not_in_stock', 'state', v_u.state)
                                                 else jsonb_build_object('code', v_t.code, 'reason', 'not_counted') end);
    elsif exists (select 1 from public.stock_count_task_lines l
                   where l.task_id = v_task.id and l.state = 'pending' and l.item_id = v_u.item_id and l.location_id = v_u.location_id
                     and l.variant_id is not distinct from v_u.variant_id and l.lot_id is not distinct from v_u.lot_id) then
      v_read := v_read || v_u.id;
    elsif exists (select 1 from public.stock_count_task_lines l
                   where l.task_id = v_task.id and l.state = 'counted' and l.item_id = v_u.item_id and l.location_id = v_u.location_id
                     and l.variant_id is not distinct from v_u.variant_id and l.lot_id is not distinct from v_u.lot_id) then
      -- the first read of a line is final; this tells a blind counter nothing of what was expected
      v_left := v_left || jsonb_build_array(jsonb_build_object('code', v_t.code, 'reason', 'already_counted'));
    else
      v_left := v_left || jsonb_build_array(case when v_sees then jsonb_build_object('code', v_t.code, 'reason', 'other_place')
                                                 else jsonb_build_object('code', v_t.code, 'reason', 'not_counted') end);
    end if;
  end loop;

  -- a pending per-unit line with a piece of its own read at its place is counted with the pieces read there, items in id order
  for v_line in
    select l.* from public.stock_count_task_lines l
     where l.task_id = v_task.id and l.state = 'pending'
       and (public.item_effective_core(l.item_id) #>> '{parameters,tag_mode,value}') = 'per_unit'
       and exists (select 1 from public.stock_tagged_units u
                    where u.id = any (v_read) and u.item_id = l.item_id and u.location_id = l.location_id
                      and u.variant_id is not distinct from l.variant_id and u.lot_id is not distinct from l.lot_id)
     order by l.item_id, l.id
  loop
    select count(*)::int into v_n from public.stock_tagged_units u
     where u.id = any (v_read) and u.item_id = v_line.item_id and u.location_id = v_line.location_id
       and u.variant_id is not distinct from v_line.variant_id and u.lot_id is not distinct from v_line.lot_id;
    v_res := public.stock_cycle_count_line_v1(p_workspace_id, md5(p_request_id::text || ':' || v_line.id::text)::uuid, v_line.id, v_n::text);
    v_lines := v_lines || jsonb_build_array(jsonb_build_object('line_id', v_line.id, 'item_id', v_line.item_id, 'variant_id', v_line.variant_id,
      'lot_id', v_line.lot_id, 'location_id', v_line.location_id, 'read', v_n));
    if v_sees then
      -- a piece once, whatever its tags
      select coalesce(jsonb_agg(jsonb_build_object('piece_id', x.id, 'code', x.code, 'location_id', x.location_id) order by x.code), '[]'::jsonb) into v_res
        from (select u.id, u.location_id, min(g.code) as code
                from public.stock_tagged_units u join public.stock_tags g on g.piece_id = u.id and g.state = 'active'
               where u.workspace_id = p_workspace_id and u.item_id = v_line.item_id and u.location_id = v_line.location_id and u.state = 'in_stock'
                 and u.variant_id is not distinct from v_line.variant_id and u.lot_id is not distinct from v_line.lot_id and not (u.id = any (v_read))
               group by u.id, u.location_id) x;
      v_missing := v_missing || v_res;
    end if;
  end loop;
  select t.state into v_state from public.stock_count_tasks t where t.id = v_task.id;
  v_result := jsonb_build_object('task_id', v_task.id, 'request_id', p_request_id, 'task_state', v_state, 'lines',
    (select coalesce(jsonb_agg(e || jsonb_build_object('state', (select l.state from public.stock_count_task_lines l where l.id = (e ->> 'line_id')::uuid))), '[]'::jsonb)
       from jsonb_array_elements(v_lines) e),
    'left_out', v_left, 'replayed', false);
  if v_sees then
    v_result := v_result || jsonb_build_object('missing', v_missing);
  end if;
  return public.purchase_request_end(p_workspace_id, p_request_id, 'stock_count_tag_read', v_digest, v_result);
end;
$function$
