CREATE OR REPLACE FUNCTION public.vat_rate_family(p_rate_id uuid)
 RETURNS SETOF vat_rates
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with recursive fam as (
    select r.* from public.vat_rates r where r.id = p_rate_id
    union
    select r.* from public.vat_rates r
      join fam on r.supersedes_id = fam.id or fam.supersedes_id = r.id
  )
  select * from fam;
$function$
