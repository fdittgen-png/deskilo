-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.ensure_default_site(p_workspace_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_ws public.workspaces;
  v_site public.sites;
  v_country text;
begin
  select * into v_site from public.sites s where s.workspace_id = p_workspace_id and s.is_default;
  if v_site.id is not null then return v_site.id; end if;
  -- Of two calls at once the second waits here and then finds the first one's site. Not "for update": both may have
  -- written a site already, whose reference to the business such a lock would wait for.
  select * into v_ws from public.workspaces w where w.id = p_workspace_id for no key update;
  select * into v_site from public.sites s where s.workspace_id = p_workspace_id and s.is_default;
  if v_ws.id is null or v_site.id is not null then return v_site.id; end if;
  -- A country no list knows was accepted once and is refused on a new row: the site's stays empty then.
  v_country := case when public.country_known(v_ws.country_code, 'postal') then v_ws.country_code else '' end;

  -- Documents of the default site carry the business's country, so a site abroad cannot become it: its documents would
  -- change their country and their tax with it. Nor can one whose own numbers are not the business's: its documents
  -- would name another company from here on.
  select * into v_site from public.sites s
   where s.workspace_id = p_workspace_id
     and (btrim(s.country_code) = '' or upper(btrim(s.country_code)) = v_ws.country_code)
     and (btrim(coalesce(v_ws.legal_id, '')) = ''
          or replace(s.legal_id, ' ', '') in ('', replace(v_ws.legal_id, ' ', '')))
     and (btrim(coalesce(v_ws.vat_id, '')) = ''
          or upper(replace(s.vat_id, ' ', '')) in ('', upper(replace(v_ws.vat_id, ' ', ''))))
   order by s.created_at, s.sort_order, s.id limit 1;
  if v_site.id is null then
    insert into public.sites (workspace_id, name, country_code, is_default)
    values (p_workspace_id, btrim(left(coalesce(nullif(btrim(v_ws.name), ''), 'Site'), 80)), v_country, true)
    returning * into v_site;
    return v_site.id;
  end if;

  update public.sites s
     set is_default = true,
         country_code = case when btrim(s.country_code) = '' then v_country else s.country_code end
   where s.id = v_site.id;
  -- An address goes over whole or not at all, never one line of it beside another address. A site's fields are longer
  -- than the business's: what does not fit stays on the site only, because a cut address is a wrong one.
  update public.workspaces w
     set street = v_site.street, postal_code = v_site.postal_code, city = v_site.city
   where w.id = p_workspace_id
     and btrim(concat(w.street, w.postal_code, w.city, w.address)) = ''
     and btrim(concat(v_site.street, v_site.city)) <> ''
     and char_length(v_site.street) <= 120 and char_length(v_site.postal_code) <= 12 and char_length(v_site.city) <= 60;
  -- The documents of the site's members showed its numbers until now and show the business's from here on.
  update public.workspaces w
     set legal_id = case when btrim(coalesce(w.legal_id, '')) = '' and char_length(v_site.legal_id) <= 30
                         then v_site.legal_id else w.legal_id end,
         vat_id = case when btrim(coalesce(w.vat_id, '')) = '' and char_length(v_site.vat_id) <= 20
                       then v_site.vat_id else w.vat_id end,
         tax_exemption_reason = case when btrim(coalesce(w.tax_exemption_reason, '')) = ''
                                      and char_length(v_site.tax_exemption_reason) <= 120
                                     then v_site.tax_exemption_reason else w.tax_exemption_reason end
   where w.id = p_workspace_id
     and btrim(concat(v_site.legal_id, v_site.vat_id, v_site.tax_exemption_reason)) <> '';
  return v_site.id;
end;
$function$
