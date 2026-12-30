-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_reorder_check(p_point_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_pt public.stock_reorder_points;
  v_on numeric;
  v_open uuid;
  v_actor uuid;
begin
  select * into v_pt from public.stock_reorder_points where id = p_point_id;
  if v_pt.id is null or not public.feature_effective(v_pt.workspace_id, 'stockReorder') then return; end if;
  select e.id into v_open from public.events e
   where e.workspace_id = v_pt.workspace_id and e.type = 'stock_low'
     and e.payload ->> 'point' = p_point_id::text and not (e.payload ? 'ended')
   order by e.created_at, e.id limit 1;
  v_on := public.stock_site_on_hand(v_pt.workspace_id, v_pt.item_id, v_pt.variant_id, v_pt.site_id);
  if v_pt.active and v_on <= v_pt.reorder_point then
    if v_open is null then
      select m.id into v_actor from public.members m
       where m.workspace_id = v_pt.workspace_id and m.is_owner and m.status = 'active'
       order by m.joined_at, m.id limit 1;
      if v_actor is null then return; end if;
      insert into public.events (workspace_id, type, action, actor_member_id, subject_member_id, payload, status)
      values (v_pt.workspace_id, 'stock_low', 'created', v_actor, v_actor,
              jsonb_build_object('point', v_pt.id, 'item_id', v_pt.item_id, 'variant_id', v_pt.variant_id,
                                 'site_id', v_pt.site_id, 'on_hand', v_on::text,
                                 'reorder_point', v_pt.reorder_point::text),
              'applied')
      on conflict ((payload ->> 'point')) where type = 'stock_low' and not (payload ? 'ended') do nothing;
    end if;
  elsif v_open is not null then
    update public.events
       set payload = payload || jsonb_build_object('ended', 'cleared', 'ended_at', public.business_now(v_pt.workspace_id))
     where id = v_open;
  end if;
end;
$function$
