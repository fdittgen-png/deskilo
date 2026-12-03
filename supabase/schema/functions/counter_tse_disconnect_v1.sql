-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_tse_disconnect_v1(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'vault'
AS $function$
begin
  if not public.is_owner_of(p_workspace_id) then
    perform public.refuse('DKN01', null, 'only the owner disconnects the business''s TSE');
  end if;
  delete from vault.secrets where name like public.counter_tse_secret_name(p_workspace_id, '%');
  delete from public.counter_tse_connections where workspace_id = p_workspace_id;
  return jsonb_build_object('connected', false);
end;
$function$
