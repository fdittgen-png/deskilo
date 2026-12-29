-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.businesses_of_row(p_table text, p_row jsonb)
 RETURNS uuid[]
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v uuid[] := array[(p_row ->> 'workspace_id')::uuid];
begin
  case p_table
    when 'workspaces' then v := v || (p_row ->> 'id')::uuid;
    when 'privacy_notices' then v := v || (p_row ->> 'space_id')::uuid;
    when 'workspace_templates' then v := v || (p_row ->> 'owner_workspace_id')::uuid;
    when 'organisations', 'organisation_houses' then v := v || (p_row ->> 'head_workspace_id')::uuid;
    when 'deployments' then v := v || (p_row ->> 'from_workspace_id')::uuid || (p_row ->> 'to_workspace_id')::uuid;
    when 'billing_party_links', 'party_links', 'invoice_link_deliveries' then
      v := v || (p_row ->> 'target_workspace_id')::uuid;
    when 'interworkspace_orders' then v := v || (p_row ->> 'buyer_workspace_id')::uuid;
    when 'interworkspace_changes', 'interworkspace_deliveries' then
      v := v || (select o.buyer_workspace_id from public.interworkspace_orders o where o.id = (p_row ->> 'order_id')::uuid);
    when 'conversation_participants' then
      v := v || (select c.workspace_id from public.conversations c where c.id = (p_row ->> 'conversation_id')::uuid);
    when 'member_employment', 'member_public_contact', 'member_preference_overrides' then
      v := v || (select m.workspace_id from public.members m where m.id = (p_row ->> 'member_id')::uuid);
    when 'space_inquiry_messages' then
      v := v || (select i.workspace_id from public.space_inquiries i where i.id = (p_row ->> 'inquiry_id')::uuid);
    when 'guest_participation_audit' then
      v := v || (select g.workspace_id from public.guest_participations g where g.id = (p_row ->> 'participation_id')::uuid);
    when 'message_events', 'message_reactions', 'message_stars' then
      -- the other two kinds of message are between persons
      v := v || case p_row ->> 'message_kind'
        when 'member_note' then
          (select n.workspace_id from public.member_notes n where n.id = (p_row ->> 'message_id')::uuid)
        when 'inquiry_message' then
          (select i.workspace_id from public.space_inquiry_messages s join public.space_inquiries i on i.id = s.inquiry_id
            where s.id = (p_row ->> 'message_id')::uuid) end;
    else null;
  end case;
  return (select coalesce(array_agg(distinct x), '{}') from unnest(v) x where x is not null);
end
$function$
