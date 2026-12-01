-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.analytics_workspace_changed()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_new record; v_old record;
begin
  select * into v_new from public.analytics_hours_of(coalesce(new.booking_rules, '{}'::jsonb));
  if tg_op = 'INSERT' then
    insert into public.analytics_history (workspace_id, since)
    values (new.id, now()) on conflict (workspace_id) do nothing;
  else
    select * into v_old from public.analytics_hours_of(coalesce(old.booking_rules, '{}'::jsonb));
    if (v_new.open_weekdays, v_new.work_start_minutes, v_new.work_end_minutes)
       is not distinct from
       (v_old.open_weekdays, v_old.work_start_minutes, v_old.work_end_minutes) then
      return null;
    end if;
  end if;
  delete from public.opening_hours_history
   where workspace_id = new.id and upper_inf(valid) and lower(valid) >= now();
  update public.opening_hours_history
     set valid = tstzrange(lower(valid), now(), '[)')
   where workspace_id = new.id and upper_inf(valid);
  insert into public.opening_hours_history (workspace_id, open_weekdays,
              work_start_minutes, work_end_minutes, valid)
  values (new.id, v_new.open_weekdays, v_new.work_start_minutes,
          v_new.work_end_minutes, tstzrange(now(), null, '[)'));
  return null;
end
$function$
