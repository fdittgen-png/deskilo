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
begin
  if new.total_cents > 0 then
    v_body := '1' || lpad(nextval('public.invoice_qrr_seq')::text, 25, '0');
    new.legal_snapshot := coalesce(new.legal_snapshot, '{}'::jsonb)
      || jsonb_build_object('qrr', v_body || public.qrr_check_digit(v_body)::text);
  elsif new.legal_snapshot ? 'qrr' then
    new.legal_snapshot := new.legal_snapshot - 'qrr';
  end if;
  -- The snapshot's fingerprint (0349: SHA-256 of the snapshot without it)
  -- must cover the reference too: restated over the final snapshot.
  if new.legal_snapshot ? 'fingerprint' then
    new.legal_snapshot := (new.legal_snapshot - 'fingerprint')
      || jsonb_build_object('fingerprint', encode(extensions.digest(
           convert_to((new.legal_snapshot - 'fingerprint')::text, 'UTF8'), 'sha256'), 'hex'));
  end if;
  return new;
end;
$function$
