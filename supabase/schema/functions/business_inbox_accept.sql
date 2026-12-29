-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_inbox_accept(p_method text, p_path text, p_headers jsonb, p_body_b64 text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_raw bytea;
  v_body jsonb;
  v jsonb;
  v_link uuid;
  v_event uuid;
  r public.business_inbox;
  v_answer jsonb;
begin
  begin
    v_raw := decode(p_body_b64, 'base64');
  exception when data_exception or statement_too_complex then
    v_raw := null;
  end;
  if p_method is distinct from 'POST' or p_path is distinct from '/business-inbox' or coalesce(octet_length(v_raw), 0) not between 1 and 262144 then
    return '{"outcome": "malformed"}';
  end if;
  v := public.business_message_verify(p_method, p_path, p_headers, v_raw);
  if v ->> 'outcome' <> 'verified' then
    return v;
  end if;
  v_link := (v ->> 'link_id')::uuid;
  -- nothing is kept and nothing is refused: the other server sends the same message again until this business goes on
  if public.business_at_rest((select l.workspace_id from public.remote_business_links l where l.link_id = v_link)) then
    return public.business_moved_answer((select l.workspace_id from public.remote_business_links l where l.link_id = v_link));
  end if;
  v_event := (v ->> 'event')::uuid;
  begin
    v_body := convert_from(v_raw, 'UTF8')::jsonb;
  exception when data_exception or statement_too_complex then
    v_body := null;
  end;
  if jsonb_typeof(v_body) is distinct from 'object' or v_body ->> 'link_id' is distinct from v_link::text
     or v_body ->> 'kind' is null then
    return '{"outcome": "malformed"}';
  elsif not coalesce(v_body ->> 'method' = any (public.business_message_methods()), false) then
    return '{"outcome": "unknown_method"}';
  end if;
  perform pg_advisory_xact_lock(hashtextextended('remote_link:' || v_link, 0));
  perform 1 from public.remote_business_links where link_id = v_link for update;
  -- the wait for the lock may have been for new keys: what the old ones opened is checked again
  v := public.business_message_verify(p_method, p_path, p_headers, v_raw);
  if v ->> 'outcome' <> 'verified' then
    return v;
  end if;
  select * into r from public.business_inbox where link_id = v_link and event_id = v_event;
  if r.event_id is not null then
    if r.digest = v ->> 'digest' then
      return jsonb_strip_nulls(jsonb_build_object('outcome', 'duplicate', 'answer', r.answer));
    end if;
    update public.business_inbox set conflict_digest = v ->> 'digest', conflict_body = convert_from(v_raw, 'UTF8'), conflict_at = now()
     where link_id = v_link and event_id = v_event and conflict_at is null;
    perform public.remote_link_attention(v_link, 'event_conflict');
    return '{"outcome": "event_conflict"}';
  end if;
  if v ->> 'by' = 'next' then
    perform public.remote_link_adopt(v_link);
  end if;
  if v ->> 'by' = 'claim' then
    v_answer := public.remote_link_claimed(v_link, (v ->> 'source')::uuid, v_body);
  else
    v_answer := public.remote_link_told(v_link, v_body);
  end if;
  -- only what was taken is remembered: a refusal changed nothing and is decided afresh when the message comes again
  if v_answer ->> 'outcome' in ('applied', 'superseded') and v_body ->> 'kind' <> 'link.open' then
    insert into public.business_inbox (link_id, event_id, workspace_id, generation, kind, digest, body, outcome, answer)
    select l.link_id, v_event, l.workspace_id, l.generation, v_body ->> 'kind', v ->> 'digest', convert_from(v_raw, 'UTF8'),
           v_answer ->> 'outcome', v_answer -> 'answer'
      from public.remote_business_links l where l.link_id = v_link;
  end if;
  return v_answer;
end;
$function$
