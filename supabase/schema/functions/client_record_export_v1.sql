-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.client_record_export_v1(p_workspace_id uuid, p_request_id uuid, p_member_id uuid, p_reason text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  -- asked at every call, before the request is looked up: a right taken away refuses an answered request too
  v_me uuid := public.command_actor(p_workspace_id, 'administerClientRecords', 'clientRecords',
                                    'this page is closed to you', 'this page is closed to you');
  v_reason text := btrim(coalesce(p_reason, ''));
  v_digest text := md5(jsonb_build_array(p_member_id, v_reason)::text);
  v_done jsonb;
  v_e public.client_record_exports;
begin
  if not exists (select 1 from public.client_record_customer(p_workspace_id, p_member_id)) then
    perform public.client_record_closed();
  end if;
  v_done := public.request_begin(p_workspace_id, p_request_id, 'client_record_export', v_digest);
  if v_done is null then
    if char_length(v_reason) not between 1 and 500 then
      raise exception 'an export names its reason in 1 to 500 characters' using errcode = 'DKO01', detail = 'export_reason';
    end if;
    insert into public.client_record_exports (workspace_id, request_id, member_id, exported_by_member_id, reason,
                                              record_ids, revision_ids, consent_ids, assignment_ids)
    values (p_workspace_id, p_request_id, p_member_id, v_me, v_reason,
            array(select r.id from public.client_records r
                   where r.workspace_id = p_workspace_id and r.member_id = p_member_id order by r.created_at, r.id),
            array(select n.id from public.client_record_note_revisions n
                   where n.workspace_id = p_workspace_id and n.member_id = p_member_id order by n.note_id, n.revision),
            array(select c.id from public.client_record_consents c
                   where c.workspace_id = p_workspace_id and c.member_id = p_member_id order by c.purpose, c.version),
            array(select a.id from public.client_record_assignments a
                   where a.workspace_id = p_workspace_id and a.member_id = p_member_id order by a.assigned_at, a.id))
    returning * into v_e;
    insert into public.client_record_reads (workspace_id, member_id, read_kind, reader_member_id, reach, revision_ids)
    values (p_workspace_id, p_member_id, 'export', v_me, 'administrator', v_e.revision_ids);
    perform public.request_finish(p_workspace_id, p_request_id, 'client_record_export', v_digest,
                                  jsonb_build_object('id', v_e.id));
  else
    select * into v_e from public.client_record_exports e
     where e.id = (v_done ->> 'id')::uuid and e.workspace_id = p_workspace_id and e.member_id = p_member_id;
    if v_e.id is null then
      perform public.client_record_closed();
    end if;
  end if;
  return jsonb_build_object(
    'id', v_e.id, 'member_id', v_e.member_id, 'exported_at', v_e.exported_at, 'reason', v_e.reason,
    'replayed', v_done is not null,
    'records', (select coalesce(jsonb_agg(jsonb_build_object(
                         'id', r.id, 'purpose', r.purpose, 'category', r.category, 'state', r.state, 'revision', r.revision,
                         'retention_policy_id', r.retention_policy_id, 'retention_policy_version', r.retention_policy_version,
                         'author_member_id', r.author_member_id, 'created_at', r.created_at) order by r.created_at, r.id), '[]'::jsonb)
                  from public.client_records r where r.id = any (v_e.record_ids)),
    'notes', (select coalesce(jsonb_agg(jsonb_build_object(
                       'id', n.id, 'record_id', n.record_id, 'note_id', n.note_id, 'revision', n.revision,
                       'corrects_revision', n.corrects_revision, 'category', n.category, 'body', n.body,
                       'author_member_id', n.author_member_id, 'written_by_member_id', n.written_by_member_id,
                       'written_at', n.written_at) order by n.note_id, n.revision), '[]'::jsonb)
                from public.client_record_note_revisions n where n.id = any (v_e.revision_ids)),
    'consents', (select coalesce(jsonb_agg(jsonb_build_object(
                          'id', c.id, 'purpose', c.purpose, 'document_version', c.document_version, 'version', c.version,
                          'decision', c.decision, 'source', c.source, 'evidence', c.evidence, 'effective_at', c.effective_at,
                          'recorded_by_member_id', c.recorded_by_member_id) order by c.purpose, c.version), '[]'::jsonb)
                   from public.client_record_consents c where c.id = any (v_e.consent_ids)),
    'assignments', (select coalesce(jsonb_agg(jsonb_build_object(
                             'id', a.id, 'assignee_member_id', a.assignee_member_id,
                             'assigned_by_member_id', a.assigned_by_member_id, 'assigned_at', a.assigned_at,
                             'ended_at', a.ended_at, 'ended_by_member_id', a.ended_by_member_id)
                             order by a.assigned_at, a.id), '[]'::jsonb)
                      from public.client_record_assignments a where a.id = any (v_e.assignment_ids)),
    -- the same list in the same words for every client: it says what an export never carries, not what there is
    'left_out', jsonb_build_array(
      jsonb_build_object('what', 'holds', 'note', 'whether the business has to keep a record longer is never part of an export'),
      jsonb_build_object('what', 'reads', 'note', 'who read a record is in the export the person makes of their own data')));
end;
$function$
