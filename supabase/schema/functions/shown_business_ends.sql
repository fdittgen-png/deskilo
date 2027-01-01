-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.shown_business_ends()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_lets text := coalesce(current_setting('deskilo.rest_lets', true), '');
begin
  perform set_config('deskilo.rest_lets', old.workspace_id::text, true);
  update public.workspaces set invite_code = public.gen_invite_code() where id = old.workspace_id;
  perform set_config('deskilo.rest_lets', v_lets, true);
  update public.businesses_at_rest set reason = 'other' where workspace_id = old.workspace_id and reason = 'shown';
  insert into public.database_authority_audit (installation_id, action, actor, detail)
  values (public.installation_id(), 'business_hidden', 'instance_operator:' || coalesce(auth.uid()::text, ''), jsonb_build_object('business', old.workspace_id));
  return null;
end
$function$
