-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.assert_reservation_limit(p_member uuid)
 RETURNS void
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_limit int;
  v_active int;
begin
  select max_active_reservations into v_limit
    from public.members where id = p_member;
  if v_limit is null then return; end if;
  select count(*) into v_active from public.reservations r
    where r.member_id = p_member and not r.rented
      and r.status in ('reserved', 'checked_in')
      and r.ends_at > public.business_now(r.workspace_id);
  if v_active > v_limit then
    -- the client pins the substring 'reservation limit'
    raise exception 'reservation limit reached — at most % open reservations',
      v_limit using errcode = 'DKK03';
  end if;
end;
$function$
