-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.apply_payment_terms_decision()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if new.status = old.status then return new; end if;
  if new.type = 'payment_terms_change' and new.status = 'confirmed' then
    if new.payload ->> 'part' = 'profile' then
      update public.members
         set payment_term_profile_id = (select p.id from public.payment_term_profiles p
                                          where p.id = nullif(new.payload ->> 'profile_after', '')::uuid
                                            and p.workspace_id = new.workspace_id and p.retired_at is null)
       where id = (new.payload ->> 'member_id')::uuid;
    else
      update public.members
         set payment_terms = case when public.payment_terms_clean(new.payload->'after') = '{}'::jsonb then null else public.payment_terms_clean(new.payload->'after') end
       where id = (new.payload->>'member_id')::uuid;
    end if;
  end if;
  return new;
end;
$function$
