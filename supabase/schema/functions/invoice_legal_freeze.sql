-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoice_legal_freeze()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_goods text;
  v_body jsonb;
begin
  if new.legal_snapshot is null then
    new.legal_snapshot := public.invoice_legal_snapshot(
      new.workspace_id, new.member_id, new.parties);
    if new.credit_of_invoice_id is not null then
      select i.legal_snapshot ->> 'vat_exigibility_goods' into v_goods
        from public.invoices i where i.id = new.credit_of_invoice_id and i.workspace_id = new.workspace_id;
      v_body := (new.legal_snapshot - 'fingerprint' - 'vat_exigibility_goods')
        || case when v_goods is null then '{}'::jsonb else jsonb_build_object('vat_exigibility_goods', v_goods) end;
      new.legal_snapshot := v_body || jsonb_build_object('fingerprint',
        encode(extensions.digest(convert_to(v_body::text, 'UTF8'), 'sha256'), 'hex'));
    end if;
    -- the dated rules the issue read, named, with the days that chose them
    new.legal_snapshot := public.invoice_legal_snapshot_ruled(new);
  end if;
  return new;
end
$function$
