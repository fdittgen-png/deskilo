-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_move_agree_v1(p_workspace_id uuid, p_place jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  c_id constant text := '^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$';
  v_main uuid := public.business_move_owner_require(p_workspace_id);
  v_rooms uuid[] := public.business_rest_rooms(v_main);
  v public.business_departures;
begin
  if jsonb_typeof(p_place) is distinct from 'object' or octet_length(p_place::text) > 8000
     or p_place -> 'format' is distinct from '1'::jsonb
     or exists (select 1 from unnest(array['place', 'business', 'server', 'address', 'key', 'name', 'country', 'hand_back']) k
                 where jsonb_typeof(p_place -> k) is distinct from 'string')
     or p_place ->> 'place' !~ c_id or p_place ->> 'business' !~ c_id or p_place ->> 'server' !~ c_id
     or p_place ->> 'hand_back' !~ '^[0-9a-f]{64}$' or not coalesce(public.country_code_ok(p_place ->> 'country', false), false)
     or char_length(p_place ->> 'name') not between 1 and 200 or char_length(p_place ->> 'key') not between 1 and 2000
     or not coalesce(public.server_origin_valid(p_place ->> 'address'), false) then
    perform public.refuse('DKR27', jsonb_build_object('reason', 'place_text'), 'this is not the text of a place, or not all of it');
  end if;
  if (p_place ->> 'business')::uuid <> all (v_rooms) then
    perform public.refuse('DKR27', jsonb_build_object('reason', 'other_business'), 'this place was made for another business');
  end if;
  if p_place ->> 'address' = public.instance_own_origin() then
    perform public.refuse('DKR27', jsonb_build_object('reason', 'same_server'), 'this place is on this very server');
  end if;
  perform 1 from public.workspaces w where w.id = v_main for share;
  select * into v from public.business_departures d where d.business_id = v_main and d.ended_at is null for update;
  if v.released_at is not null then
    perform public.refuse('DKR27', jsonb_build_object('reason', 'released'), 'this server has let the business go already');
  end if;
  if exists (select 1 from public.business_departures d where d.place_id::text = p_place ->> 'place'
                                                        and (d.business_id <> v_main or d.released_at is not null)) then
    perform public.refuse('DKR27', jsonb_build_object('reason', 'place_taken'), 'this place is taken or was used before: ask for a new one');
  end if;
  if v.id is null or v.place_id::text <> p_place ->> 'place' then
    update public.business_departures set ended_at = now(), ended_how = 'replaced', release = null where id = v.id;
    begin
    insert into public.business_departures (business_id, business_name, place_id, to_server, to_address, to_label, to_country, to_key, hand_back_print)
    values (v_main, (select w.name from public.workspaces w where w.id = v_main), (p_place ->> 'place')::uuid, (p_place ->> 'server')::uuid,
            p_place ->> 'address', p_place ->> 'name', p_place ->> 'country', p_place ->> 'key', p_place ->> 'hand_back');
    exception when unique_violation then
      -- another business agreed to it at the same moment
      perform public.refuse('DKR27', jsonb_build_object('reason', 'place_taken'), 'this place is taken or was used before: ask for a new one');
    end;
    insert into public.database_authority_audit (installation_id, action, actor, detail)
    values (public.installation_id(), 'business_move_agreed', 'owner:' || auth.uid(),
            jsonb_build_object('business', v_main, 'place', p_place ->> 'place', 'address', p_place ->> 'address'));
  end if;
  return public.business_move_v1(p_workspace_id);
end
$function$
