-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.remote_link_invite_v1(p_workspace_id uuid, p_side text, p_party_id uuid, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  return public.remote_link_invitation_put(p_workspace_id, p_side, p_party_id, p_request_id,
                                           public.remote_link_actor(p_workspace_id, p_side, false));
end;
$function$
