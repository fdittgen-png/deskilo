-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.sessions_engagement()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_chosen boolean := tg_op = 'INSERT' and new.engagement_id is not null;
  v_in_force uuid[];
begin
  if tg_op = 'UPDATE' then
    if old.state = 'completed'
       and (new.engagement_id is not distinct from old.engagement_id
            or exists (select 1 from public.session_practitioner_engagements e
                        where e.id = old.engagement_id and e.kind <> 'unstated')) then
      if new.engagement_id is distinct from old.engagement_id then
        raise exception 'a completed session keeps the engagement it was given under'
          using errcode = 'DKO01', detail = 'engagement_frozen';
      end if;
      return new;
    end if;
    v_chosen := new.engagement_id is not null and new.engagement_id is distinct from old.engagement_id;
    -- nothing that decides the engagement changed: no read at all (the timetable rewrites many sessions); a session
    -- completed without one takes the one in force, if there is exactly one, so what it was given under is kept
    if not v_chosen and new.engagement_id is not distinct from old.engagement_id
       and (new.practitioner_id, new.service_id, new.starts_at)
           is not distinct from (old.practitioner_id, old.service_id, old.starts_at)
       and not (new.state = 'completed' and new.engagement_id is null) then
      return new;
    end if;
  end if;
  v_in_force := public.session_engagements_in_force(new.workspace_id, new.practitioner_id, new.service_id,
    (select (new.starts_at at time zone w.timezone)::date from public.workspaces w where w.id = new.workspace_id));
  if v_chosen then
    if not new.engagement_id = any(v_in_force) then
      raise exception 'This engagement has ended or is not this practitioner''s'
        using errcode = 'DKO01', detail = 'engagement_not_in_force';
    end if;
    return new;
  end if;
  if new.engagement_id is null or not new.engagement_id = any(v_in_force) then
    -- exactly one in force is taken without a question; with two or more nothing is guessed
    new.engagement_id := case when cardinality(v_in_force) = 1 then v_in_force[1]
      else (select l.engagement_id from public.session_leaders l
             where l.session_id = new.id and l.practitioner_id = new.practitioner_id and l.engagement_id = any (v_in_force)) end;
  end if;
  return new;
end;
$function$
