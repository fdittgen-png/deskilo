CREATE OR REPLACE FUNCTION public.membership_fact_home()
 RETURNS TABLE(home_installation_id uuid, home_origin text, home_key text)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select k.peer_installation_id, i.personal_home_url, i.personal_home_key
    from public.federation_keys k
   cross join public.installation_identity i
   where k.direction = 'outbound' and k.purpose = 'membership_fact' and k.retired_at is null
     and i.personal_home_kind = 'endpoint'
   limit 1;
$function$
