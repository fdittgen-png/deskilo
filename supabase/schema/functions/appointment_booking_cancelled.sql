-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.appointment_booking_cancelled()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_s public.sessions;
  v_d public.session_deposits;
  v_cost text;
begin
  if coalesce(current_setting('deskilo.appointment_move', true), '') = new.id::text then
    return null;
  end if;
  select * into v_s from public.sessions s where s.id = new.session_id;
  if v_s.origin is distinct from 'appointment' then
    return null;
  end if;
  select * into v_d from public.session_deposits d where d.booking_id = new.id;
  if v_d.state = 'held' then
    perform public.session_deposit_release(v_d.id);
  elsif v_d.state = 'paid' then
    select r.rules ->> 'late_cost' into v_cost from public.session_rule_versions r
     where r.workspace_id = new.workspace_id and r.service_id = v_s.service_id and r.version = new.rule_version;
    perform public.session_deposit_conclude(v_d.id, coalesce(new.cancelled_late, false) and coalesce(v_cost, 'credit') <> 'nothing');
  end if;
  update public.sessions set state = 'cancelled', state_reason = 'booking_cancelled', hold_until = null
   where id = v_s.id and state in ('scheduled', 'held_for_payment');
  return null;
end;
$function$
