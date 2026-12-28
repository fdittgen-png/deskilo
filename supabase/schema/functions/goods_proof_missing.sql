-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.goods_proof_missing(p_way text, p_sender text, p_alone boolean, p_papers jsonb)
 RETURNS text[]
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select case
      when p_way = 'export' then case when h.kinds && array['exit_certificate', 'other_accepted'] then '{}' else array['exit_certificate'] end
      when p_alone and 'arrival_confirmation' = any (h.kinds) then '{}'
      else case h.issuers when 0 then array['two_papers'] when 1 then array['second_paper'] else '{}' end
           || case when p_sender in ('customer', 'carrier_customer') and not 'customer_statement' = any (h.kinds)
                   then array['customer_statement'] else '{}' end end
    from (select coalesce(array_agg(p ->> 'kind'), '{}') kinds,
                 -- what the customer writes is no paper of an independent party
                 count(distinct lower(regexp_replace(p ->> 'issuer', '\s', '', 'g')))
                   filter (where p ->> 'kind' not in ('customer_statement', 'arrival_confirmation')) issuers
            from jsonb_array_elements(p_papers) p) h;
$function$
