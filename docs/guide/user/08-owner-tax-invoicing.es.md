<!-- anchor: user.invoicing.overview -->
## Impuestos, facturación y contabilidad

Para propietarios y administradores de facturación: quién es usted como vendedor, cómo se trata el IVA, adónde van las facturas electrónicas, qué aspecto tienen sus documentos y el ritmo mensual de emitir, enviar y reclamar facturas.

> **Atención** DesKilo imprime lo que usted declara y comprueba que estén presentes los datos obligatorios. No certifica sus facturas, su tratamiento del IVA ni su contabilidad. Cada vez que una sección siguiente diga «consúltelo con su gestor», hágalo.

En este capítulo:
- Lo que emite la aplicación por sí misma y lo que queda en manos de su gestor
- Su identidad legal y las menciones que se imprimen en cada factura
- IVA: régimen, número, tipos, grupos y la declaración periódica
- Facturación electrónica: adónde se envía la factura legible por máquina
- La plantilla PDF de factura y el editor de informes
- Emitir y cerrar un mes: la pantalla de Facturación, facturar el mes, una factura y un cliente, los pagos y las notas de crédito, el asistente de cierre mensual, la reagrupación, los gastos compartidos
- Recordatorios de pago
- El registro de facturas, las exportaciones contables y el análisis de negocio

<!-- anchor: user.invoicing.scope -->
### Lo que emite la aplicación y lo que queda en manos de su gestor

**Público:** Propietario · Administrador/a de facturación

Quiere saber, antes de confiar en ella, qué facturas emite DesKilo por sí mismo y cuáles sigue emitiendo con su gestor. Este es el alcance de esta versión.

| Situación | En la aplicación | Fuera de la aplicación |
|---|---|---|
| Un espacio en la Unión Europea, el Reino Unido, Suiza o Canadá, cobre IVA o no | Facturas emitidas, numeradas, enviadas y seguidas | — |
| Un puesto, una oficina o una sala, sea quien sea el cliente, también en el extranjero | Emitidas con su IVA: el lugar de la prestación es el edificio | — |
| Trabajos en un edificio o terreno en el extranjero, para una empresa | Emitidas sin IVA, una vez que usted ha confirmado que el cliente lo debe allí | Los clientes particulares y un registro de IVA en el extranjero, con su gestor |
| Un espacio en otro país | Reservas, extractos y pagos | Las facturas, con su gestor |
| Mercancía vendida a un cliente en el extranjero, por una empresa en Francia o en Alemania | Facturada sin IVA cuando se cumplen [todas las condiciones](help:user.money.goods-abroad) | Los casos rechazados, con su gestor |
| Un servicio general a una empresa de otro país de la UE | Emitido sin IVA (inversión del sujeto pasivo), una vez que su número de IVA resultó válido | La factura sin esa comprobación, con su gestor |
| Comprador exento | Registrado en el miembro | Las facturas, con su gestor |
| Factura electrónica | El archivo EN 16931, enviado a la plataforma que usted configura | La elección de la plataforma y lo que le exige el sistema nacional |
| Contabilidad | Exportaciones reconstruidas a partir de facturas y pagos | El libro mayor, el cierre y las cuentas |
| Declaración de IVA | Los importes, calculados a partir de facturas y pagos | Su presentación ante la administración tributaria |

**Conviene saber**

- La factura electrónica tiene tres pasos: DesKilo produce la factura estructurada; el conector la envía a su plataforma; la plataforma la hace llegar al cliente y a la administración según el sistema nacional. Un archivo válido es solo el primer paso.
- En Francia, solo una plataforma autorizada (plateforme agréée) puede transmitir facturas dentro de la reforma, y DesKilo no lo es: configure la plataforma que elija. Todas las empresas afectadas deben poder recibir facturas electrónicas a partir del 1 de septiembre de 2026; las pymes y las microempresas deben emitirlas a partir del 1 de septiembre de 2027.
- DesKilo no lleva una contabilidad por partida doble: su gestor completa los archivos exportados.
- Esta tabla cambia con la aplicación. Cuando una fila pasa a la aplicación, esta sección lo dice.

**Véase también:** [Emitir una factura](help:user.invoicing.new-invoice) · [La plataforma de facturación electrónica](help:user.money.einvoice.overview) · [Exportaciones contables](help:user.invoicing.accounting-export) · [Régimen de IVA](help:user.money.vat.regime)

<!-- anchor: user.money.legal.identity -->
### Su identidad legal

**Público:** Propietario

Quiere que sus facturas le nombren correctamente: quién es, cómo está registrado y cómo cobra el IVA.

**Pasos**

1. Abra [Espacio](app:/workspace-settings?section=payments) y pulse **Identidad legal y facturación electrónica**, o vaya directamente a [Identidad legal y facturación electrónica](app:/legal-identity).
2. Trabaje de arriba abajo: primero el régimen de IVA, después los identificadores, la dirección y las **Menciones de facturación**.
3. Pulse **Guardar**: el botón sigue visible bajo la página y se ofrece en cuanto algo cambia. En una ventana ancha, el nombre de cada sección está junto a sus campos.

**Conviene saber**

- La pantalla solo muestra los campos que necesita su régimen de IVA: el motivo por el que no se cobra IVA solo se pregunta si no lo cobra. Si cambia el régimen, el formulario lo sigue.
- La penalización por demora, la indemnización por cobro y el descuento por pronto pago aparecen donde la ley de su país los exige en la factura a una empresa (Francia, por ejemplo).
- Un campo que su régimen o su país no usa sigue visible mientras tenga un valor: nada guardado se oculta nunca.
- Las facturas ya emitidas conservan la identidad con la que se firmaron. Un cambio se aplica a las siguientes.
- Solo los propietarios pueden abrir esta pantalla.

**Véase también:** [Régimen de IVA](help:user.money.vat.regime) · [Tipo de organización](help:user.money.legal.seller-kind) · [Facturación electrónica](help:user.money.einvoice.overview)

<!-- anchor: user.money.legal.seller-kind -->
### Tipo de organización

**Público:** Propietario

Usted dirige una empresa o una asociación sin ánimo de lucro, y sus facturas deben reflejarlo.

<p><img src="images/user-money-legal-seller-kind--f.es.jpg" width="280"></p>

**Pasos**

1. Abra [Identidad legal y facturación electrónica](app:/legal-identity) y baje hasta **Menciones de facturación**.
2. Elija **Empresa** o **Asociación (sin ánimo de lucro)**.
3. Pulse **Guardar**.

**Conviene saber**

- Para una asociación, los textos de ejemplo cambian (por ejemplo, un registro como el RNA en lugar de un registro mercantil). Qué cláusulas de pago se imprimen depende de su país y de la condición del cliente, no del tipo de organización.
- Una asociación sin actividad comercial normalmente queda fuera del ámbito del IVA. La pantalla le avisa si elige «exento» para una asociación; confirme la opción correcta con su gestor.

**Véase también:** [Condición del cliente](help:user.money.legal.customer-capacity) · [Régimen de IVA](help:user.money.vat.regime)

<!-- anchor: user.money.legal.customer-capacity -->
### Condición del cliente por defecto

**Público:** Propietario

A las empresas clientes y a los particulares no se les deben las mismas cláusulas de pago. Usted define el valor por defecto del espacio.

<p><img src="images/user-money-legal-customer-capacity--f.es.jpg" width="280"></p>

**Pasos**

1. En **Menciones de facturación**, busque **Condición del cliente por defecto**.
2. Elija **Sin indicar**, **Empresa** o **Consumidor**.
3. Pulse **Guardar**.

**Conviene saber**

- Los valores legales por defecto de penalización por demora, indemnización de cobro y descuento solo se aplican a clientes empresa de un espacio en Francia; para otros países no se imprime nada salvo lo que haya escrito usted. Un consumidor nunca recibe la indemnización de cobro.
- La condición propia de un miembro prevalece sobre este valor por defecto.
- Cada factura conserva las cláusulas con las que se emitió.

**Véase también:** [Penalización por demora](help:user.money.legal.late-penalty) · [Indemnización de cobro](help:user.money.legal.recovery)

<!-- anchor: user.money.legal.legal-form -->
### Forma jurídica y capital

**Público:** Propietario

Sus facturas indican la forma jurídica de su empresa y, si procede, su capital social.

<p><img src="images/user-money-legal-legal-form--f.es.jpg" width="280"></p>

**Pasos**

1. En **Menciones de facturación**, pulse **Forma jurídica y capital**.
2. En **Forma jurídica**, elija la forma de su empresa de la lista de su país, por ejemplo S.L. o S.A.
3. Si la forma tiene capital social, introdúzcalo en **Capital social**. La línea de abajo muestra la mención tal como la imprimen las facturas, por ejemplo «S.L. con capital social de 3.000 €».
4. Pulse **Guardar**.

**Conviene saber**

- Si su forma no está en la lista, elija **Otra: conservar mi texto** y escriba la línea tal como debe imprimirse, hasta 300 caracteres (una asociación podría escribir «Asociación sin ánimo de lucro»).
- En un país sin lista, escribe usted mismo la línea.
- Si escribió la línea antes de que existiera la lista y se lee como una forma de la lista, la pantalla le propone esa entrada; pulse **Usarla** para adoptarla, o conserve su texto.
- Consulte con su gestor la redacción exacta que exige su forma jurídica.

**Véase también:** [Registro mercantil](help:user.money.legal.registration)

<!-- anchor: user.money.legal.registration -->
### Registro mercantil

**Público:** Propietario

Indica dónde está registrada su organización.

<p><img src="images/user-money-legal-registration--f.es.jpg" width="280"></p>

**Pasos**

1. En **Menciones de facturación**, pulse **Registro mercantil**.
2. Escriba la línea de registro, por ejemplo «RCS Saint-Brieuc 680 357 910». Una asociación podría introducir un número RNA, y un SIRET si lo tiene.
3. Pulse **Guardar**.

**Conviene saber**

- Esta línea es una mención impresa en el documento. El identificador que necesita la propia factura electrónica es el [número de registro](help:user.money.legal.legal-id) o el [número de IVA](help:user.money.vat.number), según su régimen.

**Véase también:** [Forma jurídica y capital](help:user.money.legal.legal-form)

<!-- anchor: user.money.legal.payment-terms -->
### Condiciones de pago

**Público:** Propietario

Indica cuándo vencen las facturas.

<p><img src="images/user-money-legal-payment-terms--f.es.jpg" width="280"></p>

**Pasos**

1. En **Menciones de facturación**, pulse **Condiciones de pago**.
2. Escriba sus condiciones, por ejemplo «Pago en un plazo de 30 días desde la fecha de la factura».
3. Pulse **Guardar**.

**Conviene saber**

- Si lo deja vacío, las facturas imprimen «Pago a la recepción».
- Un miembro puede tener sus propias condiciones de pago; estas se imprimen en los documentos de ese miembro en su lugar.
- Los recordatorios no leen este texto: cuentan desde la fecha de la factura más **Días para pagar antes del primer recordatorio** en las reglas de recordatorio. Las condiciones de pago son solo lo que imprime el documento. El primero corresponde al día siguiente.

**Véase también:** [Reglas de recordatorio](help:user.money.reminders.rules)

<!-- anchor: user.money.legal.late-penalty -->
### Penalización por demora

**Público:** Propietario

Indica la penalización por pago tardío.

<p><img src="images/user-money-legal-late-penalty--f.es.jpg" width="280"></p>

**Pasos**

1. En **Menciones de facturación**, pulse **Penalización por demora**.
2. Escriba su cláusula, o déjela vacía.
3. Pulse **Guardar**.

**Conviene saber**

- Si lo deja vacío, no se inventa nada por usted, salvo en un espacio en Francia que factura a un cliente empresa: entonces se imprime la redacción legal (tres veces el tipo de interés legal).
- Confirme con su gestor la cláusula que se aplica a su país.

**Véase también:** [Condición del cliente por defecto](help:user.money.legal.customer-capacity)

<!-- anchor: user.money.legal.recovery -->
### Indemnización de cobro

**Público:** Propietario

Indica la indemnización fija por costes de cobro.

<p><img src="images/user-money-legal-recovery--f.es.jpg" width="280"></p>

**Pasos**

1. En **Menciones de facturación**, pulse **Indemnización de cobro**.
2. Escriba su cláusula, o déjela vacía.
3. Pulse **Guardar**.

**Conviene saber**

- Si lo deja vacío, la indemnización fija de 40 € solo se imprime en las facturas de un espacio en Francia a un cliente empresa.
- Un consumidor nunca recibe esta mención.

**Véase también:** [Condición del cliente por defecto](help:user.money.legal.customer-capacity)

<!-- anchor: user.money.legal.escompte -->
### Descuento por pronto pago

**Público:** Propietario

Indica si pagar antes da derecho a un descuento.

<p><img src="images/user-money-legal-escompte--f.es.jpg" width="280"></p>

**Pasos**

1. En **Menciones de facturación**, pulse **Descuento por pronto pago**.
2. Escriba las condiciones de su descuento, o déjelo vacío.
3. Pulse **Guardar**.

**Conviene saber**

- Si lo deja vacío, las facturas de un espacio en Francia a un cliente empresa imprimen «Sin descuento por pronto pago»; en otros casos la línea se omite salvo que escriba una.

**Véase también:** [Condiciones de pago](help:user.money.legal.payment-terms)

<!-- anchor: user.money.legal.insurance -->
### Seguro profesional

**Público:** Propietario

Si su actividad le obliga a indicar su seguro profesional, se imprime en sus facturas.

<p><img src="images/user-money-legal-insurance--f.es.jpg" width="280"></p>

**Pasos**

1. En **Menciones de facturación**, pulse **Seguro profesional**.
2. Escriba la aseguradora, la póliza y la cobertura geográfica tal como deben leerse.
3. Pulse **Guardar**.

**Conviene saber**

- No hay valor por defecto: un campo vacío no imprime nada.
- Si debe indicarlo o no depende de su actividad. Pregunte a su gestor.

**Véase también:** [Menciones particulares](help:user.money.legal.special-mentions)

<!-- anchor: user.money.legal.special-mentions -->
### Menciones particulares

**Público:** Propietario

Una línea propia que debe aparecer en todas las facturas.

<p><img src="images/user-money-legal-special-mentions--f.es.jpg" width="280"></p>

**Pasos**

1. En **Menciones de facturación**, pulse **Menciones particulares**.
2. Escriba el texto.
3. Pulse **Guardar**.

**Conviene saber**

- No se imprime nada cuando el campo está vacío.
- Bajo las menciones, cuando la función **Ventanilla de dirección** está activada, **Ventanilla de dirección** fija dónde se coloca la dirección del destinatario para que se vea a través de un sobre con ventanilla.

**Véase también:** [La plantilla PDF de factura](help:user.money.reports.invoice-template)

<!-- anchor: user.money.vat.regime -->
### Régimen de IVA

**Público:** Propietario

Declara cuál es la situación de su organización respecto al IVA. La elección decide qué número necesitan sus documentos.

<p><img src="images/user-money-vat-regime--f.es.jpg" width="280"></p>

**Pasos**

1. Abra [Identidad legal y facturación electrónica](app:/legal-identity).
2. En **¿Cobra IVA?**, elija **Nuestra actividad está fuera del IVA (asociación, organismo público)**, **Estamos por debajo del límite de las pequeñas empresas** o **Cobramos IVA**.
3. Pulse **Guardar**.

**Conviene saber**

- Fuera del ámbito del IVA: no se imprime ningún número de IVA; le identifica el número de registro.
- Por debajo del límite de las pequeñas empresas: su número de IVA si lo tiene; si no, su número de registro. Si cobra IVA, se le pide su número de IVA.
- Elegir el régimen es una decisión fiscal, no un ajuste del programa. Confírmela con su gestor antes de emitir facturas.
- En esta versión la aplicación emite facturas por sí misma para espacios en los Estados miembros de la Unión Europea, el Reino Unido, Suiza y Canadá, a clientes nacionales, sea cual sea la respuesta que elija de las tres. En España, Italia, Polonia y Rumanía, la plataforma nacional de facturación debe estar antes abierta para su empresa. En otros países, conserve aquí los extractos y emita las facturas fuera de la aplicación.

**Véase también:** [Número de IVA](help:user.money.vat.number) · [Número de registro](help:user.money.legal.legal-id)

<!-- anchor: user.money.vat.small-business-limit -->
### El límite de las pequeñas empresas

**Público:** Propietario

Una empresa por debajo del límite de las pequeñas empresas no cobra IVA. DesKilo compara su volumen de negocio del año con los límites de su país y le avisa cuando se acerca a uno o lo supera.

**Pasos**

1. Abra [Facturación](app:/invoices) y despliegue **Avisos legales**. Si vende en una caja, el mismo aviso está en la página **Cierre del día**.
2. Lea su volumen de negocio, la parte de la caja, el límite y el día en que se superó.
3. Si el aviso dice que las ventas de la caja cuentan ahora, toque **He leído esto**. No vuelve a aparecer para ese límite y ese año.
4. Cuando termine su franquicia, cambie su respuesta a **¿Cobra IVA?** en [Identidad legal y facturación electrónica](app:/legal-identity).

**Conviene saber**

- Cuentan sus facturas y las ventas de su caja, sin IVA, según los días de su empresa. Se restan las facturas rectificativas y las correcciones de la caja. Una factura pagada en caja cuenta una vez, como factura.
- El aviso aparece para empresas de Alemania y de Francia. Un volumen de negocio exactamente igual al límite no lo ha superado.
- En Alemania, el primer límite termina la franquicia con el año y el segundo desde el día en que se supera.
- En Francia, una empresa que vende bienes tiene dos pares de límites: todo lo que vende frente a los límites de bienes, y solo sus servicios frente a los límites de servicios. Sin bienes, solo valen los límites de servicios.
- Las facturas que no dicen si vendieron bienes o un servicio cuentan como servicios. La comida consumida en el local y el alojamiento cuentan con los bienes en Francia, pero la aplicación no los reconoce.
- Las facturas y los tiques en otra moneda se nombran y no cuentan. La venta de equipo que usted utilizaba cuenta aquí, aunque la ley francesa la excluye: réstela usted.
- En Alemania una factura cuenta el día en que se paga, y un pago parcial cuenta por su parte. Una factura rectificativa se resta cuando usted devuelve el dinero. Lo facturado y aún sin pagar aparece junto al volumen de negocio con su suma y todavía no cuenta.
- Si una factura en Alemania o en Francia consta como pagada pero nadie registró el día, el aviso la nombra y no la cuenta.
- En Francia rige una regla nueva desde el 1 de julio de 2026, y la aplicación la usa para 2026 y cada año posterior: cuenta el día en que el IVA sería exigible. Un servicio cuenta el día en que se paga, o el día de su factura si usted eligió eso para su IVA. Los bienes cuentan el día en que se entregan, o el día de la factura si no indica un día de entrega.
- Para 2025 y los años anteriores en Francia, y en todos los demás países, la aplicación cuenta una factura el día en que se emite. Por eso, en Francia una factura de un servicio emitida en diciembre de 2025 y pagada en enero de 2026 cuenta en los dos años.
- Cuando la regla cambia de un año al siguiente, un importe puede no contar en ninguno de los dos. En Francia es el paso de 2025 a 2026: el primer año toma el día de la factura, el segundo el día de la entrega o del pago. Los bienes entregados, o el dinero recibido, en el primer año para una factura del segundo faltan entonces en los dos. El aviso nombra esas facturas con el importe que falta sin IVA, también el año siguiente. Una factura rectificativa de una de ellas se resta de todos modos. Pregunte a su asesor fiscal a qué año pertenece el importe.
- Un profesional fiscal todavía no ha confirmado la regla francesa. El aviso lo dice donde indica el día que cuenta.
- En Francia, en el año en que empieza, los límites se reducen a los días que quedan del año. La aplicación no conoce su primer día de actividad y muestra los límites completos.
- La aplicación nunca cambia por sí misma su ajuste de IVA y no decide qué venta es la primera con IVA. Pregunte a su oficina de impuestos.

