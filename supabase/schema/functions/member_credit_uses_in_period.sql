-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.member_credit_uses_in_period(p_member_id uuid, p_from timestamp with time zone, p_to timestamp with time zone)
 RETURNS integer
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select case
    when public.use_catalogue_on((select m.workspace_id from public.members m where m.id = p_member_id)) then
      (select coalesce(sum(u.units), 0)::int
         from public.session_entitlement_uses u
         join public.reservations r on r.id = u.reservation_id
        where r.member_id = p_member_id
          and u.state = 'used'
          and r.starts_at >= p_from and r.starts_at < p_to)
    else
      (select coalesce(sum(u.half_days), 0)::int
         from public.member_credit_uses u
         join public.reservations r on r.id = u.reservation_id
        where r.member_id = p_member_id
          and u.released_at is null
          and r.starts_at >= p_from and r.starts_at < p_to)
  end;
$function$
