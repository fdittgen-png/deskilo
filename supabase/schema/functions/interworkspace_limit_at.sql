-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.interworkspace_limit_at(p_link_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select public.interworkspace_limit_said(l.auto_limit_percent, l.auto_limit_cents, l.auto_limit_notice)
    from (select b.id, b.auto_limit_percent, b.auto_limit_cents, b.auto_limit_notice from public.billing_party_links b
          union all select p.id, p.auto_limit_percent, p.auto_limit_cents, p.auto_limit_notice from public.party_links p) l
   where l.id = p_link_id;
$function$
