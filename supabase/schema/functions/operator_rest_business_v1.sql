-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.operator_rest_business_v1(p_workspace_id uuid, p_reason text, p_note text DEFAULT ''::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_rooms uuid[];
  v_left jsonb;
  v public.businesses_at_rest;
begin
  perform public.instance_operator_require(true);
  -- 'arrived' is written by the load of a copy alone: chosen here it would leave a business that nobody can wake
  if p_reason is null or p_reason not in ('moving_away', 'other') then
    perform public.refuse('DKR26', jsonb_build_object('reason', 'reason_missing'), 'say why: moving_away or other');
  end if;
  if char_length(coalesce(p_note, '')) > 500 then
    perform public.refuse('DKR26', jsonb_build_object('reason', 'note_too_long'), 'the note has at most 500 characters');
  end if;
  v_rooms := public.business_rest_rooms(p_workspace_id);
  -- looked at before the lock, so that nobody waits for the search, and once more under it, when nothing can begin any more
  v_left := public.business_rest_obstacles(v_rooms);
  if v_left = '[]'::jsonb then
    perform public.business_rest_lock(v_rooms);
    v_left := public.business_rest_obstacles(v_rooms);
  end if;
  if v_left <> '[]'::jsonb then
    perform public.refuse('DKR26', jsonb_build_object('reason', 'half_done', 'left', v_left),
                          'something of this business is half done and has to end first: '
                          || (select string_agg((e ->> 'kind') || ' (' || (e ->> 'count') || ')', ', ') from jsonb_array_elements(v_left) e));
  end if;
  select * into v from public.businesses_at_rest r where r.workspace_id = p_workspace_id;
  if v.workspace_id is null then
    perform public.business_rest_note(v_rooms, 'rested', jsonb_build_object('reason', p_reason, 'note', coalesce(p_note, ''), 'since', now()));
    update public.workspaces set name = name where id = any (v_rooms);
    insert into public.businesses_at_rest (workspace_id, rested_by, reason, note)
    select x, auth.uid(), p_reason, coalesce(p_note, '') from unnest(v_rooms) x;
    -- this transaction asks again as well
    perform set_config('deskilo.at_rest', '', true);
    select * into v from public.businesses_at_rest r where r.workspace_id = p_workspace_id;
  end if;
  return jsonb_build_object('at_rest', true, 'since', v.rested_at, 'reason', v.reason, 'businesses', to_jsonb(v_rooms));
end
$function$
