-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_practitioner_engagements_rule()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  if tg_op = 'DELETE' then
    -- ended, never deleted: it goes only with its practitioner or its business
    if auth.uid() is not null
       and exists (select 1 from public.session_practitioners p where p.id = old.practitioner_id)
       and exists (select 1 from public.workspaces w where w.id = old.workspace_id) then
      raise exception 'an engagement is ended, never deleted' using errcode = 'DKO01', detail = 'engagement_kept';
    end if;
    return old;
  end if;
  if tg_op = 'UPDATE'
     and (new.kind, new.valid_from, new.practitioner_id) is distinct from (old.kind, old.valid_from, old.practitioner_id) then
    raise exception 'an engagement keeps its kind and start: it is ended and another begins'
      using errcode = 'DKO01', detail = 'engagement_fixed';
  end if;
  if new.valid_until is not null and new.valid_from is not null and new.valid_until <= new.valid_from then
    raise exception 'an engagement ends after it starts' using errcode = 'DKO01', detail = 'engagement_dates';
  end if;
  -- "not stated" is what a practitioner kept from before has; nobody states it
  if tg_op = 'INSERT' and new.kind = 'unstated' and auth.uid() is not null then
    raise exception 'an engagement says how the person works' using errcode = 'DKO01', detail = 'engagement_unstated';
  end if;
  if exists (select 1 from public.session_practitioner_engagements o
              where o.practitioner_id = new.practitioner_id and o.kind = new.kind and o.id <> new.id
                and daterange(o.valid_from, o.valid_until, '[)') && daterange(new.valid_from, new.valid_until, '[)')) then
    raise exception 'the engagement overlaps another of the same kind' using errcode = 'DKO01', detail = 'engagement_overlap';
  end if;
  return new;
end;
$function$
