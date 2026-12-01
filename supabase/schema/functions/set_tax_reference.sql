-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.set_tax_reference(p_domain text, p_country text, p_key text, p_value jsonb, p_source text, p_confirmed boolean, p_valid_from date)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_country text := upper(btrim(coalesce(p_country, '')));
  v_key text := btrim(coalesce(p_key, ''));
  v_last public.tax_reference;
  v_row public.tax_reference;
begin
  if auth.uid() is null or public.mcp_is_delegated() or not public.is_platform_owner() then
    raise exception 'platform owners only' using errcode = 'DKN01';
  end if;
  if v_country <> '*' and v_country !~ '^[A-Z]{2}$' then
    raise exception 'the country is an ISO code or *';
  end if;
  if v_key = '' then raise exception 'a key is required'; end if;
  if p_source is null or btrim(p_source) = '' then
    raise exception 'a source is required: a value without one is a guess';
  end if;
  if p_valid_from is null then raise exception 'valid_from is required'; end if;
  if not public.tax_reference_valid(p_domain, p_value) then
    raise exception 'the value does not have the shape of the domain %', p_domain;
  end if;
  perform pg_advisory_xact_lock(hashtextextended('tax_reference:' || p_domain || ':' || v_country || ':' || v_key, 0));

  select * into v_last from public.tax_reference t
   where t.domain = p_domain and t.country = v_country and t.key = v_key
   order by t.valid_from desc limit 1;
  if found then
    if p_valid_from <= v_last.valid_from then
      raise exception 'a new version must start after %, when the current one started', v_last.valid_from;
    end if;
    if v_last.valid_to is null then
      update public.tax_reference set valid_to = p_valid_from where id = v_last.id;
    elsif p_valid_from < v_last.valid_to then
      raise exception 'the version overlaps the one that ended on %', v_last.valid_to;
    end if;
  end if;

  -- #4501 (0993) -- the codes are picked from their lists; a new series names a country the store holds
  if v_last.id is null and p_domain <> 'country' and v_country <> '*'
     and not exists (select 1 from public.tax_reference t where t.domain = 'country' and t.country = v_country) then
    perform public.refuse('DKL02', jsonb_build_object('reason', 'country'), 'a country the store does not hold');
  end if;
  if public.tax_reference_code_refusal(p_domain, p_value, v_last.value) is not null then
    perform public.refuse('DKL02', jsonb_build_object('reason', public.tax_reference_code_refusal(p_domain, p_value, v_last.value)),
      'a code its list does not hold');
  end if;
  insert into public.tax_reference (domain, country, key, valid_from, value, source, confirmed)
  values (p_domain, v_country, v_key, p_valid_from, p_value, btrim(p_source), coalesce(p_confirmed, false))
  returning * into v_row;

  insert into public.database_authority_audit (installation_id, action, actor, detail)
  values (public.installation_id(), 'tax_reference_set', 'platform_owner:' || auth.uid(),
          jsonb_build_object('domain', p_domain, 'country', v_country, 'key', v_key,
                             'valid_from', p_valid_from, 'confirmed', v_row.confirmed,
                             'source', v_row.source));

  return jsonb_build_object('id', v_row.id, 'domain', v_row.domain, 'country', v_row.country,
                            'key', v_row.key, 'valid_from', v_row.valid_from, 'valid_to', v_row.valid_to,
                            'value', v_row.value, 'source', v_row.source, 'confirmed', v_row.confirmed);
end;
$function$
