-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.whatsapp_group_taken_out_v1(p_workspace_id uuid, p_mark_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_mark public.workspace_whatsapp_group_marks;
begin
  perform public.whatsapp_groups_guard(p_workspace_id);
  perform 1 from public.workspace_whatsapp_group_marks k where k.id = p_mark_id and k.workspace_id = p_workspace_id for update;
  -- an entry that is gone by now is what was asked for; a mark that stands for somebody the group is for again is left alone
  select * into v_mark from public.whatsapp_group_to_take_out(p_workspace_id) k where k.id = p_mark_id;
  if v_mark.left_at is not null then
    delete from public.workspace_whatsapp_group_marks k where k.id = v_mark.id;
  else
    update public.workspace_whatsapp_group_marks k set joined_at = null where k.id = v_mark.id;
  end if;
end;
$function$
