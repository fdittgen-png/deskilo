-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_old_records_step(p_departure uuid, p_rows integer, p_seconds integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  r public.business_old_records;
  v jsonb;
  v_person uuid;
begin
  select * into r from public.business_old_records x where x.departure_id = p_departure;
  if r.rows_gone_at is null then
    v := public.business_records_piece(r.rooms, p_rows, clock_timestamp() + make_interval(secs => p_seconds));
    update public.business_old_records set rows_gone = rows_gone + (v ->> 'gone')::bigint, trouble = case when (v ->> 'gone')::bigint = 0 then v ->> 'trouble' end,
           rows_gone_at = case when not (v ->> 'left')::boolean then now() end where departure_id = r.departure_id;
    if (v ->> 'left')::boolean then return v || jsonb_build_object('state', 'rows'); end if;
    -- a person of the directory goes when no account, no other business and nothing else names them any more
    foreach v_person in array coalesce(r.people, '{}') loop
      begin
        if not public.business_person_named(v_person) then delete from public.directory_people p where p.id = v_person; end if;
      exception when foreign_key_violation then null;
      end;
    end loop;
    delete from public.business_names_kept k where k.business_id = any (r.rooms) and not exists (select 1 from public.interworkspace_orders o
      where k.business_id in (o.workspace_id, o.buyer_workspace_id)) and not exists (select 1 from public.party_links l where l.target_workspace_id = k.business_id)
      and not exists (select 1 from public.billing_party_links l where l.target_workspace_id = k.business_id);
  end if;
  -- here again before its files went: they stay, and it is not called done
  if public.business_here_again(r.rooms) then
    update public.business_old_records set trouble = 'back' where departure_id = r.departure_id;
    return jsonb_build_object('state', 'back');
  end if;
  if exists (select 1 from public.business_old_files(r.rooms)) then
    perform public.maintenance_tick('old-records-files');
    update public.business_old_records set people = null, trouble = null where departure_id = r.departure_id;
    return jsonb_build_object('state', 'files');
  end if;
  update public.business_old_records set people = null, trouble = null, done_at = now() where departure_id = r.departure_id;
  perform public.business_move_note('old_records_gone', jsonb_build_object('departure', r.departure_id));
  return jsonb_build_object('state', 'done');
end
$function$
