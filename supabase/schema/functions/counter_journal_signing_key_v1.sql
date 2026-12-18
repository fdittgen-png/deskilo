-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_journal_signing_key_v1(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'vault'
AS $function$
  select jsonb_build_object('key_id', k.id, 'private_key', s.decrypted_secret)
    from public.counter_journal_keys k
    join vault.decrypted_secrets s on s.name = public.counter_journal_key_secret_name(p_workspace_id)
   where k.workspace_id = p_workspace_id and k.retired_at is null
$function$
