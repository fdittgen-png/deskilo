-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.client_record_disposal_run_v1(p_workspace_id uuid, p_request_id uuid, p_records jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  -- asked at every call, before the request is looked up: a right taken away refuses an answered request too
  v_me uuid := public.command_actor(p_workspace_id, 'administerClientRecords', 'clientRecords',
                                    'this page is closed to you', 'this page is closed to you');
  v_digest text := md5(coalesce(p_records, 'null'::jsonb)::text);
  v_answer jsonb;
  v_whole boolean;
  v_today date := public.workspace_today(p_workspace_id);
  v_item record;
  v_member uuid;
  v_r public.client_records;
  v_j record;
  v_reason text;
  v_done jsonb := '[]'::jsonb;
  v_left jsonb := '[]'::jsonb;
  v_failed jsonb := '[]'::jsonb;
begin
  v_answer := public.request_begin(p_workspace_id, p_request_id, 'client_record_disposal_run', v_digest);
  if v_answer is not null then
    return v_answer || jsonb_build_object('replayed', true);
  end if;
  begin
    select count(*) between 1 and 200 and count(distinct x.record_id) = count(*)
           and bool_and(x.revision is not null and x.note_revisions is not null)
      into v_whole
      from jsonb_to_recordset(p_records) x(record_id uuid, revision integer, note_revisions integer, policy_version integer);
  exception when data_exception then
    v_whole := false;
  end;
  if v_whole is distinct from true then
    raise exception 'a disposal takes 1 to 200 records of a preview, each once' using errcode = 'DKO01', detail = 'records';
  end if;
  -- a hold on the whole business and a run wait for each other; two runs do not, but at a record
  perform pg_advisory_xact_lock_shared(hashtextextended('client_record_holds:' || p_workspace_id::text, 0));
  -- in one order, so that two runs over the same records never wait for each other crosswise
  for v_item in
    select * from jsonb_to_recordset(p_records) x(record_id uuid, revision integer, note_revisions integer, policy_version integer)
     order by x.record_id
  loop
    begin
      v_reason := null;
      -- the client's row before the record, in the order of the erasure of a membership, so that the two never wait for
      -- each other crosswise (the act that is kept refers to that row)
      select r.member_id into v_member from public.client_records r where r.id = v_item.record_id and r.workspace_id = p_workspace_id;
      perform 1 from public.members m where m.workspace_id = p_workspace_id and m.id = v_member for key share;
      select * into v_r from public.client_records r
       where r.id = v_item.record_id and r.workspace_id = p_workspace_id for update;
      if v_r.id is null or v_r.state = 'anonymised' then
        v_reason := 'gone';
      else
        -- asked after the lock, in a statement of its own: it sees what whoever held the record before did to it
        select * into v_j from public.client_record_disposal_judge(p_workspace_id, v_today, v_r.id);
        v_reason := case
          when v_r.revision <> v_item.revision or v_r.retention_policy_version is distinct from v_item.policy_version
               or (select count(*) from public.client_record_note_revisions n where n.record_id = v_r.id) <> v_item.note_revisions
            then 'changed'
          when public.client_record_held(p_workspace_id, v_r.id) then 'held'
          when v_j.verdict = 'due' then null
          when coalesce(v_j.verdict, 'not_due') = 'not_due' then 'not_due'
          else 'to_review' end;
      end if;
      if v_reason is null then
        perform public.client_record_dispose(v_r, v_j.action, v_j.cause, v_me, p_request_id);
        v_done := v_done || jsonb_build_object('record_id', v_r.id, 'outcome',
          case v_j.action when 'erase' then 'erased' when 'archive' then 'archived' else 'anonymised' end);
      else
        v_left := v_left || jsonb_build_object('record_id', v_item.record_id, 'reason', v_reason);
      end if;
    exception when integrity_constraint_violation or data_exception or transaction_rollback or lock_not_available
                or raise_exception or sqlstate 'DKO01' or sqlstate 'DKX06' then
      -- what a record, its rules or a lock can answer: this record's part is undone whole; why is not told, a message of
      -- the machine may carry content. A fault of the server beyond these ends the run, with nothing done
      v_failed := v_failed || jsonb_build_object('record_id', v_item.record_id, 'reason', 'failed');
    end;
  end loop;
  return public.request_finish(p_workspace_id, p_request_id, 'client_record_disposal_run', v_digest,
                               jsonb_build_object('day', v_today, 'done', v_done, 'left_out', v_left, 'failed', v_failed));
end;
$function$
