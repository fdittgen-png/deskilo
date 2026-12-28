-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.remote_link_peer_put(p_link_id uuid, p_card jsonb)
 RETURNS void
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
  update public.remote_business_links
     set peer_trade_business_id = (p_card ->> 'trade_business_id')::uuid, peer_installation_id = (p_card ->> 'installation_id')::uuid,
         peer_name = p_card ->> 'name', peer_country = p_card ->> 'country', peer_tax_number = p_card ->> 'tax_number',
         peer_environment = p_card ->> 'environment'
   where link_id = p_link_id
$function$
