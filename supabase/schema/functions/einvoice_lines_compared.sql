-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.einvoice_lines_compared(p_xml text, p_lines jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO ''
AS $function$
begin
  if p_xml is null then
    return (select jsonb_agg(jsonb_build_object('net', abs((l ->> 'net_cents')::bigint), 'quantity', abs((l ->> 'quantity')::numeric))
                             order by abs((l ->> 'net_cents')::bigint), abs((l ->> 'quantity')::numeric))
              from jsonb_array_elements(p_lines) l);
  end if;
  return (
    select jsonb_agg(jsonb_build_object('net', x.net, 'quantity', x.quantity, 'text', x.said) order by x.net, x.quantity, x.said collate "C")
      from (select abs(round(btrim(t.net)::numeric * 100))::bigint as net, abs(trim_scale(btrim(t.quantity)::numeric)) as quantity,
                   lower(btrim(regexp_replace(t.said, '\s+', ' ', 'g'))) as said
              from xmltable('//*[local-name()="InvoiceLine" or local-name()="CreditNoteLine" or local-name()="IncludedSupplyChainTradeLineItem"]'
                            passing xmlparse(document p_xml) columns
                            net text path 'string((./*[local-name()="LineExtensionAmount"] | .//*[local-name()="LineTotalAmount"])[1])',
                            quantity text path 'string((./*[local-name()="InvoicedQuantity" or local-name()="CreditedQuantity"] | .//*[local-name()="BilledQuantity"])[1])',
                            said text path 'string((./*[local-name()="Item"]/*[local-name()="Name"] | ./*[local-name()="SpecifiedTradeProduct"]/*[local-name()="Name"])[1])') t) x);
exception when data_exception or internal_error then
  return null;
end;
$function$
