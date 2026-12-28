-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.save_customer_vat_number_v1(p_workspace_id uuid, p_subject uuid, p_vat_id text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_vat text := btrim(coalesce(p_vat_id, ''));
  v_country text := public.vat_id_country(p_vat_id);
begin
  if public.customer_vat_may(p_workspace_id, p_subject) is not true then
    raise exception 'writing the VAT numbers of a customer needs its own right' using errcode = 'DKN01';
  end if;
  perform public.require_feature(p_workspace_id, 'standaloneInvoicing');
  -- the customer is held, so two saves for one country follow each other
  perform 1 from public.members m where m.id = p_subject and m.workspace_id = p_workspace_id and public.customer_record_kept(m) for update;
  if not found then raise exception 'unknown billing subject' using errcode = 'DKU04'; end if;
  if char_length(v_vat) > 40 or coalesce(v_country, '') = '' or public.country_known(v_country, 'postal') is not true
     or char_length(public.vies_vat_parts(v_vat, '') ->> 'number') < 2 then
    raise exception 'a VAT number begins with the two letters of its country' using errcode = 'DKU25', detail = 'country';
  end if;
  if exists (select 1 from public.customer_vat_numbers_of(p_workspace_id, p_subject) n where n.is_first and n.country = v_country) then
    raise exception 'the first VAT number of the customer is of this country' using errcode = 'DKU25', detail = 'first';
  end if;
  insert into public.customer_vat_numbers (workspace_id, member_id, country, vat_id) values (p_workspace_id, p_subject, v_country, v_vat)
  on conflict (member_id, country) do update set vat_id = excluded.vat_id;
  return public.customer_vat_numbers_v1(p_workspace_id, p_subject);
end
$function$
