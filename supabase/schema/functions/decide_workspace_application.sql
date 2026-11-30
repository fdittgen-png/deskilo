-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.decide_workspace_application(p_member_id uuid, p_approve boolean, p_comment text DEFAULT ''::text, p_expected_account uuid DEFAULT NULL::uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_event uuid; v_workspace uuid;
begin
  perform public.mcp_require_native();
  if auth.uid() is null then raise exception 'not authenticated'; end if;
  if p_expected_account is not null and p_expected_account<>auth.uid() then raise exception 'account changed'; end if;
  if p_approve is null or p_comment is null or char_length(p_comment)>4000 then
    raise exception 'invalid admission decision';
  end if;
  select e.id,e.workspace_id into v_event,v_workspace from public.events e
    join public.members m on m.id=e.subject_member_id
    where m.id=p_member_id and m.status='pending' and e.type='member_join' and e.status='pending'
    order by e.created_at desc,e.id desc limit 1 for update of e,m;
  if v_event is null then raise exception 'application is not pending'; end if;
  -- The same quorum and eligibility as the validation centre, also for old clients.
  perform public.respond_to_event(v_event,p_approve);
  if btrim(p_comment)<>'' then
    insert into public.workspace_application_messages(workspace_id,event_id,author_user_id,body)
      values(v_workspace,v_event,auth.uid(),btrim(p_comment));
  end if;
end;
$function$
