-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.national_channel_binding(p_workspace_id uuid, p_channel text)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select encode(sha256(convert_to(concat_ws('|',
           p_channel, w.vat_id, w.legal_id,
           case when p_channel = 'es_verifactu' then ''
                else concat_ws('|', c.provider, c.config::text,
                               extract(epoch from c.updated_at)::text) end),
         'utf8')), 'hex')
    from public.workspaces w
    left join public.einvoice_credentials c on c.workspace_id = w.id
   where w.id = p_workspace_id
$function$
