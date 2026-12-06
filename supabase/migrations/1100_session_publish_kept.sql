-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one function restated; its signature, grants and refusals stay)
--
-- #3636 (studio S7, PR 5): a publication names the booked classes it kept. A change to the timetable leaves a session
-- somebody booked as it was (1074); session_change_set_publish now answers, beside what it applied, `kept`: each such
-- session once, with its start and its service, in the order they start. The planner lists them after Publish, so
-- the owner sees which booked dates still have the old time, room or practitioner. A replayed publication answers the
-- same list.
-- restates 1092: 7 of 72 lines change
create or replace function public.session_change_set_publish(
  p_workspace_id uuid, p_set_id uuid, p_expected_revision int, p_request_id uuid)
returns jsonb language plpgsql security definer set search_path = public as $fn$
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

  for v_item, v_position in select i.value, i.ordinality from jsonb_array_elements(s.items) with ordinality i loop
    perform public.session_change_item_check(v_item, v_position::int);
    v_entry := (v_item ->> 'entry_id')::uuid;
    -- a second change to one entry is planned on the revision the first leaves
    v_expected := coalesce((v_revisions ->> v_entry::text)::int, (v_item ->> 'expected_revision')::int);
    begin
      if v_item ->> 'kind' = 'entry' then
        v_result := public.session_entry_save(p_workspace_id, v_entry, v_expected, v_item -> 'entry');
      else
        v_result := public.session_exception_save(p_workspace_id, v_entry, v_expected,
                                                  (v_item ->> 'recurrence_date')::date, v_item -> 'change');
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
    -- the booked sessions the change left as they were (session_generate's affected)
    v_kept := v_kept || array(select jsonb_array_elements_text(coalesce(v_result -> 'sessions' -> 'affected', '[]'))::uuid);
    v_applied := v_applied || jsonb_build_array(jsonb_build_object(
      'position', v_position, 'entry_id', v_result ->> 'entry_id', 'revision', (v_result ->> 'revision')::int));
  end loop;

  v_outcome := jsonb_build_object('set_id', s.id, 'revision', s.revision + 1, 'applied', v_applied,
    'kept', (select coalesce(jsonb_agg(jsonb_build_object('session_id', k.id, 'starts_at', k.starts_at,
                                                         'service_id', k.service_id) order by k.starts_at, k.id), '[]')
               from public.sessions k where k.id = any(v_kept)));
  update public.session_change_sets
     set state = 'published', published_at = now(), published_request_id = p_request_id, publish_outcome = v_outcome,
         revision = revision + 1
   where id = s.id;
  return v_outcome;
end;
$fn$;
revoke execute on function public.session_change_set_publish(uuid, uuid, int, uuid) from public, anon;
grant execute on function public.session_change_set_publish(uuid, uuid, int, uuid) to authenticated;

notify pgrst, 'reload schema';
select public.set_deskilo_schema_version(1100);
