-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.till_bill_settle_at_drawer(e counter_cash_entries, p_member_id uuid, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_block text := public.till_bill_block(e, p_member_id);
begin
  if v_block is not null then return jsonb_build_object('settled', false, 'reason', v_block); end if;
  begin
    return public.till_bill_settle(e, p_member_id, p_request_id);
  exception when others then
    -- a rule of the payment's own command; a fault of the server is not one and goes up
    if sqlstate like 'DK%' or sqlstate in ('P0001', '42501', '0A000') then
      return jsonb_build_object('settled', false, 'reason', 'refused');
    end if;
    raise;
  end;
end;
$function$
