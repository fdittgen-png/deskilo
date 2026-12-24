-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_practitioner_engagement_terms_rule()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if public.feature_effective(new.workspace_id, 'employees') then
    perform 1 from public.members m where m.id = new.member_id for key share;
    if not public.employment_on(new.member_id, coalesce((select e.valid_from from public.session_practitioner_engagements e
                                                          where e.id = new.engagement_id), public.workspace_today(new.workspace_id))) then
      raise exception 'this person has no terms of employment on the first day of the engagement'
        using errcode = 'DKO01', detail = 'employee_without_terms';
    end if;
  end if;
  return new;
end;
$function$