**Véase también:** [Motivo por el que no se cobra IVA](help:user.money.vat.exemption-reason) · [Régimen de IVA](help:user.money.vat.regime)

<!-- anchor: user.money.vat.flat-rate -->
### Régimen a tanto alzado en Italia

**Público:** Propietario

Una empresa italiana que no cobra IVA indica qué régimen a tanto alzado tiene. La respuesta decide la mención de sus facturas y el código del régimen en sus facturas electrónicas.

**Pasos**

1. Abra [Identidad legal y facturación electrónica](app:/legal-identity).
2. En **¿Cobra IVA?**, elija una de las dos respuestas sin IVA.
3. En **¿Qué régimen a tanto alzado tiene?**, deje **El ordinario, o ninguno** o elija **El de las asociaciones (art. 86 del Decreto Legislativo 117/2017)**.
4. Pulse **Guardar**.

**Conviene saber**

- La pregunta solo aparece para una empresa en Italia que no cobra IVA. Si no elige nada, vale el régimen ordinario.
- El art. 86 es para las organizaciones de voluntariado y las asociaciones de promoción social inscritas que lo han elegido. La aplicación no lo comprueba: decídalo con su asesor.
- Con el art. 86 la factura imprime la referencia a ese artículo. Una factura electrónica escrita a partir del 11 de enero de 2027 indica el código RF21; escrita antes de ese día indica RF19, porque el formato no conoce otro hasta entonces.
- Una factura conserva el régimen con el que se emitió, y su factura rectificativa dice lo mismo, elija lo que elija después.

**Véase también:** [Motivo por el que no se cobra IVA](help:user.money.vat.exemption-reason) · [Régimen de IVA](help:user.money.vat.regime)

<!-- anchor: user.money.vat.reverse-charge -->
### Inversión del sujeto pasivo para empresas de la UE

**Público:** Propietario

Cuando cobra IVA y factura a una empresa de otro país de la UE, el impuesto puede correr a cargo del cliente.

<p><img src="images/user-money-vat-reverse-charge--f.es.jpg" width="280"></p>

**Pasos**

1. Elija **Sujeto a IVA (cobra IVA)** como régimen.
2. Active o desactive **Inversión del sujeto pasivo para empresas de la UE**.
3. Pulse **Guardar**.

**Conviene saber**

