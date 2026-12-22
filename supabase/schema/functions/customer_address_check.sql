-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.customer_address_check(a customer_addresses)
 RETURNS void
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
begin
  if char_length(a.label) not between 1 and 80 then
    raise exception 'an address has a label of 1 to 80 characters' using errcode = 'DKU14', detail = 'label';
  end if;
  if a.street = '' and a.postal_code = '' and a.city = '' then
    raise exception 'an address has a street, a postal code or a city' using errcode = 'DKU14', detail = 'street';
  end if;
  if char_length(a.recipient) > 200 then
    raise exception 'a recipient is at most 200 characters' using errcode = 'DKU14', detail = 'recipient';
  end if;
  if char_length(a.phone) > 60 then
    raise exception 'a phone is at most 60 characters' using errcode = 'DKU14', detail = 'phone';
  end if;
  if char_length(a.note) > 200 then
    raise exception 'a note is at most 200 characters' using errcode = 'DKU14', detail = 'note';
  end if;
  if a.default_for_delivery and a.archived_at is not null then
    raise exception 'an archived address is not the default' using errcode = 'DKU16';
  end if;
end;
$function$
