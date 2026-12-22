-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one trigger function restated; no column, no signature and no right changes)
--
-- An issued invoice keeps its issuing site and company whatever else is written to it.
--   * invoices_immutable compares the old and the new row without the system columns, because the modification stamp
--     moves with every write. Two of those columns are no stamp but a fact of the document: the site and the company
--     that issued it. So the three changes an issued invoice allows (the void, the settlement link, its removal) could
--     carry another site or company in the same statement. They now require both to be what they were.
--   * The one place where the site may still be written is unchanged: a server role sets a missing site once, with
--     nothing else in the statement.
--   * No function of the server changes a site or a company together with one of these changes today, and no client may
--     write an invoice, so every write that happens now still goes through.
--   * The refusal now carries the code of an invoice whose state rules the change out (DKI04, reason `issued`); its
--     words are the same.
-- What an app of the last release does after the change: the same as before; it has no right to write an invoice, so
-- it never meets this refusal.

-- restates 0770
create or replace function public.invoices_immutable()
returns trigger language plpgsql as $fn$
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
$fn$;

-- As 0770 left it: a trigger function nobody calls by hand.
revoke execute on function public.invoices_immutable() from public, anon;

select public.set_deskilo_schema_version(1268);
