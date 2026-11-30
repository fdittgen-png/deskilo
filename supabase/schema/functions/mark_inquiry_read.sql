-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mark_inquiry_read(p_inquiry uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_role text; v_requester uuid;
begin
  perform public.mcp_require_native();
  v_role := public.inquiry_role(p_inquiry);
  if v_role is null then raise exception 'inquiry unavailable'; end if;
  select requester_user_id into v_requester from public.space_inquiries where id = p_inquiry;
  if v_role = 'requester' then
    update public.space_inquiry_messages set read_by_requester_at = now()
     where inquiry_id = p_inquiry and read_by_requester_at is null
       and author_user_id is distinct from v_requester;
  else
    update public.space_inquiry_messages set read_by_hosts_at = now()
     where inquiry_id = p_inquiry and read_by_hosts_at is null
       and author_user_id is not distinct from v_requester;
  end if;
end;
$function$
