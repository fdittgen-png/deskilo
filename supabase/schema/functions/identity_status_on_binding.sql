-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.identity_status_on_binding()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_row public.identity_status_assertions;
  v_ban timestamptz;
begin
  if new.status = 'active' then
    perform public.identity_status_enforce(new.issuer, new.subject);
  elsif tg_op = 'UPDATE' and old.status = 'active' then
    -- Unlinking never lifts a status that still holds the account out: the ban is lifted here
    -- only when the assertion no longer does (active, or a suspension past its deadline).
    select * into v_row from public.identity_status_assertions
     where issuer = new.issuer and subject = new.subject for update;
    if v_row.enforced_until is not null
       and (v_row.status = 'active'
            or (v_row.status = 'suspended'
                and v_row.valid_until + make_interval(secs =>
                    (public.setting_value(null, 'identity.clock_skew_seconds') #>> '{}')::int) <= now())) then
      select u.banned_until into v_ban from auth.users u where u.id = new.local_user_id for update;
      if v_ban is not distinct from v_row.enforced_until then
        update auth.users set banned_until = null where id = new.local_user_id;
        insert into public.database_authority_audit (installation_id, action, actor, target_user_id, detail)
        values (public.installation_id(), 'identity_status_lifted', 'system', new.local_user_id,
                jsonb_build_object('status', v_row.status, 'reason', 'binding_revoked'));
      end if;
      update public.identity_status_assertions set enforced_until = null
       where issuer = new.issuer and subject = new.subject;
    end if;
  end if;
  return null;
end;
$function$
