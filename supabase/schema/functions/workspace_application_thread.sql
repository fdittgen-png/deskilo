-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.workspace_application_thread(p_event_id uuid, p_before_at timestamp with time zone DEFAULT NULL::timestamp with time zone, p_before_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.mcp_require_native();
  if not public.can_discuss_workspace_application(p_event_id) then raise exception 'application unavailable'; end if;
  if (p_before_at is null)<>(p_before_id is null) then raise exception 'invalid cursor'; end if;
  return coalesce((select jsonb_agg(entry order by entry.created_at desc,entry.id desc) from (
    select message.id,message.kind,message.body,message.created_at,
      coalesce(p.display_name,'') as author_name,message.author_user_id=auth.uid() as is_mine
    from public.workspace_application_messages message
      left join public.profiles p on p.id=message.author_user_id
    where message.event_id=p_event_id
      and (p_before_at is null or (message.created_at,message.id)<(p_before_at,p_before_id))
    order by message.created_at desc,message.id desc limit 50
  ) entry),'[]'::jsonb);
end;
$function$
