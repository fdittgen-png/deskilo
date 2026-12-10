-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (five optional columns on services; the public card names them when set; nothing set, nothing changes)
--
-- #2833 slice 2 (ADR 0055, decision 2 of 11 November 2026) -- a published service states the terms two prices are
-- compared by: the unit it is priced per (session, day, month), what it offers (an open resource type), for how many,
-- who may take it (an open eligibility), and the fees a person must pay on top (0: none). Each is optional and set by
-- the owner on the service; a service that leaves one out is shown apart, never ranked. The public card carries them
-- beside the price; a reader that does not know them ignores them.

-- audience: all row readers
alter table public.services
  add column if not exists offer_unit text
    check (offer_unit is null or offer_unit in ('session', 'day', 'month')),
  add column if not exists offer_resource text
    check (offer_resource is null or offer_resource ~ '^[a-z][a-z_]{0,39}$'),
  add column if not exists offer_party_size integer
    check (offer_party_size is null or offer_party_size between 1 and 1000),
  add column if not exists offer_eligibility text
    check (offer_eligibility is null or offer_eligibility ~ '^[a-z][a-z_]{0,39}$'),
  add column if not exists offer_fees_cents integer
    check (offer_fees_cents is null or offer_fees_cents >= 0);

comment on column public.services.offer_unit is
  '#2833 -- what the public price is per: session (for duration_minutes), day or month; null: not stated';
comment on column public.services.offer_resource is
  '#2833 -- what is offered, an open type (desk, meeting_room, office, class...); null: not stated';
comment on column public.services.offer_party_size is '#2833 -- for how many people the price holds; null: not stated';
comment on column public.services.offer_eligibility is
  '#2833 -- who may take it, an open value (anyone, members...); null: not stated';
comment on column public.services.offer_fees_cents is
  '#2833 -- fees a person pays on top of the price, in the workspace currency; 0: none; null: not stated';

-- restates 0790 (pg_get_functiondef on dev: 1022's anchored patch, products never on the page, is carried)
create or replace function public.public_workspace_offer(p_workspace uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $fn$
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
$fn$;

-- #2833 -- the fees on top are an amount in the business's currency: a house in another currency gets them fenced like
-- the price (pgTAP 434).
-- restates 1096 (pg_get_functiondef on dev)
create or replace function public.organisation_house_fenced_amounts()
 returns jsonb
 language sql
 immutable
 set search_path to 'public'
as $fn$
  select '{"services": ["price_cents", "default_sale_price_cents", "promo_price_cents", "offer_fees_cents"],
           "packages": ["price_cents"],
           "validation_policies": ["min_amount_cents"],
           "closure_days": []}'::jsonb
$fn$;
revoke execute on function public.organisation_house_fenced_amounts() from public, anon;
grant execute on function public.organisation_house_fenced_amounts() to authenticated;
revoke execute on function public.public_workspace_offer(uuid) from public, anon, authenticated;

select public.set_deskilo_schema_version(1142);
