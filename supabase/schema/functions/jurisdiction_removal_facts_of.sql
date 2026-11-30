-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.jurisdiction_removal_facts_of(p_workspace_id uuid, p_provider text, p_format text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_provider text := nullif(btrim(coalesce(p_provider, '')), '');
  v_format text := nullif(btrim(coalesce(p_format, '')), '');
begin
  return jsonb_build_object(
    'workspace_id', p_workspace_id,
    'provider', v_provider,
    'format', v_format,
    'enabled_capabilities', coalesce((
      select jsonb_agg(jsonb_build_object(
               'capability', 'einvoice_channel.' || c.provider,
               'provider', c.provider))
        from public.einvoice_credentials c
       where c.workspace_id = p_workspace_id
         and v_provider is not null and c.provider = v_provider), '[]'::jsonb),
    'unsettled_transmissions', coalesce((
      select jsonb_agg(jsonb_build_object(
               'transmission_id', t.id,
               'invoice_id', t.invoice_id,
               'provider', t.provider,
               'format', t.format,
               'phase', t.phase,
               'sent_at', t.sent_at) order by t.sent_at, t.id)
        from public.invoice_transmissions t
       where t.workspace_id = p_workspace_id
         and t.phase in ('prepared', 'sent', 'uncertain')
         and (v_provider is null or t.provider = v_provider)
         and (v_format is null or t.format = v_format)), '[]'::jsonb),
    'needed_correction_routes', coalesce((
      select jsonb_agg(jsonb_build_object(
               'invoice_id', i.id,
               'replaces_invoice_id', o.id) order by i.id)
        from public.invoices i
        join public.invoices o
          on o.id = i.replaces_invoice_id and o.workspace_id = i.workspace_id
       where i.workspace_id = p_workspace_id
         and exists (
           select 1 from public.invoice_transmissions t
            where t.workspace_id = p_workspace_id and t.invoice_id = o.id
              and t.phase = 'accepted'
              and (v_provider is null or t.provider = v_provider)
              and (v_format is null or t.format = v_format))
         and not exists (
           select 1 from public.invoice_transmissions t2
            where t2.workspace_id = p_workspace_id and t2.invoice_id = i.id
              and t2.phase = 'accepted')), '[]'::jsonb));
end;
$function$
