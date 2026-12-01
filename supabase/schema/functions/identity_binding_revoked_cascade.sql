-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.identity_binding_revoked_cascade()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if old.status = 'active' and new.status = 'revoked' then
    update public.database_administrators set status = 'revoked', revoked_at = now()
     where binding_id = new.id and status = 'active';
    update public.mcp_eligibility_grants set status = 'revoked', revoked_at = now()
     where binding_id = new.id and status = 'active';
    update public.mcp_eligibility_requests set status = 'withdrawn'
     where binding_id = new.id and status = 'pending';
    insert into public.database_authority_audit (installation_id, action, actor, target_user_id)
    values (new.installation_id, 'identity_unlinked', 'self', new.local_user_id);
    -- The last administrator unlinked: nobody governs MCP here any more,
    -- so it stops until an operator provisions a successor (#1608).
    if not exists (select 1 from public.database_administrators
                    where installation_id = new.installation_id and status = 'active') then
      update public.mcp_runtime set enabled = false where enabled;
    end if;
  end if;
  return new;
end;
$function$
