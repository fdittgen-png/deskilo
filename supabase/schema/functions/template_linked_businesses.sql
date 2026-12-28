-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.template_linked_businesses(p_workspace_id uuid)
 RETURNS SETOF uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with me as (select public.template_real_business(p_workspace_id) as id),
  others as (
    select l.target_id as id from me, unnest(array['customer', 'supplier']) k, public.business_links_of(k, me.id) l where l.state = 'confirmed'
    union
    select l.workspace_id from me join public.billing_party_links l on l.target_workspace_id = me.id where l.state = 'confirmed'
    union
    select l.workspace_id from me join public.party_links l on l.target_workspace_id = me.id
     where l.state = 'confirmed' and l.subject_kind = 'supplier')
  select o.id from others o where public.template_real_business(o.id) = o.id;
$function$
