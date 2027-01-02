-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.look_answer(p_look text, p_method text, p_path text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  c_slots constant integer := 5760;  -- the advisory locks of the calls of all visitors
  c_visit constant integer := 5761;  -- and of one visit
  c_each constant integer := 3;      -- the calls one visit may have under way
  v_room integer := (public.setting_value(null, 'instance.look_calls_at_once') #>> '{}')::integer;
  v_business uuid;
  v_sight text;
  v_visit uuid;
  v_person uuid;
  v_got boolean := false;
begin
  if auth.uid() is not null or public.mcp_is_delegated() then
    return '{"no": "signed_in", "status": 403}';
  end if;
  if p_look <> 'door' then
    if p_look !~ '^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}/(owner|member)/[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$' then
      return '{"no": "malformed", "status": 400}';
    end if;
    v_business := split_part(p_look, '/', 1)::uuid;
    v_sight := split_part(p_look, '/', 2);
    v_visit := split_part(p_look, '/', 3)::uuid;
    -- real time: a visit lasts as long as the clock on the wall says, whatever date the business stands on
    if not exists (select 1 from public.look_visits v where v.id = v_visit and v.ends_at > now()) then -- real time: the end of a visit
      return '{"no": "visit_over", "status": 401}';
    end if;
  end if;
  -- what may be asked: at the door the two calls of the door, inside what the list names
  if p_look = 'door' then
    if p_method <> 'POST' or p_path not in ('/rpc/look_scenarios_v1', '/rpc/look_enter_v1') then
      return '{"no": "not_listed", "status": 403}';
    end if;
  elsif not (case when p_path like '/rpc/%' then p_method in ('GET', 'POST') else p_method in ('GET', 'HEAD') end)
     or not exists (select 1 from public.look_readings r
                     where (r.kind = 'function' and '/rpc/' || r.name = p_path) or (r.kind = 'table' and '/' || r.name = p_path)) then
    return jsonb_build_object('no', 'not_listed', 'status', 403);
  end if;
  if p_look <> 'door' then
    select case v_sight when 'owner' then s.owner_user else s.member_user end into v_person
      from public.shown_businesses s where s.workspace_id = v_business;
    if v_person is null or not public.look_open(v_business) then
      return '{"no": "not_shown", "status": 403}';
    end if;
  end if;
  -- a free place, first of the visit and then of all visitors; the lock goes with the transaction
  for i in 1 .. case when p_look = 'door' then 0 else c_each end loop
    v_got := pg_try_advisory_xact_lock(c_visit, hashtext(v_visit::text || i));
    exit when v_got;
  end loop;
  if v_got or p_look = 'door' then
    v_got := false;
    for i in 1 .. v_room loop
      v_got := pg_try_advisory_xact_lock(c_slots, i);
      exit when v_got;
    end loop;
  end if;
  if not v_got then
    return '{"no": "busy", "status": 429, "wait": 1}';
  end if;
  return jsonb_build_object(
    'claims', jsonb_strip_nulls(jsonb_build_object('sub', v_person, 'role', 'authenticated', 'aal', case when v_person is not null then 'aal1' end,
                                                   'look', coalesce(v_business::text, 'door'))),
    'writes', p_look = 'door' and p_path = '/rpc/look_enter_v1');
end
$function$
