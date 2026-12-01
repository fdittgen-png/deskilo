-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.save_supplier_terms_v1(p_workspace_id uuid, p_request_id uuid, p_supplier_id uuid, p_terms jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_digest text;
  v_done jsonb;
  v_row public.suppliers;
  v_currency text;
  v_term int;
  v_lead int;
  v_profile uuid;
  v_out jsonb;
begin
  perform public.command_actor(p_workspace_id, 'manageBilling', 'supplierContacts', 'not allowed to maintain the supplier contacts', 'the supplier contacts are off');
  perform public.supplier_contacts_need_suppliers(p_workspace_id);
  if p_terms is null or jsonb_typeof(p_terms) <> 'object' then
    raise exception 'the terms of a supplier are an object' using errcode = 'DKX02', detail = 'terms_malformed';
  end if;
  v_digest := md5(p_workspace_id::text || '|' || coalesce(p_supplier_id::text, '') || '|' || p_terms::text);
  v_done := public.request_begin(p_workspace_id, p_request_id, 'supplier_terms_save', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
  select * into v_row from public.suppliers where id = p_supplier_id and workspace_id = p_workspace_id for update;
  if v_row.id is null then
    raise exception 'unknown supplier' using errcode = 'DKX02', detail = 'supplier_unknown';
  end if;
  v_currency := case when p_terms ? 'order_currency' then nullif(upper(btrim(coalesce(p_terms ->> 'order_currency', ''))), '') else v_row.order_currency end;
  v_term := case when p_terms ? 'payment_term_days' then nullif(p_terms ->> 'payment_term_days', '')::int else v_row.payment_term_days end;
  v_lead := case when p_terms ? 'order_lead_days' then nullif(p_terms ->> 'order_lead_days', '')::int else v_row.order_lead_days end;
  v_profile := case when p_terms ? 'payment_term_profile_id' then nullif(p_terms ->> 'payment_term_profile_id', '')::uuid else v_row.payment_term_profile_id end;
  if v_profile is distinct from v_row.payment_term_profile_id and v_profile is not null and not exists (
       select 1 from public.payment_term_profiles p
        where p.id = v_profile and p.workspace_id = p_workspace_id and p.retired_at is null) then
    raise exception 'payment_term_profile_unknown' using errcode = 'DKX03', detail = 'profile_unknown';
  end if;
  if v_currency is not null and v_currency !~ '^[A-Z]{3}$' then
    raise exception 'a currency is three capital letters' using errcode = 'DKX02', detail = 'currency_invalid';
  end if;
  if v_term is not null and v_term not between 0 and 365 or v_lead is not null and v_lead not between 0 and 365 then
    raise exception 'a term is between 0 and 365 days' using errcode = 'DKX02', detail = 'term_invalid';
  end if;
  update public.suppliers set order_currency = v_currency, payment_term_days = v_term, order_lead_days = v_lead, payment_term_profile_id = v_profile where id = v_row.id;
  v_out := jsonb_build_object('supplier_id', v_row.id, 'order_currency', v_currency, 'payment_term_days', v_term, 'order_lead_days', v_lead, 'payment_term_profile_id', v_profile);
  return public.request_finish(p_workspace_id, p_request_id, 'supplier_terms_save', v_digest, v_out);
end;
$function$
