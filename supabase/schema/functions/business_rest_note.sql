-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_rest_note(p_businesses uuid[], p_action text, p_detail jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  insert into public.events (workspace_id, type, action, actor_member_id, subject_member_id, payload, status)
  select m.workspace_id, 'business_rest', 'modified', m.id, m.id,
         jsonb_build_object('change', p_action, 'reason', p_detail ->> 'reason', 'since', p_detail ->> 'since'), 'applied'
    from (select distinct on (x.workspace_id) x.workspace_id, x.id from public.members x
           where x.workspace_id = any (p_businesses) and x.is_owner
           order by x.workspace_id, x.created_datetime, x.id) m;
  insert into public.database_authority_audit (installation_id, action, actor, detail)
  values (public.installation_id(), 'business_' || p_action, 'instance_operator:' || coalesce(auth.uid()::text, nullif(current_setting('deskilo.move_operator', true), '')),
          p_detail || jsonb_build_object('businesses', to_jsonb(p_businesses)));
end
$function$
