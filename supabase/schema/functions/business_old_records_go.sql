-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_old_records_go(p_rows integer DEFAULT 5000, p_seconds integer DEFAULT 3)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  r record;
  v_state text := 'nothing';
begin
  for r in select b.departure_id from public.businesses_back() b where b.gone or not b.at_rest loop
    begin
      perform public.business_back_rest(r.departure_id);
    exception when others then
      -- busy, most of the time: the next minute tries again, and until then Diagnostics says that it is open
      raise log 'a business that came back is not at rest yet: %', sqlstate;
    end;
  end loop;
  insert into public.business_old_records (departure_id, asks_at)
  select d.id, public.business_old_records_after(d.released_at) from public.business_departures d
   where d.released_at is not null and d.ended_at is null and (public.business_old_records_departure(d.business_id)).id = d.id
     and public.business_old_records_after(d.released_at) - public.business_old_records_notice() <= now()
  on conflict do nothing;
  for r in select x.departure_id from public.business_old_records x
            where x.told_at is null and x.agreed_at is null and x.asks_at - public.business_old_records_notice() <= now() loop
    begin
      perform public.business_old_records_push(r.departure_id, 'question');
    exception when others then
      update public.business_old_records set trouble = 'error: ' || sqlstate where departure_id = r.departure_id;
    end;
  end loop;
  for r in select x.departure_id from public.business_old_records x where x.goes_at <= now() and x.began_at is null order by x.goes_at loop
    begin
      if public.business_old_records_begin(r.departure_id) then v_state := 'began'; end if;
    exception
      when sqlstate 'DKR25' or sqlstate 'DKR26' or lock_not_available or deadlock_detected then
        -- the server is busy: the next minute tries again, and the next business is not kept waiting
        update public.business_old_records set trouble = 'busy' where departure_id = r.departure_id;
      when others or query_canceled then
        update public.business_old_records set trouble = 'error: ' || sqlstate where departure_id = r.departure_id;
    end;
  end loop;
  -- one that is here again waits with its word, and takes no turn from the others
  update public.business_old_records x set trouble = 'back'
   where x.rows_gone_at is not null and x.done_at is null and x.trouble is distinct from 'back' and public.business_here_again(x.rooms);
  select x.departure_id into r from public.business_old_records x where x.began_at is not null and x.done_at is null
     and (x.rows_gone_at is null or not public.business_here_again(x.rooms))
   order by x.trouble is not null, x.modified_datetime, x.departure_id limit 1 for update skip locked;
  if r.departure_id is null then return jsonb_build_object('state', v_state); end if;
  begin
    return public.business_old_records_step(r.departure_id, p_rows, p_seconds);
  exception when others or query_canceled then
    update public.business_old_records set trouble = 'error: ' || sqlstate where departure_id = r.departure_id;
    return jsonb_build_object('state', 'trouble');
  end;
end
$function$
