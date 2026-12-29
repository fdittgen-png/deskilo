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
   where workspace_id = any (p_rooms) and created_by = p_who and used_at is null and revoked_at is null;
  update public.billing_access_grants set revoked_at = now(), revoked_by_user_id = auth.uid(), revoke_reason = 'the membership was ended'
   where workspace_id = any (p_rooms) and p_who in (inviter_user_id, principal_user_id) and revoked_at is null;
  delete from public.push_endpoints where member_id = any (p_members);
  -- A badge made since the person came was shown to them or handed to them, whoever made it: the kiosk asks only whether the member is
  -- active, so it would go on opening the record. An older one stays with the record. Of it this server has nothing but the print of a
  -- long random code, so the person could not read it out; all they could do is switch signing in with it on, and that ends.
  update public.member_badges g set revoked_at = now()
    from public.business_move_before b where b.member_id = g.member_id and g.member_id = any (p_members) and g.created_at >= b.came_at and g.revoked_at is null;
  update public.member_badges set auth_enabled = false where member_id = any (p_members) and auth_enabled;
  update public.kiosk_devices set revoked_at = now() where enrolled_by = any (p_members) and revoked_at is null;
  update public.till_terminals set status = 'revoked', revoked_at = now() where approved_by = any (p_members) and status <> 'revoked';
  update public.till_terminal_leases set revoked_at = now(), revoked_reason = 'by_owner', token_ciphertext = null, token_nonce = null
   where workspace_id = any (p_rooms) and (user_id = p_who or member_id = any (p_members)) and revoked_at is null;
  update public.profiles set default_workspace_id = null where id = p_who and default_workspace_id = any (p_rooms);
end
$function$
