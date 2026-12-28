-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.goods_proof_records_append_only()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
  c_withdrawal constant text[] := array['withdrawn_by_member_id', 'withdrawn_on', 'withdrawn_reason', 'modified_datetime', 'modified_by_user'];
begin
  if tg_op = 'DELETE' and not exists (select 1 from public.invoices i where i.id = old.invoice_id) then return old; end if;
  if tg_op = 'UPDATE' and old.withdrawn_on is null and new.withdrawn_on is not null
     and to_jsonb(new) - c_withdrawal = to_jsonb(old) - c_withdrawal then
    return new;
  end if;
  raise exception 'a recorded paper is never changed or deleted, only withdrawn' using errcode = 'DKQ25', detail = 'append_only';
end
$function$
