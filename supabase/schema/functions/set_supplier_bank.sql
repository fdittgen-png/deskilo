-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.set_supplier_bank(p_supplier_id uuid, p_account_holder text, p_iban text, p_bic text)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_ws uuid;
  v_member uuid;
  v_cur public.supplier_bank_revisions;
  v_holder text := btrim(coalesce(p_account_holder, ''));
  v_iban text := upper(regexp_replace(coalesce(p_iban, ''), '\s', '', 'g'));
  v_bic text := upper(regexp_replace(coalesce(p_bic, ''), '\s', '', 'g'));
  v_iban_check text;
  v_validation text;
  v_detail text := '';
  v_rev int;
begin
  select workspace_id, bank_revision into v_ws, v_rev from public.suppliers where id = p_supplier_id for update;
  if v_ws is null then raise exception 'unknown supplier'; end if;
  v_member := public.supplier_guard(v_ws);
  if not public.has_permission(v_ws, 'manageBilling') then
    raise exception 'the payment destination is changed by whoever manages billing';
  end if;
  select * into v_cur from public.supplier_bank_revisions
   where supplier_id = p_supplier_id and revision = v_rev;
  if v_cur.id is not null and v_cur.account_holder = v_holder
     and v_cur.iban = v_iban and v_cur.bic = v_bic then
    return v_rev;
  end if;
  if v_cur.id is null and v_holder = '' and v_iban = '' and v_bic = '' then
    return v_rev;
  end if;
  v_iban_check := public.supplier_iban_check(v_iban);
  if v_holder = '' and v_iban = '' and v_bic = '' then
    v_validation := 'cleared';
  elsif v_iban_check not in ('valid', 'empty') then
    v_validation := 'invalid'; v_detail := 'iban_' || v_iban_check;
  elsif v_bic <> '' and v_bic !~ '^[A-Z]{6}[A-Z0-9]{2}([A-Z0-9]{3})?$' then
    v_validation := 'invalid'; v_detail := 'bic_format';
  elsif v_iban_check = 'empty' then
    v_validation := 'invalid'; v_detail := 'iban_empty';
  else
    v_validation := 'valid';
  end if;
  v_rev := v_rev + 1;
  insert into public.supplier_bank_revisions
    (workspace_id, supplier_id, revision, account_holder, iban, bic, validation, validation_detail, changed_by)
  values (v_ws, p_supplier_id, v_rev, v_holder, v_iban, v_bic, v_validation, v_detail, v_member);
  update public.suppliers set bank_revision = v_rev where id = p_supplier_id;
  return v_rev;
end;
$function$
