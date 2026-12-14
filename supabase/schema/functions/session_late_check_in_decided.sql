-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_late_check_in_decided()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_b public.session_bookings;
  v_back jsonb;
begin
  if new.type <> 'session_late_check_in' or new.status <> 'confirmed' or old.status = 'confirmed' then
    return new;
  end if;
  select * into v_b from public.session_bookings b
   where b.workspace_id = new.workspace_id and b.id = (new.payload ->> 'booking_id')::uuid for update;
  if v_b.state is distinct from 'no_show' then
    update public.events set payload = payload || '{"applied": {"attended": false, "given_back": false}}'::jsonb
     where id = new.id;
    return new;
  end if;
  update public.session_bookings
     set state = 'attended', checked_in_at = new.created_at, checked_in_by = new.actor_member_id,
         checked_in_via = new.payload ->> 'via'
   where id = v_b.id;
  v_back := public.session_entitlement_give_back(new.workspace_id, v_b.id);
  update public.events
     set payload = payload || jsonb_build_object('applied', jsonb_build_object('attended', true,
                     'given_back', coalesce((v_back ->> 'given_back')::boolean, false), 'use_id', v_back -> 'use_id'))
   where id = new.id;
  return new;
end;
$function$
