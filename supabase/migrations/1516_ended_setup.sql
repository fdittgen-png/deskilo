-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one function of the server ends more; no answer changes)
--
-- When the owner ends a membership that somebody took by mistake, what that person set up ends with it. Four things are added: the open
-- invitations of businesses on other servers (they name the member who made them, not the account), the open codes a customer or supplier
-- links with, the open codes that connect a till board, and connections to an accounting service. The owner makes new ones.

do $patch$
declare
  v text := pg_get_functiondef('public.business_move_setup_end(uuid[], uuid[], uuid)'::regprocedure);
  v_old text := $a$   where workspace_id = any (p_rooms) and created_by = p_who and used_at is null and revoked_at is null;$a$;
  v_new text := $a$   where workspace_id = any (p_rooms) and created_by = any (p_members) and used_at is null and revoked_at is null;
  update public.billing_party_link_codes set revoked_at = now()
   where workspace_id = any (p_rooms) and created_by = any (p_members) and used_at is null and revoked_at is null;
  update public.till_terminal_codes set cancelled_at = now()
   where workspace_id = any (p_rooms) and created_by = any (p_members) and claimed_at is null and cancelled_at is null;
  -- an accounting service is reached with the account of whoever connected it
  perform public.clear_accounting_credentials(c.id) from public.accounting_connections c
   where c.workspace_id = any (p_rooms) and c.connected_by_member_id = any (p_members) and c.revoked_at is null;
  update public.accounting_connections set status = 'revoked', status_detail = '', revoked_at = now()
   where workspace_id = any (p_rooms) and connected_by_member_id = any (p_members) and revoked_at is null;$a$;
begin
  if (length(v) - length(replace(v, v_old, ''))) <> length(v_old) then
    raise exception 'business_move_setup_end: the anchor is not there exactly once' using errcode = 'DK409';
  end if;
  execute replace(v, v_old, v_new);
end
$patch$;

select public.set_deskilo_schema_version(1516);
