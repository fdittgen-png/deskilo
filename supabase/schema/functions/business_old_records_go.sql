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
  v jsonb;
  v_person uuid;
  v_state text := 'nothing';
begin
  insert into public.business_old_records (departure_id, asks_at)
  select d.id, public.business_old_records_after(d.released_at) from public.business_departures d
   where d.released_at is not null and d.ended_at is null and (public.business_old_records_departure(d.business_id)).id = d.id
     and public.business_old_records_after(d.released_at) - public.business_old_records_notice() <= now()
  on conflict do nothing;
  for r in select x.departure_id from public.business_old_records x
            where x.told_at is null and x.agreed_at is null and x.asks_at - public.business_old_records_notice() <= now() loop
    perform public.business_old_records_push(r.departure_id, 'question');
  end loop;
  for r in select x.departure_id from public.business_old_records x where x.goes_at <= now() and x.began_at is null order by x.goes_at loop
    begin
      if public.business_old_records_begin(r.departure_id) then v_state := 'began'; end if;
    exception when sqlstate 'DKR25' or sqlstate 'DKR26' or lock_not_available or deadlock_detected or integrity_constraint_violation then
      -- the server is busy: the next minute tries again, and the next business is not kept waiting
      update public.business_old_records set trouble = sqlerrm where departure_id = r.departure_id;
    end;
  end loop;
  select * into r from public.business_old_records x where x.began_at is not null and x.done_at is null
   order by x.trouble is not null, x.modified_datetime, x.departure_id limit 1 for update skip locked;
  if r.departure_id is null then return jsonb_build_object('state', v_state); end if;
  if r.rows_gone_at is null then
    v := public.business_records_piece(r.rooms, p_rows, clock_timestamp() + make_interval(secs => p_seconds));
    update public.business_old_records set rows_gone = rows_gone + (v ->> 'gone')::bigint, trouble = case when (v ->> 'gone')::bigint = 0 then v ->> 'trouble' end,
           rows_gone_at = case when not (v ->> 'left')::boolean then now() end where departure_id = r.departure_id;
    if (v ->> 'left')::boolean then return v || jsonb_build_object('state', 'rows'); end if;
    -- a person of the directory goes when no account, no other business and nothing else names them any more
    foreach v_person in array coalesce(r.people, '{}') loop
      begin
        delete from public.directory_people p where p.id = v_person and not exists (select 1 from public.members m where m.person_id = p.id)
           and not exists (select 1 from public.suppliers s where s.person_id = p.id) and not exists (select 1 from public.profiles f where f.person_id = p.id);
      exception when foreign_key_violation then null;
      end;
    end loop;
    delete from public.business_names_kept k where k.business_id = any (r.rooms) and not exists (select 1 from public.interworkspace_orders o
      where k.business_id in (o.workspace_id, o.buyer_workspace_id)) and not exists (select 1 from public.party_links l where l.target_workspace_id = k.business_id)
      and not exists (select 1 from public.billing_party_links l where l.target_workspace_id = k.business_id);
  end if;
  if exists (select 1 from public.business_old_files(r.rooms)) then
    perform public.maintenance_tick('old-records-files');
    update public.business_old_records set people = null where departure_id = r.departure_id;
    return jsonb_build_object('state', 'files');
  end if;
  update public.business_old_records set people = null, trouble = null, done_at = now() where departure_id = r.departure_id;
  perform public.business_move_note('old_records_gone', jsonb_build_object('departure', r.departure_id));
  return jsonb_build_object('state', 'done');
end
$function$
