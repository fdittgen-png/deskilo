-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.billing_party_link_code_answer(c billing_party_link_codes, p_code text, p_replayed boolean)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object('code_id', c.id, 'code', p_code, 'created_at', c.created_at, 'expires_at', c.expires_at,
                            'revoked_at', c.revoked_at, 'used_at', c.used_at, 'replayed', p_replayed)
$function$
