-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.refresh_public_profile_cards()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_workspace uuid; v_row jsonb;
begin
 v_row:=case when tg_op='DELETE' then to_jsonb(old) else to_jsonb(new) end;
 if tg_table_name='workspaces' then
  perform public.refresh_public_workspace_card((v_row->>'id')::uuid);
 elsif tg_table_name in ('workspace_public_pages','members','services','setting_values') then
  -- A platform-wide setting names no workspace.
  if v_row->>'workspace_id' is not null then
   perform public.refresh_public_workspace_card((v_row->>'workspace_id')::uuid);
  end if;
 else
  for v_workspace in select distinct workspace_id from public.members where
   (tg_table_name='member_public_contact' and id=(v_row->>'member_id')::uuid)
   or (tg_table_name='account_contact_settings' and user_id=(v_row->>'user_id')::uuid)
   or (tg_table_name='profiles' and user_id=(v_row->>'id')::uuid) loop
   perform public.refresh_public_workspace_card(v_workspace);
  end loop;
 end if;
 return null;
end;
$function$
