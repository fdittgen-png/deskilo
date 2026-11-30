-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_counts_guard()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  if tg_op = 'DELETE' then
    if not exists (select 1 from public.workspaces w where w.id = old.workspace_id) then return old; end if;
    raise exception 'a count is never deleted: it is cancelled' using errcode = 'DKG08';
  end if;
  if old.state <> 'recorded' then
    raise exception 'a decided count is final' using errcode = 'DKG19';
  end if;
  if (new.id, new.workspace_id, new.count_id, new.item_id, new.variant_id, new.lot_id, new.location_id,
      new.observed_quantity, new.baseline_quantity, new.baseline_moves, new.reason, new.author_member_id,
      new.request_id, new.digest)
     is distinct from
     (old.id, old.workspace_id, old.count_id, old.item_id, old.variant_id, old.lot_id, old.location_id,
      old.observed_quantity, old.baseline_quantity, old.baseline_moves, old.reason, old.author_member_id,
      old.request_id, old.digest) then
    raise exception 'a count is decided, never edited' using errcode = 'DKG08';
  end if;
  return new;
end;
$function$
