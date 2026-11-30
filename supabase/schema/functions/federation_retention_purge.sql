-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.federation_retention_purge()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_keep interval := public.federation_retention_interval();
  v_receipts int;
  v_statuses int;
  v_tombstones int;
  v_pages int;
begin
  perform set_config('deskilo.federation_retention', 'on', true);
  delete from public.federation_inbox_receipts where received_at <= now() - v_keep;
  get diagnostics v_receipts = row_count;
  delete from public.identity_status_outbox
   where state in ('delivered', 'expired') and valid_until <= now() - v_keep
     and coalesce(delivered_at, valid_until) <= now() - v_keep;
  get diagnostics v_statuses = row_count;
  perform set_config('deskilo.federation_retention', '', true);
  delete from public.membership_facts
   where status = 'tombstone' and received_at <= now() - v_keep;
  get diagnostics v_tombstones = row_count;
  delete from public.membership_snapshot_pages where received_at <= now() - v_keep;
  get diagnostics v_pages = row_count;
  return jsonb_build_object('receipts', v_receipts, 'identity_statuses', v_statuses,
    'tombstones', v_tombstones, 'snapshot_pages', v_pages);
end;
$function$
