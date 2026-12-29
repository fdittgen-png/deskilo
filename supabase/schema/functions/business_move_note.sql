-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_move_note(p_action text, p_detail jsonb)
 RETURNS void
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  insert into public.database_authority_audit (installation_id, action, actor, detail)
  values (public.installation_id(), 'business_' || p_action,
          'instance_operator:' || coalesce(auth.uid()::text, nullif(current_setting('deskilo.move_operator', true), ''), 'server'), p_detail)
$function$
