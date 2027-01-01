-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.purchase_documents_guard()
 RETURNS trigger
 LANGUAGE plpgsql
AS $function$
declare
  o jsonb := to_jsonb(old) - public.system_column_names();
  n jsonb := to_jsonb(new) - public.system_column_names();
  v_open text[] := array['state', 'approved_event_id', 'recipient_snapshot',
                         'supplier_snapshot', 'legacy_decided_at',
                         'decided_by_member_id', 'decided_at', 'decision_reason'];
begin
  if old.state in ('approved', 'rejected', 'cancelled') then
    if o is distinct from n
       and not (old.state = 'approved' and old.original_date is null
                and coalesce(current_setting('deskilo.purchase_tax', true), '') = old.id::text
                and o - 'original_date' = n - 'original_date')
       -- an applied credit note is taken back by its command alone, which says who and why
       and not (old.state = 'approved' and new.state = 'cancelled' and old.kind = 'credit_note'
                and coalesce(current_setting('deskilo.purchase_take_back', true), '') = old.id::text
                and o - array['state', 'decided_by_member_id', 'decided_at', 'decision_reason']
                  = n - array['state', 'decided_by_member_id', 'decided_at', 'decision_reason']) then
      raise exception 'a decided purchase is frozen, correct it with a linked reversal'
        using errcode = 'DKD01', detail = jsonb_build_object('state', old.state)::text;
    end if;
    return new;
  end if;
  if old.state = 'pending' then
    if (o - v_open) is distinct from (n - v_open) then
      raise exception 'a purchase awaiting approval cannot be edited'
        using errcode = 'DKD01', detail = jsonb_build_object('state', old.state)::text;
    end if;
    if new.state = 'draft' then
      raise exception 'a submitted purchase does not go back to draft'
        using errcode = 'DKD01', detail = jsonb_build_object('state', old.state)::text;
    end if;
  end if;
  return new;
end;
$function$
