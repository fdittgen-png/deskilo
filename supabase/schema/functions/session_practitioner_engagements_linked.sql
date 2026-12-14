-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_practitioner_engagements_linked()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  if (new.kind = 'employee'
      and not exists (select 1 from public.session_practitioner_engagement_members l where l.engagement_id = new.id))
     or (new.kind in ('contractor', 'supplied')
      and not exists (select 1 from public.session_practitioner_engagement_suppliers l where l.engagement_id = new.id)) then
    raise exception 'an employee is linked to a member, a contractor or a supplied practitioner to a supplier'
      using errcode = 'DKO01', detail = 'engagement_link';
  end if;
  return null;
end;
$function$
