-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.membership_fact_on_member_change()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  begin
    if tg_op in ('UPDATE', 'DELETE') then
      perform public.membership_fact_produce(old.workspace_id, old.user_id);
    end if;
    if tg_op in ('INSERT', 'UPDATE') then
      perform public.membership_fact_produce(new.workspace_id, new.user_id);
    end if;
  exception when others then
    insert into public.database_authority_audit (installation_id, action, actor, detail)
    values (public.installation_id(), 'membership_fact_unissued', 'system',
            jsonb_build_object('sqlstate', sqlstate));
  end;
  return null;
end;
$function$
