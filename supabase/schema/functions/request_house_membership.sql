-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.request_house_membership(p_house uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_house public.workspaces;
  v_from public.workspaces;
  v_member public.members;
  v_head uuid;
  v_welcome boolean;
  v_defaults jsonb;
  v_id uuid;
  v_status text;
begin
  if auth.uid() is null or public.mcp_is_delegated() then
    raise exception 'only a person asks to join a house' using errcode = '42501';
  end if;
  select * into v_house from public.workspaces where id = p_house;
  if v_house.id is null or v_house.organisation_id is null
     or (v_house.pair_id is not null and v_house.environment <> 'prod') then
    raise exception 'this business is no house of an organisation' using errcode = '22023';
  end if;
  select o.head_workspace_id into v_head from public.organisations o where o.id = v_house.organisation_id;
  v_welcome := public.house_welcomes_members(p_house);
  -- the house the person comes from: one where they are active, the head first
  select w.* into v_from
    from public.workspaces w
    join public.members m on m.workspace_id = w.id and m.user_id = auth.uid() and m.status = 'active'
   where w.organisation_id = v_house.organisation_id and w.id <> v_house.id
     and not (w.pair_id is not null and w.environment <> 'prod')
   order by w.id = v_head desc, lower(w.name), w.id
   limit 1;
  if v_from.id is null then
    raise exception 'only a member of a house of this organisation asks to join another' using errcode = '42501';
  end if;

  select * into v_member from public.members where workspace_id = p_house and user_id = auth.uid();
  if v_member.id is not null and v_member.status <> 'exited' then
    -- already there, or already asking: nothing is asked twice
    return jsonb_build_object('workspace_id', p_house, 'status', v_member.status,
                              'from_workspace_id', v_from.id);
  end if;

  select coalesce(billing_rules->'new_member_defaults', '{}'::jsonb)
    into v_defaults from public.workspaces where id = p_house;
  if v_member.id is not null then
    -- an exited member returns as a new member would, never with the role
    -- or the terms they had, and the house decides: its welcome is for
    -- members new to it, not for someone it let go
    v_status := 'pending';
    v_id := v_member.id;
    perform public.member_return_as_new(v_id);
  else
    v_status := case when v_welcome then 'active' else 'pending' end;
    insert into public.members (workspace_id, user_id, is_admin, status, origin,
                                subscription_pct, overage_policy)
    values (p_house, auth.uid(), false, v_status, 'invited',
            coalesce((v_defaults->>'subscription_pct')::int, 100),
            coalesce(v_defaults->>'overage_policy', 'blocked'))
    returning id into v_id;
  end if;
  update public.members set member_number = public.next_document_number(p_house, 'member')
   where id = v_id and member_number = '';

  if v_status = 'pending' and not exists (
       select 1 from public.events
        where subject_member_id = v_id and type = 'member_join' and status = 'pending') then
    insert into public.events
      (workspace_id, type, action, actor_member_id, subject_member_id, payload, status)
    values (p_house, 'member_join', 'submitted', v_id, v_id,
            jsonb_build_object('as_admin', false, 'claimed', false,
              'from_workspace_id', v_from.id, 'from_workspace_name', v_from.name),
            'pending');
  elsif v_status = 'active' then
    -- the house's welcome decided it: the journal says who came and from where
    insert into public.events
      (workspace_id, type, action, actor_member_id, subject_member_id, payload, status, decided_at)
    values (p_house, 'member_join', 'approved', v_id, v_id,
            jsonb_build_object('as_admin', false, 'claimed', false,
              'from_workspace_id', v_from.id, 'from_workspace_name', v_from.name,
              'by', 'house_welcome'),
            'confirmed', now());
  end if;
  return jsonb_build_object('workspace_id', p_house, 'status', v_status,
                            'from_workspace_id', v_from.id);
end;
$function$
