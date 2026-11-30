-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.identity_status_on_account_change()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_user uuid;
  v_old text;
  v_new text;
begin
  if tg_op = 'DELETE' then
    v_user := old.id;
    v_new := 'erased';
  else
    v_user := new.id;
    v_old := case when old.deleted_at is not null then 'erased'
                  when old.banned_until > now() then 'suspended' else 'active' end;
    v_new := case when new.deleted_at is not null then 'erased'
                  when new.banned_until > now() then 'suspended' else 'active' end;
    if v_old = v_new then
      return new;
    end if;
  end if;
  begin
    perform public.identity_status_issue(v_user, v_new);
  exception when others then
    insert into public.database_authority_audit
      (installation_id, action, actor, target_user_id, detail)
    values (public.installation_id(), 'identity_status_unissued', 'system', v_user,
            jsonb_build_object('status', v_new, 'sqlstate', sqlstate));
  end;
  if tg_op = 'DELETE' then
    return old;
  end if;
  return new;
end;
$function$
