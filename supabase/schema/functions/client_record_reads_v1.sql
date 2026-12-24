-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.client_record_reads_v1(p_workspace_id uuid, p_member_id uuid DEFAULT NULL::uuid, p_reader_member_id uuid DEFAULT NULL::uuid, p_after jsonb DEFAULT NULL::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  -- a technical size of one answer, not a choice of the business
  c_page constant integer := 50;
  -- the first page starts after a key no read reaches, so that every page is asked the same way
  v_at timestamptz := 'infinity';
  v_id uuid := 'ffffffff-ffff-ffff-ffff-ffffffffffff';
  v_rows public.client_record_reads[];
  v_items jsonb;
begin
  -- the refusal comes before the question is looked at: it tells nothing of the client or the reader
  perform public.command_actor(p_workspace_id, 'auditClientRecords', 'clientRecords',
                               'this page is closed to you', 'this page is closed to you');
  if (p_member_id is null) = (p_reader_member_id is null) then
    raise exception 'the list is asked by client or by reader' using errcode = 'DKO01', detail = 'reads_question';
  end if;
  if p_after is not null then
    begin
      v_at := (p_after ->> 'read_at')::timestamptz;
      v_id := (p_after ->> 'id')::uuid;
    exception when invalid_text_representation or invalid_datetime_format or datetime_field_overflow then
      v_at := null;
    end;
    if v_at is null or v_id is null then
      raise exception 'the next page is asked by the key the last one gave' using errcode = 'DKO01', detail = 'page_key';
    end if;
  end if;
  -- one statement per question, each with its index; the row past the page only says that there is a next one
  if p_member_id is not null then
    select array_agg(x.r order by (x.r).read_at desc, (x.r).id desc) into v_rows
      from (select r from public.client_record_reads r
             where r.workspace_id = p_workspace_id and r.member_id = p_member_id and (r.read_at, r.id) < (v_at, v_id)
             order by r.read_at desc, r.id desc limit c_page + 1) x;
  else
    select array_agg(x.r order by (x.r).read_at desc, (x.r).id desc) into v_rows
      from (select r from public.client_record_reads r
             where r.workspace_id = p_workspace_id and r.reader_member_id = p_reader_member_id
               and (r.read_at, r.id) < (v_at, v_id)
             order by r.read_at desc, r.id desc limit c_page + 1) x;
  end if;
  -- the reader's name, also of one who has left; null once their account carries none
  select coalesce(jsonb_agg(jsonb_build_object(
           'id', (v_rows[n]).id, 'read_at', (v_rows[n]).read_at, 'member_id', (v_rows[n]).member_id,
           'reader_member_id', (v_rows[n]).reader_member_id,
           'reader_name', (select nullif(public.account_display_name(m.user_id), '') from public.members m
                            where m.workspace_id = p_workspace_id and m.id = (v_rows[n]).reader_member_id),
           'reach', (v_rows[n]).reach, 'read_kind', (v_rows[n]).read_kind, 'record_id', (v_rows[n]).record_id,
           'revision_ids', to_jsonb((v_rows[n]).revision_ids)) order by n), '[]'::jsonb)
    into v_items
    from generate_series(1, least(coalesce(cardinality(v_rows), 0), c_page)) n;
  return jsonb_build_object('items', v_items,
    'next', case when cardinality(v_rows) > c_page
                 then jsonb_build_object('read_at', (v_rows[c_page]).read_at, 'id', (v_rows[c_page]).id) end);
end;
$function$
