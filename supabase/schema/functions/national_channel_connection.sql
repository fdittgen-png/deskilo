-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.national_channel_connection(p_workspace_id uuid, p_channel text)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select encode(sha256(convert_to(jsonb_build_array(c.provider, c.config,
           extract(epoch from c.updated_at))::text, 'utf8')), 'hex')
    from public.einvoice_credentials c
   where c.workspace_id = p_workspace_id and c.provider = p_channel
$function$
