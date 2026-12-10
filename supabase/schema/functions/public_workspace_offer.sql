-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.public_workspace_offer(p_workspace uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object(
    'kinds', coalesce((
      select jsonb_agg(k.code order by k.at)
        from (select code, min(at) as at
                from (select nullif(btrim(public.public_workspace_setting_text(p_workspace, 'business.kind')), '') as code,
                             0::bigint as at
                      union all
                      select nullif(btrim(t.c), ''), t.n
                        from unnest(string_to_array(
                               coalesce(public.public_workspace_setting_text(p_workspace, 'business.more_kinds'), ''),
                               ',')) with ordinality as t(c, n)) codes
               where code is not null
               group by code) k), '[]'::jsonb),
    'services', coalesce((
      select jsonb_agg(s.item order by s.uncategorised, s.category_key, s.sort_order, s.name_key, s.id)
        from (select nullif(btrim(sv.category), '') is null as uncategorised,
                     lower(coalesce(btrim(sv.category), '')) as category_key,
                     lower(sv.name) as name_key, sv.sort_order, sv.id,
                     jsonb_strip_nulls(jsonb_build_object(
                       'name', sv.name,
                       'category', nullif(btrim(sv.category), ''),
                       'duration_minutes', sv.duration_minutes,
                       'price_minor', sv.price_cents,
                       'currency', w.currency_code,
                       'tax_treatment', public.public_workspace_tax_treatment(w.id),
                       -- #2833 the terms an offer is compared by, each only when the owner states it
                       'unit', sv.offer_unit,
                       'resource', sv.offer_resource,
                       'party_size', sv.offer_party_size,
                       'eligibility', sv.offer_eligibility,
                       'fees_minor', sv.offer_fees_cents)) as item
                from public.services sv
                join public.workspaces w on w.id = sv.workspace_id
               where sv.workspace_id = p_workspace and sv.active and sv.is_public and not sv.stockable
               order by nullif(btrim(sv.category), '') is null, lower(coalesce(btrim(sv.category), '')),
                        sv.sort_order, lower(sv.name), sv.id
               limit public.public_page_service_limit()) s), '[]'::jsonb),
    'takes_inquiries', public.feature_effective(p_workspace, 'spaceInquiries'));
$function$
