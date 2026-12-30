-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.complete_check_out(p_reservation_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_res public.reservations;
  v_start timestamptz;
begin
  select r.* into v_res from public.reservations r where r.id = p_reservation_id for update;
  if v_res.id is null then return; end if;
  -- The completed row must still describe a forward-running presence: an
  -- early same-day check-in (0113) can sit BEFORE starts_at, and that
  -- widening stays. What is gone is the narrowing of ends_at.
  v_start := case when v_res.rented then v_res.starts_at else least(v_res.starts_at, coalesce(v_res.checked_in_at, public.business_now(v_res.workspace_id))) end;
  update public.reservations
     set status = 'completed', checked_out_at = public.business_now(v_res.workspace_id), starts_at = v_start
   where id = p_reservation_id;
end;
$function$
