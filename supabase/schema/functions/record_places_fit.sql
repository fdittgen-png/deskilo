-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.record_places_fit(p_member uuid, p_ids uuid[])
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  r public.reservations;
  v_fits boolean := false;
begin
  begin
    update public.reservations set member_id = p_member where id = any (p_ids);
    for r in select * from public.reservations where id = any (p_ids) loop
      perform public.assert_one_place(r);
      perform public.assert_member_quota(p_member, r.starts_at);
    end loop;
    perform public.assert_reservation_limit(p_member);
    v_fits := true;
    raise exception 'the trial is over' using errcode = 'DKU22';
  exception when sqlstate 'DKU22' or sqlstate 'DKU01' or sqlstate 'DKK02' or sqlstate 'DKK03' or sqlstate 'DKK19' then
    return v_fits;
  end;
end;
$function$
