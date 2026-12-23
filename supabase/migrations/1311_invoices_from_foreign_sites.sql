-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
--
-- The invoices a business issued from a site that needs a business of its own.
-- A new invoice from a site in another country with another currency is refused (site_needs_house). The ones issued
-- before that stand, and an accountant wants to look at them: invoices_from_foreign_sites_v1 lists them, newest first,
-- in pages of 50. It reads what each invoice froze about its seller, never the site as it stands today, so a site that
-- was moved or removed since is still named. It changes nothing.
create or replace function public.invoices_from_foreign_sites_v1(
  p_workspace_id uuid, p_before uuid default null, p_limit integer default 50)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_w public.workspaces;
  v_limit integer := least(greatest(coalesce(p_limit, 50), 1), 50);
  v_answer jsonb;
begin
  -- either right is enough: the one the reader holds is the one that is asked for
  perform public.command_actor(p_workspace_id,
    case when public.has_permission(p_workspace_id, 'viewFinances') then 'viewFinances' else 'issueInvoices' end,
    p_refusal => 'you may not read the invoices of this business');
  select * into v_w from public.workspaces w where w.id = p_workspace_id;

  with frozen as (
    select i.id, i.number, i.issued_at, i.kind, i.total_cents, i.currency, i.voided_at is not null as voided,
           (i.issued_at at time zone v_w.timezone)::date as day,
           upper(coalesce(i.parties -> 'seller' ->> 'country', '')) as country,
           coalesce(nullif(i.parties -> 'seller' ->> 'site', ''),
                    (select s.name from public.sites s
                      where s.id::text = i.parties -> 'seller' ->> 'site_id' and s.workspace_id = i.workspace_id), '') as site
      from public.invoices i
     where i.workspace_id = p_workspace_id
  ), listed as (
    -- the rule of site_needs_house, on the day of issue and in the invoice's own currency; a country without a
    -- currency of its own counts as another one there, and here
    select f.*, row_number() over (order by f.issued_at desc, f.id desc) as n
      from frozen f
     where f.country <> '' and f.country <> upper(v_w.country_code)
       and (select c.value ->> 'currency' from public.tax_reference c
             where c.domain = 'country' and c.key = 'catalogue' and c.country = f.country
               and c.valid_from <= f.day and (c.valid_to is null or c.valid_to > f.day)
             order by c.valid_from desc limit 1) is distinct from f.currency
  ), page as (
    select l.* from listed l
     where p_before is null or l.n > (select b.n from listed b where b.id = p_before)
     order by l.n limit v_limit
  )
  select jsonb_build_object(
           'total', (select count(*) from listed),
           'rows', coalesce(jsonb_agg(jsonb_build_object('id', g.id, 'number', g.number, 'day', g.day, 'site', g.site,
                     'country', g.country, 'kind', g.kind, 'amount_cents', g.total_cents, 'currency', g.currency,
                     'voided', g.voided) order by g.n), '[]'::jsonb),
           -- the invoice the next page continues after, when there is a next page
           'next', case when max(g.n) < (select count(*) from listed)
                        then (select x.id from page x order by x.n desc limit 1) end)
    into v_answer
    from page g;
  return v_answer;
end
$fn$;
comment on function public.invoices_from_foreign_sites_v1(uuid, uuid, integer) is
  'The invoices and credit notes a business issued from a site in another country with another currency, newest first, in pages of 50 after p_before, with how many there are. Reads only.';
revoke execute on function public.invoices_from_foreign_sites_v1(uuid, uuid, integer) from public, anon;
grant execute on function public.invoices_from_foreign_sites_v1(uuid, uuid, integer) to authenticated;

select public.set_deskilo_schema_version(1311);
