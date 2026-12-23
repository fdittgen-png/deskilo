-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_leaders_rules()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_s public.sessions;
  v_held uuid;
  v_in_force uuid[];
begin
  select * into v_s from public.sessions s where s.id = case when tg_op = 'DELETE' then old.session_id else new.session_id end;
  if v_s.id is null then
    -- the session goes and takes its leaders with it; a row of no session is refused by its key
    return case when tg_op = 'DELETE' then old else new end;
  end if;
  -- depth 1 is a write of these rows themselves; what follows a write of the session is allowed, or the two would disagree
  if v_s.state in ('completed', 'cancelled') and pg_trigger_depth() = 1
     and (tg_op <> 'UPDATE' or (new.session_id, new.practitioner_id, new.role, new.position)
                               is distinct from (old.session_id, old.practitioner_id, old.role, old.position)) then
    perform public.refuse('DKO01', '{"reason": "leaders_frozen"}'::jsonb, 'a session that is over keeps who led it');
  end if;
  if tg_op = 'DELETE' then
    return old;
  end if;
  if new.position = 0 then
    -- the lead's engagement is the session's; a row that says another is refused when the statement ends
    if new.practitioner_id = v_s.practitioner_id and (tg_op = 'INSERT' or old.position <> 0) then
      new.engagement_id := v_s.engagement_id;
    end if;
    return new;
  end if;
  if new.role = 'organiser' then
    new.engagement_id := null;
    return new;
  end if;
  if tg_op = 'UPDATE' then
    v_held := old.engagement_id;
    if v_s.state in ('completed', 'cancelled')
       and exists (select 1 from public.session_practitioner_engagements e where e.id = v_held and e.kind <> 'unstated') then
      if new.engagement_id is distinct from v_held then
        raise exception 'a completed session keeps the engagement it was given under'
          using errcode = 'DKO01', detail = 'engagement_frozen';
      end if;
      return new;
    end if;
  end if;
  v_in_force := public.session_engagements_in_force(new.workspace_id, new.practitioner_id, v_s.service_id,
    (select (v_s.starts_at at time zone w.timezone)::date from public.workspaces w where w.id = new.workspace_id));
  if new.engagement_id is not null and new.engagement_id is distinct from v_held then
    if not new.engagement_id = any (v_in_force) then
      raise exception 'This engagement has ended or is not this practitioner''s'
        using errcode = 'DKO01', detail = 'engagement_not_in_force';
    end if;
    return new;
  end if;
  if new.engagement_id is null or not new.engagement_id = any (v_in_force) then
    new.engagement_id := case when cardinality(v_in_force) = 1 then v_in_force[1] end;
  end if;
  return new;
end;
$function$
