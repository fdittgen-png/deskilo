-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.send_inquiry_message_v1(p_inquiry uuid, p_body text, p_request_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_inquiry public.space_inquiries;
  v_digest text := public.inquiry_request_digest('reply', p_inquiry, p_body);
  v_id uuid;
begin
  perform public.mcp_require_native();
  select * into v_inquiry from public.space_inquiries where id = p_inquiry;
  if v_inquiry.id is null or public.inquiry_role(p_inquiry) is null then
    raise exception 'inquiry unavailable';
  end if;
  if p_body is null or length(btrim(p_body)) not between 1 and 4000 then
    raise exception 'invalid message';
  end if;
  v_id := public.inquiry_request_outcome('reply', p_request_id, v_digest);
  if v_id is not null then return v_id; end if;
  if v_inquiry.closed_at is not null then raise exception 'inquiry closed'; end if;
  if not public.feature_operation_allowed(v_inquiry.workspace_id, 'spaceInquiries', 'service_existing') then
    raise exception 'inquiries unavailable';
  end if;
  if (select count(*) from public.space_inquiry_messages
       where author_user_id = auth.uid() and created_at > now() - interval '1 minute') >= 30 then
    raise exception 'message limit reached';
  end if;
  insert into public.space_inquiry_messages (inquiry_id, author_user_id, body, request_id, request_digest)
  values (p_inquiry, auth.uid(), btrim(p_body), p_request_id,
          case when p_request_id is null then null else v_digest end)
  returning id into v_id;
  update public.space_inquiries set last_message_at = now() where id = p_inquiry;
  return v_id;
end;
$function$
