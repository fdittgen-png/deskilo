-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_keys_judged()
 RETURNS TABLE(table_name text, column_name text, reason text)
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$
  values ('interworkspace_orders', 'proposed_by', 'the partner keeps the order; the person of the business that left goes with it'),
    ('interworkspace_orders', 'answered_by', 'the partner keeps the order; the person of the business that left goes with it'),
    ('interworkspace_orders', 'quote_id', 'the partner reads the lines in the order itself, not in the quote of the other'),
    ('interworkspace_orders', 'sales_order_id', 'the partner keeps its own purchase order'),
    ('interworkspace_orders', 'purchase_order_id', 'the partner keeps its own sales order'),
    ('interworkspace_changes', 'made_by', 'the partner keeps the change; the person of the business that left goes with it'),
    ('interworkspace_changes', 'answered_by', 'the partner keeps the change; the person of the business that left goes with it'),
    ('interworkspace_changes', 'agreed_by', 'the partner keeps the change; the person of the business that left goes with it'),
    ('billing_party_links', 'requested_by', 'the partner keeps its link; the person of the business that left goes with it'),
    ('billing_party_links', 'revoked_by', 'the partner keeps its link; the person of the business that left goes with it'),
    ('billing_party_links', 'auto_accept_by', 'the partner keeps its link; the person of the business that left goes with it'),
    ('party_links', 'auto_accept_by', 'the partner keeps its link; the person of the business that left goes with it'),
    ('billing_party_link_codes', 'link_id', 'a used code of the partner; the link it opened belonged to the business that left'),
    ('billing_party_link_codes', 'party_link_id', 'a used code of the partner; the link it opened belonged to the business that left'),
    ('workspace_template_applications', 'template_id', 'the business that used the template keeps its name and version as text'),
    ('profiles', 'default_workspace_id', 'the app of the person opens another business of theirs'),
    ('workspace_creation_requests', 'created_workspace_id', 'the request stays as it was decided, without the business')
$function$
