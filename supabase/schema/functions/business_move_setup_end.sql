-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_move_setup_end(p_rooms uuid[], p_members uuid[], p_who uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  delete from public.invitations where workspace_id = any (p_rooms) and created_by = p_who and redeemed_at is null;
  update public.remote_link_invitations set revoked_at = now(), ticket_secret_id = null
   where workspace_id = any (p_rooms) and created_by = any (p_members) and used_at is null and revoked_at is null;
  update public.billing_party_link_codes set revoked_at = now()
   where workspace_id = any (p_rooms) and created_by = any (p_members) and used_at is null and revoked_at is null;
  update public.till_terminal_codes set cancelled_at = now()
   where workspace_id = any (p_rooms) and created_by = any (p_members) and claimed_at is null and cancelled_at is null;
  -- an accounting service is reached with the account of whoever connected it
  perform public.clear_accounting_credentials(c.id) from public.accounting_connections c
   where c.workspace_id = any (p_rooms) and c.connected_by_member_id = any (p_members) and c.revoked_at is null;
  update public.accounting_connections set status = 'revoked', status_detail = '', revoked_at = now()
   where workspace_id = any (p_rooms) and connected_by_member_id = any (p_members) and revoked_at is null;
  update public.billing_access_grants set revoked_at = now(), revoked_by_user_id = auth.uid(), revoke_reason = 'the membership was ended'
   where workspace_id = any (p_rooms) and p_who in (inviter_user_id, principal_user_id) and revoked_at is null;
  delete from public.push_endpoints where member_id = any (p_members);
  -- Every badge of the record that is still good ends, whatever its kind and whenever it was made. Whoever held the record could read its
  -- badges, so none of them proves the right person any more; and the kiosk asks only whether the member is active. The owner makes new ones.
  update public.member_badges set revoked_at = now() where member_id = any (p_members) and revoked_at is null;
  update public.kiosk_devices set revoked_at = now() where enrolled_by = any (p_members) and revoked_at is null;
  update public.till_terminals set status = 'revoked', revoked_at = now() where approved_by = any (p_members) and status <> 'revoked';
  update public.till_terminal_leases set revoked_at = now(), revoked_reason = 'by_owner', token_ciphertext = null, token_nonce = null
   where workspace_id = any (p_rooms) and (user_id = p_who or member_id = any (p_members)) and revoked_at is null;
  update public.profiles set default_workspace_id = null where id = p_who and default_workspace_id = any (p_rooms);
end
$function$
