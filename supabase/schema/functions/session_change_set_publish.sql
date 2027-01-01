-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_change_set_publish(p_workspace_id uuid, p_set_id uuid, p_expected_revision integer, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  s public.session_change_sets;
  v_item jsonb;
  v_position bigint;
  v_entry uuid;
  v_expected int;
  v_revisions jsonb := '{}'::jsonb;
  v_result jsonb;
  v_applied jsonb := '[]'::jsonb;
  v_kept uuid[] := array[]::uuid[];
  v_moved uuid[] := array[]::uuid[];
  v_called_off uuid[] := array[]::uuid[];
  v_skipped jsonb := '{}'::jsonb;
  v_begun jsonb := '[]'::jsonb;
  v_outcome jsonb;
  v_state text;
  v_message text;
  v_detail text;
  v_hint text;
begin
  perform public.session_timetable_guard(p_workspace_id);
  if p_request_id is null then
    perform public.refuse('DKG11', '{"field": "request_id", "reason": "missing"}'::jsonb, 'a request id is required');
  end if;
  select * into s from public.session_change_sets c
   where c.id = p_set_id and c.workspace_id = p_workspace_id for update;
  if s.id is null then
    raise exception 'no such draft' using errcode = 'DKO01', detail = 'set_unknown';
  end if;
  if s.state = 'published' then
    if s.published_request_id = p_request_id then
      return s.publish_outcome || '{"replayed": true}'::jsonb;
    end if;
    raise exception 'the draft is published' using errcode = 'DKO01', detail = 'set_published';
  end if;
  if s.revision is distinct from p_expected_revision then
    raise exception 'the draft changed since it was read' using errcode = 'DKO05', detail = s.revision::text;
  end if;
  perform public.session_timetable_lock(p_workspace_id);
  perform public.session_entries_lock(
    array(select (i ->> 'entry_id')::uuid from jsonb_array_elements(s.items) i where i ->> 'entry_id' ~* '^[0-9a-f-]{36}$'),
    array(select z.id::uuid
            from jsonb_array_elements(s.items) i
            cross join lateral (values (i -> 'entry'), (i -> 'change')) c(change)
            cross join lateral (
              select c.change ->> 'practitioner_id' as id
              union all
              select y ->> 'practitioner_id'
                from jsonb_array_elements(case when jsonb_typeof(c.change -> 'leaders') = 'array' then c.change -> 'leaders' else '[]' end) y) z
           where z.id ~* '^[0-9a-f-]{36}$'));

  for v_item, v_position in select i.value, i.ordinality from jsonb_array_elements(s.items) with ordinality i loop
    perform public.session_change_item_check(v_item, v_position::int);
    v_entry := (v_item ->> 'entry_id')::uuid;
    -- a second change to one entry is planned on the revision the first leaves
    v_expected := coalesce((v_revisions ->> v_entry::text)::int, (v_item ->> 'expected_revision')::int);
    begin
      if v_item ->> 'kind' = 'entry' then
        if (v_item ->> 'from') is not null then
          perform public.session_entry_hold(p_workspace_id, v_entry, v_expected, (v_item ->> 'from')::date,
                                            v_item -> 'entry');
        end if;
        v_result := public.session_entry_save(p_workspace_id, v_entry, v_expected, v_item -> 'entry',
                                              coalesce(v_item ->> 'booked', 'keep'));
      else
        v_result := public.session_exception_save(p_workspace_id, v_entry, v_expected,
                                                  (v_item ->> 'recurrence_date')::date, v_item -> 'change',
                                                  coalesce(v_item ->> 'booked', 'keep'));
      end if;
    -- the refusals of the timetable's commands, and a change whose values its table refuses
    exception when sqlstate 'DKO01' or sqlstate 'DKO02' or sqlstate 'DKO05' or sqlstate 'DKO06' or check_violation
                   or not_null_violation or foreign_key_violation or invalid_text_representation
                   or invalid_datetime_format or datetime_field_overflow then
      get stacked diagnostics v_state = returned_sqlstate, v_message = message_text, v_detail = pg_exception_detail,
                              v_hint = pg_exception_hint;
      -- the change's own code and detail; its position first in the hint, then the change's own hint (a day taken)
      raise exception 'change %: %', v_position, v_message using errcode = v_state, detail = v_detail,
            hint = 'item:' || v_position || coalesce(' ' || nullif(v_hint, ''), '');
    end;
    v_revisions := v_revisions || jsonb_build_object(v_result ->> 'entry_id', (v_result ->> 'revision')::int);
    -- the booked sessions the change left as they were, moved with their people, or called off for them
    v_kept := v_kept || array(select jsonb_array_elements_text(coalesce(v_result -> 'sessions' -> 'affected', '[]'))::uuid);
    v_moved := v_moved || array(select jsonb_array_elements_text(coalesce(v_result -> 'sessions' -> 'moved', '[]'))::uuid);
    v_called_off := v_called_off
      || array(select jsonb_array_elements_text(coalesce(v_result -> 'sessions' -> 'called_off', '[]'))::uuid);
    -- the classes that stay because they have begun, or because the hour they would be given at is over
    v_begun := v_begun || (select coalesce(jsonb_agg(b.value || jsonb_build_object('service_id', coalesce(k.service_id, t.service_id))), '[]')
                             from jsonb_array_elements(coalesce(v_result -> 'sessions' -> 'begun', '[]')) b
                             join public.session_timetable_entries t on t.id = (v_result ->> 'entry_id')::uuid
                             left join public.sessions k on k.id = (b.value ->> 'session_id')::uuid);
    -- each run makes all dates of the entry, so the last one says which it could not
    v_skipped := v_skipped || jsonb_build_object(v_result ->> 'entry_id', coalesce(v_result -> 'sessions' -> 'skipped', '[]'));
    v_applied := v_applied || jsonb_build_array(jsonb_build_object(
      'position', v_position, 'entry_id', v_result ->> 'entry_id', 'revision', (v_result ->> 'revision')::int));
  end loop;

  v_outcome := jsonb_build_object('set_id', s.id, 'revision', s.revision + 1, 'applied', v_applied,
    -- a session a later change called off or moved is named there, not as kept
    'kept', public.session_publish_list(array(select unnest(v_kept) except select unnest(v_moved || v_called_off))),
    'moved', public.session_publish_list(array(select unnest(v_moved) except select unnest(v_called_off))),
    'called_off', public.session_publish_list(v_called_off),
    'not_given', (select coalesce(jsonb_agg(jsonb_build_object('service_id', t.service_id, 'day', d.value ->> 'date',
                                                               'reason', d.value ->> 'reason')
                                            order by d.value ->> 'date', t.id), '[]')
                    from jsonb_each(v_skipped) k
                    join public.session_timetable_entries t on t.id = k.key::uuid
                    cross join lateral jsonb_array_elements(k.value) d),
    -- each once, however many changes left it as it was; one that a later change moved or called off does not stay
    'begun', (select coalesce(jsonb_agg(d.value order by d.value ->> 'starts_at', d.value ->> 'session_id'), '[]')
                from (select distinct b.value from jsonb_array_elements(v_begun) b) d
               where (d.value ->> 'session_id')::uuid is null
                  or (d.value ->> 'session_id')::uuid <> all (v_moved || v_called_off) and exists (select 1 from public.sessions k where k.id = (d.value ->> 'session_id')::uuid and k.state = 'scheduled'
                                and k.starts_at = (d.value ->> 'starts_at')::timestamptz)),
    -- whether the people moved or called off were told: not while the session notices are off
    'notified', public.feature_effective(p_workspace_id, 'sessionNotices'));
  update public.session_change_sets
     set state = 'published', published_at = public.business_now(p_workspace_id), published_request_id = p_request_id, publish_outcome = v_outcome,
         revision = revision + 1
   where id = s.id;
  return v_outcome;
end;
$function$
