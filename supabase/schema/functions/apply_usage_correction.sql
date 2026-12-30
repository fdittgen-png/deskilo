-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.apply_usage_correction(p_record_id uuid, p_event_id uuid DEFAULT NULL::uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_rec public.usage_records;
begin
  select * into v_rec from public.usage_records where id = p_record_id;
  if v_rec.id is null or v_rec.basis = 'corrected' then return; end if;
  if v_rec.checked_out_at is null or v_rec.actual_minutes is null then
    return;
  end if;

  update public.usage_records
     set counted_minutes = v_rec.actual_minutes,
         corrected_from_minutes = v_rec.counted_minutes,
         basis = 'corrected',
         corrected_at = public.business_now(v_rec.workspace_id),
         corrected_event_id = p_event_id
   where id = p_record_id;

  -- The billed period IS the reservation. Moving its end is what makes
  -- the statement, the quota and the invoice lines agree with the record
  -- without a single one of them learning about usage records.
  if v_rec.reservation_id is not null then
    update public.reservations
       set ends_at = v_rec.checked_out_at
     where id = v_rec.reservation_id
       and ends_at > v_rec.checked_out_at
       and not rented;
  end if;
end;
$function$
