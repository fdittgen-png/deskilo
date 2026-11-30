-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.membership_fact_on_binding_change()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_ws uuid;
begin
  begin
    for v_ws in select m.workspace_id from public.members m where m.user_id = new.local_user_id
                union
                select split_part(s.network_id, ':', 2)::uuid from public.membership_fact_state s
                 where s.issuer = new.issuer and s.subject = new.subject loop
      perform public.membership_fact_produce(v_ws, new.local_user_id);
    end loop;
  exception when others then
    insert into public.database_authority_audit
      (installation_id, action, actor, target_user_id, detail)
    values (public.installation_id(), 'membership_fact_unissued', 'system', new.local_user_id,
            jsonb_build_object('sqlstate', sqlstate));
  end;
  return null;
end;
$function$
