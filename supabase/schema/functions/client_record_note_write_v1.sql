-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.client_record_note_write_v1(p_workspace_id uuid, p_request_id uuid, p_record_id uuid, p_note_id uuid, p_expected_revision integer, p_category text, p_body text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid := public.command_actor(p_workspace_id, 'writeClientRecords', 'clientRecords',
                                    'this page is closed to you', 'this page is closed to you');
  v_digest text := md5(jsonb_build_array(p_record_id, p_note_id, p_expected_revision, p_category, p_body)::text);
  v_done jsonb;
  v_r public.client_records;
  v_last public.client_record_note_revisions;
  v_revision integer;
begin
  select * into v_r from public.client_records r where r.id = p_record_id and r.workspace_id = p_workspace_id for key share;
  if v_r.id is not null and p_note_id is not null then
    select * into v_last from public.client_record_note_revisions n
     where n.note_id = p_note_id order by n.revision desc limit 1;
  end if;
  -- the record itself at its own category (a sensitive record: the administrator, an assignment or the record's
  -- author), then at the note's category; an operational note in a sensitive record is written only by whoever reaches
  -- the sensitive record. A correction also needs the note's own reach.
  if v_r.id is null or p_note_id is null or (v_last.id is not null and v_last.record_id <> v_r.id)
     or p_category is null or p_category not in ('operational', 'sensitive')
     or public.client_record_access(p_workspace_id, v_r.member_id, v_r.category,
                                    case when v_r.category = 'sensitive' then v_r.author_member_id end) is null
     or public.client_record_access(p_workspace_id, v_r.member_id, p_category,
                                    case when p_category = 'sensitive' then v_r.author_member_id end) is null
     or (v_last.id is not null
         and public.client_record_access(p_workspace_id, v_r.member_id, v_last.category, v_last.author_member_id) is null) then
    perform public.client_record_closed();
  end if;
  v_done := public.request_begin(p_workspace_id, p_request_id, 'client_record_note_write', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
  -- nor one that a hold keeps after its client's membership was erased: the lock above waited for the erasure
  if v_r.state <> 'active' or v_r.erase_asked_at is not null then
    raise exception 'an archived record takes no note' using errcode = 'DKO01', detail = 'record_archived';
  end if;
  if p_category is null or p_category not in ('operational', 'sensitive')
     or (v_last.id is not null and p_category <> v_last.category) then
    raise exception 'a note keeps the category it was written in' using errcode = 'DKO01', detail = 'category';
  end if;
  if p_category = 'sensitive' and v_r.category <> 'sensitive' then
    raise exception 'a sensitive note is kept in a sensitive record, under its policy' using errcode = 'DKX06',
      detail = 'policy_required';
  end if;
  if char_length(btrim(coalesce(p_body, ''))) not between 1 and 20000 then
    raise exception 'a note says something, in at most 20000 characters' using errcode = 'DKO01', detail = 'body';
  end if;
  if coalesce(v_last.revision, 0) <> coalesce(p_expected_revision, -1) then
    raise exception 'the note changed since it was read' using errcode = 'DKO05', detail = 'note_changed';
  end if;
  v_revision := coalesce(v_last.revision, 0) + 1;
  begin
    insert into public.client_record_note_revisions (workspace_id, record_id, member_id, note_id, revision, category, body,
                                                     corrects_revision, author_member_id, written_by_member_id)
    values (p_workspace_id, v_r.id, v_r.member_id, p_note_id, v_revision, p_category, p_body, v_last.revision,
            coalesce(v_last.author_member_id, v_me), v_me);
  exception when unique_violation then
    -- another edit from the same revision was written first; it stays, and this one is not
    raise exception 'the note changed since it was read' using errcode = 'DKO05', detail = 'note_changed';
  end;
  return public.request_finish(p_workspace_id, p_request_id, 'client_record_note_write', v_digest,
                               jsonb_build_object('note_id', p_note_id, 'revision', v_revision));
end;
$function$
