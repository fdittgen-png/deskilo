-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.clear_sample_data(p_workspace_id uuid, p_batch_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_batch public.sample_data_batches;
  v_members uuid[];
  v_reservations uuid[];
  v_people uuid[];
  v_left int := 0;
  v_n int;
  r record;
begin
  perform public.sample_data_guard(p_workspace_id);
  perform pg_advisory_xact_lock(hashtextextended('sample-data:' || p_workspace_id::text, 2872));
  select * into v_batch from public.sample_data_batches b
   where b.id = p_batch_id and b.workspace_id = p_workspace_id for update;
  if v_batch.id is null then
    raise exception 'no such sample data batch' using errcode = 'P0002';
  end if;
  if v_batch.cleared_at is not null then
    return public.sample_data_json(v_batch) || jsonb_build_object('remaining', '{}'::jsonb);
  end if;

  v_members := array(select s.record_id from public.sample_data_records s
                      where s.batch_id = v_batch.id and s.table_name = 'members');
  v_people := array(select s.record_id from public.sample_data_records s
                     where s.batch_id = v_batch.id and s.table_name = 'directory_people');
  -- A booking the owner made later for a sample member is the batch's too.
  v_reservations := array(
    select s.record_id from public.sample_data_records s
     where s.batch_id = v_batch.id and s.table_name = 'reservations'
    union
    select x.id from public.reservations x
     where x.workspace_id = p_workspace_id and x.member_id = any(v_members));

  begin
    -- Dependency order: a quote before its ledger charge, the ledger before
    -- the events it points at, the bookings and identities before the
    -- members, the members before their directory person.
    delete from public.reservation_charges c
     where c.workspace_id = p_workspace_id
       and (c.id in (select s.record_id from public.sample_data_records s
                      where s.batch_id = v_batch.id and s.table_name = 'reservation_charges')
            or c.reservation_id = any(v_reservations) or c.member_id = any(v_members));
    -- The one other place the append-only ledger stands down (0212), for
    -- the rows of this batch only; transaction-local and aimed at this table.
    perform set_config('deskilo.ledger_reset', 'public.ledger_entries'::regclass::oid::text, true);
    delete from public.ledger_entries l
     where l.workspace_id = p_workspace_id
       and (l.id in (select s.record_id from public.sample_data_records s
                      where s.batch_id = v_batch.id and s.table_name = 'ledger_entries')
            or l.member_id = any(v_members));
    perform set_config('deskilo.ledger_reset', '', true);
    delete from public.events e
     where e.workspace_id = p_workspace_id
       and (e.id in (select s.record_id from public.sample_data_records s
                      where s.batch_id = v_batch.id and s.table_name = 'events')
            or e.subject_member_id = any(v_members) or e.actor_member_id = any(v_members)
            or e.reservation_id = any(v_reservations));
    delete from public.reservations x
     where x.workspace_id = p_workspace_id and x.id = any(v_reservations);
    delete from public.managed_identities mi where mi.member_id = any(v_members);
    delete from public.members m
     where m.workspace_id = p_workspace_id and m.id = any(v_members);
    delete from public.directory_people dp
     where dp.id = any(v_people)
       and not exists (select 1 from public.members m where m.person_id = dp.id)
       and not exists (select 1 from public.profiles p where p.person_id = dp.id);
  exception when foreign_key_violation or raise_exception then
    perform set_config('deskilo.ledger_reset', '', true);
    raise exception 'sample data not cleared: %', sqlerrm using errcode = '55000';
  end;

  -- Nothing the batch recorded may remain.
  for r in select s.table_name, array_agg(s.record_id) as ids from public.sample_data_records s
            where s.batch_id = v_batch.id group by s.table_name loop
    execute format('select count(*) from public.%I where %I = any($1)', r.table_name,
                   case when r.table_name = 'managed_identities' then 'member_id' else 'id' end)
      into v_n using r.ids;
    v_left := v_left + v_n;
  end loop;
  if v_left > 0 then
    raise exception 'sample data not cleared: % records remain', v_left using errcode = '55000';
  end if;

  delete from public.sample_data_records s where s.batch_id = v_batch.id;
  update public.sample_data_batches b set cleared_at = now()
   where b.id = v_batch.id returning * into v_batch;
  return public.sample_data_json(v_batch)
      || jsonb_build_object('remaining', coalesce((select jsonb_object_agg(k, 0)
                                                     from jsonb_object_keys(v_batch.counts) k),
                                                  '{}'::jsonb));
end;
$function$
