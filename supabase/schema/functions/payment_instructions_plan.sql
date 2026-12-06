-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.payment_instructions_plan(p_workspace_id uuid, p_args jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_keys constant text[] := array['iban', 'bic', 'bank_name', 'account_number', 'bank_code', 'qr_iban'];
  v_stored jsonb;
  v_now jsonb;
  v_new jsonb;
  v_changes jsonb := '[]'::jsonb;
  k text;
  v text;
begin
  select coalesce(w.payment_instructions, '{}'::jsonb) into v_stored
    from public.workspaces w where w.id = p_workspace_id;
  if v_stored is null then
    raise exception 'unknown workspace' using errcode = '22023';
  end if;
  select jsonb_object_agg(x, to_jsonb(coalesce(v_stored->>x, ''))) into v_now from unnest(v_keys) x;
  v_new := v_now;
  -- #4647 -- the fields given, by the rules of the app and of the guard, each refused by its own code
  perform public.payment_details_refuse(
    (select coalesce(jsonb_object_agg(e.key, e.value), '{}'::jsonb) from jsonb_each(p_args) e
      where e.key in ('iban', 'bic', 'bank_code', 'qr_iban') and jsonb_typeof(e.value) = 'string'),
    public.banking_scheme_of((select w.country_code from public.workspaces w where w.id = p_workspace_id),
      public.workspace_today(p_workspace_id)));
  foreach k in array v_keys loop
    if not p_args ? k then continue; end if;
    if jsonb_typeof(p_args->k) <> 'string' then
      raise exception '% is a text', k using errcode = '22023';
    end if;
    v := btrim(p_args->>k);
    if v ~ '[[:cntrl:]]' or char_length(v) > (case k when 'bank_name' then 120 else 42 end) then
      raise exception '% is one short line', k using errcode = '22023';
    end if;
    if k in ('iban', 'qr_iban') then
      v := upper(regexp_replace(v, '\s', '', 'g'));
      if v <> '' and public.supplier_iban_check(v) <> 'valid' then
        raise exception '% is not a valid IBAN', k using errcode = '22023';
      end if;
      if k = 'qr_iban' and v <> '' and v !~ '^(CH|LI)[0-9]{2}3[01][0-9]{3}' then
        raise exception 'a QR-IBAN is a Swiss or Liechtenstein IBAN with an institution identifier from 30000 to 31999'
          using errcode = '22023';
      end if;
      v := btrim(regexp_replace(v, '(.{4})', '\1 ', 'g'));
    elsif k = 'bic' then
      v := upper(regexp_replace(v, '\s', '', 'g'));
      if v <> '' and v !~ '^[A-Z]{6}[A-Z0-9]{2}([A-Z0-9]{3})?$' then
        raise exception 'bic is 8 or 11 letters and digits' using errcode = '22023';
      end if;
    elsif k <> 'bank_name' and char_length(v) > 40 then
      raise exception '% is at most 40 characters', k using errcode = '22023';
    end if;
    v_new := jsonb_set(v_new, array[k], to_jsonb(v));
  end loop;
  foreach k in array v_keys loop
    if v_new->>k <> v_now->>k then
      v_changes := v_changes || jsonb_build_object('field', k, 'from', v_now->>k, 'to', v_new->>k);
    end if;
  end loop;
  return jsonb_build_object('changes', v_changes, 'revision', md5(v_now::text));
end;
$function$
