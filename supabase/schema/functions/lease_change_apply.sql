-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.lease_change_apply()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_rev int;
begin
  if new.type <> 'lease_change' or new.status <> 'confirmed' or old.status = 'confirmed' then
    return new;
  end if;
  select revision into v_rev from public.premises_leases
   where id = (new.payload ->> 'lease_id')::uuid and workspace_id = new.workspace_id;
  if v_rev is null then raise exception 'the lease no longer exists'; end if;
  perform set_config('deskilo.lease_apply', new.id::text, true);
  if new.payload ->> 'fn' = 'add_term' then
    perform public.add_lease_term_v1(new.workspace_id, (new.payload ->> 'lease_id')::uuid, v_rev,
      new.payload ->> 'kind', new.payload ->> 'label', (new.payload ->> 'new_amount_cents')::int,
      (new.payload ->> 'every_months')::int, (new.payload ->> 'effective_from')::date, gen_random_uuid());
  elsif new.payload ->> 'fn' = 'notice' then
    perform public.give_lease_notice_v1(new.workspace_id, (new.payload ->> 'lease_id')::uuid, v_rev,
      (new.payload ->> 'notice_given_on')::date, (new.payload ->> 'effective_end')::date,
      new.payload ->> 'reason', gen_random_uuid());
  end if;
  perform set_config('deskilo.lease_apply', '', true);
  return new;
end;
$function$
