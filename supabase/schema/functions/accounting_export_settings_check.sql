-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.accounting_export_settings_check(p_format_id text, p_settings jsonb)
 RETURNS void
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
declare
  v_key text;
  v_allowed text[];
begin
  if p_format_id <> 'datev' then
    if p_settings <> '{}'::jsonb then
      raise exception 'this format keeps no settings' using errcode = 'DKX05', detail = 'settings_unknown';
    end if;
    return;
  end if;
  v_allowed := array['consultant_number', 'client_number', 'account_length', 'debtor_base', 'creditor_base', 'cost_centre', 'voucher_links'];
  for v_key in select jsonb_object_keys(p_settings) loop
    if not (v_key = any (v_allowed)) then
      raise exception 'a DATEV profile has no setting called %', v_key using errcode = 'DKX05', detail = 'settings_unknown';
    end if;
  end loop;
  if p_settings ? 'consultant_number' and (jsonb_typeof(p_settings -> 'consultant_number') <> 'string'
     or (p_settings ->> 'consultant_number') !~ '^[0-9]{1,7}$') then
    raise exception 'the consultant number is 1 to 7 digits' using errcode = 'DKX05', detail = 'consultant_number';
  end if;
  if p_settings ? 'client_number' and (jsonb_typeof(p_settings -> 'client_number') <> 'string'
     or (p_settings ->> 'client_number') !~ '^[0-9]{1,5}$') then
    raise exception 'the client number is 1 to 5 digits' using errcode = 'DKX05', detail = 'client_number';
  end if;
  if p_settings ? 'account_length' and (jsonb_typeof(p_settings -> 'account_length') <> 'number'
     or (p_settings ->> 'account_length') !~ '^[4-8]$') then
    raise exception 'the account length is 4 to 8' using errcode = 'DKX05', detail = 'account_length';
  end if;
  if p_settings ? 'debtor_base' and (jsonb_typeof(p_settings -> 'debtor_base') <> 'number'
     or (p_settings ->> 'debtor_base') !~ '^[0-9]{1,9}$') then
    raise exception 'the first debtor account is a number' using errcode = 'DKX05', detail = 'debtor_base';
  end if;
  if p_settings ? 'creditor_base' and (jsonb_typeof(p_settings -> 'creditor_base') <> 'number'
     or (p_settings ->> 'creditor_base') !~ '^[0-9]{1,9}$') then
    raise exception 'the first creditor account is a number' using errcode = 'DKX05', detail = 'creditor_base';
  end if;
  if p_settings ? 'cost_centre' and (jsonb_typeof(p_settings -> 'cost_centre') <> 'string'
     or char_length(p_settings ->> 'cost_centre') > 40) then
    raise exception 'the cost centre is at most 40 characters' using errcode = 'DKX05', detail = 'cost_centre';
  end if;
  if p_settings ? 'voucher_links' and jsonb_typeof(p_settings -> 'voucher_links') <> 'boolean' then
    raise exception 'voucher links are on or off' using errcode = 'DKX05', detail = 'voucher_links';
  end if;
end;
$function$
