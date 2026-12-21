-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.keep_one_time_customer_v1(p_workspace uuid, p_member_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_member public.members;
begin
  perform public.billing_manage_guard(p_workspace);
  select * into v_member from public.members
   where id = p_member_id and workspace_id = p_workspace and status = 'customer'
   for update;
  if v_member.id is null then raise exception 'unknown billing subject' using errcode = 'DKU04'; end if;
  update public.members set one_time = false where id = v_member.id and one_time;
  return jsonb_build_object('subject_id', v_member.id, 'one_time', false);
end;
$function$
