-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoices_immutable()
 RETURNS trigger
 LANGUAGE plpgsql
AS $function$
declare
  o jsonb := to_jsonb(old) - public.system_column_names();
  n jsonb := to_jsonb(new) - public.system_column_names();
  v_same_issuer boolean := false;
begin
  -- The issuing site and company are system columns, so `o` and `n` do not hold them: compared on their own.
  if tg_op = 'UPDATE' then
    v_same_issuer := new.site_id is not distinct from old.site_id
                 and new.company_id is not distinct from old.company_id;
  end if;
  if v_same_issuer
     and old.voided_at is null
     and new.voided_at is not null
     and (o - 'voided_at' - 'voided_by_name') = (n - 'voided_at' - 'voided_by_name') then
    return new;
  end if;
  if v_same_issuer
     and old.settled_by_invoice_id is null
     and new.settled_by_invoice_id is not null
     and (o - 'settled_by_invoice_id') = (n - 'settled_by_invoice_id') then
    return new;
  end if;
  if v_same_issuer
     and old.settled_by_invoice_id is not null
     and new.settled_by_invoice_id is null
     and (o - 'settled_by_invoice_id') = (n - 'settled_by_invoice_id') then
    return new;
  end if;
  -- The issuing site, once, by the server's own roles.
  if tg_op = 'UPDATE'
     and current_user not in ('authenticated', 'anon')
     and old.site_id is null
     and new.site_id is not null
     and o = n then
    return new;
  end if;
  -- Raised here and not by public.refuse: this guard runs with the rights of whoever writes the row.
  raise exception 'invoices are immutable' using errcode = 'DKI04', detail = '{"reason": "issued"}';
end;
$function$
