-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.make_billing_party_link_code_v1(p_workspace_id uuid, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  c public.billing_party_link_codes;
  v_me uuid;
  v_alphabet constant text := '0123456789ABCDEFGHJKMNPQRSTVWXYZ';
  v_bytes bytea;
  v_code text;
begin
  if public.mcp_is_delegated() or not public.is_admin_of(p_workspace_id) then
    raise exception 'only an admin of this business makes a link code' using errcode = 'DKN01';
  end if;
  if p_request_id is null then
    raise exception 'a link code names its request id' using errcode = 'DKU07';
  end if;
  select * into c from public.billing_party_link_codes where workspace_id = p_workspace_id and request_id = p_request_id;
  if c.id is not null then
    return public.billing_party_link_code_answer(c, null, true);
  end if;
  select m.id into v_me from public.members m
   where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active';
  loop
    v_bytes := extensions.gen_random_bytes(10);
    v_code := '';
    for i in 0..9 loop
      v_code := v_code || substr(v_alphabet, (get_byte(v_bytes, i) % 32) + 1, 1);
    end loop;
    exit when not exists (select 1 from public.billing_party_link_codes
                           where code_hash = public.billing_party_link_code_hash(v_code));
  end loop;
  insert into public.billing_party_link_codes (workspace_id, code_hash, request_id, created_by, expires_at)
  values (p_workspace_id, public.billing_party_link_code_hash(v_code), p_request_id, v_me, now() + make_interval(days => 14))
  returning * into c;
  return public.billing_party_link_code_answer(c, substr(v_code, 1, 5) || '-' || substr(v_code, 6, 5), false);
end;
$function$