- Activado: un servicio general (no vinculado a los locales) a una empresa de otro país de la UE aplica la inversión del sujeto pasivo. Un puesto, una oficina o una sala nunca: lleva su IVA, sea cual sea el número de IVA del cliente. La aplicación emite una factura así una vez que el número de IVA del cliente resultó válido en [VIES](#comprobación-del-número-de-iva-vies); si no, o con esa función desactivada, usted la emite fuera de la aplicación con su gestor.
- Desactivado: desactívelo si nunca factura a empresas del extranjero.
- La opción solo aparece con el régimen de sujeto a IVA.

**Véase también:** [Tratamiento del IVA de un miembro](help:user.members.vat-treatment)

<!-- anchor: user.money.vat.vies -->
### Comprobación del número de IVA (VIES)

**Público:** Propietario · Administrador/a de facturación

Antes de aplicar la inversión del sujeto pasivo a un servicio general para una empresa de otro país de la UE, la aplicación necesita una prueba de que el cliente es una empresa: su número de IVA, válido en VIES, el registro europeo de números de IVA.

**Pasos**

1. Abra la página del miembro y pulse **Comprobación del número de IVA (VIES)**.
2. Pulse **Comprobar ahora**.
3. La fila indica entonces **Válido** con el número de consulta y la fecha, **No válido en VIES** o **VIES no respondió**.

**Conviene saber**

- El número de consulta se conserva en el miembro y se fija en cada factura con inversión del sujeto pasivo como prueba.
- La emisión rechaza una inversión del sujeto pasivo sin una comprobación válida de ese mismo número de los últimos 90 días, y lo dice: **Una comprobación VIES válida del número de IVA del miembro**. Si VIES no responde, inténtelo más tarde; la factura nunca vuelve por sí sola a su IVA.
- Un puesto, una oficina o una sala nunca aplica la inversión del sujeto pasivo: no necesita comprobación.
- La fila aparece para quien puede emitir facturas, cuando la función **Comprobación del número de IVA (VIES)** está activada.

**Véase también:** [Inversión del sujeto pasivo para empresas de la UE](#inversión-del-sujeto-pasivo-para-empresas-de-la-ue) · [Lugar de prestación de un servicio](#lugar-de-prestación-de-un-servicio)

<!-- anchor: user.money.vat.recap -->
### Declaración recapitulativa (modelo 349)

**Público:** Propietario

Cada mes en que aplica la inversión del sujeto pasivo a servicios para empresas de otros países de la UE, o les vende mercancía sin IVA, la administración espera su lista: el modelo 349 en España, la Zusammenfassende Meldung en Alemania; en Francia, la DES para los servicios y una lista propia para la mercancía.

**Pasos**

1. Abra [Declaraciones de IVA](https://fdittgen-png.github.io/deskilo/#/vat-declarations) y elija el periodo.
2. Pulse **Declaración recapitulativa (CSV)**.
3. Preséntela en el portal de la administración o entréguela a su gestor.

**Conviene saber**

- La lista suma, por mes y por número de IVA del cliente, lo que sus facturas emitidas pusieron en inversión del sujeto pasivo y, en una línea propia, la mercancía vendida sin IVA a otros países de la UE; un puesto con su IVA nunca aparece.
- Mientras haya una pendiente, la **Facturación** muestra un aviso: **Hay una declaración recapitulativa pendiente para** el mes.
- El archivo tiene columnas fijas: periodo, país, número de IVA, cliente, importe, documentos, mercancía o servicios.
- Requiere la función **Declaración recapitulativa (modelo 349)**.

**Véase también:** [Comprobación del número de IVA (VIES)](#comprobación-del-número-de-iva-vies) · [Inversión del sujeto pasivo para empresas de la UE](#inversión-del-sujeto-pasivo-para-empresas-de-la-ue)

<!-- anchor: user.money.vat.due -->
### Cuándo se devenga el IVA

**Público:** Propietario

El IVA de cada factura se devenga el día que fija la ley de su país: con el cobro, al prestarse el servicio o con la factura. Usted conserva esa regla o elige la opción que su país permite.

<p><img src="images/user-money-vat-due--f.es.jpg" width="280"></p>

**Pasos**

1. Elija **Sujeto a IVA (cobra IVA)** como régimen.
2. En **Devengo del IVA**, conserve la primera opción, la regla legal de su país, o elija la opción que su país permite: **Con el cobro (criterio de caja)** en España, **Con la factura (criterio general)** en Francia.
3. Pulse **Guardar**.

**Conviene saber**

- La regla legal para los servicios: el cobro en Francia; el mes en que se presta el servicio en Alemania y España, los anticipos al cobrarse; la factura o el pago, lo que ocurra primero, en Italia, el Reino Unido y Canadá; la factura en Suiza.
- Con el cobro, una factura pagada a plazos cae en tantos periodos como pagos tuvo; con el criterio de caja, lo no cobrado se devenga el 31 de diciembre del año siguiente. Una nota de crédito cuenta al emitirse (con el cobro, al reembolsarse), nunca en el periodo de la factura que corrige.
- La elección se imprime en cada factura y determina por igual la [declaración de IVA](help:user.money.vat.declaration), el informe de IVA y las exportaciones FEC y DATEV.
- Qué opción le corresponde es una cuestión fiscal para su gestor.
- Una factura conserva la regla que imprimió: emitida según cobros, espera al pago; con la opción por el devengo a la emisión, es exigible al emitirse, elija lo que elija después el espacio.
- En Italia, si ingresa el IVA cuando le pagan, la factura electrónica también lo dice: el régimen RF17 y un IVA que se devenga más tarde. Sigue la regla con la que se emitió la factura, como la frase impresa.

**Véase también:** [Preparar la declaración del IVA](help:user.money.vat.declaration) · [Bienes y servicios en Francia](help:user.money.vat.due-goods)

<!-- anchor: user.money.vat.due-goods -->
### Bienes y servicios en Francia

**Público:** Propietario

Usted vende bienes y servicios en Francia y quiere saber en qué mes se devenga el IVA de cada uno. Siguen dos días distintos, también cuando una factura contiene ambos:

- Bienes: con su entrega, aunque la factura no esté pagada.
- Los gastos de entrega: con los bienes a los que acompañan, salvo que el gasto sea **Un servicio propio**: véase [Gastos de entrega](help:user.money.delivery-charges).
- Servicios: con su cobro. El pago de una parte de la factura cuenta para los servicios según su proporción en ella.
- Un anticipo: con su cobro, también para bienes.

**Pasos**

1. Abra [Identidad legal y facturación electrónica](app:/legal-identity). En **Devengo del IVA**, conserve **Servicios con el cobro, bienes con la entrega**. Si usted optó por los débitos, elija **Con la factura (criterio general)**: bienes y servicios tienen entonces un solo día, el de la factura.
2. Facture los bienes y los servicios como prefiera, por separado o juntos.
3. Abra [Declaración de IVA](app:/vat-declarations) y prepare la del mes: contiene los bienes entregados en él y el dinero cobrado por servicios.

Por ejemplo, una factura de diciembre contiene 600,00 € de bienes y 600,00 € de servicios, con el IVA del 20 % incluido, y la mitad se paga en enero. El IVA devengado es de 100,00 € en diciembre, por los bienes, y de 50,00 € en enero, por la mitad de los servicios. Los últimos 50,00 € siguen con el resto del dinero.

**Conviene saber**

- La factura lo dice en francés. Solo con servicios: «TVA acquittée sur les encaissements.» Con bienes y servicios: «TVA sur les prestations de services acquittée sur les encaissements.» Solo con bienes, no dice nada del día.
- Una factura emitida antes de esta regla conserva la que imprimió. Una nota de crédito sigue a la factura que abona.
- La regla sigue los textos oficiales franceses (CGI, art. 269, 2). Ningún profesional la ha confirmado todavía: pida a su gestor que la confirme para su empresa.

**Véase también:** [Cuándo se devenga el IVA](help:user.money.vat.due) · [Preparar la declaración del IVA](help:user.money.vat.declaration)

<!-- anchor: user.money.vat.account -->
### Cuenta de IVA

**Público:** Propietario

Su gestor quiere que el IVA repercutido se contabilice en una cuenta concreta.

<p><img src="images/user-money-vat-account--f.es.jpg" width="280"></p>

**Pasos**

1. Elija **Sujeto a IVA (cobra IVA)** como régimen.
2. Escriba su número de cuenta en **Cuenta de IVA**.
3. Pulse **Guardar**.

**Conviene saber**

- La exportación contable registra el IVA repercutido en esta cuenta. Si lo deja vacío, usa la 445710.

**Véase también:** [Exportaciones contables](help:user.invoicing.accounting-export)

<!-- anchor: user.money.vat.number -->
### Número de IVA

**Público:** Propietario

Su número de identificación de IVA aparece en sus facturas y facturas electrónicas.

<p><img src="images/user-money-vat-number--f.es.jpg" width="280"></p>

**Pasos**

1. Abra [Identidad legal y facturación electrónica](app:/legal-identity).
2. Escriba el número en **Número de IVA**.
3. Pulse **Guardar**.

**Conviene saber**

- El campo está junto al número de registro, responda lo que responda sobre el IVA. Fuera del IVA, le identifica el número de registro.
- Sus miembros tienen su propio número de IVA en sus ajustes, para sus documentos.

**Véase también:** [Número de registro](help:user.money.legal.legal-id)

<!-- anchor: user.money.vat.exemption-reason -->
### Motivo por el que no se cobra IVA

**Público:** Propietario

Cuando no se cobra IVA, la ley suele exigir que el motivo figure impreso en la factura.

<p><img src="images/user-money-vat-exemption-reason--f.es.jpg" width="280"></p>

**Pasos**

1. Abra [Identidad legal y facturación electrónica](app:/legal-identity).
2. En **¿Cobra IVA?**, lea la frase que imprimen sus facturas. La aplicación la toma de su respuesta y de su país.
3. Para otro motivo, pulse **Usar otro texto** y escríbalo en **Motivo por el que no se cobra IVA**.
4. Pulse **Guardar**.

**Conviene saber**

- La aplicación propone la frase habitual. Su gestor confirma que es la que le corresponde.
- La frase se imprime en cada factura sin IVA, también en las de una pequeña empresa. La aplicación emite por sí misma estas facturas.
- En Italia, las frases del régimen a tanto alzado y del IVA al cobro citan la nueva ley desde el 1 de enero de 2027. Un documento emitido hasta el 31 de diciembre de 2026 conserva su frase, también en una copia y en una factura rectificativa posterior.

**Véase también:** [Régimen de IVA](help:user.money.vat.regime)

<!-- anchor: user.money.legal.legal-id -->
### Número de registro

**Público:** Propietario

Si está fuera del ámbito del IVA, su número de registro le identifica en las facturas electrónicas.

<p><img src="images/user-money-legal-legal-id--f.es.jpg" width="280"></p>

**Pasos**

1. En **¿Cobra IVA?**, elija **Nuestra actividad está fuera del IVA (asociación, organismo público)**.
2. Escriba el número en **Número de registro**.
3. Pulse **Guardar**.

**Conviene saber**

- El campo está junto al número de IVA, responda lo que responda sobre el IVA.
- Una asociación suele usar su registro (por ejemplo, el RNA, o el SIRET si se le ha asignado).

**Véase también:** [Registro mercantil](help:user.money.legal.registration)

<!-- anchor: user.money.legal.address -->
### Dirección estructurada

**Público:** Propietario

Una factura electrónica necesita su dirección en partes separadas, no en un único bloque de texto.

<p><img src="images/user-money-legal-address--f.es.jpg" width="280"></p>

**Pasos**

1. Abra [Identidad legal y facturación electrónica](app:/legal-identity).
2. Rellene **Calle**, **Código postal** y **Ciudad**.
3. Pulse **Guardar**.

**Conviene saber**

- La calle parte de la dirección que ya figura en los ajustes de su espacio, de modo que la completa en lugar de volver a escribirla.
- No se pueden emitir facturas sin la dirección postal del espacio.

**Véase también:** [Dirección del membrete](help:user.workspace.settings.address)

<!-- anchor: user.money.vat.rates -->
### Fijar los tipos

**Público:** Propietario · Administrador/a de facturación

Enumera los tipos de IVA que pueden usar sus facturas. Lo que pagan los miembros no cambia: los precios incluyen el IVA y el impuesto se extrae de ellos.

<p><img src="images/user-money-vat-rates--f.es.jpg" width="320"></p>

**Pasos**

1. Abra [IVA](app:/vat) (desde **Identidad legal y facturación electrónica**, pulse **Tipos de IVA**).
2. Con la lista vacía, pulse **Usar los tipos habituales** (si su país tiene un catálogo) para partir de los tipos de su país, o **Añadir un tipo** y rellene el nombre y **Tipo %** (de 0 a 99,99).
3. Pulse la estrella de exactamente un tipo para convertirlo en el tipo por defecto.
4. Pulse **Guardar**.

**Conviene saber**

- Los tipos habituales son un punto de partida. Qué operación va con qué tipo es una pregunta para su gestor.
- El tipo por defecto lo usan las suscripciones y todo lo que no tiene tipo propio.
- Un tipo que todavía usa una factura o un servicio se conserva, desactivado, en lugar de eliminarse.
- Si no hay ningún tipo por defecto en vigor mientras está sujeto a IVA, no se puede emitir ninguna factura; la pantalla de identidad legal lo advierte.
- Esta pantalla requiere la función **Gestión del IVA**; la entrada de tipos de IVA de la pantalla de identidad legal solo aparece con el régimen de sujeto a IVA.

**Véase también:** [Grupos de IVA](help:user.money.vat.groups) · [Cambio por ley](help:user.money.vat.change-by-law)

<!-- anchor: user.money.vat.groups -->
### Grupos de IVA

**Público:** Propietario · Administrador/a de facturación

Un grupo indica de qué clase es el tipo, para que la factura lo coloque en la categoría correcta.

<p><img src="images/user-money-vat-groups.es.jpg" width="320"></p>

**Pasos**

1. Abra [IVA](app:/vat).
2. En cada tipo, cuando la función **Grupos de IVA** está activada, elija un **Grupo**: **General**, **Intermedio**, **Reducido**, **Superreducido**, **Tipo cero**, **Exento**, **No sujeto**, **Envase retornable (fuera del IVA)** o **Con impuestos especiales**.
3. Para un grupo exento o no sujeto, elija la **Mención de exención** que aparece: el artículo de la Directiva del IVA que lo exime, o **No sujeto al IVA**. La factura imprime su fórmula legal en el idioma de sus documentos; una mención escrita antes de la lista sigue visible hasta que elija una.
4. Pulse **Guardar**.

**Conviene saber**

- **Qué entra en cada grupo** enumera ejemplos para su país, solo a modo orientativo.
- Una línea fuera del IVA, como un envase retornable, no puede compartir documento con líneas gravadas; emítala por separado.

**Véase también:** [Fijar los tipos](help:user.money.vat.rates)

<!-- anchor: user.money.vat.ch-return -->
### La declaración suiza: casillas 205 y 383

**Público:** Propietario · Administrador/a de facturación

Su espacio está en Suiza, y quiere las prestaciones por las que optó y el impuesto por adquisición en las casillas correctas.

**Pasos**

1. En [Identidad legal y facturación electrónica](app:/legal-identity), bajo **Alquiler y opción (Suiza)**, active **Solo alquilamos locales desnudos** si alquila locales sin servicios. Después active **Hemos optado (art. 22 LIVA suiza)** si optó, e introduzca **Opción efectiva desde (AAAA-MM-DD)**.
2. Registre un gasto comprado en el extranjero con **Comprado a un proveedor en el extranjero** activado.
3. Abra [Declaración de IVA](app:/vat-declarations) y prepare el periodo.
4. Descargue **Declaración MWST, XML eCH-0217 (carga en el ePortal)** y súbalo al ePortal.

**Conviene saber**

- La casilla 205 es la parte de su volumen de negocio (casilla 200) que es un alquiler desnudo gravado porque usted optó. Las líneas inmobiliarias de la factura dan esa parte. La declaración la sigue contando en la casilla 200.
- La casilla 383 es el impuesto por adquisición. Se declara como impuesto adeudado, y su parte deducible cuenta con el impuesto soportado. No forma parte del volumen de negocio.
- En el archivo eCH-0217, las prestaciones optadas se escriben como `opted`, y el impuesto por adquisición como un elemento `acquisitionTax` por tipo.
- Un/a operador/a que edita las casillas en **Datos de referencia fiscales** nombra las líneas adicionales de una casilla en **Otras categorías de líneas que suma (separadas por comas, p. ej. acquisition)**. La casilla 383 lleva `acquisition`.

**Véase también:** [Preparar la declaración del IVA](help:user.money.vat.declaration) · [El IVA de un gasto](help:user.money.expenses.vat)

<!-- anchor: user.money.vat.change-by-law -->
### Cambiar un tipo por ley

**Público:** Propietario · Administrador/a de facturación

Un tipo cambia a partir de una fecha determinada. Las operaciones antiguas conservan el valor antiguo; el nuevo se aplica desde ese día.

<p><img src="images/user-money-vat-change-by-law.es.jpg" width="320"></p>

**Pasos**

1. Abra [IVA](app:/vat) y asegúrese de que el tipo está guardado.
2. Pulse el botón **Cambio por ley** del tipo.
3. Escriba **Nuevo tipo %** y la **Fecha de efecto**, como escribe las fechas o elegida en el calendario. Un día que no sea posterior al inicio del tipo actual se indica bajo el campo; no se pierde nada de lo escrito.
4. Pulse **Guardar** en el panel (una hoja en el teléfono) y después **Guardar** en la pantalla.

**Conviene saber**

- El tipo antiguo se cierra en esa fecha y se abre uno nuevo, con la estrella trasladada si era el tipo por defecto.
- Nada de lo ya emitido se reasigna.
- Después de un cambio del tipo, lo que un cliente pagó por anticipado conserva el tipo con el que se pagó en Francia y en el Reino Unido; en Alemania el tipo nuevo se aplica a toda la venta: véase [Un anticipo sobre un presupuesto](help:user.money.quotes.deposit).

**Véase también:** [Fijar los tipos](help:user.money.vat.rates)

<!-- anchor: user.money.vat.declaration -->
### Preparar la declaración del IVA

**Público:** Propietario

Quiere el IVA de un periodo calculado a partir de sus facturas y cobros, listo para presentarlo ante la administración tributaria o entregarlo a su gestor. Quien lee las finanzas abre la página, lee las declaraciones y exporta sus archivos; solo el propietario prepara y presenta una declaración.

Lo que usted vende en caja está en las cifras de la declaración, cada venta y cada corrección en su día y con el tipo de su recibo. El dinero devuelto no cambia nada en el impuesto: lo hace la corrección anterior. Una factura pagada en caja cuenta una vez, como factura. También cuenta un día que nadie cerró, y la página lo nombra con su caja y su importe, porque todavía falta en sus libros. Una casilla con ventas en caja lo indica; si sus facturas suman hoy otro importe que al declarar, debajo están los dos importes.

Una declaración que usted presentó antes de que la caja estuviera en ella no cambia. La página dice cuántas ventas y correcciones faltan en ella y su total. Si usted no las ha declarado de otra forma, un propietario pulsa **Incluirlas en la próxima declaración**: la declaración siguiente las contiene entonces como corrección. Una venta que llega al servidor después de presentada la declaración pasa por sí sola a la siguiente.

<p><img src="images/user-money-vat-declaration.es.jpg" width="280"></p>

**Pasos**

1. Abra [Declaración de IVA](app:/vat-declarations).
2. Elija el **Periodo** y pulse **Preparar**.
3. Abra el resultado con **PDF** o **Exportar XML**, o consulte el **Informe de IVA (PDF)** y el **Informe de IVA (CSV)**.
4. Presente usted mismo la declaración ante la administración tributaria (o a través de su gestor), pulse **Marcar como presentada** e introduzca la **Referencia del justificante de la administración tributaria**.

**Conviene saber**

- **En una declaración pueden faltar facturas.** La declaración nombra cada una, y antes de presentar la aplicación le pregunta: consulte [Facturas que faltan en la declaración de IVA](help:user.money.vat.left-out).
- Solo existe con el régimen de sujeto a IVA. La nota de arriba indica cuándo se devenga el IVA del periodo.
- **El informe de IVA contiene la caja igual que la declaración**: una línea por cada día cerrado de una caja, por cada día que nadie cerró y por cada corrección, con su tipo y el número que tiene en sus libros. Los días sin cerrar, y lo que no está ni en la lista ni en la declaración, se nombran con su importe.
- **En España e Italia los archivos junto a la declaración contienen la caja.** El libro español de facturas expedidas y el mensaje del SII tienen un asiento por cada serie seguida de recibos de un día, uno por un recibo suelto y uno por cada corrección. El Modelo 347 nombra clientes, por eso no contiene ninguna venta en caja. Italia tiene un archivo propio, **Ventas de la caja por día (CSV)**; su registro de facturas emitidas sigue sin ellas. Lo que un archivo no contiene se nombra con su importe antes de guardarlo. Si no se puede leer la caja, no se guarda ningún archivo: inténtelo de nuevo.
- El servidor calcula los importes a partir de las facturas, de los cobros registrados uno a uno y del devengo de cada factura. Cada tipo se desglosa por categoría: tipo general, inversión del sujeto pasivo, exenta y tipo cero quedan separadas. Las facturas de agrupación se excluyen; su cobro cuenta para las facturas que agrupan.
- **Las ventas sin IVA** figuran separadas por su clase en las declaraciones de Alemania, Francia, Suiza y España: bienes vendidos al extranjero, servicios para clientes en el extranjero, trabajos en inmuebles en el extranjero, ventas en las que el cliente debe el IVA y ventas exentas. Las declaraciones del Reino Unido e Italia cuentan los trabajos en inmuebles en el extranjero en el total de las ventas. Una declaración ya presentada conserva sus casillas. Si una declaración está preparada pero no presentada, prepárela de nuevo.
- En los demás países, **los trabajos en inmuebles en el extranjero** figuran en una línea aparte, con su importe sin IVA. Tributan donde está el inmueble y no figuran en ninguna casilla de la declaración. Indique el importe donde su oficina tributaria lo pida; en caso de duda, pregunte a su gestor.
- Una declaración pasa de **Borrador** a **Preparada** y luego a **Presentada**. Prepararla de nuevo sustituye los importes; una vez presentada, nada la modifica. Si una factura o un cobro del periodo ha cambiado desde la preparación, la aplicación se niega a marcarla como presentada hasta que la prepare de nuevo. Si lleva periodos contables, la presentación cierra el periodo de la declaración; por eso puede marcarla como presentada desde el día siguiente a su último día.
- La lista **Periodo** solo ofrece periodos de la duración elegida en **Periodo de declaración del IVA** en [Identidad legal y facturación electrónica](app:/legal-identity) — mensual, trimestral o anual; trimestral mientras usted no elija. Un periodo que se solapa con una declaración presentada no puede prepararse.
- **PDF** y **Exportar XML** listan las casillas del formulario de su país — el Modelo 303 español, la CA3 francesa, la UStVA alemana, la declaración británica, la declaración suiza del IVA, la declaración GST/HST canadiense, la liquidación periódica italiana — con cada importe redondeado como lo pide ese formulario: euros enteros en la CA3, euros sin céntimos en las bases de la UStVA, libras enteras en las casillas 6 a 9 británicas. Las ventas se desglosan por categoría (exportaciones, servicios intracomunitarios, exentas), el IVA deducible de bienes de inversión aparte del resto. Los demás países reciben una casilla por tipo.
- En Alemania y Francia, **Archivo ELSTER (UStVA)** y **Archivo EDI-TVA (CA3)** escriben la declaración preparada en el formato que admite el canal de presentación, a partir de las mismas casillas que el PDF. Entregue el archivo ELSTER a su programa de transmisión o a su asesor fiscal, el archivo EDI-TVA a su socio EDI; la aplicación no transmite nada. El archivo ELSTER pide la Steuernummer cada vez (no es el número de IVA) y cubre un mes o un trimestre; el archivo EDI-TVA toma el SIREN del número de registro o de un número de IVA francés.
- Un periodo presentado queda bloqueado. Si después cambia algo en él — una factura anulada, un cobro registrado tarde con una fecha anterior — la declaración presentada se queda como estaba, y la siguiente declaración que usted prepare lleva la diferencia como **Corrección de** ese periodo, en una línea propia. Presentar esa declaración registra la corrección, de modo que se declara una sola vez. En el formulario francés las correcciones van a las líneas 15 (IVA a reintegrar) y 21 (otro IVA deducible); en los demás países se suman a las casillas del tipo del periodo en curso.
- Con **IVA soportado** activado, la declaración también lista el **IVA deducible** de los gastos aprobados en el periodo, por tipo y aparte de las ventas, y los totales muestran el **IVA a ingresar** o el **IVA a compensar**. En los formularios va a la línea 20 de la CA3, a la Kz 66 de la UStVA, a la casilla 4 británica, a la cifra 400 suiza y a la línea 108 canadiense.
- La aplicación no transmite declaraciones: Francia presenta por EDI-TVA o el espacio profesional de impots.gouv, Alemania por ELSTER. La plataforma de facturación electrónica solo transporta facturas.
- Es una ayuda para la presentación, no un asesoramiento fiscal. Verifíquela con su contabilidad antes de presentarla.

**Véase también:** [Cuándo se devenga el IVA](help:user.money.vat.due) · [Exportaciones contables](help:user.invoicing.accounting-export)

<!-- anchor: user.money.vat.left-out -->
### Facturas que faltan en la declaración de IVA

**Público:** Administrador/a · Propietario

Quiere que cada factura de proveedor aprobada cuente en la declaración de IVA. DesKilo deja fuera una factura mientras su IVA no es seguro, se la nombra y le permite indicar lo que falta.

**Pasos**

1. Abra [Declaración de IVA](app:/vat-declarations) y pulse **Abrir la declaración**. Encima de las casillas se lee, por ejemplo: «1 factura no está en esta declaración: IVA 444,00 €». Debajo está cada factura con su proveedor, su número y el motivo.
2. Pulse **Indicar el IVA deducible** junto a la factura.
3. Compruebe en cada línea el tipo de IVA, el IVA y la **Parte deducible (%)**, y active **Servicio comprado** si la línea lo es. Si la factura no tiene fecha, introduzca la **Fecha del documento**.
4. Pulse **Guardar**. La factura desaparece de la lista.
5. Si la declaración ya estaba preparada, pulse de nuevo **Preparar**, para que sus importes incluyan la factura.

**Conviene saber**

- **Por qué una factura queda fuera.** Lleva IVA, pero algo falta o no concuerda: «No se ha indicado el tipo de IVA.», «No se ha indicado la parte deducible.» o «El IVA no corresponde a su tipo.» Eso se corrige aquí. Si falta el tipo de cambio, o si la deducción del IVA está desactivada en la empresa, indicar el IVA no sirve y no se ofrece ningún botón.
- **Una factura sin fecha sí cuenta**, el día de su aprobación. Se nombra aparte, para que pueda introducir la fecha del papel.
- **Dónde más se encuentra.** **Indicar el IVA deducible** está también en la página de la factura y en **Compras**. En la tabla de una pantalla grande, la factura lleva una marca junto a su proveedor y el botón está en su fila. La lista de las facturas que faltan aparece también en [¿Cuadra el periodo?](help:user.money.accounting.period-check) una vez comprobado el periodo.
- **Quién puede hacerlo.** Quien tiene el permiso **Aprobar gastos**. Los demás leen lo que falta y quién puede indicarlo. Si usted mismo presentó la factura, otra persona con ese permiso indica su IVA; la aplicación dice quién puede.
- **Lo pagado y lo debido no cambia.** Solo se indica el IVA. El importe de la factura sigue igual.
- **Antes de presentar, la aplicación pregunta.** Mientras falte una factura, o si no se ha podido leer la lista, **Marcar como presentada**, el archivo de presentación y **Presentar por MTD** preguntan primero. **Cancelar** no presenta nada. **Presentar de todos modos** continúa sin las facturas que faltan.
- **Una factura de un periodo ya presentado** sigue en la lista de las declaraciones posteriores hasta que se indique su IVA. La siguiente declaración que prepare la recoge entonces como corrección.
- Una empresa que no cobra IVA no lo deduce: sus facturas no piden nada.
- **Los pagos de pedidos sin documento** tienen su propia lista, en la página de la declaración y en la comprobación de un periodo: dinero confirmado de un pedido que no tiene ni su factura ni una factura de anticipo, con el pedido, el cliente, el día y el importe. La lista no cambia las cifras de la declaración. Una empresa sin IVA no tiene ninguno. Cada pago dice por qué está ahí:
  - La aplicación no emite facturas de anticipo en su país (hoy lo hace en Francia, el Reino Unido, Alemania, Austria y España): pregunte a un asesor fiscal cómo se declara el IVA de ese pago.
  - Las facturas independientes están desactivadas: active **Facturas independientes** y se podrá emitir la factura de anticipo.
  - Falta algo para la factura: la lista lo nombra. Complételo en la página del pedido y elija después **Emitir la factura de anticipo**.
  - No se ha emitido ninguna factura de anticipo, por ejemplo porque el dinero se recibió antes de que la aplicación las emitiera: elija **Emitir la factura de anticipo**. El pago sale de la lista, y la comprobación y la declaración se leen de nuevo.
  - Una parte se destinó a otra factura: no se puede emitir una factura de anticipo por el resto. Facture el pedido y el pago saldrá de la lista.
- **El dinero de un periodo anterior** permanece en esa lista hasta que tiene un documento, y la lista lo dice: es posible que ya figure en una declaración anterior. Mírelo allí antes de emitir la factura de anticipo. El botón requiere el derecho de emitir facturas; quien solo puede leer las finanzas ve los pagos y **Abrir el pedido**. Antes de presentar, la aplicación le pregunta también por estos pagos.

**Véase también:** [Preparar la declaración del IVA](help:user.money.vat.declaration) · [Rellenar una factura de proveedor](help:user.money.purchases.bill-form)

<!-- anchor: user.money.einvoice.overview -->
### La plataforma de facturación electrónica

**Público:** Propietario · Administrador/a de facturación

Indica a DesKilo dónde enviar sus facturas como archivos legibles por máquina.

<p><img src="images/user-money-einvoice-overview--f.es.jpg" width="280"></p>

**Pasos**

1. Abra [Plataforma de facturación electrónica](app:/einvoice-config) (también accesible desde **Identidad legal y facturación electrónica**).
2. Rellene **URL de subida** y **Token o credencial**, y los dos campos opcionales si su plataforma los pide.
3. Pulse **Guardar**. **Eliminar la plataforma** borra los ajustes.

**Conviene saber**

- Sirve cualquier plataforma que acepte una subida con un token: una plataforma homologada, un punto de acceso Peppol, una plataforma nacional.
- El token se guarda en el servidor y no vuelve a mostrarse.
- El archivo válido es una factura EN 16931. Si su país exige una plataforma, y cuál, es algo que debe confirmar con su gestor.
- Enviar el archivo es el segundo de tres pasos: véase [Lo que emite la aplicación y lo que queda en manos de su gestor](help:user.invoicing.scope).
- En Italia, España, Polonia y Rumanía no se emite ninguna factura real antes de que el operador de la instalación haya registrado la autorización de producción de la plataforma nacional (en Italia el SdI): su referencia y su día, en **Canales nacionales de factura electrónica**, que el operador encuentra en los tres puntos de [Mis lugares](app:/me/spaces). Compruebe antes la conexión: **Enviar un documento de prueba** en el paso de facturación electrónica de la guía de configuración: la proforma del mes en curso de un miembro, con un número de prueba, va al entorno de pruebas de la plataforma con sus credenciales de prueba. Nada se emite, numera ni contabiliza. Cuando la plataforma lo acepta, el paso dice que la prueba está aceptada; no abre la emisión real. Unas credenciales nuevas u otra identidad del vendedor piden una nueva prueba y un nuevo registro. Un espacio que ya emitía con una prueba sigue emitiendo hasta que el operador registre su autorización.

**Véase también:** [Enviar una factura electrónica](help:user.money.einvoice.send) · [Recibir las facturas electrónicas de sus proveedores](help:user.money.einvoice.receive) · [Identidad legal](help:user.money.legal.identity)

<!-- anchor: user.money.einvoice.endpoint -->
### URL de subida

**Público:** Propietario · Administrador/a de facturación

La dirección en la que su plataforma recibe las facturas.

<p><img src="images/user-money-einvoice-endpoint--f.es.jpg" width="280"></p>

**Pasos**

1. Abra [Plataforma de facturación electrónica](app:/einvoice-config).
2. Pegue la dirección en **URL de subida**, exactamente como la documenta su plataforma.
3. Pulse **Guardar**.

**Conviene saber**

- Procede de la documentación de su plataforma o de su proveedor.

**Véase también:** [Token o credencial](help:user.money.einvoice.token)

<!-- anchor: user.money.einvoice.token -->
### Token o credencial

**Público:** Propietario · Administrador/a de facturación

El secreto que demuestra a la plataforma que la subida es suya.

<p><img src="images/user-money-einvoice-token--f.es.jpg" width="280"></p>

**Pasos**

1. Abra [Plataforma de facturación electrónica](app:/einvoice-config).
2. Pegue la clave en **Token o credencial**.
3. Pulse **Guardar**.

**Conviene saber**

- Una vez guardado, la pantalla dice «Hay un token guardado». Escriba uno nuevo solo para sustituirlo.
- Se conserva en el servidor y nunca sale de él.

**Véase también:** [Cabecera de autenticación](help:user.money.einvoice.auth-header)

<!-- anchor: user.money.einvoice.auth-header -->
### Cabecera de autenticación

**Público:** Propietario · Administrador/a de facturación

El nombre de la cabecera que lleva el token.

<p><img src="images/user-money-einvoice-auth-header--f.es.jpg" width="280"></p>

**Pasos**

1. Abra [Plataforma de facturación electrónica](app:/einvoice-config).
2. Si su plataforma espera otra cabecera distinta de la estándar, escriba su nombre en **Cabecera de autenticación (Authorization por defecto)**.
3. Pulse **Guardar**.

**Conviene saber**

- Si lo deja vacío, se usa **Authorization**.

**Véase también:** [Nombre del campo de archivo](help:user.money.einvoice.file-field)

<!-- anchor: user.money.einvoice.file-field -->
### Nombre del campo de archivo

**Público:** Propietario · Administrador/a de facturación

El nombre del campo del formulario que lleva el archivo de la factura.

<p><img src="images/user-money-einvoice-file-field--f.es.jpg" width="280"></p>

**Pasos**

1. Abra [Plataforma de facturación electrónica](app:/einvoice-config).
2. Si su plataforma espera otro nombre de campo, escríbalo en **Nombre del campo de archivo (file por defecto)**.
3. Pulse **Guardar**.

**Conviene saber**

- Si lo deja vacío, se usa **file**.

**Véase también:** [URL de subida](help:user.money.einvoice.endpoint)

<!-- anchor: user.money.einvoice.customer-delivery -->
### Servicio de entrega al cliente

**Público:** Propietario · Administrador/a de facturación

Es posible que su cliente reciba sus facturas en otro lugar que no sea una plataforma gubernamental: su propio punto de acceso Peppol, un portal o un servicio de subida acordado.

<p><img src="images/user-money-einvoice-customer-delivery--f.es.jpg" width="280"></p>

**Pasos**

1. Abra [Plataforma de facturación electrónica](app:/einvoice-config).
2. En **Servicio de entrega al cliente**, rellene los mismos cuatro campos que arriba.
3. Pulse **Guardar**.

**Conviene saber**

- Es independiente de la plataforma gubernamental. Pueden configurarse ambas, y cada factura ofrece los dos envíos.

**Véase también:** [Enviar una factura electrónica](help:user.money.einvoice.send)

<!-- anchor: user.money.einvoice.uat -->
### Endpoint y token UAT

**Público:** Propietario · Administrador/a de facturación

Quiere hacer un ensayo antes de enviar facturas reales.

<p><img src="images/user-money-einvoice-uat--f.es.jpg" width="280"></p>

**Pasos**

1. Abra [Plataforma de facturación electrónica](app:/einvoice-config).
2. Bajo **Entornos de prueba (UAT / Dev)**, rellene **URL de subida UAT** y **Token o credencial UAT**.
3. Pulse **Guardar**.

**Conviene saber**

- La elección del entorno solo aparece al enviar mientras el modo desarrollador está activado.
- Un envío de prueba se registra como envío de prueba.

**Véase también:** [Endpoint y token Dev](help:user.money.einvoice.dev)

<!-- anchor: user.money.einvoice.dev -->
### Endpoint y token Dev

**Público:** Propietario · Administrador/a de facturación

Un segundo endpoint de prueba, para desarrollo.

<p><img src="images/user-money-einvoice-dev--f.es.jpg" width="280"></p>

**Pasos**

1. Abra [Plataforma de facturación electrónica](app:/einvoice-config).
2. Bajo **Entornos de prueba (UAT / Dev)**, rellene **URL de subida Dev** y **Token o credencial Dev**.
3. Pulse **Guardar**.

**Conviene saber**

- Las mismas reglas que para UAT. El envío real va siempre al endpoint de producción.

**Véase también:** [Endpoint y token UAT](help:user.money.einvoice.uat)

<!-- anchor: user.money.einvoice.send -->
### Enviar una factura electrónica

**Público:** Propietario · Administrador/a de facturación

Quiere entregar una factura emitida en su forma legible por máquina.

**Pasos**

1. Abra una factura en [Facturación](app:/invoices) y pulse **Factura electrónica (XML)**.
2. Lea la comprobación de la parte superior de la hoja: indica si el archivo está listo o qué falta.
3. Pulse **Enviar a la plataforma gubernamental**, **Enviar al servicio del cliente**, o descargue o comparta el archivo (**Descargar Factur-X (PDF)** lleva el XML dentro del PDF).

**Conviene saber**

- Si falta algo, la hoja lo enumera. **Completar la identidad legal** le lleva a la pantalla que lo corrige.
- Una factura firmada antes de que completara su identidad conserva lo que tenía al emitirse. Márquela como errónea y emita una sustitutiva si es importante.
- Qué canal debe usar un cliente depende de su país y del cliente. Confírmelo con su gestor.
- Si se pierde la respuesta de la plataforma cuando el documento pudo haberse enviado, la factura muestra **resultado desconocido** y ya no se ofrece **Enviar**. Compruebe el registro de la plataforma, pulse **Registrar lo ocurrido** e indique lo que encontró, por qué está seguro y qué comprobó. Quien pueda emitir facturas puede hacerlo una vez; no se envía nada con ello.
- Una factura que ya salió no se escribe de nuevo: si la envía otra vez, vale el archivo que salió, aunque las reglas hayan cambiado desde entonces. Si la plataforma la rechazó, corrija el error y envíela de nuevo: sale un archivo nuevo y el rechazado se conserva.

**Véase también:** [La plataforma de facturación electrónica](help:user.money.einvoice.overview) · [La pantalla de Facturación](help:user.invoicing.hub)

<!-- anchor: user.money.einvoice.receive -->
### Recibir las facturas electrónicas de sus proveedores

**Público:** Propietario · Administrador/a con el permiso

Conecta su plataforma francesa una sola vez. A partir de ahí, las facturas electrónicas de sus proveedores llegan solas a DesKilo.

<p><img src="images/user-money-einvoice-receive--f.es.jpg" width="280"></p>

**Pasos**

1. Abra [Plataforma de facturación electrónica](app:/einvoice-config) y elija **Plataforma acreditada francesa (PA)** en **Canal**.
2. En **Plataforma francesa**, elija SUPER PDP e introduzca el **Identificador de cliente** y el **Secreto de cliente** de su cuenta. **Abrir una cuenta en SUPER PDP** le lleva a su página. Con **Otra plataforma con la interfaz estándar**, introduzca también sus direcciones.
3. Pulse **Guardar** y después **Comprobar la conexión**. Leerá a qué empresa pertenece la cuenta y si es una cuenta real o de prueba.
4. Mire **Recibir facturas de proveedores**. La primera comprobación correcta de su propia cuenta real lo activa. Con una cuenta de prueba, actívelo usted.

**Conviene saber**

- Mientras está activado, DesKilo pregunta cada hora a la plataforma si hay facturas nuevas. Debajo del interruptor lee cuándo preguntó por última vez y qué falló, si algo falló.
- Si desactiva el interruptor, se queda así: una comprobación posterior no lo vuelve a activar. En el lado de pruebas de una empresa está desactivado hasta que lo active allí.
- Si la comprobación dice que el número de empresa no es el suyo, use la cuenta de su propia empresa o corrija el número en su identidad legal.
- La recepción funciona en cuanto el servidor de su empresa tiene esta función; hasta entonces, la comprobación dice que la conexión aún no se puede comprobar. **Entrega de facturas al cliente** debe estar activada, y solo quien tiene el permiso **Gestionar integraciones** puede conectar la plataforma.

**Véase también:** [Facturas electrónicas recibidas](help:user.money.einvoice.received) · [La plataforma de facturación electrónica](help:user.money.einvoice.overview)

<!-- anchor: user.money.einvoice.received -->
### Facturas electrónicas recibidas

**Público:** Propietario · Administrador/a de facturación

Encuentra las facturas electrónicas de sus proveedores en un solo lugar y decide sobre cada una.

<p><img src="images/user-money-einvoice-received--f.es.jpg" width="280"></p>

**Pasos**

1. Abra **Facturas electrónicas recibidas** desde [Contabilidad e IVA](app:/money/accounting), o pulse la línea sobre las facturas electrónicas de proveedores en **Lo que le espera**. Si también se ocupa de las conexiones, la página se llama **Plataforma de facturación electrónica** y las facturas están debajo de los ajustes.
2. Mire en **Facturas de proveedores**. Lo que su plataforma ha entregado se lee al abrir la página y aparece ahí como **Por decidir**. Con eso no se aprueba ni se paga nada.
3. Para añadir una factura que ha recibido usted, pulse **Añadir una factura de proveedor (XML o PDF)** o suelte el archivo sobre la página. DesKilo lee un archivo XML al momento; en un PDF busca los datos de factura que lleva dentro. Después dice si la factura está en su bandeja, si ya estaba o si se ha apartado.
4. Pulse **Conciliar con un gasto** si el gasto ya se presentó, o **Rechazar** e indique un motivo.
5. Mire también en **Llegadas, fuera de su bandeja**: lo que hay ahí aún no está entre sus facturas, y dice por qué. Pulse **Guardar el archivo** para verlo, y **Archivar de todos modos** si la factura es para usted.

**Conviene saber**

- Una factura dirigida a otra empresa se aparta, igual que una que ya está aquí: la misma otra vez, o una cuyo número registró usted mismo con una factura de este proveedor. Espera ahí hasta que una persona decida.
- **El mismo número, pero no la misma.** Dos facturas pueden tener el mismo número, el mismo día y el mismo total y aun así ser distintas, por ejemplo en el vencimiento, las líneas o los datos bancarios. La segunda dice entonces **El mismo número que la factura del …, pero …** y nombra lo que difiere. No se ha apartado nada: las dos están aquí, y una persona decide cuál vale.
- Un archivo que no se puede leer se queda ahí con su motivo: un PDF sin datos de factura, un archivo dañado, totales que no cuadran. Guarde el archivo e introduzca la factura a mano.
- Un PDF puede ocupar 10 MB como máximo. Si añade otra vez el mismo PDF, no se guarda dos veces.
- Un proveedor que es una empresa vinculada solo se entera de su rechazo si usted lo ha activado: vea [Rechazar una factura y avisar al proveedor](help:user.money.purchases.refusal). Cualquier otro proveedor no se entera por DesKilo. Rechace la factura también en su plataforma.
- Quien ve las finanzas puede leer esta página sin ocuparse de las conexiones. Para archivar, conciliar y rechazar hace falta también el permiso **Aprobar gastos**: lo que ha llegado espera hasta que alguien con los dos abra la página.

**Véase también:** [Recibir las facturas electrónicas de sus proveedores](help:user.money.einvoice.receive) · [La plataforma de facturación electrónica](help:user.money.einvoice.overview)

<!-- anchor: user.money.reports.invoice-template -->
### La plantilla PDF de factura

**Público:** Propietario · Administrador/a de facturación

Quiere que sus facturas se parezcan a usted: logotipo, maquetación, redacción.

<p><img src="images/user-money-reports-invoice-template.es.jpg" width="280"></p>

**Pasos**

1. Abra [Informes](app:/reports?section=templates) y la pestaña **Plantillas**.
2. Pulse **Editor de informes**.

**Conviene saber**

- La plantilla cambia solo el PDF. El XML de la factura electrónica nunca se toca.
- Una factura emitida conserva el original con el que se emitió: una plantilla cambiada después solo cambia las facturas emitidas más tarde. Las imágenes que hacen una factura más grande de lo que puede ser un original impiden conservar su original; use imágenes más pequeñas.
- Puede hacerlo cualquier persona con permiso para diseñar documentos.
- Una plantilla que no se genera nunca bloquea un documento: entra en juego la maquetación integrada. Esta imprime bajo los totales las menciones exigidas por la ley, como cuándo se devenga el IVA, las condiciones de pago y los recargos por demora; también lo hacen las facturas agrupadas que se imprimen detrás de una factura.

**Véase también:** [El editor de informes](help:user.money.reports.editor)

<!-- anchor: user.money.reports.editor -->
### El editor de informes

**Público:** Propietario · Administrador/a de facturación

Diseña un documento sobre una página, en lugar de escribir código.

<p><img src="images/user-money-reports-editor.es.jpg" width="280"></p>

**Pasos**

1. Abra [Editor de informes](app:/report-editor).
2. Elija el documento con las etiquetas (Factura, Proforma, Extracto, recordatorios y los demás informes).
3. En **Diseño**, pulse una línea para editarla, añada líneas o arrastre para reordenar. Pulse **Vista previa** para verlo con sus datos.
4. Pulse **Guardar**.

**Conviene saber**

- El modo **Marcado** edita las mismas bandas como texto.
- **Insertar imagen** coloca un logotipo, un sello o una firma de la biblioteca de imágenes.
- **Vista rápida** se genera al instante con su factura más reciente, o con datos de ejemplo si no hay ninguna. **Restablecer al modelo por defecto** recupera la maquetación integrada.
- **Exportar este diseño** e **Importar un diseño** llevan un diseño de entrada y de salida como archivo. **Maqueta posicionada (XML)** es para documentos que deben ajustarse a un sobre con ventanilla o a un formulario nacional.
- Si sale con trabajo sin guardar, se le pregunta antes.

**Véase también:** [Plantillas y modelos](help:user.money.reports.presets) · [Idiomas](help:user.money.reports.languages)

<!-- anchor: user.money.reports.presets -->
### Plantillas ya preparadas

**Público:** Propietario · Administrador/a de facturación

Parte de un diseño terminado y cambia lo que quiera.

<p><img src="images/user-money-reports-presets.es.jpg" width="280"></p>

**Pasos**

1. Abra [Editor de informes](app:/report-editor) y elija un documento.
2. Pulse **Plantillas** y elija **Profesional**, **Clásico**, **Sencillo**, **Detallado** o **Carta formal**.
3. Confirme la sustitución si la aplicación se lo pide, edite y **Guardar**.

**Conviene saber**

- Sustituir una maquetación se puede deshacer con **Deshacer**.
- Los informes estructurales (plan contable, credenciales, tarjetas QR) tienen una única maquetación incluida.
- Las plantillas de factura ya incluyen sus menciones legales. Aun así, imprimen únicamente lo que usted introdujo en [Menciones de facturación](help:user.money.legal.identity).

**Véase también:** [El editor de informes](help:user.money.reports.editor)

<!-- anchor: user.money.reports.languages -->
### Un diseño por idioma

**Público:** Propietario · Administrador/a de facturación

Sus miembros leen sus documentos en su propio idioma.

<p><img src="images/user-money-reports-languages--f.es.jpg" width="280"></p>

**Pasos**

1. Abra [Editor de informes](app:/report-editor).
2. Bajo el documento, elija **Predeterminado (todos los idiomas)** o uno de **EN**, **FR**, **DE**, **ES**, **IT**.
3. Edite las bandas para ese idioma y **Guardar**. **Usar la predeterminada para este idioma** elimina un diseño propio.

**Conviene saber**

- Un punto en un idioma significa que tiene su propio diseño; de lo contrario, hereda el predeterminado.
- El documento de un miembro se imprime en su idioma cuando existe un diseño para él; si no, en el idioma por defecto del espacio.

**Véase también:** [Idioma del espacio](help:user.workspace.settings.language)

<!-- anchor: user.invoicing.hub -->
### La pantalla de Facturación

**Público:** Propietario · Administrador/a de facturación

Abre la facturación y ve lo que le deben, lo que queda por hacer y las facturas de cada cliente.

<p><img src="images/user-invoicing-hub--tasks.en.jpg" width="280"></p>

*Pendiente*

<details>
<summary>Captura completa (en inglés)</summary>

<p><img src="images/user-invoicing-hub.en.jpg" width="280"></p>

</details>

**Pasos**

1. Abra [Facturación](app:/invoices).
2. Lea **Por cobrar**: lo que está **Vencido**, lo que está **Aún no vencido**, y las cifras **Facturado en** y **Cobrado en** de este mes.
3. Avance por **Pendiente**: cada entrada dice qué hacer y para cuántos, y tiene un botón que la abre. Cuando no queda nada, dice **Todo está al día.**
4. Debajo, elija **Abiertas**, **Vencidas**, **Por confirmar**, **Pagadas** o **Facturas rectificativas**, y lea la lista por **Clientes** o por **Facturas**. **Buscar** encuentra un cliente o un número.
5. Pulse **Nueva** para una sola factura, y **Más** para **Facturas pagadas y cerradas**, **Mis propias facturas**, **Registro de facturas**, **Plantilla PDF de factura** y **Cómo funciona la facturación**.

**Conviene saber**

- Un cliente con alquileres hasta hoy que no están en ninguna factura tiene su propia entrada en **Pendiente**: su nombre, el número de alquileres, el importe y **Facturar**. El botón abre una factura nueva con esos alquileres; la página del cliente muestra la misma línea. Las fechas posteriores de un alquiler repetido esperan hasta que llega su día.
- Una factura que no se emitió por sí sola tiene una entrada en **Pendiente**; los gastos previstos y las ejecuciones que no se completaron tienen otra. **Ver los motivos** abre la lista: el cliente, el mes, el motivo y un botón. **Abrir cliente** lleva a la dirección que falta; de vuelta en la lista, pulse **Emitir**. La línea desaparece en cuanto existe la factura. Consulte [Calendario de facturación](help:user.money.billing.schedule).
- **Facturado en** cuenta las mismas facturas que el resumen, el análisis del negocio y el registro, y descuenta las notas de crédito emitidas en el mes: una factura cuenta en su mes de facturación y, si no tiene, en el mes en que se emitió. El registro abierto desde una cifra muestra las facturas que la forman.
- Una nota de crédito que la empresa debe nunca cuenta como lo que le deben: espera en **Pagar reembolsos**.
- Cada estado es una palabra además de un color: **Vence hoy**, **Pago recibido · por conciliar**, **Esperando la confirmación del cliente**, **En pausa**. Una factura está en retraso a partir del día siguiente a su vencimiento: solo entonces cuenta los días de retraso y se ofrece un recordatorio.
- Sus propias facturas están en sus finanzas, en **Mis propias facturas**.
- Una factura nunca se edita ni se borra: una errónea se corrige con una factura sustitutiva.
- Mientras la lista aún se está leyendo, dice **Aún no se ha leído todo.** en lugar de un número; cuenta cuando está completa.
- En el menú, el número junto a **Facturas** cuenta lo que le espera en las facturas de la empresa. El número junto a **Mis finanzas** se refiere solo a su propio dinero.

**Véase también:** [Facturar el mes](help:user.invoicing.month) · [Seguir una factura](help:user.invoicing.open)

<!-- anchor: user.invoicing.month -->
### Facturar el mes

**Público:** Propietario · Administrador/a de facturación

El mes que acaba de terminar tiene clientes por facturar, y los factura de una vez.

<p><img src="images/user-invoicing-month--review.en.jpg" width="280"></p>

*Hay que completarlo*

<details>
<summary>Captura completa (en inglés)</summary>

<p><img src="images/user-invoicing-month.en.jpg" width="280"></p>

</details>

**Pasos**

1. En [Facturación](app:/invoices), busque **Facturar** y el mes en **Pendiente**, y pulse el botón de ese mes, por ejemplo **Revisar abril de 2027**.
2. Lea la lista: cada cliente con algo por facturar está marcado, con su importe. **Todos** marca o desmarca todos a la vez.
3. Un cliente marcado **Hay que completarlo** dice lo que falta. Pulse **Completar**, complételo y vuelva: el cliente se lee de nuevo.
4. Pulse **Emitir** con el número y el importe.
5. Lea lo que pasó (**Emitida**, **Espera una validación** o **No hecho**) y pulse **Hecho**.

**Conviene saber**

- Un mes cuyos abonos superan sus cargos emite una nota de crédito: la empresa la debe, y espera en **Pagar reembolsos**.
- Un dato que falta a su empresa se dice una sola vez, arriba, con un solo **Completar**; no se emite nada mientras falte.
- Lo que no se hizo queda en **Pendiente**, y **Reintentar para estas** lo intenta de nuevo sin emitir nada dos veces.
- Quien se fue también aparece en la lista, con «Era miembro hasta» y el mes, hasta que se factura su último mes. Qué se factura por él: [Termine una membresía](help:user.members.leaving).
- **Aún en ninguna factura** aparece encima de la lista solo mientras algo aceptado después de emitir una factura no figure en ninguna. **Poner en la factura de** y el mes lo hace para una entrada, y un botón para todas las seguras. El día se conserva y nada se factura dos veces.
- Una entrada **Por comprobar** quizá ya figure en la factura de su mes: mire usted primero esa factura. Cuando no basta un toque, la línea dice por qué: no habrá más facturas para quien se fue, o las cuentas de ese día están cerradas.
- **Ver la proforma** muestra la factura de un cliente antes de que exista.

**Véase también:** [La pantalla de Facturación](help:user.invoicing.hub) · [Pagar una nota de crédito](help:user.invoicing.refunds)

<!-- anchor: user.invoicing.new-invoice -->
### Emitir una factura

**Público:** Propietario · Administrador/a de facturación

Factura un mes a un miembro.

<p><img src="images/user-invoicing-new-invoice.es.jpg" width="280"></p>

**Pasos**

1. En [Facturación](app:/invoices), pulse **Nueva**. Para facturar un mes entero, vea [Facturar el mes](help:user.invoicing.month).
2. Elija el **Miembro** y el mes. Las partidas proceden de lo registrado.
3. Active **Incluir el anexo detallado (asistencias, servicios, pagos)** si lo desea.
4. Pulse **Emitir factura**.

**Conviene saber**

- Las facturas se derivan de datos registrados y no se pueden componer a mano. La línea final es el **Saldo**.
- Un mes solo se puede facturar una vez por miembro, y un mes aún en curso le avisa de que las partidas pueden cambiar.
- Puede elegir a quien se fue para los meses en que era miembro. Los meses posteriores no se facturan aquí: hágale una [factura de bienes o servicios](help:user.money.invoices.standalone).
- Si falta un dato obligatorio, **Complete estos datos antes de emitir** lo enumera (dirección, número de IVA, fundamento de la exención, tipo de IVA; también el país del espacio, que debe ser un Estado miembro de la Unión Europea, el Reino Unido, Suiza o Canadá).
- En esta versión, la emisión en la aplicación está disponible para espacios en los Estados miembros de la Unión Europea, el Reino Unido, Suiza y Canadá, también para clientes en el extranjero: un puesto, una oficina o una sala lleva su IVA viva donde viva el cliente. Las facturas a un comprador exento, las de mercancía para el extranjero que no cumple [todas las condiciones](help:user.money.goods-abroad), y una inversión del sujeto pasivo sin comprobación VIES válida, se emiten fuera de la aplicación con su gestor, y un servicio general a un cliente en el extranjero requiere antes su condición (empresa o consumidor).
- Una factura emitida está firmada y es inmutable.

**Véase también:** [Asistente de cierre mensual](help:user.invoicing.wizard)

<!-- anchor: user.invoicing.projects -->
### Llevar un proyecto de cliente

**Público:** Propietario · Administrador/a de facturación

Usted crea un proyecto para un cliente, registra el trabajo hecho y ve lo que aporta y lo que cuesta.

<p><img src="images/user-invoicing-project-desk.es.jpg" width="560"></p>

**Pasos**

1. En **Ventas y cobros**, abra [Proyectos](app:/money/projects) y toque **Nuevo proyecto**.
2. Escriba el **Nombre** y elija el **Cliente**. Un cliente que aún no está en la lista se crea con **Nuevo cliente**, al final de ella. Lo demás es opcional.
3. Toque **Guardar**.

**Conviene saber**

- **La página de un proyecto tiene tres pestañas.** **Resumen**: cómo va el proyecto. **Trabajo**: todo lo registrado, con los botones para añadir. **Equipo**: el cliente, quién dirige el proyecto, los miembros y los proveedores. En una pantalla ancha, la página se abre junto a la lista. Mientras **Hitos del proyecto** esté activado, hay una cuarta: [Hitos](help:user.invoicing.project-milestones).

<p><img src="images/user-invoicing-project-overview.es.jpg" width="280"></p>

- **Qué significan las cifras.** **Tiempo**: lo trabajado hasta hoy, de las **Horas previstas**. **Presupuesto**: listo para facturar, en un borrador o facturado, del **Presupuesto sin IVA**. **Por facturar**: lo que puede facturar ahora. **Sin pagar**: facturado y no pagado, con IVA; todas las demás van sin IVA. **Pedidos de clientes**: a cuánto ascienden los pedidos confirmados de este proyecto y cuánto de ello está facturado; la cifra aparece en cuanto hay un pedido así. **Margen**: las ventas y los pedidos de clientes facturados, menos los costes.
- El coste y el margen solo los ve quien tiene el permiso **Registrar facturas de proveedor**. Si un coste se escribió con IVA, en lugar del margen pone **Desconocido**.
- Una entrada cuya factura se anuló o se abonó por completo no cuenta como venta y no se vuelve a ofrecer. La página dice cuántas hay.
- **Qué cuenta, y cuántas veces.** Una factura de proveedor que sigue a un pedido de compra del proyecto es un coste en cuanto usted la envía; si un trabajo registrado nombra la misma factura, solo cuenta el coste de ese trabajo. Los documentos en otra moneda no están en las cifras, salvo una factura de proveedor cuyo tipo de cambio está registrado, y la página dice cuántos faltan.
- **Documentos**, debajo de las cifras, muestra los pedidos de clientes, las facturas y los abonos al cliente, los pedidos de compra y las facturas de proveedor: primero los cinco más recientes, y **Todos los documentos** muestra los demás. Cada uno abre su propia página. Sin el permiso **Registrar facturas de proveedor** no ve pedidos de compra ni facturas de proveedor.
- **Pedir algo para el proyecto.** **Nuevo pedido de compra**, en la parte superior del resumen, abre un pedido con el **Proyecto** ya rellenado; se ofrece a quien puede hacer pedidos, mientras el proyecto está abierto. En cada borrador puede elegir usted el **Proyecto**; los cerrados no se ofrecen. La factura del proveedor llega al proyecto por su pedido: indíquelo en la factura, en **Pedido de compra**.
- La **Cronología** muestra lo que viene después y lo último que se hizo. **Todo el trabajo** abre la pestaña **Trabajo**.
- En la pestaña **Trabajo**, toque **+ Tiempo**, **+ Venta**, **+ Compra**, **+ Persona** o **+ Evento**. El proyecto ya está elegido. En mitad de su jornada, toque un trabajo en el [Calendario](app:/calendar): su proyecto se abre en esta pestaña, donde está ese trabajo.
- **Quién hace qué.** En cuanto la empresa tiene varios miembros activos, un evento y un tiempo dicen quién lo hace. Un evento abierto que no hace nadie dice **nadie todavía**. En el formulario, el campo se llama **Quién lo hace**; con **Asignar** usted da un evento a otra persona.
- **Hecho** guarda en un evento el día en que se hizo; **Reabrir** lo deshace.
- **Dónde tiene lugar un evento.** Un evento tiene el campo **Lugar (opcional)**, por ejemplo «Obra, calle del Molino 12». El lugar aparece entonces en la línea del evento, en el calendario y en la página del miembro que lo hace. Cuando el evento se convierte en tiempo, la nota de ese tiempo nombra el lugar.
- **Reservar un espacio.** En la pestaña **Trabajo**, **Reservar un espacio** abre la [página de reserva](help:user.reserve.book) para el proyecto. Elija el espacio y el horario como siempre. Cuando la reserva es firme, el proyecto muestra un evento con su día y su horario. **Reservar sin el proyecto** hace solo una reserva. El botón está mientras las reservas estén activadas y usted pueda hacerlas.
- **Una reserva, un evento.** Un evento con un espacio reservado toma el día y el horario de la reserva: cámbielos allí, con **Abrir la reserva**. Si la reserva se cancela, el evento se queda y lo indica. Si quita el evento, la reserva se mantiene. Quien no puede ver la reserva solo lee **Hay un espacio reservado**.
- **Una reserva sin proyecto.** Una reserva que esperaba una decisión, o que no pudo entrar en el proyecto, figura en **Reservas sin proyecto**. **Vincular esta reserva al proyecto** crea su evento, una sola vez aunque lo pida varias.
- **¿Ya ocupado?** Si introduce un evento a una hora en la que esa persona tiene otro trabajo, el formulario indica **También previsto** con ese trabajo. Es un aviso; puede guardar igualmente.
- En la pestaña **Equipo**, **Añadir al equipo** incorpora a un miembro o a un proveedor, con lo que hace. Un proveedor no recibe una cuenta por ello. Quien puede hacer pedidos abre un **Nuevo pedido de compra** desde la ficha de un proveedor del equipo; el proveedor y el proyecto ya están elegidos.
- **La tarifa de un miembro.** Mientras **Tiempo de los miembros** esté activado, los miembros del equipo [registran su propio tiempo](help:user.invoicing.project-time). En la pestaña **Equipo**, **Fijar tarifa** dice a qué precio se factura una hora suya. Sin tarifa, su tiempo cuenta en las horas y no es facturable; una tarifa nueva vale solo para el tiempo que se registre después.
- **El tiempo que espera.** En la pestaña **Trabajo**, **A la espera de una decisión** muestra el tiempo de los miembros que nadie ha aceptado todavía o que se les devolvió. No cuenta en ningún total ni llega a ninguna factura. Mientras haya tiempo en espera, el proyecto no se puede cerrar: quien puede decidir lo acepta o lo rechaza en [Eventos](app:/events).

<p><img src="images/user-invoicing-project-waiting.es.jpg" width="280"></p>

- Escriba un tiempo como lo dice: «2 d», «7,5 h», «1:30» o «90 min». Un día son ocho horas, y el campo muestra cómo lo leyó, por ejemplo «2 días = 16 h». Un número solo son horas.
- Cuando el trabajo lo hace un autónomo, elija el proveedor y escriba el **Coste sin IVA / h** junto a su precio. Empieza con lo último que pidió ese proveedor en este proyecto o, si no, en otro.
- **Elegir el trabajo de una factura.** Toque **Facturar tiempo y ventas** en la parte superior del resumen. Todo lo que está listo hasta hoy aparece marcado, 100 líneas como máximo; el trabajo de un día posterior está en **Previsto para más tarde**, sin marca, y un evento programado no se ofrece. Debajo figuran el **Total sin IVA** de lo marcado y la **Fecha de la prestación**, el último día marcado. **Crear borrador** abre el borrador; revíselo y emítalo como cualquier factura.
- **Lo que no marca sigue listo** para la próxima factura. Una línea que quita del borrador también vuelve a estar lista. Nada se factura dos veces.
- **La factura del proveedor se prepara a la vez.** Debajo del total, una sola marca crea un borrador de factura para cada proveedor cuyo trabajo está marcado, con una línea por entrada. Sin esa marca, crea la factura más tarde con **Crear borrador** en la entrada.
- Esa factura añade el IVA, al tipo de la última factura de ese proveedor o, si no, a su propio tipo general. Compárela con el documento antes de enviarla. El proyecto sigue contando el coste que usted introdujo, aunque la factura indique otro importe. El trabajo de los proveedores y sus facturas solo se ven con el permiso **Registrar facturas de proveedor**.
- **No facturable**, en un tiempo o una venta aún por facturar, lo deja fuera de toda factura; su coste cuenta igualmente. El formulario del tiempo también lo ofrece, para las horas que trabaja para la propia empresa: entonces no pide ningún precio. **Facturable** lo deshace; si el tiempo no tiene precio, antes se le pide uno. Cuando el trabajo está en un borrador, no se ofrece ninguno de los dos.
- **Artículos en una venta.** Si lleva existencias, **Vendido de las existencias**, en el formulario de una venta, rellena el nombre, la unidad y el precio de una unidad, con o sin IVA según el precio del artículo. Es el precio fijado para el día de la venta: con otro día se vuelve a pedir, salvo que haya escrito el suyo. Los artículos salen de las existencias con la factura.
- **Un precio con el IVA incluido.** Si su empresa cobra IVA, active **El precio incluye el impuesto** debajo del precio cuando haya acordado un importe con IVA. La siguiente anotación empieza con la misma elección. La anotación dice **IVA incluido** junto al precio; en el archivo y en papel está en una columna propia, **Precio con IVA**. Por ejemplo, 120 horas a 50,00 con un 20 % de IVA incluido son 6.000,00 en la factura, y el proyecto cuenta 5.000,00 sin IVA. La tarifa de un miembro y el precio de un hito son siempre sin IVA.
- **Cerrar proyecto**, en la parte superior del resumen, pone fin al trabajo: ya no se puede añadir ni facturar nada, y todo sigue siendo legible. Mientras quede trabajo por facturar o en un borrador, el proyecto sigue abierto y dice cuánto falta: factúrelo o márquelo como **No facturable**, emita los borradores y ciérrelo después. **Reabrir** deshace el cierre.
- El **Inicio** es hoy hasta que lo cambie. Indique el **Fin** o una **Duración** en días, semanas o meses: cuenta lo último que escribió y calcula lo otro. Un nuevo inicio deja el fin donde está.
- **Más**, en el formulario, contiene la categoría, el **Responsable** (un miembro activo, cuando hay varios) y, con el permiso **Registrar facturas de proveedor**, el **Presupuesto de costes**. Si la empresa cobra IVA, hay dos campos más: el **Tipo de servicio**, que determina el IVA de qué país se aplica a los clientes en el extranjero, y el **Tipo de IVA** de los borradores de factura.

<p><img src="images/user-invoicing-project-more.es.jpg" width="280"></p>

- **Trabajos en un edificio en el extranjero.** Estos trabajos tributan donde está el edificio, no donde está el cliente. Elija **Trabajos en un edificio o terreno** como **Tipo de servicio** y aparece un campo de país: **País del edificio**. Empieza con su propio país; en su país nada cambia. Para otro país, active **El cliente debe el IVA en este país** cuando sepa que es así. Los borradores de factura del proyecto toman ambos datos.
- **Un ejemplo.** Un pintor de Colonia pinta una oficina en Estrasburgo para una empresa francesa, por 1.200,00 sin IVA. Elige Francia y activa **El cliente debe el IVA en este país**. La factura es de 1.200,00, sin IVA.
- **Sin confirmar, o un cliente particular.** El proyecto se puede guardar, pero su factura no se emite. Confírmelo en la línea o corrija el país. A un cliente particular no se le puede facturar así: quizá tenga usted que registrarse a efectos de IVA en ese país. La aplicación no le registra en ningún sitio y no da ningún tipo de IVA de otro país. En caso de duda, pregunte a un gestor antes de facturar.
- **Otro cliente, otro país u otro tipo de servicio** anula la confirmación. Compruébelo entonces y actívela de nuevo.
- **Nueva categoría**, en **Más**, crea una categoría, para quien puede cambiar los ajustes de la empresa. Para añadir o renombrar una más tarde, abra **Ajustes**, luego **Datos maestros**, luego **Categorías de servicios**. Un proyecto anterior conserva sus propias palabras hasta que elija una categoría.
- Para cambiar un proyecto, toque **Editar proyecto** en el resumen. Si el cambio se rechaza, por ejemplo porque un nuevo periodo dejaría trabajo registrado fuera, el formulario dice por qué y conserva lo que escribió.
- **Cuando otra persona ha cambiado el proyecto entretanto.** Los cambios en campos distintos se conservan ambos. Si los dos cambiaron el mismo campo, el formulario lo nombra y no guarda nada. Toque otra vez **Guardar** para que valga lo que escribió, o **Volver a cargar el proyecto** para ver cómo está ahora; lo que escribió se pierde entonces.

**Véase también:** [Emitir una factura](help:user.invoicing.new-invoice)

<!-- anchor: user.invoicing.project-time -->
### Registrar su tiempo en un proyecto

**Público:** Miembro · Administrador/a · Propietario

Ha trabajado en un proyecto y sus horas deben contar para él. Las mide con el cronómetro o las introduce usted mismo, y ve si se aceptaron. La página no le muestra ninguna tarifa ni ningún cliente.

<p><img src="images/user-invoicing-project-time.es.jpg" width="280"></p>

**Pasos**

1. Abra [Tiempo](app:/time) en el menú y toque **Empezar**.
2. Toque **Detener** cuando termine. Su tiempo dice ahora **Aún sin guardar**.
3. Toque **Completar** en ese tiempo. Compruebe el **Proyecto**, el **Día** y la **Duración**, y diga en **¿Qué ha hecho?** cuál fue el trabajo.
4. Toque **Guardar**.

Sin cronómetro, toque **Registrar tiempo** junto a **Mi tiempo** y rellene el mismo formulario. Indique la **Duración**, por ejemplo «2 h» o «1:30»; **Hora de inicio (opcional)** guarda la hora a la que empezó. Si solo está en el equipo de un proyecto, ya está elegido.

**Conviene saber**

- **Mientras el cronómetro está en marcha.** Toque **Indicar proyecto y trabajo** para decir qué mide, o hágalo después con **Completar**.
- **El mismo trabajo otra vez.** **Continuar** en un tiempo, o en un evento de **Mis tareas**, empieza un cronómetro nuevo para ese trabajo. El que está en marcha termina en ese momento y espera como **Aún sin guardar**.
- **Solo en este dispositivo.** El cronómetro se queda en el dispositivo en el que lo empezó y sigue con la aplicación cerrada. **Empezar** y **Detener** no necesitan conexión; **Guardar**, sí.
- **Descartar** elimina para siempre un tiempo que no ha guardado.
- **Antes de guardar.** Nadie más ve ese tiempo, y no cuenta.
- **Quién puede registrar.** **Tiempo** está en el menú mientras **Tiempo de los miembros** esté activado en [Funciones](app:/features), para quien tiene el derecho **Anotar el propio tiempo en proyectos**. El formulario ofrece los proyectos abiertos cuyo equipo le nombra. Si no tiene tarifa en él, el formulario dice que ese tiempo se registra como no facturable; quien lleva el proyecto puede darle un precio más tarde. Si usted mismo emite facturas, no tiene que pedírselo a nadie: si ningún proyecto abierto le nombra, **Añadirme** en la página le incorpora a uno con su tarifa, o **Nuevo proyecto** crea el primero. Si solo falta la tarifa, el formulario ofrece **Fijar tarifa** junto a esa línea, y lo que escribió o cronometró se conserva.
- **Una sala para su trabajo.** **Reservar un espacio** en la página **Tiempo** abre la [página de reserva](help:user.reserve.book); su reserva figura después en **Mis tareas**. **Vincular esta reserva a un proyecto** hace lo mismo con una reserva anterior. El tiempo que registre a partir de ella toma el día y el horario de la reserva.
- **Lo que el formulario rechaza.** Un día que aún no ha llegado, un día fuera de las fechas del proyecto y más de 24 horas en una entrada. Lo dice en el campo, antes de enviar nada.
- **Hasta que se acepta.** En **Mi tiempo** dice **A la espera de una decisión**; **Retirar** se lo devuelve. Un tiempo rechazado, o que nadie responde en siete días, también vuelve a usted: dice **Aún no cuenta: corríjalo o quítelo**, con el motivo si se dio alguno. Toque **Corregir y volver a enviar** o **Quitar**: hasta entonces no cuenta.
- **Aceptado**, el tiempo cuenta para el proyecto y usted ya no puede cambiarlo. Si su negocio no pide ninguna decisión, su tiempo queda aceptado en cuanto lo guarda.

**Véase también:** [Aceptar o rechazar una solicitud](help:user.collaborate.accept) · [Llevar un proyecto de cliente](help:user.invoicing.projects)

<!-- anchor: user.invoicing.project-schedule -->
### Planificar un proyecto

**Público:** Propietario · Administrador/a de facturación

Usted quiere saber cuándo puede terminar un proyecto y qué tarea lo decide. La planificación dibuja las tareas, qué depende de qué y los hitos.

**Pasos**

1. Abra un proyecto y toque **Planificación**.
2. Toque **Nueva tarea**. Diga **Qué hay que hacer** y cuántos **Días laborables** lleva; 0 la convierte en un hito. En **Empieza después de**, elija las tareas a las que espera.
3. Lea encima del diagrama cuándo termina el proyecto. Una tarea marcada con **Determina la fecha final** mueve el final con cada día que dura de más; las demás muestran sus **Días de margen**.
4. Arrastre una tarea a otro día, tire de su final o arrástrela sobre otra tarea para que empiece después de ella. Todo lo que la espera la sigue mientras usted la sostiene. **Deshacer** revierte el cambio.

**Conviene saber**

- El trabajo se planifica en los días en que su empresa está abierta. **No antes del** evita que una tarea empiece demasiado pronto.
- La planificación contiene tareas e hitos. Un evento con su día y su **Lugar (opcional)**, como una reunión de obra, está en la pestaña **Trabajo** y en el [Calendario](app:/calendar).
- Un hito puede llevar el día que usted prometió: **Prometido para el**. Si se retrasa, el diagrama sigue mostrando ese día. El **Fin** del proyecto es su **Fecha límite** en el diagrama.
- Cuando una tarea está hecha, introduzca **Empezó realmente el** y **Terminó realmente el**: lo que la espera se planifica desde esos días.
- La planificación existe en cuanto **Planificación de proyectos** está activada, en [Funciones](app:/features). **Guardar como archivo de calendario** entrega sus días a Outlook, Calendario de Apple o Google Calendar.

**Véase también:** [Llevar un proyecto de cliente](help:user.invoicing.projects) · [Día, semana, mes y lista en el Calendario](help:user.reserve.calendar-views)

<!-- anchor: user.invoicing.project-milestones -->
### Hitos y precios fijos

**Público:** Propietario · Administrador/a de facturación

Usted acordó con un cliente qué entrega un proyecto y para cuándo, quizá cada parte a un precio fijo. Los hitos dicen cuánto está entregado y llevan el precio a una factura cuando la parte está lista.

**Pasos**

1. Active **Hitos del proyecto** en [Funciones](app:/features). La página de un proyecto tiene entonces la pestaña **Hitos**.
2. Abra un proyecto, toque **Hitos** y después **Añadir el primer hito**.
3. Diga en **Qué se entrega** de qué se trata. El día en **Fecha prevista** está dentro de las fechas del proyecto; puede omitirlo.
4. Dele un **Peso**, un número entero. La línea de debajo dice qué porcentaje del proyecto es hoy.
5. Si acordó un precio, introduzca el **Precio fijo sin IVA**. Active **El cliente lo acepta** si no se factura nada antes del sí del cliente.
6. Cuando esté listo, toque **Marcar como alcanzado** y después, si el cliente lo acepta, **Registrar la aceptación**. Toque entonces **Revisar** para llevar el precio a una factura.

**Conviene saber**

- **Cuánto está entregado.** El resumen muestra el peso de los hitos alcanzados frente al peso de todos, y cuál viene después. Un hito con el triple de peso cuenta el triple.
- **Qué incluye el precio.** El tiempo registrado para un hito con precio forma parte de ese precio y no se factura. Active **Facturarlo además del precio** para una hora que se añade. Si fija un precio más tarde, la aplicación dice cuántas horas abiertas forman ahora parte de él.
- **Para qué hito es un trabajo.** Lo pregunta el formulario de un tiempo, un evento o una venta. Para un trabajo ya registrado, toque **Elegir hito** en su tarjeta. La elección de lo que va en una factura presenta el trabajo por hito.
- **Una vez en un borrador o una factura**, el precio y la aceptación quedan como están. Quite la línea del borrador para cambiarlos.
- **Reabrir** deshace que esté alcanzado. **Archivar** aparta un hito, **Restaurar** lo devuelve. **Quitar** solo aparece mientras nunca se alcanzó y ningún trabajo lo nombra.
- **Cerrar el proyecto.** Mientras un hito con precio espera al cliente, el proyecto sigue abierto y lo dice.
- Un hito con día figura también en el calendario, para quien factura, y como marca en la **Planificación**. Los hitos que allí planifica como tareas son otra cosa: deciden cuándo termina el proyecto.

**Véase también:** [Llevar un proyecto de cliente](help:user.invoicing.projects) · [Planificar un proyecto](help:user.invoicing.project-schedule)

<!-- anchor: user.invoicing.project-report -->
### El trabajo de un proyecto como informe

**Público:** Propietario · Administrador/a de facturación

Usted quiere saber qué se hizo en un proyecto en una semana o un mes, quién lo hizo y para qué parte, o facturarlo. La lista del trabajo lo responde: acótela, lea lo que suma y después imprímala, expórtela o factúrela.

**Pasos**

1. Abra un proyecto y toque **Trabajo**.
2. Acote la lista: toque **Esta semana**, o **Todas las fechas** para elegir los días. **Persona**, **Hito**, **Tipo** y **Estado** la acotan más. En un teléfono están detrás de **Filtrar**, que indica cuántos hay puestos.
3. Lea los totales encima de las filas: **Horas**, **Horas facturables** y **Ventas netas**.
4. Toque **Imprimir (PDF)** para una hoja con estas filas y sus totales, o **Exportar (CSV)** para un archivo que abre una hoja de cálculo.
5. Para facturar, marque el trabajo y toque **Facturar la selección**. La elección de lo que va en la factura se abre con estas filas marcadas.
6. **Borrar filtros** devuelve toda la lista.

**Conviene saber**

- **Los totales son de las filas mostradas**, no de todo el proyecto. Sin filtro son las cifras del resumen.
- **Por día de trabajo.** El trabajo cuenta en el día en que se hizo, no en el día en que se registró o se facturó. Lo previsto para un día posterior no se cuenta; una línea debajo dice cuánto es.
- **Solo se puede marcar el trabajo terminado**, es decir, el que está en el estado **Por facturar**. Una fila que no se puede marcar dice por qué.
- **Hito** está mientras el negocio use hitos. Un filtro de un hito o de una persona que ya no existe lo dice y deja la lista vacía.
- **Quién ve qué.** **Imprimir (PDF)** y **Exportar (CSV)** necesitan el permiso **Exportar contabilidad y datos**. **Coste sin IVA** y el trabajo de los proveedores están con el permiso **Registrar facturas de proveedor**, en la página, en el archivo y en papel. Mire las columnas antes de entregar una hoja a un cliente: muestra sus costes si usted puede leerlos.
- La dirección de la página guarda los filtros: un enlace que comparta abre la misma lista para quien pueda verla.
- **Para su propio tiempo**, la página **Tiempo** tiene la misma elección de días. Dice cuántas horas de los días mostrados cuentan; el tiempo que aún espera respuesta no cuenta.
- **En todos los proyectos**, el [Análisis de negocio](app:/bi) muestra **Horas en proyectos** y **Margen de los proyectos** del periodo elegido; una línea lleva a su proyecto. El margen necesita los permisos de ver las finanzas y de registrar facturas de proveedor. Allí una factura cuenta entera, también sus líneas escritas a mano, por lo que el margen puede diferir del de la página del proyecto.

**Véase también:** [Llevar un proyecto de cliente](help:user.invoicing.projects) · [Hitos y precios fijos](help:user.invoicing.project-milestones) · [Registrar su tiempo](help:user.invoicing.project-time)

<!-- anchor: user.invoicing.open -->
### Seguir una factura

**Público:** Propietario · Administrador/a de facturación

Abre una factura y ve en qué punto está, lo que pasó y lo único que hay que hacer ahora.

<p><img src="images/user-invoicing-open--history.en.jpg" width="280"></p>

*Lo que pasó*

<details>
<summary>Captura completa (en inglés)</summary>

<p><img src="images/user-invoicing-open.en.jpg" width="280"></p>

</details>

**Pasos**

1. En [Facturación](app:/invoices), pulse un cliente y después la factura (o púlsela en la lista por **Facturas**).
2. Lea arriba lo que queda pendiente del total y cuándo vence, o **Pagada por completo**.
3. Lea **Lo que pasó**: la emisión, si se envió por correo y cuándo, el vencimiento, cada recordatorio, un pago que el cliente declaró, el pago.
4. Use la acción de abajo: **Pago recibido**, compartir el recordatorio con su nivel, **Confirmar el pago**, **Conciliar el pago** o **Devolver**.
5. Pulse **Más** para el PDF (**Ver el PDF**, **Descargar el PDF**, **Compartir el PDF**), **Pausar los recordatorios**, **Conciliar un pago** y las **Correcciones**: **Corregir con una factura sustitutiva**, **Anular esta factura, emitida por error**, **Dar por perdido el resto**.

**Registrar un pago.** El cliente paga en el mostrador o el dinero está en su cuenta: pulse **Pago recibido** en la factura. El **Importe** es lo que queda pendiente y el **Día** es hoy; cámbielos si fue distinto, pero el día nunca es posterior a hoy. El pago cuenta ese día, también en la declaración de IVA, mientras el mes esté abierto y su declaración no esté presentada; si no, cuenta desde hoy. Nunca cuenta antes del día de la factura. Elija **Cómo se pagó**: **Efectivo**, **Tarjeta**, **Transferencia**, **Cheque** u otra forma; la acordada en la factura, o la última usada, ya está elegida. Pulse **Añadir una nota** si la necesita y después **Guardar**. La factura de un pedido se paga igual, en su propia página.

**Una parte, o más de lo pendiente.** Antes de guardar, el formulario dice a qué lleva el importe: **La factura queda pagada**, cuánto queda por pagar o cuánto queda como saldo a favor del cliente. Después de una parte, **Pago recibido** sigue en la página para el resto. Un saldo a favor paga otra factura cuando usted lo concilia con ella.

**Cuando el pago espera.** Sin una regla de validación para los pagos, un pago que usted registra para un cliente cuenta enseguida. Con una regla puede esperar: la página dice entonces **Esperando la confirmación del cliente** o, si el cliente no tiene acceso, **Espera una segunda aprobación**. La segunda persona lo encuentra bajo **Esperando su confirmación**, véase [Aceptar o rechazar una solicitud](help:user.collaborate.accept). Un pago de su propia factura espera a otra persona, que pulsa **Confirmar el pago** o **No recibido** en la factura; si usted es propietario y la regla dice **La propiedad puede validar lo propio** y pide una sola persona, o si nadie más puede decidir, cuenta enseguida. Mientras un pago espera, no se puede registrar otro en esa factura.

**Conviene saber**

- **Por correo** envía la factura a la dirección de la ficha de facturación del cliente. Si no hay ninguna, va a la dirección de la cuenta del cliente o, para un miembro sin cuenta, a la del perfil que usted lleva por él. **Volver a enviar** la envía una vez más, a la dirección que figure entonces. Los recordatorios van a la misma dirección. Un correo aceptado por el proveedor no prueba que se haya leído.
- Si la página dice que el cliente no tiene dirección, o que una dirección no está completa, **Introducir la dirección de correo** abre la ficha donde se introduce. Un cliente con cuenta mantiene él mismo su dirección.
- Desde el lado de prueba la factura le llega a usted, no al cliente, y la página lo dice antes de enviar: véase [Para qué sirve un espacio de prueba](help:user.advanced.test-space).
- En pausa, no sale ningún recordatorio hasta que la reanude.
- Mientras otro pago espera su aprobación, no sale ningún recordatorio, ni compartido ni por correo, y **Dar por perdido el resto** no se ofrece. La página dice por qué. Rechace el pago y ambos vuelven.
- La sustitución o la anulación se ofrecen mientras no haya nada conciliado con la factura, **Dar por perdido el resto** en cuanto se haya pagado una parte. Una factura nunca se edita. Si su mercancía ha salido, la anulación pregunta dónde está: consulte [La mercancía de una factura anulada](help:user.money.invoices.goods-cancelled).
- Un cliente que dice haber pagado espera su respuesta: compruebe su banco y después **Confirmar el pago** o **No recibido**. Solo quien puede decidirlo ahora tiene estos botones; los demás leen **Espera una segunda aprobación**.
- **Cuando un pago aprobado no paga su factura.** Lee enseguida qué factura sigue abierta y por qué: no quedaba nada del pago para ella, el pago está en otra moneda, o la factura ya estaba asignada, anulada o incluida en otra. Mientras la factura espera, aparece también en [Lo que le espera](app:/attention), también para un pago en línea, y en su página, donde **Asignar el pago** abre los pagos del cliente. Solo lo ven allí las personas que pueden emitir facturas.
- **Reglas fiscales aplicadas**, plegado bajo los importes, nombra las reglas fiscales fechadas con las que se hizo la factura o la nota de crédito: la regla, el día en que empieza su versión y el día para el que se leyó. Una nota de crédito nombra las de la factura que corrige. Un documento más antiguo no tiene esta parte. Para imprimir las líneas, ponga el campo `tax_rules` en su diseño de factura; ningún diseño incluido las imprime.

**Véase también:** [Compartir los recordatorios](help:user.invoicing.reminders) · [Conciliar un pago recibido](help:user.invoicing.payments)

<!-- anchor: user.invoicing.reminders -->
### Compartir los recordatorios

**Público:** Propietario · Administrador/a de facturación

En su espacio los recordatorios se comparten a mano, y algunos están pendientes.

<p><img src="images/user-invoicing-reminders--queue.en.jpg" width="280"></p>

*Recordatorios por compartir*

<details>
<summary>Captura completa (en inglés)</summary>

<p><img src="images/user-invoicing-reminders.en.jpg" width="280"></p>

</details>

**Pasos**

1. En [Facturación](app:/invoices), busque **Compartir recordatorios a mano** en **Pendiente** y pulse **Compartir recordatorios**.
2. Cada línea nombra al cliente, el importe y el retraso, con su nivel (Recordatorio 1, …). **Vista previa** muestra la carta.
3. Pulse **Compartir** en una línea y envíe la carta como prefiera; el botón bajo la lista comparte la siguiente.
4. Si el cliente tiene dirección de correo, **Enviar por correo** la envía; un botón al final envía por correo cada línea que tiene dirección.
5. Pulse **Hecho** cuando la lista diga lo que se compartió.

**Conviene saber**

- Un recordatorio solo se registra en su factura cuando se compartió o se envió de verdad. Un envío que cerró no registra nada.
- Si hay dinero recibido aún sin asignar, la lista le pide comprobarlo primero (**Compruebe primero: dinero recibido y no asignado**): puede que el cliente ya haya pagado.
- Cuando los recordatorios salen solos, esta entrada no está en **Pendiente**; **Reglas** define cómo funcionan.
- **Conciliar** abre los pagos de ese cliente como una página sobre los recordatorios; Atrás vuelve a ellos tal como los dejó.

**Véase también:** [Reglas de recordatorio](help:user.money.reminders.rules) · [Recordatorios automáticos](help:user.money.reminders.automatic)

<!-- anchor: user.invoicing.payments -->
### Conciliar un pago recibido

**Público:** Propietario · Administrador/a de facturación

Un pago ya está en la cuenta del cliente, por ejemplo desde el extracto bancario, y usted indica qué facturas paga. Para registrar el dinero que llega para una factura, use **Pago recibido** en la factura: véase [Seguir una factura](help:user.invoicing.open).

<p><img src="images/user-invoicing-payments--payment.en.jpg" width="280"></p>

*Pagos por conciliar*

<p><img src="images/user-invoicing-payments--assignment.en.jpg" width="280"></p>

*Asignar a facturas*

<details>
<summary>Captura completa (en inglés)</summary>

<p><img src="images/user-invoicing-payments.en.jpg" width="280"></p>

</details>

**Pasos**

1. En [Facturación](app:/invoices), busque **Conciliar pagos** en **Pendiente** y pulse **Conciliar pagos**, y después **Conciliar** en el cliente.
2. **Pagos por conciliar** muestra cada pago recibido con las facturas que puede pagar; **Mismo importe** marca la que coincide.
3. Pulse esa factura para conciliarla, o **Asignar a facturas** para repartir un pago entre varias.
4. En **Asignar a facturas**, marque las facturas y compruebe los importes; la más antigua se paga primero. Pulse **Asignar a facturas** para confirmar.

**Conviene saber**

- Lo que queda del pago se queda como saldo a favor del cliente, y la hoja dice cuánto.
- Una factura pagada en parte necesita una nota.
- Una conciliación puede esperar una segunda aprobación cuando una regla lo pide. Hasta entonces, el saldo a favor que guardó de un pago en exceso figura en la cuenta del cliente, pero no paga nada. Rechazar el pago retira ese saldo a favor y vuelve a abrir la factura.
- Una vez aprobada, una persona asigna ese saldo a favor a una factura; ninguna factura mensual lo descuenta por sí sola. Un pago cuyo saldo a favor ya paga una factura no se puede rechazar hasta que eso se deshaga.
- No se registra nada si algo cambió entretanto: la página vuelve a leer el pago y dice por qué.
- **Pagos por conciliar** es una página con su propia dirección: Atrás vuelve al lugar de donde vino. Después del último pago sigue abierta y dice que no queda nada por conciliar.

**Véase también:** [Seguir una factura](help:user.invoicing.open) · [La página de un cliente y su estado de cuenta](help:user.invoicing.customer)

<!-- anchor: user.invoicing.refunds -->
### Pagar una nota de crédito

**Público:** Propietario · Administrador/a de facturación

La empresa debe dinero a un cliente por una nota de crédito, y usted registra que se le devolvió.

<p><img src="images/user-invoicing-refunds--refund.en.jpg" width="280"></p>

*La empresa debe este reembolso*

<details>
<summary>Captura completa (en inglés)</summary>

<p><img src="images/user-invoicing-refunds.en.jpg" width="280"></p>

</details>

**Pasos**

1. En [Facturación](app:/invoices), busque **Pagar reembolsos** en **Pendiente** y pulse **Pagar reembolsos**.
2. Pulse el cliente y después la nota de crédito: indica **Reembolso pendiente** y **La empresa debe este reembolso**.
3. Pulse **Devolver**, compruebe el importe, el día y la forma, y pulse **Devolver**. [Devolver el importe de una rectificativa](help:user.money.invoices.pay-back) explica el formulario.

**Conviene saber**

- Una nota de crédito nunca cuenta en **Por cobrar**.
- Una vez devuelto todo, la nota de crédito indica **Reembolsada** y sale de **Pendiente**.

**Véase también:** [Facturar el mes](help:user.invoicing.month)

<!-- anchor: user.invoicing.customer -->
### La página de un cliente y su estado de cuenta

**Público:** Propietario · Administrador/a de facturación

Quiere todo sobre un cliente: lo que debe, sus facturas y un estado de cuenta para enviarle.

<p><img src="images/user-invoicing-customer--balance.en.jpg" width="280"></p>

*Debe*

<p><img src="images/user-invoicing-customer--story.en.jpg" width="280"></p>

*Historial*

<details>
<summary>Captura completa (en inglés)</summary>

<p><img src="images/user-invoicing-customer.en.jpg" width="280"></p>

</details>

**Pasos**

1. En [Facturación](app:/invoices), pulse el cliente.
2. Lea lo que **Debe**, o **Nada pendiente**, y su saldo a favor si lo hay: pagos que ninguna factura ha tomado aún. Lo que se queda de una factura anulada figura ahí como **Entregado, sin facturar**: consulte [La mercancía de una factura anulada](help:user.money.invoices.goods-cancelled).
3. Lea las **Facturas** y el **Historial**: emisiones, pagos, recordatorios compartidos, pagos declarados.
4. Pulse **Estado de cuenta** para las partidas abiertas a fecha de hoy, o **Extracto de un periodo** para los movimientos entre dos fechas con el saldo inicial y final.

**Conviene saber**

- Un estado de cuenta está en una sola moneda; si hay varias, usted elige cuál.
- Si no hay nada abierto, no hay estado de cuenta a fecha de hoy que imprimir.
- En un extracto de un periodo, los saldos anteriores al primer día registrado se reconstruyen a partir de los datos de hoy, y el extracto lo indica.
- Un pago figura en el día en que llegó el dinero. Por eso, el estado de un día anterior, impreso de nuevo, puede mostrar un pago que ha registrado desde entonces.

**Véase también:** [Conciliar un pago recibido](help:user.invoicing.payments)

<!-- anchor: user.invoicing.wizard -->
### El asistente de cierre mensual

**Público:** Propietario · Administrador/a de facturación

Un único recorrido guiado para la rutina del dinero: emitir, enviar, recordar, registrar pagos, conciliar y cerrar.

<p><img src="images/user-invoicing-wizard.es.jpg" width="280"></p>

**Pasos**

1. En [Facturación](app:/invoices), pulse **Más** y **Asistente de cierre mensual** (o abra el [Asistente de facturación](app:/invoicing/wizard)).
2. Elija la ejecución: **Inicio de mes** (suscripciones que los miembros pagan por adelantado, para el mes siguiente) o **Fin de mes** (uso, consumo y cargos extra del mes que acaba de terminar). La fecha propone una.
3. Siga los pasos: **Revisión**, **Emitir**, **Enviar**, **Recordar**, **Pagos**, **Conciliar**, **Cerrar**, **Resumen**.
4. Pulse **Siguiente** en cada paso y **Terminar** al final.

**Conviene saber**

- Puede desmarcar a un miembro para dejarlo fuera de un lote; los miembros ya cubiertos aparecen como hechos.
- **Resumen** enumera lo que hizo la ejecución, y lo que sigue abierto y a quién le toca actuar.
- Un paso sin nada que hacer lo indica.

**Véase también:** [La pantalla de Facturación](help:user.invoicing.hub) · [Agrupar facturas](help:user.invoicing.settlement)

<!-- anchor: user.invoicing.settlement -->
### Agrupar facturas en una

**Público:** Propietario · Administrador/a de facturación

Un miembro tiene varias facturas abiertas y debería pagar una sola.

<p><img src="images/user-invoicing-settlement.es.jpg" width="280"></p>

**Pasos**

1. En [Facturación](app:/invoices), pulse **Más** y **Agrupar facturas en una**.
2. Elija al menos dos facturas abiertas del mismo miembro.
3. Confirme. Se le pregunta si desea adjuntar las facturas agrupadas.

**Conviene saber**

- La nueva factura es la que se debe y se reclama. Las originales siguen siendo legibles detrás de ella.
- Las líneas y el IVA se trasladan; la declaración de IVA cuenta las originales una sola vez.
- Un pedido cuya factura está agrupada muestra el pago de la nueva factura y lleva a ella. Un pago se registra en la nueva factura, no en las originales, y no se envía ningún recordatorio de una original. En **Mis negocios** la nueva factura cuenta entre las no pagadas y las vencidas; las originales ya no.
- También sigue a la nueva factura aquello por lo que se hizo cada factura: cuando está pagada por completo, un pase es válido, una cita que esperaba su anticipo queda confirmada y una plaza en una clase queda reservada. Un pago parcial todavía no cambia nada.

**Véase también:** [Facturas abiertas](help:user.invoicing.open)

<!-- anchor: user.invoicing.shared-expense -->
### Repartir un gasto compartido

**Público:** Propietario · Administrador/a de facturación

Un coste compartido por la comunidad se divide entre los miembros.

<p><img src="images/user-invoicing-shared-expense.es.jpg" width="280"></p>

**Pasos**

1. Abra [Mis finanzas](app:/money) y pulse **Repartir un gasto**, junto a **Compras**.
2. Describa **El gasto** y después elija **Repartir por**: **Partes iguales**, **Suscripción**, **Uso** o **Clave propia**.
3. Compruebe las **Partes**, desmarque a quien quiera **Excluir** y pulse **Contabilizar las partes**.

**Conviene saber**

- Una vez contabilizadas (tras la validación, si una regla la exige), las partes se incorporan como líneas en la siguiente factura de uso de cada miembro.
- **Reversión — devolver como notas de crédito** devuelve el dinero.
- **Recordar esta regla** vuelve a proponer la regla ajustada el mes siguiente.

**Véase también:** [El asistente de cierre mensual](help:user.invoicing.wizard)

<!-- anchor: user.money.reminders.rules -->
### Reglas de recordatorio

**Público:** Propietario · Administrador/a de facturación

Decide cuándo y con qué frecuencia se reclama una factura vencida.

<p><img src="images/user-money-reminders-rules.es.jpg" width="280"></p>

**Pasos**

1. En [Facturación](app:/invoices), pulse **Más** y **Reglas de recordatorio**.
2. Defina **Número de niveles de recordatorio**, **Días para pagar antes del primer recordatorio** y **Días entre recordatorios**.
3. Pulse **Guardar**.

**Conviene saber**

- Los recordatorios imprimen las menciones de pago que usted ha configurado.
- Un recordatorio queda registrado en la factura y aparece con la etiqueta **Recordado**.

**Véase también:** [Recordatorios automáticos](help:user.money.reminders.automatic) · [Condiciones de pago](help:user.money.legal.payment-terms)

<!-- anchor: user.money.reminders.automatic -->
### Recordatorios automáticos

**Público:** Propietario · Administrador/a de facturación

Quiere que los recordatorios salgan solos.

<p><img src="images/user-money-reminders-automatic.es.jpg" width="280"></p>

**Pasos**

1. Abra **Reglas de recordatorio** desde **Más** en Facturación.
2. Active **Recordatorios automáticos**.
3. Pulse **Guardar**.

**Conviene saber**

- Una vez al día, las facturas que han superado su plazo de pago registrado reciben el nivel siguiente, por el importe aún pendiente.
- Nunca mientras haya un pago pendiente o la factura esté en espera. Las facturas sin plazo registrado quedan en sus manos.
- Desactivado: usted envía cada recordatorio.
- Cuándo se ejecuta: cada mañana en el servidor si la instalación programa tareas; si no, cuando un administrador abre Finanzas. El operador de su servidor sabe cuál se aplica.
- Que el servidor acepte una solicitud push no prueba que un dispositivo la haya recibido. El resultado sigue siendo desconocido si el servicio push no revela la entrega; el recordatorio sigue registrado y el importe adeudado no cambia.

**Véase también:** [Reglas de recordatorio](help:user.money.reminders.rules)

<!-- anchor: user.invoicing.register -->
### El registro de facturas

**Público:** Propietario · Administrador/a de facturación

Todas las facturas en una sola lista ordenable.

<p><img src="images/user-invoicing-register.es.jpg" width="280"></p>

**Pasos**

1. Abra [Registro de facturas](app:/invoice-register).
2. Elija el **Año** o **Todos los años**.
3. Ordene por **Número**, **Fecha**, **Nombre** o **Importe**; el total está al final.

**Conviene saber**

- Los miembros ven las suyas; quienes emiten facturas ven las del espacio.
- La exportación contable empieza aquí.

**Véase también:** [Exportaciones contables](help:user.invoicing.accounting-export)

<!-- anchor: user.money.accounting-journals -->
### Sus diarios contables

**Público:** Propietario

El programa de su gestor conoce sus diarios por sus propios códigos, y usted quiere que cada exportación los use.

<!-- image: user-money-accounting-journals -->

**Pasos**

1. Abra [Contabilidad e IVA](app:/money/accounting) y pulse **Diarios contables**.
2. Para **Ventas**, **Banco**, **Compras** y **Operaciones diversas**, introduzca el **Código** y la **Descripción** que usa su gestor.
3. Pulse **Guardar**. **Usar los códigos estándar** vuelve a poner los códigos estándar del país.

**Conviene saber**

- Cada exportación contable de la aplicación los usa: el FEC, el diario genérico, los libros mayores SAF-T y los libros impresos.
- Un código no tiene saltos de línea, tabuladores ni |, y dos diarios nunca comparten código; el formulario indica qué campo corregir.
- Un código cambiado también cambia los números de asiento de un periodo exportado de nuevo.
- Los envíos a Pennylane y Business Central también usan estos códigos; el diario debe existir allí con el mismo código.

**Véase también:** [Exportaciones contables](help:user.invoicing.accounting-export)

<!-- anchor: user.invoicing.accounting-export -->
### Exportaciones contables

**Público:** Propietario · Administrador/a de facturación

Entrega a su gestor las facturas y los pagos del año.

Los archivos hechos a partir de los libros contienen los días cerrados de la caja. La lista para su asesor (CSV) tiene una línea por cada día cerrado y tipo de IVA y una por cada corrección; una factura pagada en caja figura una sola vez, como factura. Los demás archivos hechos a partir de las facturas no contienen ninguna venta en caja: antes de que elija un archivo, la aplicación dice cuántas faltan y su total. Un día que no ha cerrado todavía no está en los libros ni en la lista, y la carpeta para su asesor lo dice. Si usted solo vende en caja, también obtiene sus archivos: son del año más reciente con una factura o una venta en caja.

<p><img src="images/user-invoicing-accounting-export.es.jpg" width="280"></p>

**Pasos**

1. Abra [Registro de facturas](app:/invoice-register) y pulse **Exportación contable**.
2. En **Exportación contable**, elija un formato, como **FEC (Francia, exigido en una inspección)**, **SAF-T (XML, internacional)**, **CSV contable**, **Pista de auditoría** o **Archivo del ejercicio (zip)**. La lista depende de su país; algunos países añaden el suyo, como **DATEV (Buchungsstapel)**.
3. En **Antes de guardar**, lea la comprobación y pulse **Guardar archivo e informe**. Si lleva libros en DesKilo, el CSV contable muestra primero [si el año cuadra](help:user.money.accounting.period-check).

**Conviene saber**

- Con el CSV contable, las diferencias solo salen después de marcar que las ha visto. Si los libros han cambiado desde la comprobación, repítala. Su resultado está en la carpeta como `period-check.json`.
- Cada formato indica lo que pretende ser. «Para que su gestor lo importe y lo revise — no es una presentación» no es una declaración de impuestos.
- DesKilo no lleva libro de contabilidad por partida doble: los archivos se reconstruyen a partir de las facturas y los pagos, y su gestor los completa.
- Un archivo queda bloqueado hasta que se corrigen los problemas del origen. El mensaje indica lo que falta y su botón abre la página donde usted lo introduce. Si no hay botón, el mensaje dice por qué, por ejemplo que la página está cerrada para usted.
- Algunos formatos señalan que DesKilo no es un programa certificado en su país.
- Los documentos del archivo del ejercicio se imprimen con su propia plantilla de factura. Si la plantilla no se puede leer, no se guarda ningún archivo, y **Reintentar** empieza de nuevo.
- **E-reporting Francia (B2C, internacional, pagos)** se hace para un mes. Si hay varios, elíjalo en **Mes del informe**: muestra los meses con una venta o un pago que declarar, y el último ya está elegido. DesKilo escribe el archivo y no envía nada.
  - Los bienes figuran en el mes de su entrega y los servicios en el mes de su factura, también cuando una factura contiene ambos. El dinero de los servicios figura en el mes en que entró, así que un mes con solo un pago también tiene informe.
  - Si entró dinero de una factura con bienes y servicios, el mes de ese dinero aún no tiene informe: el mensaje indica la factura.
  - El anticipo de un particular figura entre los pagos del mes en que entró, y la venta posterior indica solo el resto. El anticipo de una empresa extranjera figura entre las ventas, el día de su factura.
  - Si eligió **Con la factura (criterio general)**, el informe no recoge dinero de servicios, y un anticipo cuenta el día de su factura.
  - El informe de un mes anterior, hecho de nuevo, muestra ahora también servicios que antes faltaban. Compárelo con el archivo que entregó.

**Véase también:** [Cuenta de IVA](help:user.money.vat.account) · [El registro de facturas](help:user.invoicing.register)

<!-- anchor: user.money.accounting.period-check -->
### ¿Cuadra el periodo?

**Público:** Propietario · Administrador/a de facturación

Antes de que las cifras lleguen a su gestor, ve si un periodo cuadra: lo que los clientes debían al principio, lo que cambió y lo que deben al final.

Lo que usted vende en caja todavía no se comprueba aquí. Junto al resultado, también cuando todo cuadra, usted lee cuántas ventas faltan y su total; el informe del día tiene las cifras para los libros.

**Pasos**

1. Abra [Contabilidad e IVA](app:/money/accounting) y vaya a **¿Cuadra el periodo?**.
2. Pulse las fechas para elegir otro periodo y luego **Comprobar este periodo**. Un negocio grande espera unos segundos.
3. Lea la primera línea, luego la tabla de cada moneda y luego las diferencias. Pulse una línea para abrir su documento.

**Conviene saber**

- Se comprueban cinco partes: **Saldos de clientes**, **Asientos contables**, **Pagos de proveedores de pago**, **Controles permanentes** y **Enviado al contable**. El periodo solo cuadra cuando cuadran las cinco.
- **No comprobado** significa que una parte no se pudo leer. Nunca significa que esté bien. Repita la comprobación o elija un periodo más corto.
- **Conocido y correcto** muestra lo que parece raro y está bien, como un impuesto que pertenece a otro mes.
- **Por aclarar** muestra lo que alguien debe elegir o preguntar, como un proveedor de pago cuyas comisiones aún no tienen elección. No cuenta como diferencia.
- **No registrado** junto a **Enviado al contable** significa que los periodos contables y los sistemas contables están desactivados. Es un ajuste, no un error.
- La comprobación también nombra una factura cuando un periodo cerrado contiene otro importe cobrado que los pagos de esos días. Usted decide: vuelva a abrir el periodo con un motivo y expórtelo de nuevo, o pida a su contable que registre la diferencia en un periodo abierto. De más en el periodo cerrado: clientes al debe, banco al haber. De menos: al revés.
- Un pago cuenta el día en que llegó el dinero, también si lo registra o lo aprueba más tarde, mientras ese mes esté abierto y su declaración de IVA no esté presentada. Si no, se registra el día en que lo introduce o lo aprueba, y su texto en los libros nombra el día en que llegó el dinero.
- Un propietario cierra un periodo en **Periodos contables** con **Cerrar un periodo**, cuando su último día ha terminado en su negocio: un mes se puede cerrar desde el primer día del siguiente. El primer día se abre después del último periodo cerrado, y ayer es el último día que puede elegir.
- La comprobación solo muestra. No corrige nada ni crea asientos.
- Con varias sedes, los asientos y las exportaciones se refieren solo a la sede elegida. Las demás partes se refieren a todo el negocio.

**Véase también:** [Exportaciones contables](help:user.invoicing.accounting-export) · [Transferencias](help:user.invoicing.transfers)

<!-- anchor: user.invoicing.transfers -->
### Transferencias: el vínculo digital con su sistema contable

**Público:** Propietario · Administrador/a de facturación

Lleva sus registros de IVA en otro sistema contable y debe mostrar cómo llegaron allí las cifras, por ejemplo para el Making Tax Digital británico.

**Pasos**

1. Abra [Contabilidad e IVA](app:/money/accounting) y toque **Sistemas contables**.
2. Lea **Transferencias**: cada archivo entregado y cada documento enviado a una conexión en el periodo, cada uno con el SHA-256 de lo transmitido.
3. Entregue el **CSV contable** a su asesor. Su `report.json` cita la lista de Transferencias del año.

**Conviene saber**

- Un vínculo digital es un archivo o un envío por conexión registrado en **Transferencias**. Teclear cifras a mano en el otro sistema no es un vínculo digital.
- El SHA-256 prueba que el archivo que recibió el otro sistema es el que entregó DesKilo.
- Una lista vacía dice «No se entregó ni envió nada en este periodo.»

**Véase también:** [Exportaciones contables](help:user.invoicing.accounting-export) · [Dónde se conservan los registros](help:user.invoicing.records-location)

<!-- anchor: user.invoicing.accounting-maps -->
### Asignar sus registros al sistema contable

**Público:** Propietario · Administrador/a de facturación

Entrega documentos a Pennylane o a Business Central, y el otro sistema necesita saber qué cuenta, qué código de impuesto y qué cliente suyos representan cada uno de sus registros.

**Pasos**

1. Abra [Contabilidad e IVA](app:/money/accounting), toque **Sistemas contables** y luego las correspondencias de la conexión.
2. Toque **Añadir una correspondencia** y elija **Lo que se hace corresponder**: una cuenta, un código de impuesto, un cliente o un artículo.
3. Elija el registro de su propia contabilidad: la **Función en la contabilidad** de su plan de cuentas, el **Tipo de IVA** o el **Miembro, sede o proveedor**.
4. Indique el **Código en el sistema** (o su identificador) que usa el otro sistema y guarde.

**Conviene saber**

- Nunca escribe una clave. La aplicación la deduce del registro elegido: un registro renombrado conserva su asignación.
- Un tipo de IVA conserva su asignación cuando cambia su porcentaje; un documento se entrega con el código del tipo vigente en su fecha.
- Una función solo se ofrece si su plan de cuentas tiene una cuenta detrás.
- Una asignación cuyo registro se desactivó, se eliminó o nunca se encontró aparece con **Dado de baja — vuelva a asignarlo**, **Ya no existe — vuelva a asignarlo** o **Sin vincular a un registro — elija uno**. Se sigue leyendo al entregar documentos; ábrala y elija un registro para asignarla de nuevo.

**Véase también:** [Transferencias: el vínculo digital con su sistema contable](help:user.invoicing.transfers)

<!-- anchor: user.invoicing.chart-of-accounts -->
### La contabilidad

**Público:** Propietario · Administrador/a de facturación

Usted lleva las cuentas en DesKilo, o las lleva su asesor, y quiere los archivos del año con todos los documentos.

**Pasos**

1. Abra [Contabilidad](app:/money/accounting/chart) en **Caja y contabilidad**, o desde su tarjeta de la página **Datos maestros**. La página muestra cuatro pasos con su estado y se abre en el primero pendiente. Con varias sedes, elija la sede en la barra.
2. Responda a **¿Quién lleva su contabilidad?**: **Yo, aquí** o **Mi asesor contable**. El emisor, la moneda y el inicio del año ya están rellenados; **Cambiar** los muestra. **Yo, aquí** añade también las cuentas propuestas.
3. En **Cuentas**, añada una cuenta o toque una para editarla. En **Tipos de asiento**, toque **Cambiar** junto a un tipo, elija la cuenta y el día desde el que vale, y guarde.
4. En **Diarios y exportación**, toque un archivo. Un archivo que no se puede crear dice por qué, con un botón al paso que lo resuelve.

**Conviene saber**

- Las cuentas se aplican desde el inicio del año de su primer documento. Si empiezan más tarde, la página cuenta los documentos omitidos y ofrece aplicarlas desde ese día. Un periodo cerrado nunca cambia.
- Las mercancías y los servicios pueden tener cuentas propias. Cuando **Venta de mercancías** y **Compra de mercancías para reventa** tienen una cuenta, las líneas de factura que venden mercancías y las compras marcadas **Mercancías para reventa** van a ella; sin cuenta, quedan en ingresos y existencias.
- No se escribe ningún diario mientras las cuentas no contengan ningún documento del año: la página dice cuántos faltan.
- Cuando un tipo de asiento usa una cuenta, su código, tipo y asientos no cambian. Una cuenta sin tipo de asiento se puede eliminar.
- Un cambio vale desde su día y no reescribe nada anterior.

<!-- anchor: user.money.accounting.provider-fees -->
### Comisiones de los proveedores de pago

**Público:** Propietario · Administrador/a de facturación

Un proveedor de pago retiene una comisión de cada pago. Usted indica una vez por proveedor cómo tributa esa comisión, y los libros lo siguen.

**Pasos**

1. Abra [Contabilidad](app:/money/accounting/chart) y elija **Comisiones de los proveedores de pago**. Un proveedor sin elección muestra **Pendiente**.
2. Toque el proveedor y elija una de las tres clases. El contrato o la factura del proveedor dice cuál.
3. Compruebe el día en **Vale desde** y guarde. La app propone el primer día con los libros abiertos.

**Conviene saber**

- **Servicio del extranjero, el IVA lo debemos nosotros**: el IVA se suma a la comisión, se debe y se deduce.
- **Con IVA en la factura del proveedor**: el IVA está incluido en la comisión. El gasto es la comisión sin el IVA.
- **Sin IVA**: toda la comisión es gasto.
- Un negocio que no cobra IVA contabiliza cada comisión como gasto sin IVA, elija lo que elija. Cuando el negocio empieza o deja de cobrar IVA, cada comisión sigue la situación de su propio día.
- Hasta que elija, la comisión cuenta como servicio del extranjero, y la comprobación de un periodo indica el proveedor.
- Una elección posterior deja los días anteriores como están. Se rechaza un día dentro o antes de un periodo cerrado. Los meses cerrados o exportados antes de que existiera esta elección conservan sus cifras.
- Las comisiones en otra moneda que la de sus libros no se contabilizan. La comprobación de un periodo indica el proveedor y el importe.

**Véase también:** [¿Cuadra el periodo?](help:user.money.accounting.period-check) · [La contabilidad](help:user.invoicing.chart-of-accounts)

<!-- anchor: user.invoicing.records-location -->
### Dónde se conservan los registros

**Público:** Propietario · Administrador/a de facturación · Operador/a

Algunos países dicen dónde guarda una empresa sus libros, y quiere saber qué indica la app sobre los suyos.

**Pasos**

1. Abra [Contabilidad](app:/money/accounting/chart) y elija **Quién lleva las cuentas**.
2. Lea **Dónde se conservan los registros**, junto a los plazos de conservación.
3. Para una empresa canadiense cuyos registros se guardan fuera de Canadá, introduzca **Autorización de la CRA para conservar los registros fuera de Canadá** en los ajustes del espacio, bajo **Lugar de conservación de los registros**.

**Conviene saber**

- El operador o la operadora de la instalación declara **País donde esta instalación conserva sus datos**, como lo indica el contrato de alojamiento. La app nunca lo adivina. Sin declarar, el mosaico lo dice y no indica ningún lugar.
- Canadá exige los libros en Canadá salvo autorización de la CRA; Alemania exige los libros electrónicos en la UE. El mosaico avisa cuando el país declarado no encaja.
- Un archivo británico, irlandés, canadiense o estadounidense lleva sus tablas con un `tables/README.txt` que describe en inglés cada tabla y columna, y dice dónde se conservan los registros.

**La caja en la contabilidad**

- Un día de caja está en la contabilidad cuando existe su informe del día: un asiento con el efectivo, los cobros con tarjeta, las ventas, su impuesto y una diferencia en el recuento. Una caja sin sesiones no tiene informe del día: sus ventas se contabilizan cuando el día ha terminado. **Un día sin cerrar no está en la contabilidad**; **¿Cuadra el periodo?** lo nombra con su caja.
- Una venta se contabiliza en su propio día, aunque la sesión se cierre después de medianoche. Una corrección, y el dinero devuelto de otra forma que en efectivo desde la caja, son asientos propios del día en que se hicieron.
- **Las cuentas.** La caja necesita hasta tres, y solo cuando un asiento las usa: **Caja**, **Cobros con tarjeta en camino** y **Diferencias de caja**. El plan contable propuesto indica los números en los que coinciden las fuentes de su país. Usted elige la cuenta en Italia y Canadá para las tres, en España y los Países Bajos para las tarjetas, en Bélgica para las diferencias, en Luxemburgo y Portugal para las tarjetas y las diferencias. Una exportación que necesita una cuenta sin elegir la nombra.
- **Los cobros con tarjeta** permanecen en su cuenta hasta que se contabiliza el abono del proveedor.
- **Una factura pagada en la caja** se contabiliza en la caja o en los cobros con tarjeta, no en el banco. DATEV sin libro en la aplicación es la excepción: contabiliza esa factura en el banco.
- **El efectivo que se mete o se saca** va a la cuenta de su motivo de efectivo. Fíjela en **Datos maestros** › **Motivos de efectivo**, en el campo **Cuenta en la contabilidad**, con el día desde el que vale. Sirve cualquier cuenta menos una de ingresos, así que una retirada del titular puede ir al patrimonio neto. Sin cuenta, el dinero espera en la cuenta de dinero en tránsito; un gasto sin cuenta se contabiliza como gasto.
- **El dinero en tránsito** contiene también el dinero llevado al banco, una compra pagada desde la caja con su documento y el efectivo de una venta rechazada. Cada uno sale de ahí cuando se concilia: el dinero llevado al banco con su movimiento en **Banco**, la factura con su pago en **Facturas pagadas desde la caja**. La caja de una sede que emite sus propias facturas registra sus ingresos en el banco y su cajón en los libros de esa sede, mientras que las facturas de los proveedores están en los libros principales: ambos importes quedan entonces como dinero en tránsito, uno en cada libro. **¿Cuadra el periodo?** nombra lo que queda ahí, con su motivo y su importe.
- **En los archivos.** Sage 50 recibe el día como líneas de diario sin código de impuesto; por eso la declaración de IVA de Sage no contiene el impuesto de la caja. El SAF-T de Luxemburgo rechaza un periodo con cobros con tarjeta o una diferencia de caja y dice qué cuenta no tiene lugar en la lista oficial.
- **Por una conexión**, un pago se envía entero o no se envía. Una factura pagada en parte en efectivo y en parte con tarjeta no se envía: la aplicación le indica que la introduzca a mano. Mientras el operador no haya actualizado la parte del servidor de la conexión, los asientos de la caja y los pagos en la caja o a través de un proveedor de pagos esperan: **Transferencias** lo indica en cada uno, y después usted envía de nuevo el período.
- **La declaración de IVA y la declaración francesa de ventas contienen las ventas de la caja**, también las de un día que nadie cerró. La francesa las da por día, por bienes o servicios y por tipo, con el número de recibos, y el dinero cobrado por servicios. Un recibo para una empresa detiene la declaración y se nombra: anule la venta en caja y haga una factura por ella. La declaración del impuesto sobre las ventas de Estados Unidos no contiene nada de la caja, porque un recibo no indica a qué estado ni a qué autoridad fiscal corresponde su impuesto. Su página y el archivo que usted guarda dan el número y la suma de las ventas y correcciones que faltan, o dicen que no se han podido contar. Una empresa que cobra el impuesto sobre las ventas y no aplica IVA encuentra el periodo y la hoja en el menú, en **Declaración de IVA**.

**Véase también:** [Transferencias: el vínculo digital con su sistema contable](help:user.invoicing.transfers)

<!-- anchor: user.invoicing.accounting-state -->
### Detener el trabajo contable nuevo

**Público:** Propietario · Administrador/a de facturación

Quiere que sus conectores contables dejen de aceptar trabajo nuevo, por ejemplo al cambiar de gestor, sin perder lo que ya se envió.

**Pasos**

1. Abra **Sistemas contables** y lea la tarjeta **Nuevo trabajo contable**: indica si los conectores están **Activo**, **En mantenimiento** o **Retirado**.
2. Para pausar, pulse **Detener el trabajo nuevo**. Para admitir trabajo de nuevo, pulse **Reanudar el trabajo nuevo**.
3. El propietario puede pulsar **Retirar los conectores** desde mantenimiento y **Reabrir para mantenimiento** desde retirado. Ambos piden un **Motivo**.

**Conviene saber**

- Mientras no se admita nada nuevo, puede seguir leyendo el historial, revocar una conexión y terminar los envíos ya empezados.
- Retirar se rechaza mientras haya envíos en curso; termínelos o resuélvalos antes.
- La tarjeta solo la ven quienes gestionan los conectores; solo el propietario ve las acciones de retirar y reabrir.
- Sin una decisión propia, la tarjeta sigue el ajuste de los conectores contables.

**Véase también:** [Exportaciones contables](help:user.invoicing.accounting-export)

<!-- anchor: user.invoicing.bi -->
### Análisis de negocio

**Público:** Propietario · Administrador/a de facturación

Observa cómo rinde el espacio.

**Pasos**

1. Abra [Análisis de negocio](app:/bi), o **Informes** en el menú.
2. Elija la **Duración del periodo** (**Semana**, **Mes**, **Trimestre**, **Año**), una comparación y, cuando se ofrezca, una agrupación.
3. Lea los análisis por área, como **Finanzas** (**Facturado**, **Cobrado**) y **Espacios y capacidad**.
4. Guarde una vista en **Vistas**, o pulse **Exportar a PDF**.

<p><img src="images/user-invoicing-bi--week.es.jpg" width="280"></p>

**Análisis mostrados** elige qué análisis muestra la página y en qué orden: marque los que quiera y arrastre el asa de una fila para moverla (las flechas junto a ella hacen lo mismo con el teclado). Su elección se recuerda para usted en este espacio, en cualquier dispositivo, y se abre de nuevo la próxima vez; una dirección que nombra análisis, o una vista que abra, prevalece en esa visita. **Volver al estándar** la borra.

**Conviene saber**

- Solo ve los análisis que tiene permiso para leer.
- Facturado es todo lo que la empresa ha facturado, el mismo importe en cada página. Una factura cuenta en su mes de facturación; una sin mes de facturación, como una factura suelta o la de un pedido, en el mes en que se emitió. Un abono se descuenta en el mes en que se emitió, y la línea bajo la cifra lo nombra; un mes en el que solo se abonó queda por debajo de cero. Una factura anulada y su abono no cuentan.
- Las cifras de meses pasados pueden cambiar con esta regla: antes, algunas páginas dejaban fuera una factura sin mes de facturación.
- Cobrado son los pagos conciliados con facturas. No es un beneficio: en la cifra no entra ningún coste.
- Lo que usted vendió en caja está en una línea propia bajo **Facturado**, con las correcciones descontadas, y lo que la caja cobró, bajo **Cobrado**. Ninguno de los dos se suma a la cifra. Una factura pagada en caja está en **Cobrado** y no en la línea.
- El periodo actual es parcial; sus cifras todavía cambian.
- Debajo de una cifra hay como máximo una línea: la que cambia su significado, por ejemplo que el periodo no ha terminado o que algo no se cuenta.
- **Cómo se cuenta**, al final de la página, abre todo lo demás: primero, una sola vez, lo que las cifras tienen en común, y después las notas propias de cada cifra bajo su nombre. El PDF imprime las notas junto a cada cifra.

**Véase también:** [La pantalla de Facturación](help:user.invoicing.hub)

<!-- anchor: user.invoicing.bi-classes -->
### Las clases en el análisis

**Público:** Propietario · Administrador/a de facturación

Quiere saber si sus clases estaban llenas, qué ingresaron y cuánto tiempo dio clase cada profesor.

**Pasos**

1. Abra [Análisis de negocio](app:/bi) y elija el periodo. **Semana** va de lunes a domingo.
2. En el área de espacio y capacidad, lea **Ocupación de las clases**, **Asistencia**, **No vinieron**, **Cancelaciones tardías** y **Aún en espera al empezar**.
3. En el área de finanzas, lea **Facturado por las clases**, **Cobrado por las clases** y **Valor de las clases**.
4. Toque una cifra, o **Mostrar las filas de detrás**, para ver las clases, documentos, pagos o plazas que la forman. Una fila con flecha abre su clase. Si acordó honorarios con profesores autónomos, **Honorarios de la clase** figura junto al valor de una clase; no se le restan.
5. Elija **Profesor** en **Agrupar por** para comparar profesores.
6. En **Ocupación de las clases**, toque **Horas impartidas por profesor** para ver las horas de cada profesor en el periodo.

<p><img src="images/user-invoicing-bi-classes--rows.es.jpg" width="280"></p>

**Conviene saber**

- **Valor de las clases** es lo que habían costado las plazas usadas. No es un segundo ingreso, y no se le resta ningún coste.
- Un profesor que cobra un porcentaje ve lo que valía la clase.
- Las cifras de pocos clientes no se muestran una por una.
- Las horas van del principio al final de cada clase dada. Una clase con dos profesores cuenta entera para ambos; las citas no se cuentan. Los nombres van en orden alfabético.
- Los importes requieren el derecho de ver las finanzas; los profesores y sus horas, el de ver datos personales.
- Un archivo contiene las cifras del periodo con sus notas: **Exportar a PDF** para la página, y un informe guardado también como **CSV (datos)** o **Libro (XLSX)**. Las filas de detrás de una cifra y las horas por profesor se leen en la página y no están en ningún archivo. Una semana no se puede exportar.

**Véase también:** [Análisis de negocio](help:user.invoicing.bi)

<!-- anchor: user.invoicing.bi-costs -->
### Costes, vencimientos y costes compartidos en el análisis

**Público:** Propietario · Administrador/a de facturación

Quiere el lado de compras del análisis: lo que el espacio gastó, todavía debe y todavía espera pagar, y cómo los costes compartidos recaen en cada recurso.

**Pasos**

1. Abra [Análisis de negocio](app:/bi) y elija los meses.
2. Lea **Gastos de explotación (registrados)**, **Ventas menos gastos de explotación registrados**, **Amortización contable (registrada)** y **Equipamiento adquirido (activado)**.
3. Lea **Pagado (registrado)**, **Pendiente de facturar (contratos)** y **Previsto a pagar (debido + contratos)** para la tesorería.
4. Lea **Costes compartidos por recurso**, y toque **Reglas de reparto** para decir cómo se reparte una categoría de compra entre plantas y despachos.
5. En una regla, elija la **Categoría de compra** (o **Una línea de compra**), los **Pesos (números enteros; vacío o 0: sin parte)**, la **Base (por qué estos pesos)** y **Vigente desde**, y guarde. **Detener la regla** la termina a partir de este mes.

**Conviene saber**

- Una regla puede nombrar una **sede** entera, no solo una planta, una sala, una mesa o un puesto. La parte de la sede va a sus salas a partes iguales, al céntimo; una sala que además tiene su propio peso recibe las dos. Una planta que no nombra ninguna sede cuenta para la sede predeterminada. Para repartir de otro modo el alquiler de un edificio, por ejemplo por superficie, quite la sede de la regla y dé un peso a cada sala.
- Una sede sin ninguna sala conserva su parte. En las líneas detrás de los importes figura bajo la sede, con la regla que la dejó ahí. Las salas de una sede son las del plano de hoy, también para los meses anteriores.
- Las cifras dicen lo que cuentan. **Ventas menos gastos de explotación registrados** no es un beneficio: no incluye amortizaciones ni nóminas, y de las comisiones bancarias solo las que registró. **Pagado (registrado)** son pagos registrados, no un saldo bancario conciliado. Debajo, la tarjeta dice cuánto confirmó el banco: la parte de esos pagos que llevan las líneas bancarias importadas, contada en el mes en que se declaró cada pago, aunque el banco lo haya contabilizado después. Un pago devuelto no está confirmado.
- Como ventas cuentan ahí sus facturas y las ventas en su caja, menos los abonos y las correcciones, todo sin impuestos. Una venta en la caja cuenta el día de su recibo. Una factura pagada en la caja cuenta una vez, como factura. Si un recibo está en otra moneda, o sus líneas no suman su total, la cifra queda vacía y la tarjeta dice por qué. Los artículos que compra son gastos del mes de la compra, no del mes en que los vende.
- **Una estimación dice de dónde sale.** Detrás del ritmo del mes en curso y de la proyección se indica qué ventas contienen: **Calculado solo a partir de las facturas.** o **Calculado a partir de las facturas y las ventas en la caja.** Las tarjetas del resumen lo dicen entre paréntesis. **Facturado** nunca contiene lo que vendió la caja; eso figura debajo, en una línea propia.
- La amortización solo se conoce si los valores contables confirmados por su asesor cubren exactamente los meses elegidos; si no, es desconocida, nunca 0.
- Un coste que ninguna regla reparte queda sin asignar, nunca dividido a partes iguales. El reparto es un análisis: no se factura a ningún miembro ni cambia ningún documento.
- Cada línea de coste se reparte una sola vez: un trimestre es, al céntimo, la suma de sus meses. Una línea de compra que nombra su mesa, su despacho o su planta cuenta allí antes de cualquier regla de categoría; una que solo nombra su sede y que ninguna regla reparte cuenta en la sede. **Líneas detrás de los importes** abre, para cada recurso y cada sede, las líneas de coste que forman su importe, con la regla y la revisión que repartieron cada una.
- Las reglas de reparto requieren **Gestionar tarifas y reglas de facturación**.

**Véase también:** [Análisis de negocio](help:user.invoicing.bi) · [El registro de equipos](help:user.money.purchases.equipment)
