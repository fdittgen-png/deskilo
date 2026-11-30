-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.protect_membership_fact()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
begin
  if tg_table_name = 'membership_fact_state' then
    if tg_op = 'DELETE' then
      raise exception 'a relationship high-water is kept' using errcode = '55000';
    end if;
    if row(new.issuer, new.subject, new.network_id) is distinct from row(old.issuer, old.subject, old.network_id)
       or new.revision < old.revision
       or (new.revision = old.revision and new.status <> old.status) then
      raise exception 'a relationship only moves forward' using errcode = '55000';
    end if;
  elsif tg_table_name = 'membership_facts' then
    if row(new.user_id, new.network_id) is distinct from row(old.user_id, old.network_id)
       or new.revision < old.revision
       or (new.revision = old.revision
           and (new.status <> old.status or new.source_installation_id <> old.source_installation_id
                or new.asserted_at <= old.asserted_at)) then
      raise exception 'a membership fact only moves forward' using errcode = '55000';
    end if;
  end if;
  return new;
end;
$function$
