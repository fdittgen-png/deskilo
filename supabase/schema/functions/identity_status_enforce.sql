-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.identity_status_enforce(p_issuer text, p_subject text)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_skew interval := make_interval(secs =>
    (public.setting_value(null, 'identity.clock_skew_seconds') #>> '{}')::int);
  v_every interval := make_interval(secs =>
    (public.setting_value(null, 'identity.status_reconcile_seconds') #>> '{}')::int);
  v_row public.identity_status_assertions;
  v_user uuid;
  v_until timestamptz;
  v_changed int := 0;
  v_ban timestamptz;
  v_ours boolean;
  v_record timestamptz;
begin
  select * into v_row from public.identity_status_assertions
   where issuer = p_issuer and subject = p_subject for update;
  if v_row.revision is null then
    return 0;
  end if;
  v_until := case v_row.status
               when 'erased' then timestamptz '2999-12-31 00:00:00+00'
               when 'suspended' then v_row.valid_until + v_skew
               else null end;
  -- A suspension whose deadline has passed enforces nothing.
  if v_until is not null and v_until <= now() then
    v_until := null;
  end if;
  v_record := v_row.enforced_until;
  for v_user in select b.local_user_id from public.identity_bindings b
                 where b.installation_id = public.installation_id()
                   and b.issuer = p_issuer and b.subject = p_subject and b.status = 'active' loop
    select u.banned_until into v_ban from auth.users u where u.id = v_user for update;
    v_ours := v_row.enforced_until is not null and v_ban is not distinct from v_row.enforced_until;
    if v_until is not null then
      if v_ban is null or v_ban <= now() then
        -- no ban in force: this enforcement takes the account
        update auth.users set banned_until = v_until where id = v_user;
        insert into public.database_authority_audit (installation_id, action, actor, target_user_id, detail)
        values (public.installation_id(), 'identity_status_enforced', 'system', v_user,
                jsonb_build_object('status', v_row.status, 'until', v_until));
        v_record := v_until;
        v_changed := v_changed + 1;
      elsif v_row.status = 'erased' then
        -- an erasure always holds the account out, whoever set the ban in force; a ban is never shortened
        if v_ban < v_until then
          update auth.users set banned_until = v_until where id = v_user;
          insert into public.database_authority_audit (installation_id, action, actor, target_user_id, detail)
          values (public.installation_id(), 'identity_status_enforced', 'system', v_user,
                  jsonb_build_object('status', v_row.status, 'until', v_until));
          v_changed := v_changed + 1;
        end if;
        v_record := v_until;
      elsif v_ours then
        -- its own ban: extended only when less than one refresh period of it remains
        if v_ban < v_until and v_ban < now() + v_every + v_skew then
          update auth.users set banned_until = v_until where id = v_user;
          v_record := v_until;
          v_changed := v_changed + 1;
        end if;
      else
        -- a ban set another way stays as it is, and is not this enforcement's
        v_record := null;
      end if;
    elsif v_ours then
      -- the status no longer holds an account out: lift the ban this enforcement set
      update auth.users set banned_until = null where id = v_user;
      insert into public.database_authority_audit (installation_id, action, actor, target_user_id, detail)
      values (public.installation_id(), 'identity_status_lifted', 'system', v_user,
              jsonb_build_object('status', v_row.status));
      v_record := null;
      v_changed := v_changed + 1;
    else
      v_record := null;
    end if;
  end loop;
  update public.identity_status_assertions set enforced_until = v_record
   where issuer = p_issuer and subject = p_subject and enforced_until is distinct from v_record;
  return v_changed;
end;
$function$
