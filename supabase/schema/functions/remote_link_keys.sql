-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.remote_link_keys(p_ticket text, p_link_id uuid, p_generation integer, p_inviting_nonce text, p_accepting_nonce text)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$
  select jsonb_object_agg(d, public.remote_link_key(p_ticket,
           concat_ws('|', 'deskilo-link-v1', d, p_link_id, p_generation, p_inviting_nonce, p_accepting_nonce)))
    from unnest(array['inviting-to-accepting', 'accepting-to-inviting']) d
$function$
