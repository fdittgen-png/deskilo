-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_enrolment_follow(p_enrolment_id uuid, p_side text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if p_enrolment_id is null then
    return;
  end if;
  -- locked before the places are counted: of two cancellations of the last two places, the second finds none left
  perform 1 from public.session_enrolments e where e.id = p_enrolment_id for update;
  if not exists (select 1 from public.session_bookings b where b.enrolment_id = p_enrolment_id and b.state <> 'cancelled') then
    perform public.session_enrolment_end(p_enrolment_id, p_side);
  end if;
end;
$function$
