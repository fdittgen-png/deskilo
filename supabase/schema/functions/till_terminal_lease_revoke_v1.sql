-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.till_terminal_lease_revoke_v1(p_lease_id uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_lease public.till_terminal_leases;
  v_reason text;
begin
  select * into v_lease from public.till_terminal_leases where id = p_lease_id for update;
  if v_lease.id is null then return false; end if;
  if v_lease.user_id is not null and v_lease.user_id = auth.uid() and not public.mcp_is_delegated() then
    v_reason := 'by_operator';
  else
    perform public.till_terminal_owner(v_lease.workspace_id);
    v_reason := 'by_owner';
  end if;
  if v_lease.revoked_at is not null then return false; end if;
  update public.till_terminal_leases set revoked_at = now(), revoked_reason = v_reason, token_ciphertext = null, token_nonce = null
   where id = v_lease.id;
  return true;
end;
$function$
