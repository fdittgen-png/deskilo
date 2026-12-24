-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_entry_leaders_stand()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_entry uuid := case when tg_op = 'DELETE' then old.entry_id else new.entry_id end;
  v_practitioner uuid;
  v_lead uuid;
begin
  select e.practitioner_id into v_practitioner from public.session_timetable_entries e where e.id = v_entry;
  if v_practitioner is null then
    return null;
  end if;
  select l.practitioner_id into v_lead from public.session_entry_leaders l where l.entry_id = v_entry and l.position = 0;
  if v_lead is null or (select count(*) <> max(l.position) + 1 from public.session_entry_leaders l where l.entry_id = v_entry) then
    perform public.refuse('DKO01', '{"reason": "leaders_order"}'::jsonb, 'a class has a lead, and its leaders follow without a hole');
  end if;
  if v_lead <> v_practitioner then
    perform public.refuse('DKO01', '{"reason": "lead_differs"}'::jsonb, 'the lead is the practitioner the entry names');
  end if;
  return null;
end;
$function$
