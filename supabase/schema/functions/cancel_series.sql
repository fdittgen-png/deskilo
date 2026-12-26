-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.cancel_series(p_series_id uuid, p_from timestamp with time zone DEFAULT NULL::timestamp with time zone)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_count int;
begin
  update public.reservations r
    set status = 'cancelled'
    from public.members m
    where r.series_id = p_series_id
      and m.id = r.member_id
      and m.user_id = auth.uid()
      and r.status = 'reserved'
      and not public.rental_kept_from_caller(r)
      and (p_from is null or r.starts_at >= p_from);
  get diagnostics v_count = row_count;
  if v_count = 0 and exists (
       select 1 from public.reservations r join public.members m on m.id = r.member_id
        where r.series_id = p_series_id and m.user_id = auth.uid() and r.status = 'reserved' and r.rented
          and (p_from is null or r.starts_at >= p_from)) then
    perform public.rental_kept_refuse();
  end if; if v_count = 0 then raise exception 'nothing to cancel'; end if;
  return v_count;
end;
$function$
