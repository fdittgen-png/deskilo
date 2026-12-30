-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.national_channel_from_transmission()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_cc text := case new.provider
    when 'it_sdi' then 'IT' when 'pl_ksef' then 'PL' when 'ro_efactura' then 'RO'
    when 'es_verifactu' then 'ES' end;
begin
  if new.environment <> 'prod' and exists (
       select 1 from public.einvoice_credentials c
        where c.workspace_id = new.workspace_id and c.updated_at > new.created_datetime) then
    return new;
  end if;
  if v_cc is not null
     and coalesce((public.issuing_gate_of_on(v_cc, public.business_country_day(new.workspace_id)) ->> 'national_channel_required')::boolean, false) then
    perform public.record_national_channel_acceptance_v1(
      new.workspace_id, v_cc, new.provider,
      case when new.environment = 'prod' then 'production' else 'sandbox' end,
      jsonb_build_object('transmission_id', new.id, 'external_id', new.external_id,
                         'receipt', coalesce(new.receipt, '{}'::jsonb),
                         'verdict', new.verdict),
      least(coalesce(new.receipt_at, now()), now()));
  end if;
  return new;
end;
$function$
