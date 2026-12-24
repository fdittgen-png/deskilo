-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.request_waits_json(p_event events, p_me uuid, p_names boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_required int := 1;
  v_owner_required boolean := false;
  v_self boolean := false;
  v_by_subject boolean := public.request_subject_decides(p_event);
  v_alone boolean := public.request_decided_alone(p_event, p_event.actor_member_id);
  v_away boolean;
  v_able uuid[];
  v_waits uuid[];
  v_short boolean;
begin
  select greatest(1, vp.required_count), vp.owner_required,
         vp.owner_may_self_validate and exists (select 1 from public.members m
           where m.id = p_event.actor_member_id and m.status = 'active' and m.is_owner and m.user_id is not null)
    into v_required, v_owner_required, v_self
    from public.effective_validation_policy(p_event.workspace_id, p_event.type) vp;
  v_required := coalesce(v_required, 1);
  v_owner_required := coalesce(v_owner_required, false);
  v_waits := array(select d.member_id from public.request_deciders(p_event) d);
  -- the person it is about has the say and a login, but is not active: the request waits for them all the same
  v_away := v_by_subject
    and exists (select 1 from public.members m
                 where m.id = p_event.subject_member_id and m.user_id is not null and m.status <> 'active')
    and not exists (select 1 from public.event_decisions d
                     where d.event_id = p_event.id and d.member_id = p_event.subject_member_id);
  if v_away then
    v_waits := v_waits || p_event.subject_member_id;
  end if;
  -- the owner's own yes counts where the rule lets the owner decide their own, or where nobody else can
  if v_alone or coalesce(v_self, false) then
    v_waits := v_waits || p_event.actor_member_id;
  end if;
  v_able := array(select unnest(v_waits) union
                  select d.member_id from public.event_decisions d
                   where d.event_id = p_event.id and d.decision = 'accept' and d.member_id is not null);
  v_short := not v_alone and (cardinality(v_able) < v_required
    or (v_owner_required and not exists (
          select 1 from public.members m where m.id = any(v_able) and m.is_owner))
    or (v_by_subject and not p_event.subject_member_id = any(v_able)));
  -- whose yes is still missing: of one yes, that of the person it is about when theirs is the one that counts; never the
  -- reader's own request waiting for the reader
  v_waits := array(select w from unnest(v_waits) w
                    where (w <> p_me or p_me <> p_event.actor_member_id)
                      and (not v_by_subject or v_required > 1 or v_owner_required or v_alone or w = p_event.subject_member_id)
                      and not exists (select 1 from public.event_decisions d
                                       where d.event_id = p_event.id and d.member_id = w));
  return jsonb_build_object('event_id', p_event.id, 'alone', v_alone, 'required', v_required,
      'able', cardinality(v_able), 'short', v_short,
      'can_withdraw', p_event.actor_member_id = p_me and public.request_withdrawable(p_event.type, p_event.payload))
    || case when v_alone and public.is_test_side(p_event.workspace_id) then '{"test_side": true}'::jsonb else '{}'::jsonb end
    || case when v_away and p_names then '{"away": true}'::jsonb else '{}'::jsonb end
    || case when p_names then public.decision_people_json(v_waits)
            else jsonb_build_object('who', '[]'::jsonb, 'more', cardinality(v_waits)) end;
end;
$function$
