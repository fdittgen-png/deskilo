-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_journal_sign_v1(p_entry_id uuid, p_signature text, p_key_id uuid DEFAULT NULL::uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_key uuid;
begin
  if p_signature !~ '^[A-Za-z0-9+/]{86}==$' then
    perform public.refuse('DKL17', '{"reason": "signature_format"}'::jsonb, 'a signature is base64 of r and s (64 bytes)');
  end if;
  select k.id into v_key from public.counter_journal_keys k join public.counter_journal_entries e on e.workspace_id = k.workspace_id
   where e.id = p_entry_id and k.retired_at is null;
  if v_key is null then
    perform public.refuse('DKL17', '{"reason": "no_key"}'::jsonb, 'no signing key for this business');
  end if;
  -- a signature made with a key replaced meanwhile is not recorded under the new one: the next run signs it again
  if p_key_id is not null and p_key_id <> v_key then
    perform public.refuse('DKL17', '{"reason": "key_replaced"}'::jsonb, 'this signature was made with a key replaced since');
  end if;
  update public.counter_journal_entries
     set signature = p_signature, signature_algo = 1, key_id = v_key, signed_at = now() -- real time: when it was signed
   where id = p_entry_id and signature = '';
  -- signed now or by another run: it waits no longer
  delete from public.counter_journal_tries where entry_id = p_entry_id;
end;
$function$
