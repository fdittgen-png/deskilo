-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoice_qrr_freeze()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_body text;
  v_rf text;
begin
  -- A caller never chooses a reference: whatever the insert carried goes.
  if new.legal_snapshot is not null then
    new.legal_snapshot := new.legal_snapshot - 'qrr' - 'rf';
  end if;
  if new.total_cents > 0 then
    v_body := '1' || lpad(nextval('public.invoice_qrr_seq')::text, 25, '0');
    new.legal_snapshot := coalesce(new.legal_snapshot, '{}'::jsonb)
      || jsonb_build_object('qrr', v_body || public.qrr_check_digit(v_body)::text);
    -- #5209 -- the creditor reference of the number, frozen with it.
    v_rf := public.scor_reference_of(new.number);
    if v_rf is not null then
      new.legal_snapshot := new.legal_snapshot || jsonb_build_object('rf', v_rf);
    end if;
  end if;
  -- The snapshot's fingerprint (0349: SHA-256 of the snapshot without it)
  -- must cover the references too: restated over the final snapshot.
  if new.legal_snapshot ? 'fingerprint' then
    new.legal_snapshot := (new.legal_snapshot - 'fingerprint')
      || jsonb_build_object('fingerprint', encode(extensions.digest(
           convert_to((new.legal_snapshot - 'fingerprint')::text, 'UTF8'), 'sha256'), 'hex'));
  end if;
  return new;
end;
$function$
