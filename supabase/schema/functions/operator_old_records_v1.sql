-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.operator_old_records_v1()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  perform public.instance_operator_require(false);
  return (select coalesce(jsonb_agg(jsonb_build_object('business', d.business_id, 'name', d.business_name, 'address', d.to_address, 'moved_at', d.released_at,
      'rows', d.copy_rows, 'files', d.copy_files, 'asks_at', coalesce(r.asks_at, public.business_old_records_after(d.released_at)), 'goes_at', r.goes_at,
      'began_at', r.began_at, 'rows_gone', r.rows_gone, 'rows_gone_at', r.rows_gone_at, 'trouble', r.trouble, 'done_at', r.done_at,
      -- here again with a restored backup: whether it is at rest; null when it did not come back
      'back', (select b.at_rest from public.businesses_back() b where b.departure_id = d.id)) order by d.released_at, d.id), '[]')
    from public.business_departures d left join public.business_old_records r on r.departure_id = d.id where d.released_at is not null and d.ended_at is null);
end
$function$
