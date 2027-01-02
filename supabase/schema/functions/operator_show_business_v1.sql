-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.operator_show_business_v1(p_workspace_id uuid, p_scenario text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  w public.workspaces;
  v_rest public.businesses_at_rest;
  v_file jsonb;
  v_owner uuid;
  v_member uuid;
  v_left jsonb;
  v_related uuid[];
begin
  perform public.instance_operator_require(true);
  select * into w from public.workspaces x where x.id = p_workspace_id;
  if w.id is null then
    perform public.refuse('DKR37', '{"reason": "unknown_business"}', 'there is no business with this id on this server');
  end if;
  if exists (select 1 from public.workspaces x where x.id = any (public.business_rest_rooms(p_workspace_id)) and x.environment is distinct from 'dev') then
    perform public.refuse('DKR37', '{"reason": "not_a_test"}', 'only a test business is shown, and one that belongs to no real one');
  end if;
  -- the row is held: nobody wakes it until this is through
  select * into v_rest from public.businesses_at_rest r where r.workspace_id = p_workspace_id for update;
  if v_rest.workspace_id is null or v_rest.reason not in ('other', 'moving_away', 'arrived', 'shown') then
    perform public.refuse('DKR37', '{"reason": "not_at_rest"}', 'only a business at rest is shown: put it to rest first');
  end if;
  select s.file into v_file from public.look_scenarios s where s.key = p_scenario;
  if v_file is null or not exists (select 1 from jsonb_array_elements(v_file -> 'businesses') b where b ->> 'name' = w.name)
     or v_file ->> 'country' <> w.country_code or v_file ->> 'currency' <> w.currency_code then
    perform public.refuse('DKR37', '{"reason": "not_in_scenario"}', 'the scenario names no business with this name, country and currency');
  end if;
  v_left := public.look_real_addresses(p_workspace_id);
  if v_left <> '[]'::jsonb then
    perform public.refuse('DKR37', jsonb_build_object('reason', 'real_person', 'left', v_left),
                          'this business holds addresses that may belong to real people: every one has to end in a domain for examples');
  end if;
  if exists (select 1 from public.remote_business_links l where l.workspace_id = p_workspace_id) then
    perform public.refuse('DKR37', '{"reason": "other_server"}', 'its records name a business on another server, which visitors cannot be shown');
  end if;
  select m.user_id into v_owner from public.members m
   where m.workspace_id = p_workspace_id and m.is_owner and m.status = 'active' and m.user_id is not null order by m.joined_at, m.id limit 1;
  select m.user_id into v_member from public.members m
   where m.workspace_id = p_workspace_id and m.status = 'active' and m.user_id is not null and not m.is_owner and not m.is_admin and not m.is_kiosk
   order by exists (select 1 from public.workspace_role_members r where r.member_id = m.id), m.joined_at, m.id limit 1;
  if v_owner is null then
    perform public.refuse('DKR37', '{"reason": "nobody_lends"}', 'this business has no owner with an account who could lend their sight');
  end if;
  if public.look_runs_the_server(v_owner) or public.look_runs_the_server(v_member) then
    perform public.refuse('DKR37', '{"reason": "runs_the_server"}', 'somebody who runs the server lends their sight to nobody');
  end if;
  v_related := public.look_related(p_workspace_id);
  insert into public.shown_businesses as s (workspace_id, scenario_key, owner_user, member_user, related, shown_by)
  values (p_workspace_id, p_scenario, v_owner, v_member, v_related, auth.uid())
  on conflict (workspace_id) do update set scenario_key = excluded.scenario_key, owner_user = excluded.owner_user, member_user = excluded.member_user,
    related = excluded.related, shown_by = excluded.shown_by;
  -- a copy from another server keeps its reason: it can be looked at, and nobody wakes it here
  update public.businesses_at_rest set reason = 'shown' where workspace_id = p_workspace_id and reason <> 'arrived';
  -- an owner reads the code of the own business: what visitors read is a code that opens nothing
  perform set_config('deskilo.rest_lets', p_workspace_id::text, true);
  update public.workspaces set invite_code = 'EXAMPLE' || upper(left(md5(id::text), 12)) where id = p_workspace_id;
  perform set_config('deskilo.rest_lets', '', true);
  insert into public.database_authority_audit (installation_id, action, actor, detail)
  values (public.installation_id(), 'business_shown', 'instance_operator:' || auth.uid(),
          jsonb_build_object('business', p_workspace_id, 'scenario', p_scenario));
  return jsonb_build_object('shown', true, 'open', public.look_open(p_workspace_id));
end
$function$
