-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.lease_terms_guard()
 RETURNS trigger
 LANGUAGE plpgsql
AS $function$
declare
  o jsonb := to_jsonb(old) - public.system_column_names() - 'effective_to';
  n jsonb := to_jsonb(new) - public.system_column_names() - 'effective_to';
begin
  if tg_op = 'DELETE' then raise exception 'a lease term is history and is never deleted'; end if;
  if o is distinct from n then raise exception 'a lease term is superseded, never edited'; end if;
  if old.effective_to is not null and new.effective_to is distinct from old.effective_to
     and new.effective_to > old.effective_to then
    raise exception 'a closed lease term is not reopened';
  end if;
  return new;
end;
$function$
