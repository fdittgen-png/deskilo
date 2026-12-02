-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.revoke_billing_party_link_code_v1(p_code_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  c public.billing_party_link_codes;
  v_me uuid;
begin
  if public.mcp_is_delegated() then
    raise exception 'only an admin of this business revokes a link code' using errcode = 'DKN01';
  end if;
  select * into c from public.billing_party_link_codes where id = p_code_id for update;
  -- a code the caller may not revoke is unknown to it
  if c.id is null or not public.is_admin_of(c.workspace_id) then
    raise exception 'unknown link code' using errcode = 'DKU04';
  end if;
  if c.revoked_at is not null or c.used_at is not null then
    return public.billing_party_link_code_answer(c, null, true);
  end if;
  select m.id into v_me from public.members m
   where m.workspace_id = c.workspace_id and m.user_id = auth.uid() and m.status = 'active';
  update public.billing_party_link_codes set revoked_at = now(), revoked_by = v_me where id = c.id
  returning * into c;
  return public.billing_party_link_code_answer(c, null, false);
end;
$function$
