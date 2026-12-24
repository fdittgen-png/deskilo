-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.client_record_holds_v1(p_workspace_id uuid, p_after jsonb DEFAULT NULL::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  -- a technical size of one answer, not a choice of the business
  c_page constant integer := 50;
  -- the first page starts after a key before every hold, so that every page is asked the same way
  v_at timestamptz := '-infinity';
  v_id uuid := '00000000-0000-0000-0000-000000000000';
  v_answer jsonb;
begin
  -- the refusal comes before the key is looked at
  perform public.command_actor(p_workspace_id, 'administerClientRecords', 'clientRecords',
                               'this page is closed to you', 'this page is closed to you');
  if p_after is not null then
    begin
      v_at := (p_after ->> 'placed_at')::timestamptz;
      v_id := (p_after ->> 'id')::uuid;
    exception when invalid_text_representation or invalid_datetime_format or datetime_field_overflow then
      v_at := null;
    end;
    if v_at is null or v_id is null then
      raise exception 'the next page is asked by the key the last one gave' using errcode = 'DKO01', detail = 'page_key';
    end if;
  end if;
  -- The hold on the business stands on the first page and is never the last of a full one, so a key is always that of a
  -- hold on a record. The row past the page only says that there is a next one.
  with page as (
    select h.id, h.record_id, h.reason, h.placed_by_member_id, h.placed_at,
           row_number() over (order by h.record_id is not null, h.placed_at, h.id) as place
      from public.client_record_holds h
     where h.workspace_id = p_workspace_id and h.released_at is null
       and case when h.record_id is null then p_after is null else (h.placed_at, h.id) > (v_at, v_id) end
     order by place limit c_page + 1),
  -- the names as the other lists of the records say them: who placed it, also if they have left, and null once their
  -- account carries none; the client as in the preview of a disposal
  told as (
    select p.place, p.id, p.placed_at,
           jsonb_build_object('id', p.id, 'scope', case when p.record_id is null then 'business' else 'record' end,
             'placed_by_name', nullif(public.account_display_name(b.user_id), ''), 'placed_at', p.placed_at, 'reason', p.reason,
             'record', case when p.record_id is not null then
               jsonb_build_object('record_id', r.id, 'member_id', r.member_id,
                 'member_name', coalesce(nullif(public.account_display_name(c.user_id), ''),
                                         nullif(public.billing_party_display_name(c.id), '')),
                 'category', r.category, 'created_at', r.created_at, 'state', r.state) end) as told
      from page p
      left join public.members b on b.workspace_id = p_workspace_id and b.id = p.placed_by_member_id
      left join public.client_records r on r.workspace_id = p_workspace_id and r.id = p.record_id
      left join public.members c on c.workspace_id = p_workspace_id and c.id = r.member_id)
  select jsonb_build_object(
           'items', coalesce(jsonb_agg(t.told order by t.place) filter (where t.place <= c_page), '[]'::jsonb),
           'next', case when count(*) > c_page
                        then (select jsonb_build_object('placed_at', l.placed_at, 'id', l.id) from told l where l.place = c_page) end)
    into v_answer from told t;
  return v_answer;
end;
$function$
