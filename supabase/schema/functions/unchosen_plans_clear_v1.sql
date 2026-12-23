-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.unchosen_plans_clear_v1(p_workspace_id uuid, p_revision text, p_members uuid[])
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_member uuid;
  v_changed int := 0;
  v_waiting int := 0;
begin
  perform public.mcp_require_native();
  if not public.has_permission(p_workspace_id, 'manageMembers') then
    raise exception 'not allowed to change subscriptions' using errcode = 'DKN01';
  end if;
  perform pg_advisory_xact_lock(hashtext(p_workspace_id::text));
  if public.unchosen_plans_json(p_workspace_id) ->> 'revision' is distinct from p_revision then
    -- done before: each of these people has no plan, or the end of it is on its way
    if cardinality(p_members) > 0 and not exists (
         select 1 from unnest(p_members) x(id)
          where not exists (
            select 1 from public.members m
             where m.id = x.id and m.workspace_id = p_workspace_id
               and (m.subscription_pct = 0
                    or exists (select 1 from public.member_term_changes c
                                where c.member_id = m.id and c.kind = 'share' and c.to_pct = 0 and c.state = 'scheduled')
                    or exists (select 1 from public.events e
                                where e.subject_member_id = m.id and e.type = 'subscription_change'
                                  and e.status = 'pending' and e.payload ->> 'after' = '0')))) then
      return jsonb_build_object('changed', 0, 'waiting', 0, 'replayed', true);
    end if;
    raise exception 'the plans nobody chose changed since they were read' using errcode = 'DK409';
  end if;
  for v_member in select p.member_id from public.unchosen_plan_people(p_workspace_id) p order by p.member_id loop
    if (public.request_subscription_change(v_member, 0) ->> 'pending')::boolean then
      v_waiting := v_waiting + 1;
    else
      v_changed := v_changed + 1;
    end if;
  end loop;
  return jsonb_build_object('changed', v_changed, 'waiting', v_waiting, 'replayed', false);
end
$function$
