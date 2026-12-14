-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.client_record_read_v1(p_workspace_id uuid, p_record_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid := public.client_record_reader(p_workspace_id);
  v_r public.client_records;
  v_path text;
  v_notes jsonb;
  v_ids uuid[];
begin
  select * into v_r from public.client_records r where r.id = p_record_id and r.workspace_id = p_workspace_id;
  if v_r.id is null then
    perform public.client_record_closed();
  end if;
  v_path := public.client_record_access(p_workspace_id, v_r.member_id, v_r.category,
                                        case when v_r.category = 'sensitive' then v_r.author_member_id end);
  with latest as (
    select distinct on (n.note_id) n.* from public.client_record_note_revisions n
     where n.record_id = v_r.id order by n.note_id, n.revision desc)
  select coalesce(jsonb_agg(jsonb_build_object('note_id', l.note_id, 'revision', l.revision, 'category', l.category,
                                               'body', l.body, 'author_member_id', l.author_member_id,
                                               'written_by_member_id', l.written_by_member_id, 'written_at', l.written_at)
                            order by l.written_at, l.note_id), '[]'::jsonb),
         coalesce(array_agg(l.id), '{}')
    into v_notes, v_ids
    from latest l
   where public.client_record_access(p_workspace_id, v_r.member_id, l.category, l.author_member_id) is not null
     -- a record out of the reader's reach still shows them the notes they wrote
     and (v_path is not null or l.author_member_id = v_me);
  if v_path is null and cardinality(v_ids) = 0 then
    perform public.client_record_closed();
  end if;
  insert into public.client_record_reads (workspace_id, member_id, record_id, read_kind, reader_member_id, reach, revision_ids)
  values (p_workspace_id, v_r.member_id, v_r.id, 'record', v_me, coalesce(v_path, 'author'), v_ids);
  return jsonb_build_object('id', v_r.id, 'member_id', v_r.member_id, 'purpose', v_r.purpose, 'category', v_r.category,
                            'state', v_r.state, 'revision', v_r.revision, 'review_needed', v_r.retention_policy_id is null,
                            'notes', v_notes);
end;
$function$
