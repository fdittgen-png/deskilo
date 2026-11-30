-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.commitment_variance_apply()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if new.type <> 'commitment_variance' or new.status <> 'confirmed' or old.status = 'confirmed' then
    return new;
  end if;
  perform pg_advisory_xact_lock(hashtext(new.workspace_id::text));
  perform public.commitment_variance_write(new.workspace_id, (new.payload ->> 'occurrence_id')::uuid,
    (new.payload ->> 'purchase_id')::uuid, (new.payload ->> 'line_no')::int,
    (new.payload ->> 'amount_cents')::bigint, new.payload ->> 'reason',
    (new.payload ->> 'request_id')::uuid, new.actor_member_id);
  return new;
end;
$function$
