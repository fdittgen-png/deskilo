-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.schedule_member_share_change(p_member_id uuid, p_pct integer, p_effective_on date, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_m public.members;
  v_actor public.members;
  v_prior public.member_term_changes;
  v_earliest date;
  v_id uuid;
  v_event uuid;
begin
  select * into v_m from public.members where id = p_member_id;
  if v_m.id is null then raise exception 'unknown member' using errcode = '22023'; end if;
  if not public.has_permission(v_m.workspace_id, 'manageMembers') then
    raise exception 'not allowed to change subscriptions' using errcode = 'DKN01';
  end if;
  if p_request_id is null then raise exception 'a request id is required' using errcode = '22023'; end if;
  perform pg_advisory_xact_lock(hashtext(v_m.workspace_id::text));
  select * into v_prior from public.member_term_changes where request_id = p_request_id limit 1;
  if v_prior.id is not null then
    if v_prior.member_id = p_member_id and v_prior.kind = 'share'
       and v_prior.to_pct = p_pct and v_prior.due_on = p_effective_on then
      return jsonb_build_object('change_id', v_prior.id, 'state', v_prior.state, 'replayed', true);
    end if;
    raise exception 'this request id belongs to another change' using errcode = '22023';
  end if;
  v_actor := public.my_active_member(v_m.workspace_id);
  if p_pct is null or p_pct < 0 or p_pct > 100 then
    raise exception 'pct out of range' using errcode = '22023';
  end if;
  -- the earliest open first day (this month's, when nothing from it on is
  -- invoiced) is accepted though it has passed: the immediate command would
  -- date the change the same
  v_earliest := public.member_first_open_period(p_member_id, public.workspace_today(v_m.workspace_id));
  if p_effective_on is null
     or (p_effective_on < public.workspace_today(v_m.workspace_id) and p_effective_on <> v_earliest) then
    raise exception 'a change is scheduled for today or later — the earliest is %', v_earliest
      using errcode = '22023', detail = v_earliest::text;
  end if;
  v_earliest := public.member_first_open_period(p_member_id, p_effective_on);
  if v_earliest > date_trunc('month', p_effective_on)::date then
    raise exception 'this period is already invoiced — the earliest is %', v_earliest
      using errcode = '22023', detail = v_earliest::text;
  end if;
  if extract(day from p_effective_on) <> 1 then
    v_earliest := public.member_first_open_period(p_member_id,
      (date_trunc('month', p_effective_on) + interval '1 month')::date);
    raise exception 'a share changes on the first day of a period — the earliest is %', v_earliest
      using errcode = '22023', detail = v_earliest::text;
  end if;
  if public.validation_requires(v_m.workspace_id, 'subscription_change', 0) then
    insert into public.member_term_changes (workspace_id, member_id, kind, to_pct, due_on, state,
      source, request_id, requested_by)
    values (v_m.workspace_id, p_member_id, 'share', p_pct, p_effective_on, 'pending', 'scheduled',
      p_request_id, v_actor.id) returning id into v_id;
    insert into public.events (workspace_id, type, action, actor_member_id, subject_member_id, payload, status)
    values (v_m.workspace_id, 'subscription_change', 'submitted', v_actor.id, p_member_id,
      jsonb_build_object('member_id', p_member_id, 'before', v_m.subscription_pct, 'after', p_pct,
        'change_id', v_id, 'effective_on', p_effective_on), 'pending')
    returning id into v_event;
    update public.member_term_changes set event_id = v_event where id = v_id;
    return jsonb_build_object('change_id', v_id, 'state', 'pending', 'event_id', v_event,
      'effective_on', p_effective_on);
  end if;
  insert into public.member_term_changes (workspace_id, member_id, kind, to_pct, due_on, state,
    source, request_id, requested_by)
  values (v_m.workspace_id, p_member_id, 'share', p_pct, p_effective_on, 'scheduled', 'scheduled',
    p_request_id, v_actor.id) returning id into v_id;
  return jsonb_build_object('change_id', v_id, 'state', public.apply_member_term_change(v_id),
    'effective_on', p_effective_on);
end;
$function$
