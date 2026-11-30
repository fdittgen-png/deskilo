-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.start_space_inquiry_v1(p_workspace uuid, p_body text, p_request_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_digest text := public.inquiry_request_digest('start', p_workspace, p_body);
  v_id uuid;
begin
  perform public.mcp_require_native();
  if p_body is null or length(btrim(p_body)) not between 1 and 4000 then
    raise exception 'invalid message';
  end if;
  v_id := public.inquiry_request_outcome('start', p_request_id, v_digest);
  if v_id is not null then return v_id; end if;
  if not exists (select 1 from public.public_workspace_cards where workspace_id = p_workspace)
     or not public.feature_operation_allowed(p_workspace, 'spaceInquiries', 'accept_new') then
    raise exception 'inquiries unavailable';
  end if;
  if public.inquiry_host(p_workspace, auth.uid()) then
    raise exception 'you host this space';
  end if;
  if (select count(*) from public.space_inquiry_messages
       where author_user_id = auth.uid() and created_at > now() - interval '1 minute') >= 30 then
    raise exception 'message limit reached';
  end if;
  perform pg_advisory_xact_lock(hashtextextended(p_workspace::text || auth.uid()::text, 1824));
  select id into v_id from public.space_inquiries
   where workspace_id = p_workspace and requester_user_id = auth.uid() and closed_at is null;
  if v_id is null then
    insert into public.space_inquiries (workspace_id, requester_user_id)
    values (p_workspace, auth.uid()) returning id into v_id;
  end if;
  insert into public.space_inquiry_messages (inquiry_id, author_user_id, body, request_id, request_digest)
  values (v_id, auth.uid(), btrim(p_body), p_request_id,
          case when p_request_id is null then null else v_digest end);
  update public.space_inquiries set last_message_at = now() where id = v_id;
  return v_id;
end;
$function$
