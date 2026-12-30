-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_old_records_take(p_workspace_id uuid)
 RETURNS business_old_records
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_main uuid := public.business_old_records_owner(public.business_move_owner_require(p_workspace_id));
  d public.business_departures;
  r public.business_old_records;
begin
  -- a hand-back takes this row too: one of the two happens
  perform 1 from public.business_departures x where x.business_id = v_main and x.ended_at is null for update;
  d := public.business_old_records_departure(v_main);
  if d.id is null then
    perform public.refuse('DKR27', jsonb_build_object('reason', 'not_moved'), 'this business has not moved, or it came back: its records stay');
  end if;
  insert into public.business_old_records (departure_id, asks_at) values (d.id, public.business_old_records_after(d.released_at)) on conflict do nothing;
  select * into r from public.business_old_records x where x.departure_id = d.id for update;
  if r.began_at is not null then
    perform public.refuse('DKR27', jsonb_build_object('reason', 'records_go'), 'the old records are being deleted already: this cannot be taken back');
  end if;
  return r;
end
$function$
