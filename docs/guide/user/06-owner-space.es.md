<!-- anchor: user.space.overview -->
## Su espacio, configurado por usted (Ajustes del espacio)

Este capítulo está dirigido a quienes dirigen un espacio: propietarios, copropietarios y los administradores en quienes confían para los ajustes. Aquí usted dibuja las plantas, decide quién puede entrar y cuándo, elige qué funciones existen, da al espacio su aspecto y sus palabras, y hace una copia de todo.

En este capítulo:
- [Dibuje sus plantas, salas y mesas](help:user.space.editor.levels)
- [Invite a personas con el ID del espacio](help:user.workspace.code)
- [Indique cuándo está abierto el espacio](help:user.workspace.availability.open-weekdays)
- [Active y desactive funciones](help:user.features.processes)
- [Rellene los ajustes del espacio](help:user.workspace.settings.country)
- [Dé al espacio sus colores y sus palabras](help:user.workspace.settings.wording)
- [Decida quién puede hacer qué](help:user.roles.matrix)
- [Ponga en marcha una tableta de pared y credenciales](help:user.kiosk.mode)
- [Mantenga una biblioteca de documentos](help:user.documents.add)
- [Exporte e importe el espacio](help:user.workspace.export.space-xml)

> **Consejo** La mayoría de las pantallas de este capítulo están en el menú, bajo **Espacio**, **Disponibilidad**, **Funciones** y **Roles**. Cada entrada solo aparece a quien tiene el permiso necesario, y algunas solo mientras su función está activada. Un administrador solo ve estas pantallas si el propietario le ha dado el permiso en la matriz de roles.

<!-- anchor: user.space.editor.levels -->
### Editor del espacio: añadir, renombrar y eliminar plantas

**Público:** Propietario · Administrador/a

Usted quiere dar al edificio sus plantas, en el orden que la gente espera. El **Editor del espacio** enumera todas las plantas del espacio.

<p><img src="images/user-space-editor-levels.es.jpg" width="280"></p>

**Pasos**

1. Abra [Editor del espacio](app:/editor), o toque **Editar espacio** en la pantalla Reservar.
2. Toque **Añadir planta**, escriba el nombre y toque **Guardar**.
3. Arrastre el tirador a la izquierda de una planta para cambiar el orden.
4. Toque los tres puntos (**Acciones de la planta**) para **Cambiar nombre…** o **Eliminar** una planta.
5. Toque una planta para dibujar en ella.

**Conviene saber**

- Eliminar una planta borra todas las oficinas, mesas y asientos que contiene. La confirmación indica qué ocurre con las reservas que apuntan a ellos.
- La línea bajo cada planta le dice si es **Reservable por completo** o **No reservable por completo**.
- Sin ninguna planta, el editor dice **Aún no hay plantas. Añada la primera planta de su espacio.**

**Véase también:** [Reservar una planta entera](help:user.space.editor.level-booking) · [Dibujar salas, mesas y asientos](help:user.space.editor.rooms)

<!-- anchor: user.space.editor.level-booking -->
### Permitir reservar una planta entera

**Público:** Propietario · Administrador/a

Usted quiere que un equipo pueda ocupar una planta completa durante un día.

<p><img src="images/user-space-editor-level-booking.es.jpg" width="280"></p>

**Pasos**

1. En el [Editor del espacio](app:/editor), toque el botón de capas en la fila de la planta.
2. Active **Reservable por completo**.
3. Escriba el **Precio por media jornada**.
4. Toque **Guardar**.

**Conviene saber**

- El botón de capas aparece relleno cuando la planta es reservable por completo.
- Reservar una planta, oficina o mesa entera exige además la función **Reservas de mesa, oficina y planta**. Cada miembro necesita el derecho de reservar plantas; los administradores lo tienen automáticamente. Véase [Un interruptor de función](help:user.features.switch). Mientras la función está desactivada, el interruptor lo dice, con **Activar** para quien puede activar funciones.

**Véase también:** [Propiedades de oficinas y mesas](help:user.space.editor.office)

<!-- anchor: user.space.editor.rooms -->
### Dibujar salas, mesas y asientos

**Público:** Propietario · Administrador/a

Usted quiere que el plano en pantalla se parezca a la planta real. Todo está dentro de una sala: dibuja una sala, coloca mesas en ella y después asientos en las mesas.

<p><img src="images/user-space-editor-rooms.es.jpg" width="280"></p>

**Pasos**

1. Abra una planta desde el [Editor del espacio](app:/editor). Una planta vacía ofrece **Dibujar la primera sala**.
2. Toque **Oficina** y arrastre sobre la cuadrícula para dibujar una sala.
3. Toque **Mesa** y arrastre dentro de la sala para dibujar una mesa.
4. Toque **Asiento** y después toque una mesa para añadirle un asiento.
5. Toque **Imagen** y después toque el lugar donde debe ir una ilustración.
6. Toque un elemento para seleccionarlo. La barra inferior ofrece **Duplicar**, **Propiedades** y **Eliminar**.

**Conviene saber**

- Si toca de nuevo la herramienta activada, la suelta, y el lienzo vuelve a seleccionar.
- La app rechaza una forma que **Se superpone con un elemento existente.** o que **Debe estar completamente dentro de una oficina.** Los asientos solo pueden colocarse en una mesa, y una mesa llena dice **No queda sitio en esta mesa.**
- El botón de imagen, arriba a la derecha, define, sustituye o quita la **Imagen de fondo** de la planta, por ejemplo un escaneo del plano real.
- Eliminar una sala se lleva consigo sus mesas y asientos.

**Véase también:** [Propiedades del asiento](help:user.space.editor.seat) · [Transparencia de mesas](help:user.workspace.settings.desk-transparency)

<!-- anchor: user.space.editor.office -->
### Dar nombre y precio a una oficina o una mesa

**Público:** Propietario · Administrador/a

Usted quiere que una sala o una mesa tenga su propio nombre y que se pueda reservar de una sola vez.

<p><img src="images/user-space-editor-office.es.jpg" width="280"></p>

**Pasos**

1. Seleccione la oficina o la mesa en la planta y toque **Propiedades**.
2. Cambie **Nombre de la oficina** (o **Nombre de la mesa**).
3. Active **Reservable en su totalidad** si alguien puede reservarla entera, con todo lo que contiene.
4. Escriba el **Precio por media jornada** que aparece.
5. Toque **Guardar**.

**Conviene saber**

- El campo del precio solo aparece mientras el interruptor está activado.
- Una sala reservable en su totalidad solo puede reservarse mientras no haya nada reservado dentro de ella.

**Véase también:** [Reservar una planta entera](help:user.space.editor.level-booking) · [Propiedades del asiento](help:user.space.editor.seat)

<!-- anchor: user.space.rental -->
### Alquilar un espacio

**Público:** Propietario · Administrador/a de facturación

Alquila una planta, una oficina, una mesa o un puesto de su empresa a una sociedad que no es miembro, por un número de horas, medias jornadas, días, semanas, meses o años, o por un tiempo libre, y quiere reservarlo y cobrarlo en un solo paso.

**Pasos**

1. Active **Alquiler de espacios** (con **Clientes facturados**) en la página de funciones.
2. Abra [Espacios y alquileres](app:/money/space-rental), en **Ventas y cobros** o desde la tarjeta **Tarifas de alquiler** en la página **Datos maestros**, y toque el espacio en **Espacios y tarifas**. **Añadir un precio** para cada línea de su tarifa: una **Unidad**, el tramo que cubre (**Desde**, **Hasta**; un **Hasta** vacío no tiene fin), **Por unidad** o **En total**, y su **Precio**. Por ejemplo: día 1–4 a 120 € cada uno, día desde 5 a 100 € cada uno, semana desde 1 a 450 € cada una.
3. En la misma página, toque **Alquilar**; o en el plano, toque el espacio y luego **Alquilar**. Ambos abren el mismo formulario.
4. Elija el **Cliente**, o toque **Nuevo cliente** para añadir uno, y el **Espacio de alquiler**: un espacio, una planta o una sede completa. La lista muestra lo que tiene tarifa; **Mostrar los espacios sin tarifa** muestra el resto.
5. Elija el **Día**, **Desde** y **Hasta**; o en **Duración** una unidad y cuántas, por ejemplo 1 mes. El formulario muestra el horario y el precio con su IVA, por ejemplo «2 × hora · 24,00 € = 48,00 € IVA 20 % incluido (neto 40,00 €)».
6. Para alquilar el espacio de nuevo cada semana o cada mes, elija **Semanalmente** o **Cada mes** en **Se repite**, y el **Último día**. El formulario nombra las fechas ocupadas, por ejemplo «3 de 24 fechas están ocupadas: …», y muestra el precio de las demás en conjunto.
7. Toque **Alquilar**. Con **Alquilar y facturar**, el espacio se alquila del mismo modo y se abre una factura nueva para este cliente con el alquiler.

**Conviene saber**

- Una mesa, una oficina o un puesto sin precios propios no se cobra según los de su espacio superior, salvo que active **Usar los precios de …** en su tarifa.
- Una duración se cobra en su unidad, por la línea cuyo tramo contiene el número; un alquiler hasta una hora concreta, al total más bajo de las líneas del espacio.
- Los tramos de una misma unidad no se solapan; la tarifa lo dice antes de guardar.
- El alquiler es una reserva del espacio para el cliente: nadie más lo reserva entonces (una planta alquilada ocupa todo lo que contiene), y una clase que se da en él rechaza ese horario.
- Se cobra en la cuenta del cliente; cancelar la reserva retira el cargo. Si el alquiler ya está en una factura, esa factura queda como está: la pregunta antes de cancelar la nombra, y **Abonar la factura** abre un abono solo para este alquiler. Un espacio sin tarifa para esa duración no se puede alquilar: la tarea lo dice, y **Fijar la tarifa** abre sus tarifas de alquiler.
- Un miembro también puede alquilar: elíjalo en **Cliente**, donde los miembros están después de los clientes, y nadie se registra dos veces. Quien alquila ve la reserva, y solo usted la cambia o la cancela.
- Un espacio en una planta que usted alquila a otra persona solo se alquila a un cliente cuando su contrato lo dice, con **Alquilar a clientes**. Si no, la tarea lo dice, y quien puede gestionar las salas alquiladas sigue con **Abrir las salas alquiladas**. Cuando no hay un contrato activo registrado, la tarea lo dice; quien puede gestionar las salas alquiladas sigue con **Registrar el contrato**, o con **La planta es nuestra** para marcar la planta como suya, lo que permite alquilar el espacio.
- Un alquiler repetido tiene como máximo 60 fechas. Cada una conserva su hora y es una reserva con su propio cargo: cancelar una deja las demás. Un mes sin ese día toma su último día.
- Solo se omiten las fechas ocupadas. Si una fecha se rechaza por otro motivo, por ejemplo porque falta una tarifa, no se reserva ninguna y el formulario la nombra. Una sede completa no se repite.
- Con **Alquilar y facturar**, la factura de un alquiler repetido toma las fechas del mes de la primera. Las fechas posteriores esperan: cuando llega su día, el cliente está en **Pendiente**, en [Facturación](app:/invoices).
- **Próximos alquileres** muestra los espacios alquilados a partir de ahora; toque uno para cancelarlo. Para otra hora u otro espacio, cancélelo y alquile de nuevo el espacio. **Tomamos en alquiler**, en la misma página, reúne lo que usted alquila a otros: el contrato del local y las plantas alquiladas.

<!-- anchor: user.space.place-page -->
### Todo sobre un lugar

**Público:** Todos

Quiere saber para qué se usa una sala, un cuarto, un despacho, una mesa, una sala de reuniones, una planta o una sede entera, y qué es lo próximo que ocurre allí.

**Pasos**

1. En el plano, toque el lugar y después **Todo sobre este lugar**. El mismo camino está junto a una sala de clases, una ubicación de existencias, un lugar de un contrato de arrendamiento y una sede.
2. Arriba aparecen la sede, la planta y la sala donde está; toque una para abrir su página.
3. **Para qué se usa** tiene una línea por cada uso, en pocas palabras: **Reservas**, **Clases**, **Alquilado a clientes**, **Mercancías guardadas aquí**, **Caja**, **Contrato de arrendamiento** y **Parte de los gastos**. Toque una línea para abrir la página correspondiente.
4. **Lo próximo aquí** nombra las próximas reservas y clases de las dos semanas siguientes.
5. En **Usarlo también para otra cosa**, elija por ejemplo **Dar clases aquí** o **Guardar mercancías aquí**. El formulario se abre con este lugar ya puesto.

**Conviene saber**

- Solo ve las líneas cuya página puede abrir usted. Que falte una línea no significa que el lugar no se use para eso.
- Lo que está dentro del lugar también cuenta. Lo que vale para toda la planta o toda la sede se dice con su nombre, por ejemplo un contrato «(para Planta baja)».
- La página tiene su propia dirección: puede copiarla o guardarla en favoritos. Quien la abre ve lo que puede ver.
- Un asiento suelto y una plaza de aparcamiento no tienen página propia; tóquelos en el plano.

<!-- anchor: user.space.site-figures -->
### Las sedes una junto a otra

**Público:** Propietario · Administrador/a

Su negocio tiene más de una sede y quiere ver qué ingresó y costó cada una y cómo se usó.

**Pasos**

1. Abra **Informes** y luego **Sedes una junto a otra**. La página de una sede también lleva allí, con **Comparar las sedes**.
2. Elija mes, trimestre o año y avance o retroceda con las flechas. La página empieza con el mes en curso.
3. Cada sede tiene una fila, o una tarjeta en el teléfono: **Reservas**, **Alquileres**, **Clases**, **Costes**, **Horas usadas** y **Existencias hoy**.
4. Mire **Sin sede**: estos importes no indican ninguna sede. Debajo, la página dice por qué y, donde usted puede hacer algo, abre el formulario que los sitúa.
5. **Total** es la cifra de todo el negocio.

**Conviene saber**

- Las reservas van sin impuestos; los alquileres y las clases, con impuestos. Por eso la página no suma cifras de distinta clase ni muestra un beneficio. Dos monedas quedan separadas.
- Las existencias son las de hoy, sea cual sea el periodo elegido.
- Solo ve las cifras que también puede abrir para todo el negocio. Una que falta no se nombra.
- Una planta que cambió de sede cuenta en cada sede los días que estuvo allí. Una sede eliminada sigue, marcada como eliminada, en los periodos en que tuvo algo.

<!-- anchor: user.space.editor.seat -->
### Configurar un asiento

**Público:** Propietario · Administrador/a

Usted quiere que un asiento indique hacia dónde mira la silla, qué incluye y cuándo está fuera de servicio.

<p><img src="images/user-space-editor-seat.es.jpg" width="280"></p>

**Pasos**

1. Seleccione el asiento en la planta y toque **Propiedades**.
2. Cambie **Nombre del asiento**.
3. Elija la **Dirección de asiento**: la flecha muestra hacia dónde mira la silla en el plano.
4. Elija un **Tipo de silla**.
5. Toque los **Accesorios** que pertenecen a este asiento. Un precio junto a uno es un suplemento por media jornada.
6. Si el asiento lleva una etiqueta, escriba su número en **Etiqueta NFC/RFID**, o use **Leer una etiqueta ahora**. El campo de la etiqueta aparece cuando la función **Etiquetas NFC/RFID de las sillas** está activada, y la lectura requiere un dispositivo capaz de leer etiquetas.
7. Active **Bloqueado (mantenimiento)** para dejar el asiento fuera de servicio y toque **Guardar**.

**Conviene saber**

- Un número de etiqueta solo puede pertenecer a una silla: **Esta etiqueta ya está vinculada a otra silla.**
- Si aún no hay ningún accesorio, la hoja ofrece **Aún no hay equipamiento — configúrelo**.

**Véase también:** [Registro con credencial NFC](help:user.badges.nfc)

<!-- anchor: user.workspace.code -->
### El ID del espacio

**Público:** Propietario · Administrador/a

Usted quiere que la gente encuentre su espacio y pida unirse. La pantalla **ID del espacio y QR** muestra la invitación de miembro: un código QR y el ID que hay detrás.

<p><img src="images/user-workspace-code.es.jpg" width="280"></p>

**Pasos**

1. Abra [ID del espacio y QR](app:/workspace-code). Se muestra la pestaña **Invitación de miembro**.
2. Toque **Copiar ID** para pegar el ID donde quiera, o **Compartir como PNG** para imprimir o publicar el código QR.
3. Para elegir un ID fácil de recordar, abra el menú de la página, elija **Cambiar el ID del espacio** y confirme: los códigos QR impresos y los mensajes con el ID antiguo dejan de funcionar. Después escriba de 4 a 20 letras o dígitos y toque **Guardar**.

**Conviene saber**

- El ID es único en todo DesKilo. Si ya está en uso, o no tiene de 4 a 20 letras o dígitos, la app dice **ID rechazado**.
- Quien escanea el código o escribe el ID pide unirse como miembro. Nadie entra sin aprobación.
- Cuando cambia el ID, el anterior deja de funcionar. Vuelva a imprimir el código QR.
- La pestaña **Invitación de administrador/a** es para propietarios y copropietarios.

**Véase también:** [Invitación de administrador/a](help:user.workspace.code.admin) · [Invitar a alguien](help:user.workspace.code.invite)

<!-- anchor: user.workspace.code.admin -->
### Invitar a un administrador

**Público:** Propietario

Usted quiere incorporar a una persona que le ayude a dirigir el espacio. La pestaña **Invitación de administrador/a** le da un código para una sola persona.

<p><img src="images/user-workspace-code-admin.es.jpg" width="280"></p>

**Pasos**

1. Abra [ID del espacio y QR](app:/workspace-code) y toque **Invitación de administrador/a**.
2. Entregue el código, o su QR, a la persona a quien va destinado.
3. Para el siguiente administrador, toque **Nuevo código de administrador/a**.

**Conviene saber**

- El código admite a una persona como administrador y después caduca.
- No existe una invitación de propietario. Solo un propietario puede conceder la propiedad, en **Miembros y planes**.

**Véase también:** [El ID del espacio](help:user.workspace.code) · [La matriz de roles](help:user.roles.matrix)

<!-- anchor: user.workspace.code.invite -->
### Invitar a alguien con un mensaje

**Público:** Propietario · Administrador/a

Usted quiere enviar una invitación amable y ya redactada en lugar de un código a secas.

<p><img src="images/user-workspace-code-invite.es.jpg" width="280"></p>

**Pasos**

1. En [ID del espacio y QR](app:/workspace-code), toque **Invitar a alguien**.
2. Rellene **Nombre (opcional)**, **Apellido (opcional)** y, si quiere, el número de teléfono.
3. En **Roles al llegar**, toque cualquier rol que esta persona deba recibir al unirse.
4. Elija el **Idioma del mensaje**.
5. Envíelo con **WhatsApp**, **SMS** o **Compartir…**. El código y el mensaje permanecen en la ventana, cada uno con un botón para copiar, hasta que la cierre; **Crear el código sin enviarlo** los muestra sin enviar nada.

**Conviene saber**

- El mensaje explica los pasos: descargar, crear una cuenta, unirse. Está escrito en el idioma que elija y parte del definido como [Idioma del espacio](help:user.workspace.settings.language).
- Cada mensaje lleva su propio código personal. Puede escribir su propio texto en [Mensaje de invitación](help:user.workspace.settings.invitation-message).

**Véase también:** [El ID del espacio](help:user.workspace.code)

<!-- anchor: user.workspace.availability.open-weekdays -->
### Días de apertura

**Público:** Propietario · Administrador/a con el permiso

Usted quiere que el espacio esté abierto solo los días en que trabaja. La pantalla **Disponibilidad** empieza con los días de la semana.

<p><img src="images/user-workspace-availability--open-weekdays.es.jpg" width="280"></p>

**Pasos**

1. Abra [Disponibilidad](app:/availability).
2. En **Días de apertura**, toque un día para abrirlo o cerrarlo.

**Conviene saber**

- Al menos un día de la semana debe quedar abierto.
- Se rechaza una reserva que toque un día de la semana cerrado, y el plano dibuja ese día como cerrado.

**Véase también:** [Días de cierre](help:user.workspace.availability.closure-days) · [Granularidad](help:user.workspace.availability.granularity)

<!-- anchor: user.workspace.availability.granularity -->
### Granularidad

**Público:** Propietario · Administrador/a con el permiso

Usted quiere que las reservas sigan un ritmo adecuado a su espacio: medios días, días completos o la hora que se quiera.

<p><img src="images/user-workspace-availability--granularity.es.jpg" width="280"></p>

**Pasos**

1. Abra [Disponibilidad](app:/availability).
2. En **Granularidad de las reservas**, elija la forma de una reserva.

**Conviene saber**

- Las opciones son **Franja horaria libre**, **Franjas de 5 minutos**, **Franjas de 15 minutos**, **Franjas de 30 minutos**, **Franjas de 1 hora**, **Medios días (mañana y tarde)**, **Solo días completos** y **Horas reales (de–a exacto, medias/jornadas como atajos)**. **Horas reales** aparece cuando la función **Horario laboral** está activada.
- El plano, la hoja de reserva, un código escaneado y el quiosco ofrecen solo lo que permite la granularidad.

**Véase también:** [Horario de trabajo](help:user.workspace.availability.working-hours)

<!-- anchor: user.workspace.availability.working-hours -->
### Horario de trabajo

**Público:** Propietario · Administrador/a con el permiso

Usted quiere que una mañana, una tarde y un día signifiquen lo mismo en todas partes.

<p><img src="images/user-workspace-availability--working-hours.es.jpg" width="280"></p>

**Pasos**

1. Abra [Disponibilidad](app:/availability).
2. En **Horario de trabajo**, toque **Inicio de la jornada**, **Límite de media jornada** y **Fin de la jornada** y fije cada hora.
3. Con la granularidad de horas reales, fije también **Horas facturadas como media jornada** y **Horas facturadas como jornada completa**.

**Conviene saber**

- Las ventanas de media jornada y de jornada completa en las reservas, el registro de llegada y la facturación siguen este horario.
- La pequeña etiqueta bajo el título dice si el horario es el predeterminado del producto, viene de una plantilla o es suyo. **Volver a la plantilla** y **Volver al valor predeterminado** lo recuperan.
- La jornada debe seguir un orden: inicio, después el límite de media jornada y después el fin.
- Esta sección forma parte de la función **Horario de trabajo**.

**Véase también:** [Fuera del horario de apertura](help:user.workspace.availability.outside-hours)

<!-- anchor: user.workspace.availability.closure-days -->
### Días de cierre

**Público:** Propietario · Administrador/a con el permiso

Usted quiere cerrar el espacio por una fiesta, una semana de agosto o un día para el fontanero, sin que nadie pueda reservar.

<p><img src="images/user-workspace-availability--closure-days.es.jpg" width="280"></p>

**Pasos**

1. Abra [Disponibilidad](app:/availability) y vaya a **Días de cierre**.
2. Toque **Añadir día de cierre**, elija la fecha y, si quiere, un **Motivo (opcional)**.
3. Para quitar uno, toque la papelera que hay a su lado.

**Conviene saber**

- Se rechaza una reserva en un día de cierre y se muestra el motivo.
- Los días que ya están facturados no pueden convertirse en días de cierre con el generador de días festivos.

**Véase también:** [Días festivos](help:user.workspace.availability.public-holidays)

<!-- anchor: user.workspace.availability.public-holidays -->
### Días festivos

**Público:** Propietario · Administrador/a con el permiso

Usted quiere todos los días festivos de un año como días de cierre de una sola vez.

**Pasos**

1. En [Disponibilidad](app:/availability), bajo **Días de cierre**, toque **Añadir días festivos**.
2. Use las flechas para elegir el año. La hoja enumera las fechas que se convertirían en días de cierre.
3. Toque el botón de abajo para crearlos.
4. ¿Prefiere una lista de datos abiertos? Toque **Importar días festivos (datos abiertos)**, elija la región y confirme.

**Conviene saber**

- No se crea nada antes de que confirme, y los días que ya existen aparecen marcados.
- Los meses que ya están facturados se omiten.
- Estas entradas aparecen cuando la función **Días festivos** está activada. **Importar días festivos (datos abiertos)** requiere además la función **Importar días festivos**.
- Volver a importar el mismo año y la misma región muestra primero lo que cambió la fuente de datos abiertos: días renombrados, días que ya no indica (se quedan hasta que los quite) y fechas indicadas dos veces. Sus propios días de cierre nunca se sobrescriben, y los días nuevos empiezan sin marcar para que un festivo en el que abre siga abierto. Cada día importado muestra su fuente, año, región y última confirmación.

**Véase también:** [Días de cierre](help:user.workspace.availability.closure-days)

<!-- anchor: user.workspace.availability.policies -->
### Políticas de reserva

**Público:** Propietario · Administrador/a con el permiso

Usted quiere flexibilizar o endurecer las reglas de reserva. Lo que fije aquí vale para todas las formas de reservar: la app, un código escaneado y el quiosco.

<p><img src="images/user-workspace-availability--policies.es.jpg" width="280"></p>

**Pasos**

1. Abra [Disponibilidad](app:/availability) y vaya a **Políticas de reserva**.
2. Active o desactive las políticas que quiera.
3. En **Fuera del horario de apertura** y **Límites de reserva**, fije el resto.

**Conviene saber**

- Los dos interruptores están desactivados por defecto.
- Esta sección forma parte de la función **Políticas de reserva**.
- La línea **Lo que el plano distingue**, debajo, explica los estados que los miembros ven en el plano.

**Véase también:** [Permitir reservas pasadas](help:user.workspace.availability.allow-past) · [Los administradores pueden hacer el check-out de los miembros](help:user.workspace.availability.admin-checkout) · [Límites de reserva](help:user.workspace.availability.limits)

<!-- anchor: user.workspace.availability.allow-past -->
### Permitir reservas pasadas

**Público:** Propietario · Administrador/a con el permiso

Usted quiere que los miembros puedan registrar una reserva a posteriori, en un espacio que anota la asistencia más tarde.

**Pasos**

1. En [Disponibilidad](app:/availability), bajo **Políticas de reserva**, active **Permitir reservas pasadas**.

**Conviene saber**

- Desactivada, se rechaza una reserva que ya terminó en un día anterior.
- Reservar una franja anterior el mismo día siempre está permitido.

**Véase también:** [Políticas de reserva](help:user.workspace.availability.policies)

<!-- anchor: user.workspace.availability.admin-checkout -->
### Los administradores pueden hacer el check-out

**Público:** Propietario · Administrador/a con el permiso

Usted quiere que el personal cierre la sala por la tarde y ponga fin a los registros de llegada que la gente olvidó.

**Pasos**

1. En [Disponibilidad](app:/availability), bajo **Políticas de reserva**, active **Los administradores pueden hacer el check-out de los miembros**.

**Conviene saber**

- Desactivada, el check-out es estrictamente personal.
- Activada, un administrador puede poner fin al registro de llegada en curso de un miembro.

**Véase también:** [Políticas de reserva](help:user.workspace.availability.policies)

<!-- anchor: user.workspace.availability.outside-hours -->
### Fuera del horario de apertura

**Público:** Propietario · Administrador/a con el permiso

Usted quiere decir qué ocurre cuando alguien llega temprano o se queda hasta tarde. Una sola respuesta vale para todas las granularidades.

<p><img src="images/user-workspace-availability--outside-hours.es.jpg" width="280"></p>

**Pasos**

1. En [Disponibilidad](app:/availability), busque **Fuera del horario de apertura**.
2. Elija **Desactivado**, **Solo espontáneo**, **Libre** o **De pago**.

**Conviene saber**

- **Desactivado**: nada fuera del horario, ni reserva anticipada ni llegada sin reserva.
- **Solo espontáneo**: los registros de llegada sin reserva siguen siendo posibles, horas extra de la tarde incluidas, pero se rechaza reservar con antelación fuera del horario.
- **Libre**: permitido, nunca se cuenta ni se cobra.
- **De pago**: permitido y contado como un uso normal, salvo un día en que el miembro ya tenga una reserva ordinaria.
- Una reserva que toque el horario de trabajo es una reserva ordinaria.

**Véase también:** [Horario de trabajo](help:user.workspace.availability.working-hours)

<!-- anchor: user.workspace.availability.limits -->
### Límites de reserva

**Público:** Propietario · Administrador/a con el permiso

Usted quiere decir con cuánta antelación se puede reservar, cuán corta o larga puede ser una reserva y cuántas puede tener cada persona a la vez.

<p><img src="images/user-workspace-availability--limits.es.jpg" width="280"></p>

**Pasos**

1. En [Disponibilidad](app:/availability), busque **Reservas simultáneas por miembro** y use los botones de menos y más.
2. En **Límites de reserva**, fije el **Horizonte de reserva**, la **Serie más larga**, la **Duración mínima** y la **Duración máxima**.

**Conviene saber**

- **Serie más larga** es cuántos días después de su primera reserva puede durar una reserva periódica (180 días salvo que lo cambie). Un final posterior se rechaza.
- **Reservas simultáneas por miembro** es cuántas reservas superpuestas puede tener un miembro. Con 1 solo tiene un lugar a la vez.
- Una reserva termina el día en que empieza, de modo que un día completo es lo más largo que puede ser.
- El mínimo no puede superar el máximo; de lo contrario no se aceptaría ninguna reserva. La pantalla se lo advierte.
- Cada rechazo nombra el límite y su valor.

**Véase también:** [Políticas de reserva](help:user.workspace.availability.policies)

<!-- anchor: user.features.processes -->
### Activar o desactivar procesos enteros

**Público:** Propietario · Copropietario

Usted quiere una vista de conjunto de lo que puede hacer el espacio y activar un área entera de una vez. La pantalla **Funciones** se abre con una tarjeta por cada proceso de negocio.

<p><img src="images/user-features-processes.es.jpg" width="280"></p>

**Pasos**

1. Abra [Funciones](app:/features). Se muestra la vista **Procesos**.
2. Lea cada tarjeta: su estado, cuántos subprocesos están activos y cuántas funciones están activadas.
3. Abra una tarjeta y toque **Activar** o **Desactivar** para el proceso entero o un subproceso.
4. Lea la vista previa y confirme.

**Conviene saber**

- Una tarjeta está **Activa** cuando todas sus funciones funcionan, **Parcial** cuando algunas lo hacen, **Disponible** cuando aún no hay ninguna activada y **Requiere atención** cuando una función está activada pero espera un requisito que está desactivado.
- Los filtros **Todos**, **Activo**, **Disponible** y **Requiere atención** acotan las tarjetas, y **Buscar procesos y funciones** llega a todo.
- La vista previa enumera lo que se activa, lo que es **También necesarias** de otro proceso y lo que ya está activado. Desactivar algo que otras funciones necesitan se rechaza hasta que usted elija qué ocurre con ellas.

**Véase también:** [Un interruptor de función](help:user.features.switch)

<!-- anchor: user.features.switch -->
### Un interruptor de función

**Público:** Propietario · Copropietario

Usted quiere activar o desactivar una sola función.

<p><img src="images/user-features-switches.es.jpg" width="280"></p>

**Pasos**

1. Abra [Funciones](app:/features) y toque **Interruptores**.
2. Encuentre la función con **Buscar funciones**, o acote la lista con **Modificadas** o **Madurez**.
3. Accione su interruptor.

**Conviene saber**

- Active una función y aparece cada parte de ella: la pestaña, el botón, el enlace. Desactívela y no queda ninguna, ni siquiera un enlace guardado.
- Una función que necesita otra queda bajo ella con **Requiere** y dice **Esperando a la función de arriba: actívela y esta vuelve a funcionar.** mientras la principal está desactivada. Su propia elección se conserva.
- Activar una función también puede activar lo que necesita, aunque esté en otro lugar de la lista. Una sola pregunta lo nombra todo antes, y un sí lo activa.
- Si una función con la que trabaja necesita otra que se desactivó, una línea de esta página propone activarla o desactivar también la función. Hasta que elija, todo funciona como antes.
- Una función en **Alfa** le pide confirmar primero: puede cambiar y tiene límites conocidos. Una función **Beta** lleva una pequeña marca y se activa enseguida.
- Para activar varias de una vez, pulse **Activar juntas**, márquelas y pulse **Activar**. Todas se activan en un paso, con lo que necesitan, o ninguna.
- Lo que ya está hecho se queda hecho. Una factura emitida mientras una función estaba activada conserva lo que dice.

**Véase también:** [Activar o desactivar procesos enteros](help:user.features.processes)

<!-- anchor: user.workspace.settings.business-kind -->
### ¿Qué tipo de negocio es?

**Público:** Propietario · Administrador/a con el permiso

Lleva un estudio, una consulta o un salón en lugar de un espacio de coworking y quiere que la aplicación se adapte. La guía de configuración lo pregunta en su primer paso; aquí puede cambiarlo más tarde.

<p><img src="images/user-workspace-settings--business-kind.es.jpg" width="280"></p>

**Pasos**

1. Abra [Espacio](app:/workspace-settings?section=business), sección **Negocio**.
2. Toque **¿Qué tipo de negocio es?**, elija un tipo y, si el negocio es varias cosas, marque otros tipos debajo (opcional).
3. Lea las listas **Se activa** y **Se desactiva**, desmarque lo que no quiera y pulse **Usar esto**. Si el negocio da clases o citas, la ficha pregunta también [¿Qué actividades ofrece?](help:setup.kind.activities)

**Conviene saber**

- Cada tipo obtiene lo que necesita su primer día: servicios con categorías y precios, **Clientes facturados**, facturas del mes y **Facturas independientes**, **Facturas rectificativas**, **Gestión del IVA**, **Compras** y **Suministros desde gastos**. **Estudio**, **Consulta**, **Salón** y **Empresa de servicios** obtienen además pago en línea, mensajes y una página pública.
- Con **Clases y citas**, los miembros reservan las clases del horario ([Clases](help:user.sessions.booking)) y, con **Citas**, una hora libre ([Citas](help:user.sessions.appointments)); también puede reservar para un cliente ([Reservar para un cliente](help:user.sessions.book-for-client)). Con **Bonos de sesiones**, vende bonos, pruebas y sesiones sueltas con su factura ([Bonos y membresías](help:user.sessions.products)).
- Un tipo sin plazas desactiva todo lo relativo a plazas — asientos, plano, quiosco, salas. Lo que se queda figura en **Sigue activado**.
- Nada cambia hasta **Guardar**; **Cancelar** lo deja todo como está. Elegir un tipo más tarde vuelve a proponer y nunca cambia nada en silencio.
- Una función aún no estable solo se activa si la marca; si no, actívela más tarde en **Funciones**.
- El coworking propone sus plazas, y desactivar las plazas no borra nada: vuelva a activarlas y el plano y las reservas regresan.

- **Autónomo** es para una persona que vende servicios a clientes: mantiene los lugares desactivados y activa la facturación, los clientes de facturación, los presupuestos y las compras, nunca un proveedor, mensajes ni una página pública.
- **Tienda** es para un negocio que compra, guarda en stock y vende mercancías. Mantiene los lugares desactivados y propone el stock (recepción, salida, lotes por fecha, puntos de reposición), los servicios como catálogo, las compras y los pedidos. También elige el **tipo de tienda** — comestibles, panadería, carnicería, floristería, tienda de barrio, venta al por mayor u otra tienda: cambia las palabras y los ejemplos, nunca lo que hace la aplicación. Si vende al peso, active **Las mercancías se venden al peso** en los ajustes del stock: un artículo nuevo se propone entonces en kilogramos. La caja (**Tickets de caja**, **Sesiones de caja y cierre del día**) se propone a cada tienda y se activa en Francia, Alemania, España y el Reino Unido, los países donde la aplicación tiene una caja; las etiquetas RFID se ofrecen, nunca se proponen.
- **Asociación** es para un club, una asociación o una cooperativa. Mantiene los lugares desactivados y propone una cuota por socio, las facturas, las compras, los mensajes, los documentos y los eventos. Un gasto o un pago espera una decisión; quien está solo decide solo.
- Me nombra el tipo que cada uno de sus negocios eligió, junto a su país y su moneda.
- La misma sección tiene la línea **Icono de la empresa**, una imagen o unas letras que acompañan a su nombre: véase [Icono de la empresa](help:user.workspace.settings.branding).

**Véase también:** [Funciones](help:user.features.processes)

<!-- anchor: user.workspace.settings.country -->
### País

**Público:** Propietario · Administrador/a con el permiso

Usted quiere que el espacio sepa dónde está establecido. **Espacio** muestra la lista de sus secciones: en un ordenador, la lista queda junto a la sección que está leyendo; en un teléfono, primero viene la lista y una sección se abre en su lugar.

<p><img src="images/user-workspace-settings--country.es.jpg" width="280"></p>

**Pasos**

1. Abra [Espacio](app:/workspace-settings?section=general), sección **Datos generales**.
2. Elija el **País**.
3. Toque **Guardar** al pie.

**Conviene saber**

- El país propone la moneda y la zona horaria, y decide qué tipos de IVA se ofrecen.
- En cuanto el espacio ha emitido un documento o registrado dinero, el país ya no se puede cambiar: al guardar se indica «La moneda y el país quedan fijados en cuanto el espacio ha emitido un documento o registrado dinero. No se ha guardado nada.»
- **Guardar** escribe todo el formulario junto. Si alguien cambió estos ajustes entretanto, no se guarda nada y lo que usted escribió se queda en pantalla.

**Véase también:** [Moneda y zona horaria](help:user.workspace.settings.currency-timezone)

<!-- anchor: user.workspace.settings.currency-timezone -->
### Moneda y zona horaria

**Público:** Propietario · Administrador/a con el permiso

Usted quiere que los precios y los días se cuenten como los cuenta su espacio.

<p><img src="images/user-workspace-settings--currency-timezone.es.jpg" width="280"></p>

**Pasos**

1. En [Espacio](app:/workspace-settings?section=general), bajo **Datos generales**, elija la **Moneda**.
2. Busque la **Zona horaria** y elíjala.
3. Toque **Guardar**.

**Conviene saber**

- La moneda se propone a partir del país. Puede cambiarla hasta que el espacio haya emitido un documento o registrado dinero; después queda fijada.
- La zona horaria no es cosmética: una jornada, un límite de media jornada y un día de cierre se cuentan en ella, así que un miembro en el extranjero ve el día del espacio y no el suyo.

**Véase también:** [País](help:user.workspace.settings.country)

<!-- anchor: user.workspace.settings.language -->
### Idioma del espacio

**Público:** Propietario · Administrador/a con el permiso

Usted quiere que las invitaciones y los documentos hablen el idioma de su comunidad.

<p><img src="images/user-workspace-settings--language.es.jpg" width="280"></p>

**Pasos**

1. En [Espacio](app:/workspace-settings?section=general), bajo **Datos generales**, abra **Idioma del espacio**.
2. Elija un idioma, o **Idioma de la app del remitente**.
3. Toque **Guardar**.

**Conviene saber**

- Las invitaciones se escriben por defecto en este idioma.
- No es el idioma de su propia app. Ese solo cambia lo que usted ve y está en sus ajustes personales.

**Véase también:** [Mensaje de invitación](help:user.workspace.settings.invitation-message)

<!-- anchor: user.workspace.settings.paper -->
### Papel de los documentos

**Público:** Propietario · Administrador/a con el permiso

Usted quiere que sus facturas y cartas se impriman en el papel que usa su país.

<p><img src="images/user-workspace-settings--paper.es.jpg" width="280"></p>

**Pasos**

1. En [Espacio](app:/workspace-settings?section=general), bajo **Datos generales**, abra **Papel de los documentos**.
2. Mantenga el papel habitual de su país, o elija otro que este permita.
3. Toque **Guardar**.

**Conviene saber**

- Estados Unidos y Canadá imprimen en Carta EE. UU.; los demás países en A4, salvo que usted elija Carta EE. UU.
- En Suiza solo se ofrece A4: una factura termina con una sección de pago impresa en A4.
- En Carta EE. UU., la dirección se imprime para un sobre con ventana estadounidense n.º 10 (4 1/8 × 9 1/2 pulg., una ventana a la izquierda): doble la carta en tres, con el panel de la dirección hacia fuera, y colóquela en la parte inferior del sobre. Una ventana a la izquierda y una a la derecha significan esa única ventana; el destinatario dispone de cinco líneas; una dirección más larga se imprime completa al comienzo del texto y la ventana queda vacía.
- Una factura conserva el papel con el que se emitió. Cambiar de papel cambia las facturas emitidas después.
- Una carta, un recordatorio, un extracto o un informe se imprime en el papel elegido en el momento de imprimirlo.
- Si el espacio pasa a un país que no usa el papel elegido, sigue el papel habitual de ese país.

**Véase también:** [País](help:user.workspace.settings.country)

<!-- anchor: user.workspace.settings.master-data -->
### Datos maestros

**Público:** Propietario · Administrador/a con el permiso

Los datos maestros son las listas con las que está configurada su empresa y que leen sus selectores: las unidades, los tipos de IVA, los artículos, los proveedores y el resto. **Datos maestros** muestra cada tipo en un solo lugar, por grupos. Cada tarjeta nombra el tipo, dice en una línea qué es y cuántos registros contiene, y abre la pantalla que lo edita.

**Pasos**

1. En [Espacio](app:/workspace-settings?section=appearance), abra **Datos maestros**, o elija **Datos maestros** en **Configurar el espacio** del menú.
2. Escriba en **Buscar** para dejar solo las tarjetas cuyo nombre coincide.
3. Pulse una tarjeta y edite sus registros en la pantalla que abre.

**Conviene saber**

- Solo ve una tarjeta si puede abrir su pantalla: su función está activada y tiene su permiso.
- Un número que no se puede leer lo dice, con **Reintentar**; nunca se muestra como 0.

**Véase también:** [Importar datos de un archivo](help:user.money.from-file)

<!-- anchor: user.workspace.master-data.measures -->
#### Medidas e impuestos

**Unidades de medida** con sus conversiones, y **Tipos de IVA**. Las unidades están siempre aquí, esté activada o no la función **Unidades de medida**.

<!-- anchor: user.workspace.master-data.catalogue -->
#### Catálogo

**Artículos**, **Grupos de artículos** y **Servicios**: lo que la empresa almacena y vende.

<!-- anchor: user.workspace.master-data.places -->
#### Ubicaciones y existencias

**Ubicaciones**, donde se guardan las mercancías, y **Cajas**: las cajas del mostrador, cada una con la disposición de sus teclas, y **Dispositivos**: los terminales de caja, cada uno conectado por su código QR o su código (véase [Dispositivos](help:user.workspace.settings.devices)).

**Salas de sesiones**: véase [Salas de sesiones](help:user.sessions.rooms).

<!-- anchor: user.workspace.master-data.partners -->
#### Socios comerciales

**Proveedores**, **Clientes facturados** y **Grupos de clientes**.

<!-- anchor: user.workspace.master-data.organisation -->
#### Organización

**Sedes**: las direcciones de la empresa y las plantas de cada una.

**Profesionales**: véase [Profesionales](help:user.sessions.practitioners).

**Series de numeración**: cómo numera cada diario sus documentos (prefijo, fecha, dígitos, reinicio del contador), cuando la función **Series de numeración** está activa y tiene **Gestionar tarifas y reglas de facturación**. La tarjeta abre [Series de numeración](app:/settings/number-sequences). Cuando una serie ha usado casi todos sus dígitos, su tarjeta dice a partir de qué número tienen uno más.

**Políticas de conservación** y **Almacenes de datos**, cuando la empresa lleva sus registros de privacidad (consulte [Registros de privacidad](help:user.workspace.settings.privacy-records)).

<!-- anchor: user.sessions.rooms -->
### Salas de sesiones

**Público:** Administrador/a · Propietario

Lleva las salas donde se dan sus sesiones: su tipo y cuántas personas caben en cada una.

**Pasos**

1. Abra **Datos maestros** y toque **Salas de sesiones**.
2. Toque **Añadir una sala**, dé a la sala un nombre, su **Tipo de sala** y su **Capacidad**, y guarde.

**Conviene saber**

- La tarjeta aparece cuando la función **Clases y citas** está activa y puede gestionar los servicios.
- Dos salas en uso nunca comparten nombre. Una sala nunca se borra: retírela y recupérela desde la lista de retiradas.
- El **Tipo de sala** se compara con el tipo de sala que pide un servicio; déjelo vacío para cualquiera. Elija uno de la lista o cree otro con **Nuevo tipo**; dos formas de escribir la misma palabra son un solo tipo.
- **Esta sala es un espacio** indica qué planta, sala, mesa o **Sala de reuniones** de su plano es; una clase en ella y una reserva de ese lugar no se solapan nunca.

**Véase también:** [Profesionales](help:user.sessions.practitioners)

<!-- anchor: user.sessions.practitioners -->
### Profesionales

**Público:** Administrador/a · Propietario

Lleva quién da sus sesiones, los servicios de cada uno y cuándo trabaja.

**Pasos**

1. Abra **Datos maestros** y toque **Profesionales**.
2. Toque **Añadir un profesional**, rellene **Nombre mostrado** y **Unas líneas de presentación**, y elija los **Servicios que imparte**. Si la persona quizá ya está aquí, el formulario lo dice: [Quién ya está aquí](help:user.members.already-here).
3. Añada su horario y sus excepciones (abajo) y guarde.

**Conviene saber**

- Solo se pueden elegir servicios ofrecidos como sesión: si no hay ninguno, la ficha lo dice.
- La página pública muestra a un profesional solo cuando él mismo lo ha aceptado; cambiar el nombre o las líneas lo vuelve a pedir.
- Un profesional nunca se borra: retírelo y recupérelo desde la lista de retirados. Antes, la tarea nombra los demás roles que conserva la persona; consulte [Roles aquí](help:user.members.roles-here).
- **Cuenta** vincula a la persona con su membresía: ábrala, toque **Cambiar** y elija un miembro activo que todavía no sea profesional. Encuentra entonces las clases que da entre las suyas y recibe un aviso; **Retirar el vínculo** lo termina, y las liquidaciones confirmadas para ella siguen siendo suyas. Se escribe al momento, no con **Guardar**, y pide el derecho de gestionar los servicios y el derecho de gestionar los miembros.
- Un profesor con su propia empresa en la aplicación puede vincularse a ella, con su consentimiento: abra el profesor y use **Empresa vinculada** (para el código, vea [Trabajar con una empresa vinculada](help:user.money.customers.link)).

<!-- anchor: user.sessions.practitioners.hours -->
#### Horario y excepciones

**Horario semanal**: cada línea es un día con un inicio y un final; **Añadir horario** añade el día siguiente con la jornada de la empresa. **Excepciones**: una fecha con un inicio y un final, y **Trabaja en este horario** activado para horas de más o desactivado para horas no trabajadas. Dos líneas del mismo día pueden tocarse (9:00–12:00 y 12:00–14:00) pero nunca solaparse; una excepción necesita su fecha. Una línea que incumple una regla lo dice debajo, y no se guarda nada hasta corregirla.

**Ocupado en otro lugar**: quien enseña en su negocio puede hacerle saber cuándo está ocupado en otro negocio del mismo servidor. Usted conoce solo el inicio y el fin, como tiempo de ausencia: entonces no se ofrece ninguna cita ni se mueve una clase a esas horas. De un negocio de otro servidor no se sabe nada, y eso nunca significa que la persona esté libre. **Minutos necesarios entre dos lugares** (de 0 a 240): cuando una clase movida deja menos tiempo, la planificación indica que el tiempo para llegar es corto. Continúe con un motivo, que se conserva con el cambio, o vuelva al borrador. A los clientes no les afecta.

<!-- anchor: user.sessions.practitioners.engagements -->
#### Vínculos

Cómo trabaja la persona para el negocio, cada vínculo con sus fechas; pueden correr varios a la vez. Toque **Añadir un vínculo**, elija **Cómo trabaja aquí** — **Propietario**, **Empleado** (vinculado a un miembro del negocio), **Autónomo** o **Cedido por otro negocio** (cada uno vinculado a uno de sus proveedores) — y el día en que empieza en **Desde**; **Terminar** termina uno hoy. Dos vínculos del mismo tipo nunca se solapan, pero uno que termina un día y el siguiente que empieza ese día, sí. Un autónomo o una persona cedida necesita **Compras**: mientras esté desactivado, esas dos opciones aparecen en gris con el motivo. **También empleado** abre el miembro y **También proveedor** el proveedor, para quien puede leerlos: el miembro con el derecho sobre las nóminas, el proveedor con el derecho sobre las compras. Una persona de antes, o sin vínculo, se lee **Sin indicar**. Nada aquí factura ni paga a nadie. En **Servicios de este vínculo**, un vínculo puede nombrar los servicios que la persona imparte con él — empleada para las clases, autónoma para las clases particulares; ninguno elegido los cubre todos. Para cambiarlos, termine el vínculo y añada otro ese día.

Un vínculo también puede nombrar salas y horario, al añadirlo o más tarde: toque **Salas y horario** en él. Con **Salas** elegidas, la persona da sesiones con este vínculo solo en ellas; sin elegir ninguna, en **Todas las salas**. Con un **Horario semanal** propio, ese horario vale para las sesiones de este vínculo; sin él, vale el del profesional. La línea del vínculo nombra entonces sus salas e indica **horario propio**.

**Véase también:** [Salas de sesiones](help:user.sessions.rooms) · [Ofrecido como sesión](help:user.money.services.session)

<!-- anchor: user.sessions.practitioners.waiting -->
#### Sesiones a la espera de un vínculo

Bajo los profesionales, las sesiones por venir cuyo vínculo hay que elegir. Una sesión se imparte bajo el vínculo de su profesional vigente ese día que cubre su servicio, y lo toma sola cuando hay exactamente uno; **Sin indicar** solo cuenta si ningún vínculo indicado la cubre. Una sesión espera cuando **Varios vínculos sirven** — elija uno en **Impartida como** —, cuando su vínculo habrá terminado para entonces (terminar un vínculo lista sus sesiones por venir), o cuando **Ningún vínculo cubre este servicio ese día**: entonces cambie los vínculos del profesional. Una elección hecha sobre la de otra persona se rechaza y la lista se vuelve a leer. Una sesión completada conserva el vínculo bajo el que se impartió, aunque termine más tarde. El vendedor de una sesión es siempre el negocio; nada aquí factura ni paga a nadie.

<!-- anchor: user.sessions.timetable -->
### Horario

**Público:** Administrador/a · Propietario

Pone sus clases una vez en la semana; sus sesiones se crean para las próximas semanas.

**Pasos**

1. Abra **Datos maestros** y toque **Horario**.
2. Toque **Añadir una clase a la semana**, elija la **Clase** o **Clase nueva** (vea [Su primera clase](help:user.sessions.timetable.first)), los **Docentes y organizadores** (o el **Profesional**, cuando una sola persona dirige cada clase), la **Sala** o **Aún sin sala**, y el **Día**. Ponga la **Hora de inicio**.
3. Revise **Duración en minutos** y **Plazas** (tomadas de la clase) y el **Primer día**, y guarde: la página dice cuántas sesiones se crearon.

**Conviene saber**

- El horario es una semana que vale para todas. Muéstrelo como calendario, **Por sala**, **Por profesional** o como **Lista**. Un toque en una clase la abre, un toque en un hueco libre añade allí una clase. Las semanas de antelación y los días de cierre están encima.
- Arrastre una clase a otro día u otra hora, tire de su final o arrástrela a otra sala u otro profesional. Se guarda al momento para todas las fechas futuras, y **Deshacer** lo revierte. Una clase de una sola fecha está en el Calendario, bajo **Clases**.
- No se crea ninguna sesión en un día de cierre ni en un festivo; una clase de sábado o domingo se crea como cualquier otra.
- Toque la línea de arriba que dice con cuántas semanas de antelación, y luego **Semanas de antelación**, para cambiar con cuántas semanas de antelación se crean las sesiones; cada hora se añaden las siguientes.
- Un profesional o una sala ya ocupados a esa hora se rechazan, y el mensaje dice el día.
- En **Más**, **Cuando cambia la hora ese día** decide una hora que el cambio de hora salta o repite: **Hora de antes del cambio** o **Hora de después del cambio**.
- Retirar una entrada quita sus sesiones sin reservas; una sesión reservada se queda como está. **Retirados** enumera esas clases, para recuperarlas.
- Cuando planifica una clase que da usted y aún no ha aceptado mostrarse, el formulario de la clase lo pregunta una vez: **Mostrar mi nombre a los clientes**. Solo usted puede aceptarlo.

**Véase también:** [Planificar las clases en el Calendario](help:user.sessions.planner) · [Profesionales](help:user.sessions.practitioners) · [Salas de sesiones](help:user.sessions.rooms)

<!-- anchor: user.sessions.timetable.first -->
#### Su primera clase

Un estudio que aún no tiene clases, docentes ni salas pone su primera clase en el horario con un solo formulario.

1. En **Horario**, toque **Añadir una clase a la semana**. **Clase nueva**, **Usted** y **Aún sin sala** ya están elegidos.
2. Rellene el **Nombre de la clase** y su **Precio**. Debajo del precio figura lo que paga un cliente.
3. Toque cada **Día** en que se da la clase y ponga la **Hora de inicio**.
4. Revise **Duración en minutos** (60) y **Plazas** (12, o las que caben en la sala si son menos), y toque **Guardar**.

- Varios días se guardan de una vez, todos a la misma hora. Después cada día está por separado en el horario: ábralo para cambiar solo ese día.
- La clase pasa a ser uno de sus **Servicios**, y quien la da, uno de sus **Profesionales**. **Usted** enlaza su propia cuenta; los clientes leen su nombre solo cuando usted lo acepta.
- Con **Aún sin sala** la clase se puede reservar: el horario y el Calendario lo dicen, y los clientes no leen ningún lugar. Ábrala más tarde y elija la **Sala**.
- Si un día no se puede guardar, porque el docente o la sala ya están ocupados, no se guarda nada y el formulario conserva lo que escribió.

**Véase también:** [Ofrecido como sesión](help:user.money.services.session) · [Profesionales](help:user.sessions.practitioners) · [Salas de sesiones](help:user.sessions.rooms)

<!-- anchor: user.sessions.timetable.course -->
#### Un curso en el horario

Un curso es una serie de sesiones que se reservan y se pagan como una sola cosa: seis lunes por la tarde por un solo precio, por ejemplo.

1. Ofrezca el servicio como **Un curso** (vea [Ofrecido como sesión](help:user.money.services.session)).
2. En **Horario**, toque **Añadir una clase a la semana** y elija ese servicio. El formulario pregunta entonces también por el curso.
3. Rellene **Título del curso** y **Número de sesiones**.
4. En **Precio de este curso**, escriba lo que cuesta el curso completo. Vacío, cuesta lo que cuesta su servicio.
5. Ponga el día, la hora y el **Primer día**, y guarde.

- El curso tiene una sesión por semana desde su primer día. Un día de cierre se salta: el curso conserva su número de sesiones.
- El curso tiene al menos tantas sesiones como ya se dieron o están reservadas.
- Un precio nuevo vale para quien reserve después. Quien ya reservó conserva el importe que aceptó.

**Véase también:** [Reservar un curso](help:user.sessions.course) · [Lista de asistencia](help:user.sessions.roster)

<!-- anchor: user.sessions.timetable.leaders -->
#### Docentes y organizadores

Varias personas pueden dirigir una clase juntas: docentes, que la dan, y organizadores, que reciben a las personas y registran su llegada.

1. En **Horario**, abra la clase y vaya a **Docentes y organizadores**.
2. En **Añadir**, toque a la persona. Quien da esta clase entra como docente, cualquier otra persona como organizador.
3. Elija **Docente** u **Organizador** junto a cada nombre y ponga el orden con las flechas. En primer lugar va un docente: **Dirige la clase**.
4. Guarde.

- Quien reserva lee los nombres en este orden, los de quienes aceptaron ser nombrados.
- En el Calendario, bajo **Clases**, una clase nombra a todas las personas que la dirigen, primero la responsable.
- Un organizador encuentra la clase entre las suyas, lee su lista de asistencia y registra las llegadas. La nota de la clase y las fichas de los clientes quedan para los docentes.
- Una fecha puede tener sus propias personas y plazas: toque la clase en el Calendario, bajo **Clases**, cambie **Docentes y organizadores** o **Plazas**, toque **Añadir al borrador** y luego **Publicar**. **Usar los docentes y organizadores del horario** y **Usar las plazas del horario** devuelven a la fecha lo que dice el horario.
- Para cerrar una fecha a las reservas, ponga en **Plazas** el número de las ya reservadas. Nadie más puede reservar, y quien lo pida espera una plaza.

**Véase también:** [Profesionales](help:user.sessions.practitioners) · [Lista de asistencia](help:user.sessions.roster)

<!-- anchor: user.sessions.planner -->
### Planificar las clases en el Calendario

**Público:** Administrador/a · Propietario

Una semana no es como las demás: falta un docente, una sala está ocupada, se añade una clase. Cámbiela en el Calendario; quien reserva no ve nada hasta que usted publique.

**Pasos**

1. Abra el [Calendario](app:/calendar) y elija **Clases**. Muestre los días como calendario, **Por sala**, **Por profesional** o como **Lista**.
2. Arrastre una clase a su nuevo día, su nueva hora, su nueva sala o su nuevo profesional. El Calendario pregunta si cambia solo esta fecha o cada semana desde ella.
3. Toque un hueco libre, o **Nueva clase**, para añadir una. Toque una clase para cambiar sus personas o sus plazas en esa fecha, o para elegir **Cancelar esta fecha**.
4. Cada cambio está en el borrador, debajo de los días. Toque **Revisar** para leer los cambios o quitar uno, y luego **Publicar**.

**Conviene saber**

- Quien reservó la fecha que usted mueve se cambia con la clase y recibe un aviso, salvo que los **Avisos de sesión** estén desactivados. En **Revisar** puede elegir otra cosa: **Mantener la clase como estaba**, **Moverla con las personas inscritas** o **Cancelarla para las personas inscritas**, que devuelve lo que pagó su plaza. Un cambio para cada semana deja como están las fechas ya reservadas.
- **Publicar** aplica todos los cambios o ninguno: si uno ya no encaja, el borrador se conserva y lo nombra. Después, una lista nombra las clases reservadas que se mantuvieron, se movieron o se cancelaron, y cada fecha que no se cambió porque su sala está ocupada.
- Una clase que ha empezado se queda como está, con sus personas y lo que pagó sus plazas, y ninguna clase se pone a una hora que ya ha pasado: **Revisar** la nombra, con su día y su hora, antes de que usted publique.
- **Copiar la semana pasada** añade cada clase de la semana anterior que el horario no repite por sí mismo. Una clase ya copiada no se copia de nuevo.
- **Por proyecto** da a cada proyecto una fila con su trabajo fechado; un toque abre el proyecto. Se ofrece a quien emite facturas desde Ventas.

**Véase también:** [Horario](help:user.sessions.timetable) · [Reservar una sala](help:user.sessions.reserve-room) · [Día, semana, mes y lista en el Calendario](help:user.reserve.calendar-views)

<!-- anchor: user.sessions.products -->
### Bonos y membresías

**Público:** Administrador/a · Propietario

Lleva lo que su negocio vende para pagar sus sesiones: un bono de varias sesiones, una prueba, una sesión suelta o una membresía.

**Pasos**

1. Abra **Datos maestros** y toque **Bonos y membresías**.
2. Toque **Añadir un producto** y elija su tipo: **Bono**, **Prueba**, **Sesión suelta** o **Membresía**.
3. Dele un nombre y lo que da: para un bono o una prueba, sus **Sesiones** y cuántos días es **Válido** desde la activación; para una membresía, las **Sesiones permitidas** (ilimitadas, por semana o por mes). Los números ya vienen puestos: un bono como el primero en venta, por nombre, o 10 sesiones y 180 días; una prueba o una sesión suelta, 1 sesión y 30 días. Un número que usted escribió se conserva al cambiar el tipo.
4. Indique su **Precio** con IVA; el importe sin IVA aparece debajo. Elija las **Categorías de servicios que cubre** (ninguna: todos los servicios por sesión) y, si la caja lo vende, el artículo como el que se **Vende en caja**. Guarde.

**Conviene saber**

- La tarjeta aparece cuando la función **Bonos de sesiones** está activa y puede gestionar los servicios.
- Con el **Catálogo de abonos y bonos** activado, esta página es el catálogo limitado a lo que se cuenta en sesiones, y los bonos y abonos del estudio se cambian allí.
- Si una de sus categorías de servicios es una [actividad](help:user.money.service.categories.activity), los bonos están juntos bajo la actividad para la que sirven: al vender uno, al comprar una plaza en una clase y en esta página, con el catálogo activado o desactivado. Un bono para más de una está en **Varias actividades**, y uno para todo en **Todas las actividades**.
- Un cambio vale para la próxima venta. Lo que una persona ya tiene conserva las condiciones con que se vendió.
- Dos productos activos nunca se venden como el mismo artículo de caja.
- Si alguien cambió el producto desde que lo abrió, su cambio se rechaza y la lista se vuelve a leer.
- Un producto nunca se borra: toque **Retirar** para dejar de venderlo, y **Recuperar** desde la lista **Retirados**.

**Véase también:** [Salas de sesiones](help:user.sessions.rooms)

<!-- anchor: user.sessions.booking -->
### Clases

**Público:** Miembro · Administrador/a · Propietario

Reserva una plaza en las clases de las próximas semanas (8, salvo que el negocio fije otro número), se apunta a la lista de espera de una clase completa y cancela.

[Simulación en inglés](https://deskilo-studio-network.lively-yak-9409.chatgpt.site/?guide=es-class) · Léa reserva una de las doce plazas. Compara su confirmación personal con las once plazas que aún puede ofrecer el estudio.

**Pasos**

1. Abra **Clases**. Las próximas clases aparecen en una lista por días; elija **Semana** o **Mes** y **Calendario** para verlas en sus horas. Cada una nombra su sala, quién la dirige y cuántas plazas quedan o cuántas personas esperan. Una clase que dirigen varias personas nombra a todas las que aceptaron mostrarse, primero la responsable; si ninguna aceptó, se lee **Profesional no indicado**. **Filtros** reduce la lista a una clase, un profesional o un nivel. Una clase con precio lo muestra con su IVA, o **Cubierta por su bono** cuando algo que usted tiene la paga; una clase gratuita no dice nada de dinero.
2. Toque **Reservar** para una plaza, o **Lista de espera** cuando la clase está completa. El mensaje que sigue ofrece **Deshacer** mientras devolver la plaza no cueste nada.
3. Para venir en otra fecha, toque la clase, luego **Cambiar de fecha** y después **Cambiar a esta** junto a la fecha que quiera.
4. Para devolver una plaza, toque **Cancelar la reserva**; en la lista de espera, **Salir de la lista**.

**Bueno saber**

- Si nada de lo que tiene paga la clase, la reserva se rechaza y el mensaje dice cuánto cuesta. Mientras el negocio venda un bono para ella, **Comprar esta plaza** aparece junto al mensaje. Si no se han podido leer los precios, la página lo dice y no muestra ninguno; puede reservar igualmente.
- Cuando se libera una plaza, la primera persona en espera la toma. Si antes hay que pagar, la plaza se le reserva un tiempo: **Tomar la plaza** la reserva; pasado ese tiempo, pasa a la siguiente persona.
- **Cambiar de fecha** lleva a otra fecha de la misma clase que tenga una plaza libre y traslada lo que la pagó. Su plaza sigue siendo suya hasta que lo sea la nueva. Se ofrece mientras cancelar sea gratuito.
- Una cancelación después del plazo de la empresa es tardía: se le pregunta antes, y según la regla de la empresa la sesión usada puede quedar gastada. Una reserva conserva la regla con la que se hizo.
- Si la respuesta no llega, **Enviar de nuevo** es seguro: nada se reserva dos veces.
- **Cancelar la reserva** y **Salir de la lista** preguntan antes y nombran la clase; **Mantener mi plaza** no cambia nada.
- Con un lector de pantalla, cada botón nombra su clase: su día, hora, sala y profesional.
- Un curso se reserva entero: todas sus sesiones, o ninguna ([Reservar un curso](help:user.sessions.course)).

<!-- anchor: user.sessions.course -->
### Reservar un curso

**Público:** Miembro · Administrador/a · Propietario

Reserva un curso como una sola cosa: un botón le da una plaza en cada fecha que queda, por un solo precio.

**Pasos**

1. Abra **Clases** y busque una sesión del curso. Su botón es **Reservar el curso**.
2. Tóquelo. La ventana nombra el curso, cada fecha que queda y el precio del curso completo.
3. Toque **Reservar el curso** en la ventana: se reservan todas las fechas. Un curso bajo solicitud ofrece **Pedir el curso**, que envía una sola solicitud para todas sus fechas.
4. Para dejar el curso, toque **Cancelar el curso**.

**Conviene saber**

- Una sesión de un curso se reserva con el curso, no por separado. Cuando una fecha está completa, el mensaje la nombra y el curso no se reserva: hace falta plaza en cada fecha. Un curso no tiene lista de espera.
- El precio se debe una vez, por el curso completo, y el estudio lo liquida con usted con una sola factura. Un bono no paga un curso. Si el curso ya empezó, reserva las fechas que quedan al precio completo.
- Puede cancelar hasta el plazo de la primera sesión reservada con el curso: entonces no debe nada, y una factura ya emitida se abona. Después, la regla del negocio para las cancelaciones tardías decide sobre el importe completo; una vez empezada esa primera sesión, sus plazas siguientes quedan libres y el importe se mantiene.
- Dejar una sola tarde libera su plaza esa tarde y no cambia ningún importe. Si el negocio cancela una tarde de varias, lo arregla con usted.

**Véase también:** [Clases](help:user.sessions.booking) · [Pedir unirse a una clase](help:user.sessions.requests)

<!-- anchor: user.sessions.requests -->
### Pedir unirse a una clase

**Público:** Miembro · Administrador/a · Propietario

A algunas clases se accede bajo solicitud: usted lo pide y el estudio acepta o rechaza.

**Pasos**

1. Abra **Clases**. Una clase bajo solicitud muestra **Bajo solicitud** bajo sus plazas, y su botón es **Pedir unirse**.
2. Toque **Pedir unirse**, escriba un **Mensaje (opcional)** para quien decide y toque **Enviar la solicitud**.
3. La clase muestra ahora **Esperando al estudio**. Para retirar la solicitud, toque **Retirar** y confirme con **Retirar**; **Mantenerla** no cambia nada.

**Conviene saber**

- Una solicitud en espera no reserva ninguna plaza. Aceptada, su plaza se reserva comprobando de nuevo las reglas de la clase y lo que la paga, y se le avisa. Si la clase está completa en ese momento, la aceptación se rechaza y la solicitud sigue esperando, o usted pasa a la lista de espera, según lo fije el negocio (**Clases: aceptar una solicitud si está completa**).
- Las solicitudes se cierran 24 horas antes del inicio, salvo que el negocio lo cambie (**Clases: cierre de solicitudes antes del inicio**); una solicitud aún en espera caduca entonces.
- El mensaje tiene como máximo 280 caracteres, salvo que el negocio lo cambie (**Clases: longitud del mensaje de una solicitud**); con 0 no se ofrece mensaje.
- Una solicitud no aceptada lo indica en la clase, con el motivo si se dio; puede volver a pedirlo.
- Un curso se pide una vez, para todas sus sesiones, con **Pedir el curso** ([Reservar un curso](help:user.sessions.course)).
- Si la respuesta no llega, envíe de nuevo: la solicitud nunca se envía dos veces.

**Véase también:** [Clases](help:user.sessions.booking)

<!-- anchor: user.sessions.held -->
### Mis bonos y abonos

**Público:** Miembro · Administrador/a · Propietario

Sus bonos, clases de prueba, sesiones sueltas y abonos en el negocio en el que está: lo que queda y hasta cuándo, y sus abonos mensuales.

**Pasos**

1. Abra **Clases** y toque **Mis bonos y abonos**, o elíjalo en el menú de los tres puntos de [Mis finanzas](app:/me/data?view=finances).
2. Cada bono muestra las sesiones que quedan de las vendidas y el día hasta el que es válido; un abono con cupo muestra las sesiones usadas esta semana o este mes.
3. En **Abonos mensuales**, cada uno muestra su precio al mes, el mes en curso, el próximo mes facturado y el día en que una pausa, una cancelación o un fin tiene efecto. **Terminar el abono** lo termina con el mes en curso, sin dar un motivo; la pregunta indica el último día.

**Conviene saber**

- Lo que tiene conserva las condiciones de su venta: un cambio posterior del producto no cambia nada aquí.
- Un bono vendido y aún no pagado muestra **Pendiente de pago**; paga una sesión una vez liquidado su pago.
- Las fechas congeladas retrasan el fin de un bono otros tantos días; una sesión en esas fechas no se paga con él.
- Para pausar o cancelar un abono, diríjase al negocio: hace el cambio, y la facturación lo sigue.

<!-- anchor: user.sessions.withdrawal -->
### Desistir de un bono comprado en línea

**Público:** Miembro · Administrador/a · Propietario

Envíe un aviso de desistimiento de un bono o una membresía que compró en línea y lea en qué quedó.

**Pasos**

1. Antes de comprar, la ventana dice hasta cuándo se puede enviar aquí un aviso sobre el bono, que no hay plazo registrado, o que una sola clase en una fecha fija queda excluida.
2. Abra **Clases** y toque **Mis bonos y abonos**, o el directorio de clases en **Yo** si no es miembro. **Bonos comprados en línea** muestra sus bonos.
3. Toque **Desistir de esta compra**, lea lo que se cancela, añada un mensaje si quiere y toque **Enviar aviso**.
4. La ventana muestra cuándo se recibió el aviso, qué se devolvió y qué sigue pendiente. El mismo texto queda en **Bonos comprados en línea**.

**Conviene saber**

- Las clases reservadas pendientes que paga el bono se cancelan. Las clases a las que asistió, faltó o canceló demasiado tarde cuentan como usadas, según las reglas de la empresa.
- Lo que no se usó se abona con una nota de crédito. La aplicación no mueve dinero: la empresa indica si el importe se reembolsó o se guardó como saldo.
- Si no hay plazo registrado, su aviso se conserva y su bono sigue igual hasta que la empresa decida.
- Para la empresa: los avisos pendientes están en la pantalla de pagos por asignar, y cada uno en su factura. Los resuelve quien gestiona la facturación; aceptar un aviso o reintentar su abono requiere también el derecho a emitir facturas.

<!-- anchor: user.sessions.notices -->
### Avisos que recibo

**Público:** Miembro · Administrador/a · Propietario

Cuando el negocio envía avisos de sesión, recibe un aviso en su cuenta y por notificación sobre las clases que reserva: la reserva confirmada, un recordatorio antes del inicio, una plaza guardada para usted desde la lista de espera, una clase cancelada.

**Pasos**

1. Abra **Clases** y toque **Avisos que recibo**.
2. Active o desactive **Cuando se confirma una reserva** o **Un recordatorio antes de que empiece la sesión**. Cada interruptor se guarda al momento.
3. Toque una entrada de su cuenta para abrir la clase de la que habla.

**Conviene saber**

- Una plaza guardada para usted y una clase cancelada siempre se avisan: cambian lo que tiene que hacer o lo que pagó.
- Una notificación nunca dice qué clase, cuándo ni dónde; la entrada de su cuenta sí.
- Un recordatorio se comprueba de nuevo justo antes de enviarse: una clase movida, cancelada o que usted canceló no envía ninguno, ni tampoco un recordatorio desactivado después de reservar.
- El negocio fija cuánto antes de una clase llega el recordatorio, en sus ajustes (Clases: recordar a quien reservó); 0 no envía ninguno.
- Si una notificación no llega a su teléfono, la entrada de su cuenta se queda y su reserva no cambia.
- Si imparte clases, aparecen tres interruptores más: alguien reserva una de sus clases después del plazo de cancelación, alguien cancela su plaza después de él, y una de sus clases se cancela por falta de reservas. Cada entrada abre los participantes de la clase. No se le avisa de lo que hizo usted mismo, y cuando otro profesor asume una clase, sus avisos dejan de ser para usted.
- Si el negocio vende bonos, aparece un interruptor más: **Mi bono caduca pronto**. Un bono, una prueba o un abono vendido por un tiempo se avisa una vez en su cuenta y por notificación cuando se acerca su último día, con su nombre y ese día; la entrada abre sus bonos y abonos, donde lo renueva. No se avisa nada si lo renovó, si se prolongó o se agotó, o si una suscripción en curso lo renueva. El negocio fija cuántos días antes en sus ajustes (Clases: avisar de que un bono caduca pronto); 0 no avisa a nadie.

<!-- anchor: user.sessions.appointments -->
### Reservar una cita

**Público:** Miembro · Administrador/a · Propietario

Cuando el negocio ofrece citas (un masaje, una clase particular), usted reserva una en una hora libre de un profesional: un servicio, un profesional o cualquiera, un día y una de las horas libres.

**Pasos**

1. Abra **Clases** y toque **Reservar una cita**.
2. En **Qué**, elija el servicio; en **Con quién**, un profesional o **Cualquiera**.
3. Elija un **Día**, luego una de las **Horas libres**, y toque **Reservar**.

**Conviene saber**

- Las horas libres salen del horario del profesional, menos lo ya reservado, con el tiempo que el servicio deja libre antes y después. El negocio fija esos tiempos y el intervalo entre dos horas libres en sus ajustes (Citas: intervalo entre horas libres, tiempo libre antes, tiempo libre después); un servicio puede fijar los suyos en su ficha, en **Tiempos de la cita**.
- Cuando un servicio pide un anticipo (una parte de su precio, fijada por la empresa o en la ficha del servicio en **Tiempos de la cita**), la reserva guarda la hora y emite la factura del anticipo. La hora queda reservada el tiempo que fija la empresa (30 minutos salvo otro ajuste) y esa reserva termina antes de que termine la cancelación gratuita. Pague la factura desde sus finanzas: **Pagar** en la confirmación las abre. Pagado entero a tiempo, la cita queda confirmada.
- Si no está pagado cuando termina la reserva, la hora vuelve a quedar libre y la factura del anticipo se anula con una factura rectificativa: no debe nada. El dinero que llegue de todos modos sigue siendo su crédito con la empresa, que anota si se reembolsó o se mantiene como crédito; la cita no vuelve.
- Solo se pide un anticipo donde el país de la empresa lo factura (hoy Francia y el Reino Unido); en otros lugares, un servicio que lo pide no se puede reservar y su ficha dice por qué. Una hora demasiado cerca del final de su cancelación gratuita no se reserva con anticipo, y usted tiene como máximo tantos anticipos sin pagar como permite la empresa (Citas: anticipos sin pagar por persona, uno salvo otro ajuste).
- Para la empresa: un anticipo pagado después de terminar su reserva aparece arriba en **Pagos por conciliar**, donde quien gestiona la facturación lo marca como **Reembolsado** o **Mantenido como crédito**.
- Cuando una sala es también un espacio que los miembros reservan (una oficina, una mesa), solo se ofrece una hora en ella si nadie ha reservado ese espacio, la planta en la que está o un puesto dentro de él, para esa hora. Otra sala libre del mismo tipo sigue ofreciendo la hora.
- **Cualquiera** da la hora al primer profesional que la tiene libre, en un orden fijo. Solo se nombra a los profesionales que aceptaron mostrarse.
- Si otra persona reservó la misma hora justo antes que usted, se le avisa y se le ofrecen las **Siguientes horas libres**: toque una para elegirla.
- Si la conexión se corta mientras reserva, toque **Enviar de nuevo**: nunca se reserva dos veces.
- Su cita aparece después en **Clases** como una clase de una persona. Mientras dura la cancelación gratuita, **Mover** a su lado abre las horas libres del mismo servicio: elija una y toque **Mover al**. Un anticipo, pagado o aún retenido, y el precio siguen a la cita, y la hora anterior queda libre.
- **Cancelar** libera la hora. Cancelada a tiempo, un anticipo pagado se devuelve con una factura rectificativa; uno sin pagar se anula con una rectificativa, como al terminar su retención. Cancelada después de la cancelación gratuita, o si no acude, las reglas del servicio pueden retener el anticipo: el negocio lo trata como su titular eligió.
- Cuando la cita ha tenido lugar, se le factura el resto del precio (el precio menos el anticipo), citando la factura de anticipo; ambas suman el precio.
- Antes de reservar, la página muestra el precio, la duración, el profesional y el anticipo con la hora hasta la que hay que pagarlo. Antes de cancelar, la pregunta dice si un anticipo pagado se devuelve o se retiene, y por qué, o que el negocio puede cobrar el precio.
- Para el negocio: una cita atendida sin anticipo figura con su precio entre lo que le espera, hasta que se factura desde su página. Una cita perdida o cancelada tarde figura también allí, si las reglas del servicio hacen que cueste algo, y su factura dice cuál de las dos fue. Así se proponen para facturar las citas a partir del 1 de enero de 2027; las anteriores se quedan como están.
- Para el negocio: en **Valores de los ajustes**, debajo de los ajustes de las citas y mientras se pida un anticipo (el negocio o uno de sus servicios), **Anticipos retenidos en una cancelación tardía** fija cómo se trata un anticipo retenido: retenido tal como se facturó, anulado con una rectificativa y una indemnización por cancelación no sujeta al IVA, o devuelto con una rectificativa. El tratamiento sugerido para su país viene preseleccionado; confírmelo con su asesor contable y toque **Confirmar esta elección**. Mientras no lo haga, todo anticipo se devuelve. El historial de ajustes guarda quién eligió y cuándo. Una rectificativa se liquida con la persona como cualquier otra (reembolsada o compensada con una factura); nada se reembolsa automáticamente.
- En **Yo**, una cita aparece como tal, junto a sus clases y sus plazas. Un asistente que haya conectado puede pedir una cita por usted, con las mismas reglas.

<!-- anchor: user.members.client-records -->
### Llevar el expediente de un cliente

**Público:** Miembro · Administrador/a · Propietario

El expediente de un cliente guarda notas sobre él para una finalidad, y los consentimientos que dio. Está en la ficha del miembro, pestaña **Expediente**, y en la ficha de un cliente de facturación, en **Expedientes de clientes**.

**Pasos**

1. Abra el cliente y luego **Expediente**.
2. Toque **Nuevo expediente**, diga para qué es y toque **Guardar**.
3. Abra el expediente y toque **Añadir una nota**; toque una nota para corregirla.
4. Toque **Registrar un consentimiento**: la finalidad, la versión del documento, la decisión y, si lo registra por el cliente, dónde lo dio.

**Conviene saber**

- Un profesional lee el expediente de un cliente mientras haya una cita con él por venir, y algunos meses después de la última; el paso de configuración **Expedientes: plazo de lectura** fija cuántos. Una cita cuenta cuando otra persona la reservó, o cuando el cliente acudió.
- Fuera de ese plazo, solo la asignación del administrador de expedientes abre el expediente. Una nota marcada como sensible solo la leen su autor, un profesional asignado y el administrador.
- Una corrección nunca sobrescribe: cada versión queda. Si alguien cambió la nota desde que la abrió, se le avisa y la vuelve a abrir.
- Cada apertura de un expediente queda registrada. Una página que no puede abrir solo dice que le está cerrada.
- Un consentimiento cubre la versión del documento que nombra; una nueva versión se pide de nuevo. Una retirada es una nueva decisión, y las anteriores quedan.
- **Quién leyó el expediente de este cliente** abre una lista: quién abrió algo, cuándo, por qué motivo, qué se abrió y cuántas versiones de notas, lo más reciente primero; toque una línea para ver lo que leyó esa persona. Solo la ven las personas con el derecho **Ver quién leyó los expedientes**: el propietario y a quien él se lo dé en la página de roles. La lista nunca dice qué contiene un expediente y no abre ninguno.
- El administrador de expedientes puede **Exportar el expediente para el cliente**, por ejemplo cuando el cliente lo pide. Indique el motivo: se guarda, y el cliente puede leerlo en la exportación de sus propios datos. El archivo (JSON) contiene los expedientes, cada versión de las notas, los consentimientos y las asignaciones. Deja fuera, y lo dice, si la empresa tiene que guardar un expediente más tiempo y quién lo leyó. Cada exportación figura en la lista de quién leyó.
- Un archivo exportado, impreso o entregado queda fuera de DesKilo: lo que se cambie o elimine aquí más tarde no cambia esas copias.

<!-- anchor: user.members.client-record-disposal -->
### Eliminar expedientes de clientes

**Público:** Administrador/a · Propietario

La página es para quien administra los expedientes de clientes, mientras estén activados. La línea «Expedientes que han llegado al final de su política» está en la página de miembros y en la página de privacidad.

Un expediente que ha llegado al final de su política de retención está **vencido**. La página muestra lo que ha vencido hoy, según el día del negocio: de quién es el expediente, su tipo, cuándo se creó, con qué política y versión se conserva, qué se hará con él y desde cuándo está vencido. Nunca muestra lo que dice un expediente. Cuando se borró una membresía, también vencen los expedientes sobre esa persona.

**Qué hace cada acción**

- **Hecho anónimo:** se quitan el contenido y el vínculo con el cliente. De un expediente hecho anónimo quedan su tipo, la política bajo la que se conservaba y el día en que se creó el expediente.
- **Borrado:** el expediente se quita con todo lo que contiene.
- **Archivado:** el expediente queda y se puede leer, y ya no cambia.

Hacer anónimo y borrar no se pueden deshacer.

**Pasos**

1. Abrir la página. No hay nada elegido de antemano.
2. Marcar los expedientes, o elegir todos los que se muestran y pueden irse.
3. Tocar el botón. La pregunta dice para cada acción cuántos expedientes son. Confirmar.
4. Leer qué fue de cada expediente: hecho, dejado como está con el motivo, o fallido. Cada expediente se examina de nuevo en ese momento: el que cambió desde entonces, está retenido o ya no está vencido queda como está.

Si la respuesta no llega, la página dice que no conoce el resultado. Preguntar otra vez: es la misma eliminación y nada se hace dos veces.

**Conservar un expediente: la retención**

Una retención impide eliminar expedientes hasta que alguien la levanta. Vale para un expediente o para todos los expedientes de clientes del negocio. La página muestra las vigentes debajo de los expedientes, primero la de todo el negocio: quién la puso, cuándo y por qué, y de un expediente su cliente, su tipo, su día y su estado. Quien administra los expedientes de clientes las ve, las pone y las levanta; no se muestran a nadie más.

- **Poner:** toca **Poner una retención** junto a un expediente, o **Retener todos los expedientes** debajo de la lista, y escribe el motivo. La de todos los expedientes detiene la eliminación para todos los clientes mientras dure, venza lo que venza.
- **Ver por qué:** toca **Por qué se conserva** junto a un expediente retenido.
- **Levantar:** toca **Levantar la retención** y escribe el motivo. Levantarla no elimina nada; un expediente vencido que ninguna otra retención conserva se puede elegir después. Si alguien la levantó antes, la página lo dice.

**Asignar una política a un expediente por revisar**

1. Junto al expediente, toca **Asignar una política**. Se muestran las políticas en vigor para expedientes de su tipo, cada una con sus meses y lo que ocurre al final.
2. Elige una y confirma. Asignarla no elimina nada; desde entonces la política dice cuándo vence el expediente.

Si alguien cambió el expediente entretanto, la página lo dice y lo muestra de nuevo. Si ninguna política encaja, la fija quien puede cambiar los ajustes del negocio en **Políticas de conservación**.

**Conviene saber**

- Nada se elimina solo. Una eliminación empieza siempre con una persona en esta página.
- Un día posterior muestra lo que habrá vencido para entonces. Esa vista solo mira hacia delante; desde ella no se puede eliminar nada.
- Un expediente con una **retención** se muestra y lo dice. No se puede elegir y queda mientras dure la retención.
- **Por revisar** muestra los expedientes que ninguna política elimina, cada uno con su motivo: no nombra ninguna política, su política está retirada, aún no está en vigor, cambió desde entonces o no fija ningún plazo.
- Lo que queda tras una eliminación: los consentimientos, la lista de quién abrió un expediente y la constancia de que se eliminó.
- Lo que no abarca: las copias fuera de DesKilo, como archivos exportados e impresiones, y las copias de seguridad hasta que caduquen.
- El negocio fija sus plazos y responde de ellos. DesKilo no propone ninguno.

<!-- anchor: user.members.employment -->
### Empleo y personal empleado

**Público:** Propietario · Administrador/a
Con la función «Personal empleado» activada, la ficha de un miembro tiene la sección **Empleo** en lugar del interruptor. Muestra las condiciones de hoy, el **próximo cambio**, el **historial** y si hay una **cuenta bancaria** indicada. Desde aquí no se paga ni se contabiliza nada, y la aplicación no calcula bruto, neto ni impuestos: el importe es el que indica la gestoría.

**Quién lee qué**

- Tú lees tus propias condiciones y tu propia cuenta bancaria.
- «Ver sueldos» lee las condiciones de todos y si hay una cuenta indicada.
- «Gestionar sueldos» lee las condiciones y las cuentas, y las cambia.
- Un propietario cuyo rol no tiene ninguno de los dos derechos lee solo si hay una cuenta indicada.
- Nadie más tiene la sección.

**Cambiar un empleo** (con «Gestionar sueldos»)

- **Añadir condiciones** a partir de un día. Las que siguen abiertas terminan el día anterior; el formulario lo dice antes de guardar.
- **Corregir estas condiciones** cuando algo se indicó mal.
- **Terminar el empleo** en su último día. Las condiciones que empezarían después se retiran; el formulario las nombra. Antes, la tarea nombra los demás roles que conserva la persona; consulte [Roles aquí](help:user.members.roles-here).
- **Indicar la cuenta bancaria**, o decir que ya no hay. Una cuenta que no supera la comprobación se conserva y queda marcada.

El historial conserva cada versión. Un importe que nadie indicó se lee «Importe no indicado» y nunca cuenta como cero. Si otra persona cambió el empleo mientras escribías, el formulario lo dice, lo vuelve a leer y conserva tus datos.

**La página Personal empleado** está en el menú para quien tenga uno de los dos derechos. Muestra de cada persona desde cuándo, el importe, la base, el vencimiento, la cuenta y el próximo cambio, con un total por moneda. Quien no tiene importe aparece nombrado junto al total.

**Las ausencias** están en la misma ficha para quien pueda gestionar miembros, con las ausencias activadas: pedir una ausencia para esta persona, comunicar que está ausente ahora y terminarla cuando vuelva. La persona lo ve en Yo. El motivo no se muestra en la ficha.

<!-- anchor: user.sessions.roster -->
### Lista de asistencia

**Público:** Administrador/a · Propietario

Las personas reservadas en una clase, quién vino y quién no: regístrelas cuando lleguen.

**Pasos**

1. Abra **Lista de asistencia** en el menú. Muestra las sesiones de hoy con cuántas personas vinieron y cuántas están reservadas; **Las mías** muestra las sesiones que usted da, **Todas** cada sesión (todas solo si sus derechos lo permiten); si no da ninguna sesión, la lista se abre con todas y ofrece **Las mías** solo si guarda una sala. Las flechas cambian de día.
2. Toque una sesión. Sus personas aparecen en **Participantes**, cada una con su estado. En una ventana ancha aparecen junto a la lista del día; otro toque muestra las personas de otra sesión.
3. Toque **Registrar llegada** cuando una persona llegue. Toque **No vino** para una persona ausente una vez empezada la sesión, y **Deshacer** para volver a reservarla.
4. Cuando alguien viene sin reserva, o quiere una plaza en una sesión próxima, toque **Añadir un cliente**. Escriba al menos dos letras de su nombre y elija a la persona, o toque **Nuevo cliente** e introduzca **Nombre** y **Apellidos**. La ficha dice qué ocurre ahora y qué paga. Con el registro de asistencia abierto, toque **Añadir y registrar la asistencia**: la persona queda reservada y registrada a la vez. Antes, quien reserva para clientes toca **Reservar**; si la clase está completa, **Añadir a la lista de espera**.

**Conviene saber**

- Necesita los derechos **Ver las listas de asistencia de las clases** para leer una lista y **Registrar la asistencia a las clases** para registrar llegadas. Los administradores los tienen por defecto; los demás los reciben mediante la gestión de roles.
- El equipo registra llegadas desde 30 minutos antes del inicio por defecto (ajuste **Clases: apertura del registro antes del inicio**); una persona se registra desde la app desde 15 minutos antes hasta el final (**Clases: apertura del registro propio antes del inicio**, 0 lo desactiva), nunca sobre una plaza que el equipo marcó como ausente. Quien se registra demasiado pronto lee cuándo se abre: **El registro se abre a las 12:00.**
- Junto a la hora de llegada, la lista dice cómo se registró cuando no fue el equipo: **Registrado desde la app** para una persona que se registró ella misma, **Registrado en la entrada** para una tarjeta en la tableta de la entrada.
- Cuando una clase está llena, la **Lista de espera** aparece debajo de sus personas: primero, quien tiene reservada una plaza libre y hasta cuándo; después, las demás con su número. Llámelas si no usan la aplicación. La lista desaparece cuando la clase ha terminado, y las citas no la tienen.
- La asistencia se cierra 30 minutos después del final por defecto (ajuste **Clases: la asistencia sigue abierta tras el final durante**): después ya no se registra ni se marca a nadie, y quien no ha venido cuenta entonces como ausente según la regla de ausencias del negocio.
- Tras el cierre, una persona marcada como ausente que sí vino aún puede contar: toque **Comunicar un registro tardío** en su fila. Es una solicitud que deciden los validadores (regla de validación **Registro tardío en una clase**); la fila sigue en **No vino** hasta que se acepte. Aceptada, la persona cuenta como registrada y lo que gastó su plaza vuelve una vez; rechazada, nada cambia. Una plaza se revisa una sola vez, y no hay plazo para pedirlo.
- En una sesión de **Las mías** aún por venir, toque **Pedir un sustituto** si no puede impartirla. Añada una nota si lo desea y toque **Enviar la solicitud**: las personas que planifican las sesiones la reciben una sola vez y deciden sobre ella (regla de validación **Sustituto para una sesión**). Usted sigue siendo quien imparte la sesión hasta que la planificación lo cambie; mientras una solicitud está abierta, una segunda para la misma sesión se rechaza.
- Encima de las personas de una sesión figura su **Nota de la sesión**: una nota logística breve (la sala ha cambiado, las esterillas que hay que traer), de 500 caracteres como máximo. Toque **Escribir una nota** o **Modificar la nota** y luego **Guardar la nota**; la nota indica quién la escribió por última vez y cuándo, y una nota vacía la elimina. Quien imparte la sesión y quienes reservan para cualquier profesional la leen y la escriben; otro profesional no ve nada de ella. La salud de un cliente o los detalles de su caso nunca van aquí: pertenecen a la ficha del cliente.
- La palabra para las personas sigue el tipo de negocio (participantes, o clientes para una consulta o un salón) y se puede renombrar en **Vocabulario**.
- Una persona sin reserva ocupa una plaza de la sesión, y la falta de un bono no detiene a nadie en la puerta: una clase de pago toma lo que la persona tiene y, si no hay nada que tomar, la plaza queda **pendiente**. Lo mismo ocurre cuando usted reserva una clase para otra persona. Quien reserva para sí o se añade a sí mismo necesita un bono, como antes, igual que toda persona que añada su asistente.
- Quien gestiona la facturación o los servicios lee bajo cada nombre lo que ha pagado, **Bono · quedan 9** o **Suscripción**, o bien **Sin bono · 20,00 € IVA incluido pendiente**, y encima de las personas cuántas plazas están pendientes y por qué importe. Los demás no ven ningún importe ni nada sobre el pago. Una plaza pendiente se paga de tres maneras, en el menú de la fila en un teléfono: **Usar un bono** cuando la persona tiene uno, **Vender un bono**, cuya factura debe estar pagada antes de que el bono cuente, o **Cobrar esta clase**, que emite una sola factura de la clase a su precio con el IVA incluido y requiere el derecho de emitir facturas. Una plaza nunca se cobra dos veces. Anular la factura vuelve a dejar la plaza pendiente; un abono no. Una plaza cancelada a tiempo no debe nada, y una factura ya emitida por ella se abona; una cancelada tarde sin bono tampoco debe nada. Quien no vino debe la clase, salvo que sus reglas digan que una ausencia no cuesta nada. Las plazas reservadas antes de que la clase tuviera precio siguen siendo gratuitas.
- Una plaza de un curso nombra el curso y su único importe, **Curso: Breathwork · 90,00 £ pendiente por el curso completo**. **Cobrar este curso** emite una sola factura del curso completo; liquidado desde una tarde, queda pagado en todas. Un bono no paga un curso. Un curso que alguien canceló y aún debe aparece debajo de las personas de su primera sesión, en **Cursos cancelados, aún pendientes**, y se cobra allí.
- Quien gestiona la facturación y ve las listas de asistencia encuentra también las plazas pendientes en **Lo que le espera**: cuántas son y cuánto deben en total, con el IVA incluido, también las de días pasados. La línea abre la clase que lleva más tiempo esperando y desaparece cuando todas las plazas están pagadas. Un curso cuenta una vez, con su importe completo.
- Un nuevo cliente se guarda solo con su nombre: sin inicio de sesión, sin suscripción, sin afiliación. Dos clientes con el mismo nombre siguen siendo dos personas: elija el encontrado antes de añadir uno nuevo. Si alguien con ese nombre quizá ya está aquí, el formulario lo dice: [Quién ya está aquí](help:user.members.already-here).
- Si se corta la conexión, toque de nuevo **Añadir y registrar la asistencia**: la persona nunca se añade dos veces.

<!-- anchor: user.sessions.reserve-room -->
### Reservar una sala

**Público:** Administrador/a · Propietario

Un profesional guarda una sala durante un tiempo, y nadie más recibe allí una clase, una cita ni una reserva.

**Pasos**

1. Abra **Lista de asistencia**, o **Clases** en el [Calendario](app:/calendar), vaya al día y toque **Reservar una sala**.
2. Diga para qué es la sala: **Sesiones de la empresa** o **Clientes propios del profesional**. No hay nada elegido de antemano. Quien gestiona los servicios elige también al profesional, o **Limpieza o mantenimiento** para bloquear la sala sin nadie.
3. Fije el día y las horas. Se muestran todas las salas: las libres se pueden elegir, las demás están en gris con el motivo (qué ocupa la sala y hasta cuándo, o una regla de la empresa).
4. Elija una sala y toque **Reservar**. Aparece ese día en **Salas reservadas**, en el Calendario bajo **Clases** y, para el profesional, en **Mis salas de esta semana** dentro de **Las mías**.
5. Toque una reserva para abrirla. **Mover la reserva** le da otra sala, otro día u otra hora; **Cancelar la reserva** deja libre la sala.
6. En una reserva para las sesiones de la empresa, quien planifica toca **Planificar una clase aquí**: el formulario se abre con la sala, el día, la hora y el profesional ya rellenos.

**Conviene saber**

- El derecho **Reservar salas** permite a un profesional reservar solo para sí mismo; necesita su propia ficha de profesional. Quien tiene **Gestionar servicios y paquetes** reserva para cualquiera y no está sujeto a las reglas siguientes.
- Las horas, la antelación, la duración mínima y máxima, los clientes propios y la aprobación se fijan para la empresa y para cada sala (**Salas: aprobación** y los ajustes contiguos).
- Una reserva pendiente de aprobación ya guarda su sala. Si la mueve quien gestiona los servicios, decide otra persona.
- Quien solo puede ver la lista de asistencia lee que una sala está **Ocupada** y cuándo, nunca por quién ni para qué.
- Una clase planificada en una reserva es un borrador hasta que toque **Publicar**: los clientes no ven nada antes. El planificador rechaza una clase en una sala que guarda otra persona.
- Una reserva en la que ya hay personas inscritas no se mueve ni se cancela; se le indica cuántas son. Mueva o cancele antes esas sesiones.
- Si se corta la conexión, toque de nuevo **Reservar**: la sala se reserva una sola vez.

**Véase también:** [Lista de asistencia](help:user.sessions.roster) · [Horario](help:user.sessions.timetable)

<!-- anchor: user.sessions.room-hire -->
### Alquilar una sala para sus propios clientes

**Público:** Administrador/a · Propietario

Un profesional que reserva una sala para sus propios clientes paga su precio. Lo lee antes de confirmar y lo encuentra después en la reserva.

**Pasos**

1. En la lista de salas, toque **Precios de alquiler** en una sala y fije lo que cuesta una hora, medio día o un día, para todos los profesionales o para uno de ellos.
2. Abra un profesional y toque **Elegir el cliente**: sus salas se facturan a ese cliente. Sin él no puede reservar una sala para sus propios clientes.
3. Cuando un profesional reserva una sala para **Clientes propios del profesional**, el formulario muestra el precio, cómo se calcula y hasta cuándo la cancelación es gratuita. No se envía nada antes de haber leído el precio.
4. Toque la reserva para leer su precio, lo cobrado y la factura. **Cancelar la reserva** dice primero lo que cuesta cancelar.
5. Un profesional que no ve la lista de asistencia abre **Mis salas** desde el menú o desde el calendario de **Yo**.
6. Quien emite las facturas abre **Salas reservadas** en el menú, elige el día y toca la sala alquilada. **Elegir el cliente** fija allí quién paga. Una vez usada la sala, **Facturar ahora** hace la factura enseguida en lugar de en el momento habitual; su número aparece entonces allí, y **Abrir la factura** la abre.

**Conviene saber**

- El precio lo leen el profesional y quien puede ver las finanzas. Quien solo gestiona los servicios lee que se aplica un precio.
- El precio se guarda al reservar: cambiar los precios después no lo cambia. Si cambia mientras el formulario está abierto, mire primero el nuevo.
- Cancelar demasiado tarde cuesta la parte que fijó la empresa. No cuesta nada cuando cancela la empresa, o cuando ella misma reservó o movió la sala.
- Cuando la empresa reserva una sala para un profesional o mueve su reserva, se le avisa. El aviso nombra la sala y la hora, no el precio, y abre la reserva.
- Quien solo emite facturas lee de una sala alquilada el profesional, la hora y si está facturada, no la nota. Cualquier otra reserva dice **Ocupada**. Esa persona no mueve ni cancela nada.
- Lo que retiene una factura se dice debajo de **Facturar ahora**: no se ha elegido cliente, no hay servicio en el ajuste **Alquiler de salas: servicio en la factura**, o el precio se acordó en otra moneda. Corríjalo y toque de nuevo: una factura nunca se hace dos veces.

**Véase también:** [Reservar una sala](#reservar-una-sala)

<!-- anchor: user.sessions.requests.decide -->
### Solicitudes para unirse

**Público:** Administrador/a · Propietario

Acepte o rechace las solicitudes para unirse a una clase que esperan una decisión, y fije cómo se participa en una sesión.

**Pasos**

1. Abra **Lista de asistencia**. Mientras haya solicitudes en espera, **Solicitudes para unirse** aparece sobre el día: cada una nombra a la persona, la clase y su hora, su mensaje y cuándo caduca. Las solicitudes de una sesión aparecen también sobre sus personas.
2. Toque **Aceptar**: la persona queda reservada.
3. O toque **Rechazar**, escriba un **Motivo (opcional)** que la persona leerá y toque **Rechazar la solicitud**.
4. Para fijar cómo se participa en una sesión, abra sus personas y elija **Forma de participar en esta sesión**: **Como lo fija su servicio**, **Reservar una plaza** o **Bajo solicitud**. La elección se guarda al instante.

**Conviene saber**

- Decide quien reserva para cualquiera. El profesional de la sesión decide también sus propias sesiones cuando **Clases: quién decide una solicitud** es **El equipo, y el profesional para sus sesiones**. Nadie decide su propia solicitud.
- Aceptar reserva la plaza comprobando de nuevo las reglas de la clase y lo que la paga. Una clase completa rechaza la aceptación y la solicitud sigue esperando, salvo que **Clases: aceptar una solicitud si está completa** ponga a la persona en la lista de espera.
- Un motivo tiene como máximo 500 caracteres; uno más largo se indica bajo el campo.
- Cuando dos personas aceptan a la vez la última plaza, una aceptación pasa y a la otra se le dice que la clase está completa.
- Una solicitud sin respuesta caduca cuando se cierran las solicitudes antes del inicio. Se avisa a la persona de cada decisión.
- La forma de participar de un servicio se fija en el servicio (**Forma de participar**), la del negocio en **Clases: forma de participar**. Solo quien gestiona los servicios fija la de una sesión.

**Véase también:** [Lista de asistencia](help:user.sessions.roster)

<!-- anchor: user.sessions.book-for-client -->
### Reservar para un cliente

**Público:** Miembro · Administrador/a · Propietario

El equipo reserva para cualquier cliente una clase próxima, o una cita con cualquier profesional; un profesional reserva citas para clientes en sus propias horas libres.

**Pasos**

1. Abra **Lista de asistencia** y toque **Reservar para un cliente** en la barra. Los servicios están en **Clases** y **Citas**.
2. Para una clase, tóquela y luego una de sus próximas fechas: cada una muestra cuántas plazas están ocupadas. Elija al cliente o toque **Nuevo cliente**, lea qué ocurre y qué paga, y toque **Reservar**.
3. Para una cita, escriba al menos dos letras del nombre del cliente y elíjalo, o toque **Nuevo cliente** e introduzca **Nombre** y **Apellidos**.
4. En **Qué**, elija el servicio; en **Con quién**, el profesional. Elija un **Día**, luego una de las **Horas libres**, y toque **Reservar**.

**Conviene saber**

- Reservar una clase para un cliente requiere **Gestionar reservas de otros** o **Gestionar servicios y paquetes**.
- Antes de reservar, la ficha nombra el bono o la afiliación que paga, o el importe que queda pendiente. Una clase completa pone al cliente en la lista de espera, que no gasta nada de un bono.
- Una reserva no es una visita: el cliente cuenta como presente desde el registro de su asistencia.
- Necesita el derecho **Reservar citas para mis clientes** para reservar con usted como profesional, o **Gestionar reservas de otros** o **Gestionar servicios y paquetes** para reservar con cualquier profesional. Nadie tiene el primero por defecto; un propietario lo concede en la gestión de roles.
- Con el derecho para sus propios clientes, solo usted aparece en **Con quién**, y el servidor rechaza cualquier otro profesional: «Solo puede reservar sus propias citas.»
- La búsqueda muestra solo nombres, con la última vez que tuvo al cliente en una sesión. No muestra ningún saldo ni expediente.
- Una reserva que usted hace para un cliente, a la que el cliente no asistió ni confirmó, no le abre ningún expediente del cliente.
- Las horas libres, el depósito y las **Siguientes horas libres** siguen las mismas reglas que una cita que una persona reserva para sí misma.
- Un nuevo cliente se guarda solo con su nombre: sin inicio de sesión, sin suscripción, sin afiliación. Si alguien con ese nombre quizá ya está aquí, el formulario lo dice: [Quién ya está aquí](help:user.members.already-here).
- En el mostrador, en una ventana grande, toque una cita próxima y luego **Reasignar** para darla a otro profesional a la misma hora: elija el **Profesional** entre quienes ofrecen el servicio, mantenga la sala o elija otra libre del mismo tipo en **Sala**, y toque **Reasignar**. El cliente conserva la misma reserva. También puede arrastrar la cita a la fila del otro profesional.
- Reasignar requiere **Gestionar reservas de otros** o **Gestionar servicios y paquetes**. El servidor rechaza un profesional que no ofrece el servicio, que no trabaja o no está libre a esa hora (indica su siguiente hora libre), y una sala que no está libre; nada cambia cuando lo rechaza.

<!-- anchor: user.sessions.customers -->
### Clientes

**Público:** Miembro · Administrador/a · Propietario

Las personas que vienen a sus sesiones, en una tabla: lo que cada una tiene y hasta cuándo, su última visita, sus cancelaciones tardías y sus ausencias.

También se encuentra a quien hasta ahora solo ha recibido una factura cuando usted reserva o vende y puede reservar para cualquiera: escriba su nombre o su apellido. Esa persona no necesita una cuenta para ello, y entra en esta tabla con su primer bono o su primera reserva.

**Pasos**

1. Abra **Clientes** desde el menú, en el grupo del estudio.
2. Escriba parte de un nombre en el filtro para encontrar a alguien, o toque **Tiene algo** para quedarse con quienes tienen un bono o una membresía ahora.
3. Toque el encabezado de una columna para ordenar por ella: **Hasta** pone arriba lo que termina primero.
4. Para vender antes de cualquier reserva, toque **Vender un bono**. Escriba el nombre del cliente y selecciónelo, elija el producto (cada uno muestra su precio con IVA y lo que da) y toque **Vender un bono**. Se emite la factura, y el bono cuenta en cuanto se paga. Un abono con precio se vende por meses: elija si empieza hoy o el primer día del mes siguiente, y lea qué días cubre el primer precio.
5. Para una persona nueva, toque **Nuevo cliente** (en un teléfono, bajo ⋮) y reserve su primera clase o cita. Después está en la lista y puede venderle un bono.
6. Para su factura, abra a la persona y toque **Dirección y datos fiscales**: se abre el formulario de la ficha que ya tiene. Quien tiene una cuenta mantiene ambos en su propio perfil, y la página lo dice.

**Conviene saber**

- El personal con **Gestionar reservas de otros** o **Gestionar servicios y paquetes** ve a todos los clientes: una persona aparece en cuanto está reservada en una sesión o tiene algo. En **Tiene**, un bono muestra las sesiones restantes, uno congelado el día en que termina la congelación, y uno vendido y aún no pagado lo indica.
- Un profesional con **Ver las listas de asistencia de las clases**, **Registrar la asistencia a las clases** o **Reservar citas para mis clientes** ve solo a sus propios clientes, con su última visita con él. No ve nada de lo que tiene un cliente, ni cancelaciones tardías ni ausencias.
- En la página de un cliente, cada abono mensual muestra el mes en curso y el siguiente; quien puede emitir facturas lo termina allí con **Terminar el abono**, y la pregunta indica el último día.
- La columna **Pendiente** y el filtro **Con importe pendiente** solo aparecen para quien tiene **Ver las finanzas del espacio** o **Emitir facturas y conciliar pagos**. Cada moneda va en su propia línea; los importes en dos monedas nunca se suman.
- Si falta un producto, créelo desde la venta con **Nuevo bono o membresía**, si puede gestionar los servicios. Una venta emite una factura: mientras las facturas a clientes estén desactivadas, se rechaza y lo dice. También se rechaza mientras los datos del negocio para las facturas estén incompletos, y nombra lo que falta. Si se corta la conexión, toque **Vender un bono** otra vez: se vende una sola vez.
- Quien gestiona la facturación encuentra también **Válido enseguida, pagado más tarde** en la venta. Úselo cuando factura primero y cobra después, por ejemplo a una empresa a fin de mes: el bono cuenta desde el día de la venta, su factura queda pendiente y el motivo que indique se guarda con el bono. Déjelo desactivado cuando la persona paga ahora o en línea: el bono cuenta entonces una vez pagado.
- La factura de un bono y la de un mes de una suscripción vencen según las condiciones de pago del cliente o, si no tiene, según las de su empresa. Si se paga en el momento en recepción, queda saldada, sea cual sea la fecha que indique.
- Cuando la factura de un bono se anula, o unas notas de abono la devuelven por completo, el bono termina: ya no paga nada, y las visitas hechas con él siguen en el historial. Las plazas reservadas con él para más adelante siguen reservadas, y usted decide sobre ellas. Una factura abonada en parte no cambia nada.

<!-- anchor: user.sessions.fees -->
### Liquidaciones de honorarios

**Público:** Propietario · Administrador/a con el permiso

Los honorarios son lo que un profesional independiente gana por una sesión o por una hora. Una liquidación por proveedor y mes reúne las sesiones impartidas, dice lo que usted debe por ellas y asegura que lo deba una sola vez.

**Pasos**

1. Abra a la persona desde **Profesionales**. Bajo una relación que nombra a un proveedor, toque **Fijar honorarios** y elija **Por sesión** o **Por hora**, el importe y el primer día, para todos los servicios o para uno. Cuentan los honorarios vigentes el día de la sesión. Con **Parte del valor** introduce un porcentaje en lugar del importe: al 60 %, una sesión con un valor de 149,00, IVA incluido, da 89,40 de honorarios. El profesor ve en su liquidación el valor de cada una de estas sesiones.
2. Abra **Liquidaciones de honorarios** en el menú, elija el mes y el proveedor, y toque **Preparar la liquidación**. Cada sesión es una línea con su día, servicio, minutos, asistencia, tarifa y honorarios; una sesión anulada figura a 0. **Actualizar** vuelve a leer las sesiones y los honorarios.
3. Mire **Sesiones por resolver**: allí figura una sesión sin relación, sin honorarios o con la asistencia abierta, con el botón que lleva a lo que falta. Con una parte, también espera allí una sesión que alguien aún tiene que pagar o que aún no está facturada. Resuélvala o déjela para la siguiente liquidación.
4. Toque **Añadir un ajuste** para un importe aparte de las sesiones, como un desplazamiento. Con un signo menos se descuenta.
5. Cuando el mes haya terminado, toque **Confirmar la liquidación**. La pregunta dice lo que se deberá. Después las líneas ya no cambian, y cada profesional lee las suyas.
6. Cuando llegue la factura del proveedor, introdúzcala en **Compras** y toque **Vincular la factura del proveedor** en la liquidación. Puede vincularla antes o después de confirmar.

**Conviene saber**

- Si después de la confirmación se devuelve un pago o se corrige una factura, la liquidación confirmada queda como está. La siguiente abierta nombra la sesión en **Sesiones cuyo valor ha cambiado**, con el valor y los honorarios de entonces y de ahora. **Incorporar la diferencia** abre la corrección ya rellenada; no se corrige nada hasta que usted la guarde.
- Lo que hace la confirmación se elige en **Honorarios: al confirmar una liquidación**: se crea un cargo enseguida, o no se crea ninguno y se espera la factura del proveedor. El cargo creado aquí es su propio registro, no la factura del profesional; no indica ningún impuesto y solo se debe cuando una segunda persona lo ha aprobado.
- **Un proveedor, otra elección**: donde fija los honorarios, **Al confirmar una liquidación de este proveedor** lo decide solo para este proveedor: **Crear el documento por aprobar** o **Esperar la factura del profesor**. Vale para todas las personas que enseñan a través de él. Para un proveedor con número de IVA se propone esperar, porque su factura indica el IVA y un cargo creado aquí no.
- La factura del proveedor ocupa el lugar del cargo creado aquí, también cuando este ya está aprobado, siempre que no se haya pagado ni abonado nada de él. El cargo aprobado se anula entonces: **Compras** lo muestra sustituido por la factura, una **Anulación de una factura** con fecha de hoy lo retira de los libros, y ningún mes anterior cambia. La factura aún debe aprobarse antes de que se deba. En ambos casos los honorarios se deben una sola vez.
- Anular un cargo aprobado requiere el permiso **Aprobar gastos**. Si usted mismo introdujo la factura, la vincula otra persona con ese permiso, salvo que su negocio le deje decidir a solas.
- Un cargo del que se pagó o abonó algo se queda. Una factura del importe que aún se debe y que no indica ningún impuesto queda adjunta a él; cualquier otra se rechaza. Si un pago se registró por error, anúlelo en el cargo y vincule la factura de nuevo. Si no, un abono del proveedor retira lo que sobra y otra factura añade lo que falta.
- **Los importes difieren**: si la factura tiene otro importe, usted ve los dos y la diferencia. Si la acepta, se debe la factura; si vuelve atrás, nada cambia. Si una factura vinculada se modifica más tarde, la liquidación muestra la diferencia: corrija el cargo mientras no esté aprobado o lleve la diferencia a la siguiente liquidación como ajuste.
- Si el cargo se rechazó, no se debe nada por él: toque **Crear el cargo de nuevo** o vincule otra factura.
- Un mes confirmado queda como está. En la siguiente liquidación, toque **Corregir una sesión anterior**, elija la sesión e indique los honorarios correctos: allí solo se añade el importe que falta o que se pagó de más.
- Una persona empleada no tiene honorarios ni liquidación. Unos honorarios con los que se pagó una sesión confirmada pueden terminar, pero no modificarse.
- DesKilo no paga al profesional, no emite su factura y no retiene ningún impuesto.

<!-- anchor: user.workspace.settings.privacy-records -->
### Registros de privacidad

**Público:** Propietario · Administrador/a con el permiso

Una empresa puede llevar sus registros de privacidad: sus **Políticas de conservación**, cuánto tiempo conserva lo que cubre cada una y con qué fundamento, y sus **Almacenes de datos**, dónde conserva datos personales, con qué finalidad y según qué política. Un aviso de privacidad y una retención indican entonces una política en lugar de describirla con palabras. Una empresa que no lleva ninguno escribe su conservación con palabras, como antes. La función **Registros de privacidad** lo activa.

**Pasos**

1. Abra **Datos maestros**, luego **Políticas de conservación**, y toque **Añadir una política**. Indique un nombre, el **Plazo en meses** (vacío cuando el fundamento fija el plazo, como la duración de un contrato) y el **Fundamento legal o motivo**, y guarde.
2. Abra **Almacenes de datos** y toque **Añadir un almacén de datos**. Indique un nombre y la **Finalidad del tratamiento**, elija su **Política de conservación** y guarde.
3. Toque **Retirar** en un registro que ya no se usa; **Registros retirados** lo lista, con **Recuperar**.
4. Cuando establezca una retención, elija junto a su motivo la **Política de conservación** que sigue.

**Conviene saber**

- Un aviso de privacidad que indica una política muestra su plazo y su fundamento desde el registro. Una política retirada más tarde permanece en los avisos, almacenes y retenciones que la indican; uno nuevo solo indica una política activa.
- Dos registros activos de un mismo tipo no pueden compartir un nombre. Un registro nunca se elimina, solo se retira.
- Un plazo es un número entero de meses de 1 a 1200.

<!-- anchor: user.workspace.settings.units -->
### Unidades de medida

**Público:** Propietario · Administrador/a con el permiso

Sus artículos, presupuestos y facturas se miden en unidades, y algunas se convierten en otras: 1 km son 1000 m. Cada negocio empieza con las habituales (pieza, g, kg, ml, cl, l, mm, cm, m, km, m², min, h); usted añade las suyas, por ejemplo una bobina de cable de 50 m.

<p><img src="images/user-workspace-settings--units.es.jpg" width="280"></p>

**Pasos**

1. En [Unidades de medida](app:/settings/units), a la que se llega desde **Datos maestros**, pulse **Nueva unidad**.
2. Rellene **Código de la unidad** (ya no podrá cambiarse), **Su nombre para la unidad**, **Mide** y **Una unidad equivale a** en la unidad base de lo que mide: 1000 para un km contado en m, 0,001 para un mm.
3. Si quiere, rellene **Código UN/ECE (para facturas electrónicas)**, que llevan las facturas electrónicas (KMT para un km).
4. Pulse **Guardar**.

**Conviene saber**

- Una unidad básica conserva su dimensión y su factor; puede darle su propio nombre.
- Una unidad en uso (un artículo contado con ella, un movimiento de stock, un presupuesto o una línea de factura) conserva para siempre su dimensión y su factor: una corrección es una unidad nueva. Una unidad que nadie usa puede archivarse (**Archivar**) y mostrarse de nuevo (**Mostrar de nuevo**).
- Una conversión es exacta: 2,5 km son 2500 m. Dos clases de unidad nunca se convierten, y un resultado que seis decimales no pueden contener se rechaza, nunca se redondea.
- Solo el propietario y los administradores autorizados a cambiar los ajustes del espacio mantienen las unidades.
- Las unidades están siempre aquí. La función **Unidades de medida** en **Funciones** decide si los presupuestos y las facturas ofrecen sus propias unidades y si los selectores de un artículo ofrecen todas las unidades; mientras está desactivada, solo ofrecen las unidades habituales.

**Véase también:** [Papel de los documentos](help:user.workspace.settings.paper)

<!-- anchor: user.workspace.settings.devices -->
### Dispositivos

**Público:** Propietario · Administrador/a con el permiso

Un terminal de caja es la pequeña pantalla del mostrador que cobra. Lo conecta a su empresa desde **Dispositivos**: la aplicación lee el código QR del terminal, muestra qué terminal es y le da el código que lo conecta a una caja. Después el terminal espera su aprobación.

**Pasos**

1. Active **Terminales de caja** en **Funciones** (necesita **Sesiones de caja y cierre del día** y está desactivado hasta que lo pida).
2. En el terminal, mantenga pulsado el botón **BOOT** 3 segundos: muestra su código QR y su código, por ejemplo 3DNGP-UN9CG. Un terminal aún no configurado los muestra por sí solo.
3. En [Dispositivos](app:/settings/devices), ponga el código QR delante de la cámara. Compare el terminal y su **Huella** con la pantalla del terminal.
4. Elija la **Caja** a la que sirve el terminal y toque **Obtener un código de conexión**. El código vale una sola vez, solo para este terminal, durante los minutos que indica su configuración (5 por defecto).
5. Cuando el terminal ha usado el código, aparece en la lista como **Pendiente de su aprobación**. Toque **Aprobar**, compruebe que la pantalla del terminal muestra la huella que indica la aplicación y confirme: el terminal queda **Conectado**.

**Conviene saber**

- Solo el propietario de la empresa obtiene un código, aprueba un terminal o lo quita. Quien puede abrir la configuración ve la lista.
- **Quitar** pone fin a la conexión de un terminal con la empresa. Para volver a usarlo, conéctelo con un código nuevo.
- Escribir el código junto al QR (donde no hay cámara) muestra qué terminal es; para conectarlo, escanee su código QR. Un terminal cuyo código QR no se acepta para conectar necesita primero el nuevo firmware.
- Un terminal sin Wi-Fi (por ahora el Elecrow CrowPanel Advance 10.1) llega a la empresa a través del dispositivo al que está enchufado. Conéctelo a un ordenador, teléfono o tableta con DesKilo abierto y, en ese dispositivo, toque **Conectar a través de este dispositivo** en **Terminales en este dispositivo**; después conéctelo con su código QR como cualquier terminal, mientras ese ordenador siga encendido.
- **Comprobado en su propio dispositivo**. Antes de que un terminal sin Wi-Fi reciba un código, el dispositivo al que está conectado le pide, por el cable, que demuestre que es el terminal cuyo código QR escaneó, y comprueba que el servidor de su negocio responde. Escanee su código QR en ese dispositivo: en cualquier otro, Dispositivos indica el dispositivo que debe usar y no da ningún código. Cuando la comprobación se detiene, Dispositivos dice por qué: ningún terminal así está conectado a través de este dispositivo, otra aplicación usa un puerto, no se puede contactar con el servidor, el terminal del cable es otro o está configurado para otro servidor, o nada respondió a tiempo. **Reintentar** lo comprueba otra vez. Un código dado y aún no tomado se muestra de nuevo al volver a escanear el terminal, nunca uno segundo; la aplicación espera a que el terminal lo tome, y **Esperar de nuevo** espera otra vez.
- **Esperas** en **Terminales en este dispositivo** fija, en segundos, cuánto espera este dispositivo la respuesta del terminal a su comprobación, la del servidor y la toma del código por el terminal (10, 10 y 120 por defecto, cada una de 3 a 900). Se guardan solo en este dispositivo.
- **Encontrado de nuevo por sí mismo.** Un terminal conectado a través de este dispositivo se vuelve a conectar por sí mismo cuando regresa: después de desconectar y volver a conectar su cable, después del reposo del ordenador, en otro puerto o cuando DesKilo se inicia de nuevo. Mientras tanto, **Terminales en este dispositivo** indica que se está buscando, con los intentos hechos; cuando la búsqueda termina, indica que el terminal no se ha encontrado, y **Olvidar** deja de buscarlo. **Detener** en un terminal también lo termina. Un terminal que acaba de instalar desde este dispositivo se conecta al arrancar, sin volver a pulsar **Conectar a través de este dispositivo**. Cada puerto indica qué es (el puerto de instalación del terminal, su USB propio o un puerto de tipo desconocido) y por qué no se puede usar: otra aplicación lo ocupa, el ordenador lo rechaza o el controlador del chip USB del terminal no está instalado. En la misma ventana **Esperas**, **Volver a encontrar un terminal** fija el primer intento (tras 2 segundos), la pausa más larga entre intentos (60 segundos), cuándo dejar de buscar (tras 60 minutos) y cuánto espera un puerto a que un terminal se identifique (12 segundos). Se guardan solo en este dispositivo.
- Un terminal con pantalla táctil configurado para seguir a la aplicación (su uso **auto**) también muestra un código QR que cambia, y se conecta solo como un terminal sin pantalla táctil: toque **Conectar**, no hay nada que escribir.
- Un código que un terminal equivocado presenta demasiadas veces se agota (5 veces por defecto). Ambos números están en la configuración de la empresa: **Código de conexión de un dispositivo: minutos** y **Código de conexión de un dispositivo: intentos**.
- Un terminal solo vende para un cajero que lo autorizó desde su propia sesión. **Un cajero sigue conectado a un terminal de caja durante** (30 minutos por defecto) fija cuánto dura una autorización, nunca más que la sesión del cajero; cerrar la sesión la termina.
- **Vender en un terminal de caja.** En **Cajas y cajones**, **Terminales de caja** lista los terminales conectados para quien puede vender. Un terminal que **Pide un cajero** ofrece **Vender en este terminal a mi nombre**: desde entonces vende a su nombre hasta la hora indicada (**Usted vende en él hasta las** …). **Terminar** lo detiene; el terminal conserva su cesta y vuelve a pedir un cajero. En **Dispositivos**, cada terminal dice quién vende en él y hasta cuándo, y el propietario puede **Terminar**.
- Un terminal muestra como máximo 6 páginas del diseño de su caja y 24 teclas por página. Cuando el diseño publicado es más grande, la ficha del terminal en **Dispositivos** lo indica, y el terminal conserva el diseño que tenía.
- **Vista previa en el terminal** muestra lo que un terminal muestra del diseño publicado de su caja, antes de conectar un terminal (una vez elegida la caja) y en la ficha de cada terminal: cada página en las proporciones del terminal, las teclas que ejecuta y las que pone en gris con el motivo: un artículo que ya no se vende, una tecla de categoría cuya página no muestra, o una tecla que aún no ejecuta (solo en la caja de la aplicación).
- **Etiqueta de precio**. En la tarjeta de un terminal conectado, **Uso** lo convierte en una **Caja** o una **Etiqueta de precio**. Una etiqueta muestra un artículo, elegido en **Artículo mostrado** entre los artículos que vende el negocio: su nombre y su precio, leídos de nuevo cada minuto. No vende nada y no pide ningún cajero. Un terminal que guarda un pago sigue siendo una caja hasta que ese pago se resuelve. Un artículo que ya no se vende deja la etiqueta vacía; cuando el terminal no llega al servidor, conserva el último precio y dice desde cuándo.
- **Pantalla de puesto**. **Uso** también puede convertir un terminal conectado en la **Pantalla de puesto** de un lugar de su plano, elegido en **Puesto mostrado**: un asiento, una mesa, una sala o una planta. El terminal muestra el nombre del lugar, libre u ocupado con el horario de la reserva, y la próxima reserva del día; una reserva de la mesa, sala o planta que contiene el lugar también cuenta. Nunca muestra quién reservó. Muestra el código del lugar: quien lo escanea con la app Deskilo registra su llegada o reserva allí, como sí mismo. Cuando el terminal no llega al servidor, conserva lo último que mostraba y dice desde hace cuánto; nunca muestra libre un lugar que no pudo leer.
- **Quiosco**. **Uso** puede convertir un terminal conectado en el **Quiosco** de una planta, elegida en **Planta mostrada**: una pantalla de pared en la entrada que muestra cada puesto de esa planta (las salas y mesas reservadas enteras, luego los puestos) libre u ocupado con la hora de la reserva, y la próxima reserva del día. Nunca muestra quién reservó. Un toque en un puesto abre su código: quien lo escanea con la app Deskilo se registra o reserva allí, en su propio nombre; la tarjeta se cierra sola al cabo de un minuto. Una planta con más puestos de los que muestra el terminal lo dice. Cuando el terminal no llega al servidor, conserva lo último que mostró y dice desde cuándo; nunca muestra libre un puesto que no pudo leer. Un terminal configurado para seguir la app (la placa de 10,1 pulgadas) cambia aquí entre **Caja** y **Quiosco**, sin nueva instalación.
- **Una placa sin pantalla táctil** (la placa pequeña) se conecta sola. Configurada una vez para su red, muestra su código QR por sí misma: escanéelo, elija la caja y toque **Conectar**. En unos segundos aparece como **Pendiente de su aprobación**: apruébela y elija después en **Uso** si es una **Etiqueta de precio** o una **Pantalla de puesto**, y la placa lo muestra. Su código QR cambia cada vez que se muestra y cada pocos minutos mientras se muestra: solo el código QR que muestra ahora la conecta.
- Un terminal que conserva un pago que no pudo confirmar lo indica en su ficha: el importe, el ticket y desde cuándo. **Quitar** lo quita igualmente, una vez que confirma tras leer qué ticket comprobar en la caja; un código que lo conectaría a otra caja espera hasta que ese pago se resuelva.
- La ficha de cada terminal indica su firmware y **Último contacto** con la fecha y la hora en que el servidor supo de él por última vez, o **Aún sin contacto**. Es una hora, no una señal de que el terminal esté encendido: léala mirando el reloj.
- Un código nunca contiene 0, O, 1, I ni L. Un carácter erróneo, o dos intercambiados, se rechaza al instante, con palabras bajo el campo; mayúsculas, espacios y guiones no importan.

<!-- anchor: user.workspace.settings.devices-install -->
### Instalar en un terminal

**Público:** Propietario · Administrador/a con el permiso

Un terminal nuevo, o uno que debe empezar de nuevo, se instala desde el ordenador al que está conectado: la aplicación escribe el firmware y los ajustes del terminal por el cable USB, sin otro programa.

**Pasos**

1. Conecte el terminal a este dispositivo con un cable USB que transmita datos. Aparece en **Terminales en este dispositivo** en [Dispositivos](app:/settings/devices).
2. Toque **Instalar en un terminal** junto a su puerto.
3. Toque **Elegir los archivos del paquete** y elija install.json y las imágenes que nombra, tal como las empaqueta la compilación del firmware para su terminal.
4. Compruebe el **Modelo de terminal**, tal como está impreso en el terminal. Elija su **Uso** y el **Idioma de su pantalla**.
5. Escriba hasta tres redes Wi-Fi y sus contraseñas, en el orden en que el terminal las prueba.
6. Toque **Instalar**. La aplicación muestra cada paso: el terminal en modo de descarga, el paquete comprobado, la escritura, el reinicio.

**Conviene saber**

- El terminal se conectará a la instalación en la que ha iniciado sesión esta aplicación, con su clave pública: no hay que escribir nada más.
- Un paquete hecho para otro modelo de terminal u otro chip se rechaza antes de escribir nada. También una imagen que no es lo que dice el paquete.
- El terminal vuelve a leer cada imagen después de escribirla. Si una no se lee igual, el terminal no se reinicia con ella: inténtelo de nuevo.
- Lo que contenía el terminal se sustituye, también sus redes Wi-Fi. Después, conéctelo con su código QR, como arriba.
- En Windows, el chip USB del terminal necesita antes su controlador (la mayoría de los terminales llevan un CH340 o un CP2102). Un terminal conectado sin controlador, un puerto que usa otra aplicación y un puerto que el ordenador rechaza se dicen cada uno con palabras.
- Antes de escribir nada, la aplicación lee toda la memoria del terminal en una copia de seguridad en este dispositivo. La copia contiene el inicio de sesión del terminal y su configuración Wi-Fi: está cifrada, solo este dispositivo puede leerla y se elimina en cuanto termina la instalación, cuando se olvida el terminal o tras los días fijados en **Esperas** › **Fin de una instalación**.
- La aplicación lee el chip del terminal, su revisión y su dirección, y los muestra. Varios modelos de terminal comparten un chip: entonces la aplicación pregunta **¿Qué terminal es este?** antes de escribir nada.
- Una instalación interrumpida (cable desconectado, ordenador en reposo) ofrece **Reanudar** en el mismo puerto: continúa desde su último paso verificado. **Empezar de nuevo** la abandona y elimina su copia de seguridad.
- Un terminal en su enlace USB (el CrowPanel P4) está listo cuando saluda tras el reinicio, dice en qué estado está y muestra su primera pantalla en su uso. Cada uno de estos pasos tiene su propia espera en **Esperas** › **Fin de una instalación**, y se nombra el paso que se espera. Un terminal en Wi-Fi está listo al reiniciarse.
- **Actualizar** escribe un paquete más reciente del mismo terminal y conserva su configuración, su identidad y sus ventas sin liquidar. **Reparar** vuelve a escribir la misma versión y también los conserva. Ninguno pide las redes.
- **Configurar**, junto a un terminal que ha dicho quién es, elige su uso, su lugar o lo que muestra, como en su ficha, sin escribirlo; después la aplicación espera a que el terminal muestre su nuevo uso.

<!-- anchor: user.workspace.settings.devices-update -->
### Actualizar un terminal

**Público:** Propietario · Administrador/a con el permiso

El firmware de un terminal se actualiza por el enlace que utiliza. Un terminal en Wi-Fi toma por sí mismo un firmware más reciente. Un terminal en su enlace USB (el CrowPanel P4) no lo busca: se actualiza desde la aplicación, por su cable. En ambos casos el terminal conserva sus ajustes, su identidad y sus ventas sin liquidar, y un firmware nuevo que no arranca bien lo deshace el propio terminal.

**Pasos** (un terminal en su enlace USB)

1. Conecte el terminal a este dispositivo con un cable USB que transmita datos. Aparece en **Terminales en este dispositivo** en [Dispositivos](app:/settings/devices) e indica el firmware que ejecuta.
2. Toque **Actualizar** junto a su puerto.
3. Toque **Elegir los archivos del paquete** y elija install.json y las imágenes que nombra, de una versión más reciente para el mismo modelo de terminal.
4. Toque **Actualizar**. La aplicación muestra cada paso, como en una instalación, y el terminal está listo en cuanto se anuncia tras su reinicio y muestra su primera pantalla.

**Conviene saber**

- **Actualizar** solo escribe una versión más reciente que la que ejecuta el terminal. Un paquete que no es más reciente, o un terminal cuya versión aún no se conoce, se rechaza antes de escribir nada: conecte primero el terminal o instálelo.
- **Por Wi-Fi**, un terminal busca una actualización un minuto después de arrancar y luego cada seis horas. Solo acepta una actualización firmada con una clave en la que confía su firmware, construida para su propio modelo de terminal y su chip, más reciente que la versión que ejecuta y no inferior a la versión más baja permitida. Un firmware que no confía en ninguna clave nunca acepta una actualización por Wi-Fi.
- El terminal escribe el nuevo firmware junto al que ejecuta mientras sigue vendiendo, y lo comprueba entero antes de usarlo. Una descarga que se interrumpe se reintenta hasta tres veces; una fallida no cambia nada y el terminal sigue con su firmware.
- El terminal solo se reinicia con el nuevo firmware cuando no hay nada en curso: ningún pago enviado y sin respuesta, ningún pago guardado y sin liquidar, ningún carrito ni pantalla en uso. Hasta entonces espera. No se borra nada para hacer sitio a la actualización.
- **Vuelta atrás.** Tras el reinicio, el nuevo firmware está a prueba. Sus registros deben abrirse, y su pantalla y su táctil o sus teclas deben funcionar enseguida; el servidor debe responder en seis intentos, con 30 segundos de intervalo. Hasta entonces no se acepta ningún pago ni cambia ningún registro. Si una comprobación falla, o el terminal se reinicia antes de que el firmware se acepte, el terminal vuelve por sí mismo al firmware del que venía. Una actualización por Wi-Fi nunca trae una versión más antigua.
- **Reparar** vuelve a escribir, por su cable, la versión que ejecuta el terminal, después de que no pudiera arrancar o superar sus comprobaciones: el camino de vuelta para un terminal que ya no arranca. Un terminal cuya versión no se conoce también se puede reparar. Un paquete de otra versión se rechaza.
- **Actualizar** y **Reparar** conservan los ajustes, la identidad y las ventas sin liquidar del terminal, y no piden las redes Wi-Fi. Un paquete que los sobrescribiría se rechaza antes de escribir nada. Antes de escribir, la aplicación guarda una copia de seguridad de la memoria del terminal en este dispositivo, como en una instalación, y una actualización interrumpida ofrece **Reanudar** o **Empezar de nuevo** en el mismo puerto.

<!-- anchor: user.workspace.settings.organisation -->
### Organización

**Público:** Propietario

Su negocio tiene sedes en el extranjero, en otro país o en otra moneda. Cada una es una casa: un negocio propio con las reglas de su país, su moneda y su propia contabilidad. Juntas forman una organización con una sede.

**Pasos**

1. En [Espacio](app:/workspace-settings?section=business), en **Negocio**, abra **Organización**.
2. Si el negocio aún no está en ninguna organización, toque **Hacer de este negocio la sede de una organización** y dele un nombre.
3. Toque **Añadir uno de mis negocios** para hacer de otro negocio del que es propietario una casa de la organización.
4. Toque **Sacar de la organización** junto a una casa para que vuelva a ser un negocio independiente.
5. Toque **Hacerla sede** junto a una casa de la que es propietario para convertirla en la sede. El propietario de otra casa ve **Salir de la organización** junto a ella.
6. Toque **Añadir una casa en el extranjero** para crear un negocio propio en otro país o en otra moneda: elija primero su país; su moneda, su zona horaria y el idioma de sus documentos se proponen a partir de él. El formulario dice qué viaja, qué llega inactivo para ponerle precio y qué no viaja. Toque **Crear la casa**: llega a ella, y su inicio muestra una vez cómo empezó.
7. En la nueva casa, su inicio muestra su primera tarea: primero los tipos de impuesto de su país y después **Ponga sus precios** para los servicios y paquetes que llegaron inactivos. Dé a cada uno un precio (0 lo hace gratuito) y un tipo, y actívelo; los tramos de cuota, el diseño y los enlaces de los documentos, las instrucciones de pago y la cuenta bancaria son propios de la casa. Toque **Hecho** cuando no quede nada.
8. En una casa de la que es propietario, active **Los miembros de las otras casas son bienvenidos aquí** para acoger al instante a un miembro de otra casa de la organización que lo pida, con las condiciones de esta casa para un nuevo miembro. Desactivado, la solicitud espera su decisión, que nombra la casa de la que viene la persona.

**Conviene saber**

- Cada casa muestra su país, su moneda y su propio rol en ella. Quién más es propietario de una casa se ve dentro de esa casa.
- Un miembro de una casa ve las otras casas de la organización en [Mis lugares](app:/me/spaces), bajo **Otras casas de** la organización, y toca **Pedir unirse**. Una pregunta dice antes lo que significa: su perfil se vuelve visible para esa casa, que es un negocio propio con sus propias condiciones, precios y moneda.
- En Mis lugares, las casas aparecen juntas bajo el nombre de la organización: primero la sede y después por país.
- Dentro de una casa, toque el nombre del negocio arriba para pasar a otra casa de la organización.
- Los importes en monedas distintas se muestran uno al lado del otro y nunca se suman.
- **Vista general** pone las cifras de las casas una al lado de otra. Cuando hay más de una casa, debajo de **Totales por moneda** se lee: **Incluye lo que estas empresas se han facturado entre sí.** Si una casa factura algo a otra, ese importe está en el total y no se descuenta.
- La sede sale la última: saque primero las demás casas.
- Solo un propietario del negocio y de la sede puede cambiar la organización.

**Véase también:** [País](help:user.workspace.settings.country)

<!-- anchor: user.businesses.summary -->
### Mis negocios

**Público:** Propietario · Administrador/a

Dirige dos negocios o más y quiere ver de un vistazo cómo está cada uno hoy. La aplicación se abre en **Mis negocios**.

**Pasos**

1. Abra la aplicación: quien dirige dos negocios o más llega a **Mis negocios**, una tarjeta por negocio.
2. Cada tarjeta muestra las reservas del día (y las sesiones), las decisiones que le esperan y las facturas por cobrar, con las vencidas y su importe en la moneda del negocio.
3. Toque una tarjeta para abrir ese negocio; toque las decisiones para abrirlas, o la línea vencida para abrir sus facturas.

**Bueno saber**

- Los importes en monedas distintas nunca se suman. Los negocios de una misma moneda tienen su propio total, que dice cuándo uno de ellos no dio cifra.
- Un negocio cuyas cifras no puede leer lo dice, y uno que no respondió conserva su **Reintentar**. Las demás tarjetas se muestran igualmente.
- Hoy es el día de cada negocio, en su zona horaria.
- Active **Abrir en el último negocio usado** para abrir en el último negocio usado, como antes. Esta elección se guarda en este dispositivo.
- Quien tiene un solo negocio sigue abriéndose en él. El propietario puede desactivar la página con la función **Resumen de mis negocios**.

**Véase también:** [Organización](help:user.workspace.settings.organisation)

<!-- anchor: user.workspace.settings.address -->
### Dirección del membrete

**Público:** Propietario · Administrador/a con el permiso

Usted quiere su dirección postal en el papel que envía el espacio.

<p><img src="images/user-workspace-settings--address.es.jpg" width="280"></p>

**Pasos**

1. En [Espacio](app:/workspace-settings?section=general), bajo **Datos generales**, toque **Dirección del espacio**: se abre [Identidad legal y facturación electrónica](app:/legal-identity).
2. Rellene la calle, el código postal y la localidad, y toque **Guardar**.

**Conviene saber**

- La dirección se introduce una sola vez: las cartas, las facturas y las facturas electrónicas la toman de ahí.
- Solo un propietario puede cambiarla. Las demás personas que abren esta página la leen.

**Véase también:** [País](help:user.workspace.settings.country)

<!-- anchor: user.workspace.settings.whatsapp-group -->
### Grupo de WhatsApp

**Público:** Propietario · Administrador/a con el permiso

Tiene uno o varios grupos de WhatsApp, y cada persona debe encontrar los que son para ella.

<p><img src="images/user-workspace-settings-community--whatsapp-group.es.jpg" width="280"></p>

**Pasos**

1. En [Espacio](app:/workspace-settings?section=community), abra **Comunidad e invitaciones**.
2. Toque **Añadir un grupo** e introduzca el nombre, para qué es el grupo y el **Enlace de invitación**. Para obtenerlo, abra el grupo en WhatsApp, toque su nombre y elija «Invitar con un enlace».
3. En **Para quién**, elija todos, ciertos roles o las personas de una actividad, una clase, un curso o una sede.
4. Toque **Guardar**. La línea de un grupo vuelve a abrir su formulario; su menú lo mueve, muestra su **Código QR para la pared** y lo elimina.

**Conviene saber**

- Cada grupo aparece encima de la lista de miembros, y solo para las personas para las que es. Nadie más conoce su nombre ni su enlace.
- El código QR lleva a una página de DesKilo, que comprueba cada vez si el grupo es para la persona. Un cartel impreso sigue valiendo cuando sustituye el enlace.
- La ficha de una clase al reservar y su entrada en el **Horario** muestran el grupo que es para la persona. Quien puede cambiar la clase encuentra allí **Enviar a WhatsApp**: un texto con la clase, el día, la hora y la sala, **Según lo previsto**, **Cambiado** o **Cancelado**. No nombra a ningún participante. Cópielo, abra WhatsApp y péguelo.
- Cuando alguien que dijo **Ya estoy dentro** se va, pierde el rol o lleva 14 días sin plaza en la clase, **Lo que le espera** le dice que saque a esa persona del grupo en WhatsApp. DesKilo no sabe quién está en el grupo y no saca a nadie. Después toque **Hecho**.
- Si restablece el enlace en WhatsApp, el antiguo deja de funcionar: introduzca aquí el nuevo. Hágalo también cuando un grupo para todos pase a ser solo para algunos.
- La línea de un grupo dice cuántas personas indican que su enlace no funciona.
- Las **Versiones anteriores de la aplicación** solo conocen un grupo. También muestran el enlace del grupo elegido ahí a personas cuya afiliación aún está pendiente o en pausa. Con **Ninguno** no muestran ningún enlace.

**Véase también:** [Mensaje de invitación](help:user.workspace.settings.invitation-message)

<!-- anchor: user.workspace.settings.invitation-message -->
### Mensaje de invitación

**Público:** Propietario · Administrador/a con el permiso

Usted quiere que las invitaciones suenen como usted, en cada idioma que use.

<p><img src="images/user-workspace-settings-community--invitation-message.es.jpg" width="280"></p>

**Pasos**

1. En [Espacio](app:/workspace-settings?section=community), abra **Comunidad e invitaciones**.
2. En **Idioma del mensaje**, elija el idioma del texto que está editando.
3. Escriba el texto. Toque una etiqueta como {firstName} o {inviteLink} para insertarla donde está el cursor.
4. Toque **Guardar**.

**Conviene saber**

- Deje el cuadro vacío para usar el mensaje integrado en ese idioma.
- La fila **Idioma del mensaje** solo dice qué borrador está en pantalla. No se guarda, y cada vez se abre en el idioma del espacio.
- Las etiquetas se rellenan al enviar una invitación. El código y el enlace los pone la app, así que no los pegue usted.

**Véase también:** [Invitar a alguien con un mensaje](help:user.workspace.code.invite)

<!-- anchor: user.workspace.settings.new-members -->
### Empezar igual a los nuevos miembros

**Público:** Propietario · Administrador/a con el permiso

Usted quiere que todos los que se unan empiecen con la misma suscripción y la misma regla para cuando se agoten sus días.

<p><img src="images/user-workspace-settings-members--defaults.es.jpg" width="280"></p>

**Pasos**

1. En [Espacio](app:/workspace-settings?section=membership), abra **Nuevos miembros**.
2. Fije el porcentaje de **Suscripción** con los botones de menos y más.
3. Elija **Bloqueado al agotarse**, **Pago por uso** o **Debe comprar un paquete**.
4. Toque **Guardar**.

**Conviene saber**

- Hasta que usted elija, quien se une por su cuenta empieza al 100 % con las reservas bloqueadas una vez agotado el derecho. En un espacio sin plazas que reservar empieza sin plan.
- Ponga el porcentaje a 0 y se lee **Sin plan**: los nuevos miembros no pagan entonces ninguna cuota mensual.
- Una persona que usted añade empieza sin plan, salvo que elija uno en el formulario.
- La suscripción propia de cada miembro se fija después, en la página del miembro.

**Véase también:** [La suscripción de un miembro](help:user.members.subscription)

<!-- anchor: user.workspace.settings.calendar -->
### Configurar los calendarios

**Público:** Propietario · Administrador/a con el permiso

Un estudio planifica en pasos de cinco minutos, una oficina reserva por medias jornadas. Diga una vez cómo se ven los calendarios de su empresa y cuándo preguntan. Vale para el Calendario, el horario, las citas y las clases para reservar.

**Pasos**

1. Abra [Espacio](app:/workspace-settings), toque **Negocio** → **Valores de los ajustes** y vaya a **Reservas**.
2. Elija las **Horas mostradas** y los **Días de una semana**, y con qué se abre el Calendario: **Primera vista en el ordenador** y **Primera vista en el teléfono**.
3. Ponga **Paso al mover** y **Duración de una entrada nueva** en los minutos con los que trabaja su empresa.
4. En **Qué representa un color**, elija si un color significa la clase, la persona o la sala.

**Conviene saber**

- **Preguntar antes de mover** empieza en **Cuando afecta a otros**: su propia reserva se mueve al momento, la de otra persona tras una pregunta. **Deshacer** revierte un cambio.
- Con **Cambiar entradas en el propio calendario** desactivado, una entrada se abre para cambiarla y nada se mueve a mano.
- **Espacio para cada hora** puede mostrar más del día de una vez. En el ordenador, Ctrl y la rueda del ratón agrandan o reducen las horas solo para usted.

**Véase también:** [Día, semana, mes y lista en el Calendario](help:user.reserve.calendar-views) · [Horario](help:user.sessions.timetable)

<!-- anchor: user.workspace.settings.wording -->
### Vocabulario

**Público:** Propietario · Administrador/a con el permiso

Usted quiere que la app use sus palabras: otro nombre para un asiento, para un estado en el plano, para una pestaña.

<p><img src="images/user-workspace-settings-wording.es.jpg" width="280"></p>

**Pasos**

1. En [Espacio](app:/workspace-settings?section=appearance), abra **Apariencia y textos** y toque **Vocabulario**.
2. Encuentre una palabra con **Buscar una palabra**, o toque **Solo modificados** para ver lo que ha renombrado.
3. Toque el lápiz que hay a su lado y escriba su palabra, para cada idioma.

**Conviene saber**

- La palabra del producto sigue visible debajo de la suya, de modo que ve lo que sustituye.
- **Restablecer** quita su palabra en lugar de copiar la del producto. El término sigue entonces al producto cuando este cambia su redacción.
- Los términos están agrupados según dónde aparecen: **Leyenda**, **El espacio**, **Navegación**, **Reserva**, y **Sesiones** cuando su negocio ofrece sesiones.
- **Sesiones** reúne lo que usted ofrece y quién lo imparte. Su tipo de negocio aporta sus propias palabras: los profesionales de un estudio son profesores; una consulta da citas con terapeutas; un salón da citas con estilistas. Una palabra que usted escribe sustituye a la de su tipo de negocio. Bajo cada palabra, **Palabra de su tipo de negocio** señala la de su tipo de negocio y **Palabra del producto** la del producto.

**Véase también:** [Colores](help:user.workspace.settings.colours)

<!-- anchor: user.workspace.settings.colours -->
### Colores

**Público:** Propietario · Administrador/a con el permiso

Usted quiere que la app vista su color. Elija uno y la app deriva de él sus temas claro y oscuro.

<p><img src="images/user-workspace-settings-colours--colours.es.jpg" width="280"></p>

**Pasos**

1. En [Espacio](app:/workspace-settings?section=appearance), abra **Apariencia y textos** y toque **Colores**. La fila está ahí mientras **Colores del espacio** esté activada en las funciones.
2. Toque uno de los colores, o escriba un código como #0F766E en **Color**.
3. Compruebe **Cómo se ve**, en **Claro** y **Oscuro**.
4. Toque **Guardar**. **Colores del producto** quita los suyos.

**Conviene saber**

- La app mantiene su propio contraste. Si un color fuera ilegible en algún sitio, se rechaza y la pantalla nombra la pareja de colores.
- En **Colores de las salas** puede añadir hasta ocho colores propios para las salas del plano.
- La marca DesKilo, los colores de los estados de los asientos y la franja que dice si un espacio es real o de prueba nunca se modifican.

**Véase también:** [Motivo](help:user.workspace.settings.pattern) · [Icono de la empresa](help:user.workspace.settings.branding)

<!-- anchor: user.workspace.settings.pattern -->
### Motivo

**Público:** Propietario · Administrador/a con el permiso

Usted quiere que su espacio se distinga fácilmente de los demás a los que pertenece una persona.

<p><img src="images/user-workspace-settings-colours--pattern.es.jpg" width="280"></p>

**Pasos**

1. Abra [Colores](app:/settings/colours).
2. En **Motivo**, toque **Liso**, **Rayas**, **Lunares**, **Cuadrícula** u **Ondas**.

**Conviene saber**

- El motivo dibuja su color en la etiqueta de este espacio y mientras el espacio se abre. En Yo, en cambio, cada negocio aparece con uno de unos pocos colores fijos, para que una persona distinga sus fechas.
- Se guarda en cuanto lo toca.

**Véase también:** [Colores](help:user.workspace.settings.colours)

<!-- anchor: user.workspace.settings.branding -->
### Icono de la empresa

**Público:** Propietario · Administrador/a con el permiso

Usted quiere que se vea de un vistazo de qué empresa se trata. Cada empresa tiene un solo icono: su imagen, o una o dos letras sobre un color, o, mientras no se elige nada, las primeras letras de su nombre.

<p><img src="images/user-workspace-settings-branding.es.jpg" width="280"></p>

**Pasos**

1. Abra [Espacio](app:/workspace-settings?section=business), sección **Negocio**, y toque **Icono de la empresa**. El paso **Nombre, país y zona horaria** de la [guía de configuración](help:user.start.questionnaire) tiene la misma línea, y [Colores](app:/settings/colours) ofrece la misma elección más abajo.
2. Para una imagen, vaya a **Imagen**, toque **Elegir una imagen** y tome un logotipo o una foto.
3. Se abre **Elegir el cuadrado**. Arrastre la imagen o muévala con las flechas, y cambie el **Tamaño de la imagen**, hasta que el cuadrado contenga lo importante. Para un logotipo ancho, active **Mostrar la imagen entera, con espacio alrededor**. Debajo ve el icono en tres tamaños, en **Claro** y en **Oscuro**. Toque **Usar esta imagen**.
4. Para unas letras, escriba una o dos en **Letras**, toque un color y después **Guardar**.
5. **Quitar** retira la imagen o las letras. **Listo** cierra el formulario.

<p><img src="images/user-workspace-settings-branding-square.es.jpg" width="280"></p>

**Conviene saber**

- La imagen va antes que las letras, y las letras van antes que las primeras letras del nombre. Puede elegir ambas: una vez quitada la imagen, vuelven sus letras.
- El icono acompaña al nombre en [Mis lugares](app:/me/spaces), donde pasa de una empresa a otra, en los mensajes, y junto a las reservas, las fechas y las clases. El menú muestra también la imagen bajo el nombre de la empresa. Nunca sustituye al logotipo de DesKilo.
- Una empresa es siempre un cuadrado de esquinas redondeadas, una persona es un círculo. El icono ayuda a distinguir las empresas; no prueba nada sobre quién es una empresa.
- Dos empresas nunca tienen las mismas letras sobre el mismo color: la app pide entonces otras. Quien no pertenece a la empresa ve solo las primeras letras de su nombre. Los datos propios de una foto, como dónde se tomó, no se conservan.

**Véase también:** [Colores](help:user.workspace.settings.colours) · [Mis lugares](help:user.me.home)

<!-- anchor: user.workspace.settings.desk-transparency -->
### Transparencia de mesas

**Público:** Propietario · Administrador/a con el permiso

Usted dibujó el plano sobre una fotografía y quiere que la sala se transparente a través del mobiliario.

<p><img src="images/user-workspace-settings-appearance--desk-transparency.es.jpg" width="280"></p>

**Pasos**

1. En [Espacio](app:/workspace-settings?section=appearance), abra **Apariencia y textos**.
2. Arrastre el control deslizante de **Transparencia de mesas**. El valor se muestra como *Opacidad*.
3. Toque **Guardar**.

**Conviene saber**

- Baje la opacidad para que la foto de fondo de una planta se vea a través de las mesas.
- Súbala al 100 % cuando los puestos importen más que la sala.

**Véase también:** [Dibujar salas, mesas y asientos](help:user.space.editor.rooms)

<!-- anchor: user.workspace.settings.clock -->
### Poner la fecha y la hora de una empresa de prueba

**Público:** Propietario

Usted elige el día en que está una empresa de prueba, para ver un fin de mes o un recordatorio sin esperar. Una empresa real tiene siempre la hora real.

1. Active **Fecha y hora de una empresa de prueba** en las funciones.
2. Abra **Fecha y hora de esta empresa de prueba** en los ajustes de la empresa.
3. Elija una fecha y una hora, o pulse **Día siguiente** o **Principio del mes siguiente**.
4. Lea qué va a pasar y pulse **Poner esta fecha**. Los días intermedios se recorren uno tras otro, cada uno con sus tareas.
5. Si un día se detiene, corrija la causa y pulse **Volver a intentar el día**.
6. Pulse **Volver a la hora real** al terminar. Las facturas y las reservas conservan su fecha.

Todos en la empresa ven la fecha en la parte superior de cada página. Una empresa que tuvo una fecha elegida sigue siendo de prueba. Desde ahí el propietario también vuelve a la hora real. Las facturas, los pedidos, los pagos en línea y las reservas dicen cuándo se crearon en realidad, y la lista de cambios dice quién cambió la fecha.

**Véase también:** [Dibujar salas, mesas y asientos](help:user.space.editor.rooms)

<!-- anchor: user.workspace.settings.move -->
### Trasladar un negocio a otro servidor

**Público:** Propietario

Desde los ajustes de su negocio, usted lo deja trasladar a otro servidor DesKilo. Los operadores de los dos servidores hacen el resto.

1. Active **Empresas en otros servidores** en las funciones.
2. Abra **Espacio**, **Negocio**, **Trasladar a otro servidor**.
3. Pulse **Introducir la línea del nuevo servidor**, pegue la línea entera y pulse **Comprobar el servidor**. La aplicación pregunta al servidor de esa dirección quién es.
4. Lea el nombre, la dirección y el país. Pulse **Dar mi acuerdo** y confirme con su segundo factor.

**Conviene saber**

- Un negocio con miembros aún no se traslada.
- La página indica lo que vuelve a conectar en el nuevo servidor: cuenta de pagos, facturas electrónicas, cajas, paneles y más. Una línea cambia sola a **Conectado de nuevo**.
- Antes de empezar indica cuántas facturas, recordatorios y apuntes periódicos hace la primera ejecución.
- Si un proveedor comunica aún un pago al servidor antiguo, aparece allí en **Llegó tarde**. El nuevo servidor lo contabiliza solo. Los reembolsos y los contracargos los compara usted a mano.
- **Socios en otros servidores** indica, para cada empresa conectada, si el servidor antiguo le dijo dónde está usted ahora. **No se le pudo avisar** significa: avísele usted.
- Las claves no se trasladan. En el nuevo servidor elija **Crear la invitación** junto a cada socio y envíela por un contacto que conozca. Cuando ambos han aceptado, los pedidos abiertos siguen solos.
- Nada se traslada cuando da su acuerdo. Hasta que el servidor antiguo deje ir el negocio, puede aceptar otro lugar, y el negocio puede quedarse donde está.
- Después del último paso, nadie puede escribir en el servidor antiguo.
- El código abre la copia una sola vez. La aplicación lo muestra solo en esta página y no lo guarda en su dispositivo.

En el nuevo servidor la misma página muestra al propietario **Quién ha venido**: quién confirmó con su código, quién ocupó su lugar sin él y quién todavía no ha venido.

**Véase también:** [Quién hace qué](Guia-de-puesta-en-marcha#trasladar-un-negocio-a-otro-servidor)

<!-- anchor: user.workspace.moved -->
### Cuando su negocio se ha mudado

**Público:** Todos

Un negocio puede mudarse a otro servidor DesKilo. Si después lo abre aquí, una página le dice primero dónde está ahora y desde cuándo. Aquí ya no se puede cambiar nada; lo que ve es el estado de ese día.

1. Pulse **Mostrar mi código**. La página muestra un código que es solo suyo. Cópielo o anótelo.
2. Pulse **Ir allí** e inicie sesión en el nuevo servidor, o pulse **Copiar la dirección** y escríbala a mano.
3. En el nuevo servidor abra **Ya era miembro** y escriba el código.
4. Pulse **Obtener mis datos** para descargar lo que está guardado aquí sobre usted.
5. Pulse **Ver el negocio como estaba** para consultarlo. Puede leer, no cambiar.

El propietario encuentra allí también el acceso a la página de la mudanza.

Cuando el propietario acepta que se borren los datos antiguos, la página indica el día. Vaya al servidor nuevo antes de ese día: después su código ya no sirve.

<!-- anchor: user.workspace.old-records -->
### Datos antiguos en este servidor

**Público:** Propietario

Su negocio se ha mudado y sus datos antiguos siguen en el servidor antiguo. Usted decide si se borran. Sin su sí, se quedan.

1. En el servidor antiguo abra **Lo que le espera** y pulse la línea de los datos antiguos. Aparece unos días antes de que el servidor le pregunte.
2. Si la página ofrece un archivo, pulse **Guardar el archivo** o **No lo necesito**. Contiene lo que solo sabe el servidor antiguo: quién leyó qué registro y los pagos que llegaron tarde.
3. Lea qué se va y qué se queda. La página nombra el servidor junto a su negocio. Pulse **Sí, borrarlos** o **No, conservarlos**.
4. Para un sí, escriba el nombre del negocio y confirme con su segundo factor.

**Conviene saber**

- El operador del servidor fija después de cuántos días se le pregunta. Al principio son 30.
- Los datos antiguos se borran siete días después de su sí, durante la noche. Hasta entonces, **Retirar mi sí** los conserva.
- Después de un no se quedan, y se le pregunta de nuevo más adelante.
- Lo que se borra no se puede recuperar. El servidor antiguo guarda el nombre del negocio, dónde está ahora y el día de la mudanza. Los socios de allí conservan los pedidos que comparten con usted.
- En cuanto empieza el borrado, los códigos del servidor antiguo ya no sirven. Antes de decir sí, mire en el servidor nuevo quién no ha venido todavía.

**Véase también:** [Cuando su negocio se ha mudado](#cuando-su-negocio-se-ha-mudado)

<!-- anchor: user.workspace.member-before -->
### Ya era miembro

**Público:** Todos

Su negocio llegó a este servidor desde otro. Con el código del servidor anterior recupera su lugar en él, con sus reservas y documentos.

1. En la página en la que introduce una invitación, pulse **Ya era miembro**.
2. Escriba el código. No importan los espacios, los guiones ni las mayúsculas y minúsculas.
3. Pulse **Confirmar** y luego **Abrir**.

Si antes de la mudanza todavía tenían que admitirle, sigue esperando aquí. Después de diez códigos erróneos en una hora tiene que esperar una hora. Una membresía en pausa no tiene código: pregunte al propietario.

**Si el propio negocio le ha dado un código,** escríbalo en el mismo lugar. Vale durante siete días. Con él vuelve a ser miembro, pero sus estrellas, sus favoritos y otras cosas personales esperan: escriba aquí también su código del servidor anterior y llegarán.

Si una página dice que el negocio ha terminado esta afiliación y cree que es un error, pregunte al negocio.

<!-- anchor: user.workspace.settings.public-page -->
### Página pública del espacio

**Público:** Propietario

Usted quiere que las personas ajenas a su espacio lo encuentren y vean lo que ofrece.

Seleccione **Equipamiento** y **Accesibilidad** solo para datos que pueda confirmar. Una opción sin marcar no publica información sobre ese dato; no significa que el negocio sea inaccesible. El **Horario de apertura** sigue los días, las horas y la zona horaria configurados para un negocio con plazas reservables. Use **Editar disponibilidad** para cambiarlos. Hasta que se configuren, la página muestra **No publicado**. Un negocio sin plazas reservables puede escribir una nota sobre sus horarios habituales en su propia zona horaria. Son horarios regulares, no una promesa de disponibilidad en tiempo real ni una lista de cierres. Guardar otro campo conserva estos datos; desmarcar una opción la elimina de la lista publicada.

<p><img src="images/user-workspace-settings-public-page.es.jpg" width="280"></p>

**Pasos**

1. Abra [Página pública del espacio](app:/settings/public-page), o tóquela en **Espacio**, en **Negocio**.
2. Active **Visible en el directorio público**.
3. Elija el tipo de anfitrión y complete **Descripción**, **Dirección pública**, **Correo público**, **Teléfono público** y **Sitio web**.
4. Toque **Guardar y ver la vista externa**.

**Conviene saber**

- Los campos marcados **De la información del espacio** siguen los datos propios del espacio. **Usar la información del espacio** los restablece después de cambiarlos.
- **Restablecer todos los datos públicos con la información del espacio** sustituye cada campo que tiene un equivalente en el espacio.
- Los administradores pueden elegir por sí mismos si se muestran como administradores públicos.
- La página de un negocio de prueba lleva la marca **Prueba** para todos los visitantes. Mientras el lado real también está publicado, Descubrir muestra solo el real; la página del lado de prueba sigue abriéndose por su dirección.

**Véase también:** [Descubrir y la red pública](help:user.collaborate.discover)

<!-- anchor: user.roles.matrix -->
### La matriz de roles

**Público:** Propietario · Copropietario

Usted quiere decidir qué permisos tiene cada rol. **Roles** muestra una tarjeta por rol con una marca por cada permiso que tiene.

[Simulación en inglés](https://deskilo-studio-network.lively-yak-9409.chatgpt.site/?guide=es-access) · Sam puede dar clase sin acceder a las cuentas del estudio. Compara ese rol con el espacio de trabajo de su propio negocio.

<p><img src="images/user-roles-matrix.es.jpg" width="280"></p>

**Pasos**

1. Abra [Roles](app:/roles).
2. En la tarjeta de un rol, marque o desmarque un permiso como **Gestionar roles y permisos**, **Gestionar miembros**, **Editar la configuración del espacio** o **Emitir facturas y conciliar pagos**.

**Conviene saber**

- Cada persona tiene exactamente un rol base: Usuario, Administrador, Copropietario o Propietario. Los demás roles se suman a él y nunca quitan nada.
- El propietario siempre tiene todos los permisos, por eso esa tarjeta está bloqueada. Un copropietario puede tener menos.
- Quien no puede gestionar roles ve la matriz en solo lectura, con **Su rol** resaltado.
- El servidor comprueba un permiso en todos los lugares, de modo que al desmarcarlo se quita en todas partes a la vez.
- La entrada **Roles** aparece cuando la función **Gestión de roles** está activada.

**Véase también:** [Roles que define este espacio](help:user.roles.space) · [Copropietarios](help:user.roles.co-owners)

<!-- anchor: user.roles.space -->
### Roles que define este espacio

**Público:** Propietario · Copropietario

Usted quiere roles adaptados a su espacio, como anfitrión o contable, además de los básicos.

<p><img src="images/user-roles-space.es.jpg" width="280"></p>

**Pasos**

1. En [Roles](app:/roles), toque **Los roles de este espacio**, o abra [Roles que define este espacio](app:/settings/roles-of-this-space). Esta pantalla aparece cuando la función **Roles que define este espacio** está activada.
2. Toque **Añadir un rol**.
3. Dé un nombre al rol y elija **Lo que añade**.
4. Toque **Guardar el rol**.
5. Para dárselo a un miembro, abra la página del miembro, busque **Roles** y toque **Añadir un rol**.

**Conviene saber**

- Cada rol suma permisos a lo que sus titulares ya pueden hacer. Ninguno quita nada, y el propietario conserva siempre todos los permisos.
- Un rol que ya no quiera puede apartarse desactivando **En uso**.
- La clave del rol nunca cambia: las personas que lo tienen apuntan a ella.
- Nadie puede darse un rol a sí mismo. Un rol que gestiona roles solo puede darlo el propietario.

**Véase también:** [La matriz de roles](help:user.roles.matrix)

<!-- anchor: user.roles.co-owners -->
### Copropietarios

**Público:** Propietario

Usted quiere que el espacio sobreviva si algún día se aparta.

**Pasos**

1. Abra [Miembros y planes](app:/members) y elija al miembro.
2. En **Copropiedad**, elija un copropietario activo o un sucesor.
3. Para traspasar ahora, elija **Promover a propietario ahora**.

**Conviene saber**

- Un copropietario activo tiene ya los permisos del propietario. Un sucesor, mostrado como **Sucesor**, espera y pasa a ser propietario cuando se activa o cuando el propietario se va.
- Si se va el último propietario, el mejor copropietario pasa a ser propietario automáticamente, el activo antes que el sucesor.
- Los copropietarios forman parte de la función **Copropietarios**.

**Véase también:** [Copropiedad](help:user.members.co-ownership) · [La matriz de roles](help:user.roles.matrix)

<!-- anchor: user.kiosk.mode -->
### Modo quiosco: una tableta de pared para registrar la llegada

**Público:** Propietario · Administrador/a

Usted quiere una tableta junto a la puerta donde la gente registre su llegada con una credencial.

**Pasos**

1. Cree una cuenta para la tableta, únala al espacio con ella y, en [Miembros y planes](app:/members), use **Convertir en quiosco** en ese miembro.
2. Asegúrese de que **Modo quiosco** está activado en [Funciones](app:/features).
3. En la tableta, abra la app. Pregunta **¿Iniciar el modo quiosco?**. Toque **Iniciar el modo quiosco**.
4. Un miembro toca un asiento, o **Esta planta**, y presenta una credencial: una tarjeta o un código QR impreso.

**Conviene saber**

- El modo quiosco nunca se inicia solo. **Ahora no — abrir la app normalmente** abre la app como de costumbre, lo que resulta práctico para la configuración.
- En modo quiosco la tableta solo muestra el plano. Para salir hay que reiniciar la tableta. Para que la cuenta vuelva a ser un miembro normal, use **Dispositivo quiosco** en **Ajustes** del dispositivo o **Revertir quiosco a miembro** en **Miembros y planes**.
- La hoja que se abre nombra la regla que sigue. En un día de cierre, el quiosco dice de entrada **El espacio está cerrado hoy**.
- La credencial es la confirmación: identifica al miembro, ejecuta la acción y la pantalla se despeja para la siguiente persona. Un asiento ocupado por otra persona muestra quién lo ocupa y le remite a la app.
- Nadie encuentra lo que eligió la persona anterior. Tras un minuto sin tocarla, la hoja abierta pregunta **¿Sigue ahí?** y se cierra 15 segundos después (ambos tiempos se ajustan en el paso [Quiosco y tarjetas](app:/setup/step/kiosk) de la configuración); **Necesito más tiempo** la mantiene abierta más rato. La reserva empieza a la hora que es, por mucho que la hoja lleve abierta, y tras una credencial no reconocida todo lo elegido sigue ahí.
- Donde la empresa decide sobre los espacios enteros, una planta reservada en la tableta espera esa decisión, como en la app. La tableta muestra entonces **Reservado. La empresa aún debe decidirlo.**
- Las credenciales tienen sus propias funciones, **Credenciales RFID / NFC** y las credenciales QR, ambas bajo **Modo quiosco**.
- Aquí no se puede mostrar una tableta de pared: el quiosco solo se inicia en un dispositivo marcado como tal.
- Con **Clases y citas** activadas, la tableta también registra la llegada a las sesiones. Una empresa con plazas conserva su plano y ofrece **Registro de sesiones** en la esquina; un estudio sin plazas muestra solo el registro en la entrada. La persona presenta su credencial y su llegada queda registrada en su plaza de la sesión abierta en ese momento. Una credencial desconocida o retirada, una persona sin sesión abierta y una tableta que ya no es un dispositivo quiosco se rechazan, cada una con su motivo. Si la respuesta no llega, presentar de nuevo la credencial es seguro: nadie queda registrado dos veces.

**Véase también:** [Registro con credencial NFC](help:user.badges.nfc) · [Códigos QR de espacios (PDF)](help:user.workspace.export.space-qr)

<!-- anchor: user.badges.nfc -->
### Registro con credencial NFC

**Público:** Propietario · Administrador/a

Usted quiere que los miembros registren su llegada acercando una tarjeta, sin teléfono.

<p><img src="images/user-badges-nfc.es.jpg" width="280"></p>

**Pasos**

1. Abra [Credenciales RFID / NFC](app:/nfc-config).
2. Active **Activar registro por credencial NFC**.
3. Lea la línea **Este dispositivo**: indica si este dispositivo puede leer tarjetas.
4. Dé una tarjeta a cada miembro en [Miembros y planes](app:/members): abra las credenciales del miembro, toque **Registrar tarjeta** y acerque la tarjeta a la parte trasera del dispositivo.

**Conviene saber**

- Necesita un dispositivo Android con NFC. Los iPad no tienen NFC, y las credenciales QR siguen funcionando allí.
- El gestor de credenciales también permite emitir una **Nueva credencial**, **Revocar** una y **Guardar como PDF** para imprimir. Una credencial revocada puede eliminarse definitivamente.
- **Inicia mi sesión** está desactivado por defecto: una credencial que registra la llegada no inicia la sesión hasta que el miembro lo decida.
- Cada miembro también puede crear su propia credencial en sus ajustes personales.
- Seguridad del acceso con credencial: los PIN fallidos de todas las tarjetas del espacio comparten un límite, 50 por defecto durante la ventana de bloqueo (15 minutos por defecto). En los ajustes del espacio → Seguridad, un propietario puede reducirlo a 1–50. Al alcanzarlo, se pausa el acceso con credencial hasta que los intentos salgan de esa ventana y los propietarios reciben una alerta en los eventos. Los demás espacios siguen disponibles.
- Al gestionar las credenciales de un miembro, un aviso pide renovar el PIN si su longitud registrada está por debajo del mínimo actual o se desconoce porque se creó antes del registro de longitud. Los PIN antiguos siguen funcionando hasta que su titular los cambie; el gestor no muestra el PIN ni su hash.

**Véase también:** [Una tableta de pared para registrar la llegada](help:user.kiosk.mode)


<!-- anchor: user.documents.add -->
### Añadir un documento a la biblioteca

**Público:** Propietario · Administrador/a

Usted quiere reunir en un solo lugar sus estatutos, guías, cuentas y actas para los miembros que los necesitan. La biblioteca contiene enlaces, no archivos.

<p><img src="images/user-documents-add.es.jpg" width="280"></p>

**Pasos**

1. Abra [Documentos](app:/documents) y toque el botón de más.
2. Rellene **Concepto** y **Enlace (https://…)**.
3. Elija **Almacenado en**, **Categoría** y **Visible para**.
4. Toque **Guardar**.

**Conviene saber**

- La biblioteca necesita la función **Biblioteca de documentos** y el permiso para gestionarla.
- Quite un documento con su papelera: antes pregunta **¿Quitar el documento?**
- Los miembros que pueden abrir la biblioteca ven los documentos que les corresponden, agrupados por categoría.

**Véase también:** [Título del documento](help:user.documents.title) · [Enlace](help:user.documents.url) · [Visible para](help:user.documents.role)

<!-- anchor: user.documents.title -->
### Título del documento

**Público:** Propietario · Administrador/a

Usted quiere que los miembros reconozcan un documento de un vistazo.

**Pasos**

1. En el formulario de añadir un documento, escriba el **Título**.

**Conviene saber**

- Un documento necesita un título y un enlace https://, o se rechaza **Guardar**.
- Escríbalo pensando en quien lo lee, pues es la línea que ve en la biblioteca.

**Véase también:** [Añadir un documento a la biblioteca](help:user.documents.add)

<!-- anchor: user.documents.url -->
### Enlace

**Público:** Propietario · Administrador/a

Usted quiere que el documento se abra donde ya está.

**Pasos**

1. Pegue el enlace para compartir de su unidad en **Enlace (https://…)**.

**Conviene saber**

- DesKilo guarda el enlace, no el archivo. Los derechos de acceso se gestionan donde está el documento.
- El enlace debe empezar por https://.

**Véase también:** [Almacenado en](help:user.documents.provider)

<!-- anchor: user.documents.provider -->
### Almacenado en

**Público:** Propietario · Administrador/a

Usted quiere que los miembros vean dónde se guarda el documento.

**Pasos**

1. Elija **Almacenado en**: Google Drive, OneDrive, SharePoint, Dropbox, Nextcloud o un enlace.

**Conviene saber**

- Es una etiqueta con un icono. No se recupera nada por usted.

**Véase también:** [Enlace](help:user.documents.url)

<!-- anchor: user.documents.category -->
### Categoría

**Público:** Propietario · Administrador/a

Usted quiere que la biblioteca se lea como una estantería ordenada.

**Pasos**

1. Elija una **Categoría**: **Estatutos y legal**, **Guías y manuales**, **Estados financieros**, **Actas de reuniones** u **Otros documentos**.

**Conviene saber**

- La biblioteca agrupa los documentos bajo estos encabezados y solo muestra un encabezado que tenga algún documento.

**Véase también:** [Visible para](help:user.documents.role)

<!-- anchor: user.documents.role -->
### Visible para

**Público:** Propietario · Administrador/a

Usted quiere algunos documentos para todos y otros solo para la junta.

**Pasos**

1. Elija **Visible para**: **Todos los miembros**, **Admins y propietarios** o **Solo propietarios**.

**Conviene saber**

- El servidor lo hace cumplir. Un miembro que no puede ver un documento no lo recibe en absoluto.

**Véase también:** [Añadir un documento a la biblioteca](help:user.documents.add)

<!-- anchor: user.workspace.export.space-xml -->
### Exportar el espacio (XML)

**Público:** Propietario · Administrador/a con el permiso

Usted quiere un archivo con el plano y los ajustes, para guardarlo como copia de seguridad, reutilizarlo o llevarlo a otro espacio.

<p><img src="images/user-workspace-settings-tools--tools.es.jpg" width="280"></p>

**Pasos**

1. Abra [Espacio](app:/workspace-settings?section=tools) y vaya a **Plantillas y datos**.
2. Toque **Exportar el espacio (XML)**.

**Conviene saber**

- Contiene los ajustes y el plano. Nunca incluye miembros, reservas ni datos de dinero, ni el código de invitación ni las credenciales de pago.
- Con **Configuración en el archivo del espacio** activada, el archivo incluye también tarifas, tipos de IVA, reglas, roles, sus propias unidades, sus actividades, servicios y bonos, y las salas de clases. Un profesor, un cliente, un bono vendido y un contador no viajan nunca, y un precio conserva su moneda: un espacio que cuenta en otra pone los suyos.
- También viajan las listas que usted prepara: grupos y variantes de artículos, categorías de gastos, grupos de clientes, condiciones de pago, cargos, pases de invitado y los precios de los puestos. Los códigos de artículos, las recetas, los informes y todo lo de la caja se quedan, igual que un precio acordado con un profesor.
- El archivo se guarda en su dispositivo.

**Véase también:** [Importar el espacio (XML)](help:user.workspace.export.space-import)

<!-- anchor: user.workspace.export.space-import -->
### Importar el espacio (XML)

**Público:** Propietario · Administrador/a con el permiso

Usted quiere aplicar a un espacio un archivo exportado.

**Pasos**

1. En [Espacio](app:/workspace-settings?section=tools), bajo **Plantillas y datos**, toque **Importar el espacio (XML)**.
2. Elija el archivo y lea la vista previa: plantas, oficinas, mesas, asientos y configuración.
3. Toque **Sustituir e importar**.

**Conviene saber**

- Sustituye el plano actual y sobrescribe los ajustes. No se puede deshacer.
- Lo que este espacio tiene con el mismo nombre queda como está, igual que lo que se cambió aquí. La vista previa nombra cada fila que no llega y por qué, y después **No aplicado** las nombra otra vez, con **Configurar** junto a lo que usted completa aquí. Una plantilla aplicada a un espacio responde igual y cita en **Aún por hacer aquí** las clases a las que aún les falta un profesor.
- Cuando un espacio ya tiene reservas, solo se aplica la configuración. El plano se conserva, y la app lo dice.
- Un archivo ilegible, o que no es de DesKilo, se rechaza con un mensaje claro.
- Cuando el archivo incluye una configuración y **Configuración en el archivo del espacio** está desactivada en este espacio, la app pregunta antes: **Activar y aplicar** la aplica, **Importar sin la configuración** importa el resto, y la vista previa indica entonces «Configuración: no aplicada.» Solo a quien puede cambiar la configuración se le ofrece activarla.

**Véase también:** [Exportar el espacio (XML)](help:user.workspace.export.space-xml)

<!-- anchor: user.workspace.export.library -->
### Biblioteca de espacios

**Público:** Propietario · Copropietario · Administrador/a con el permiso

Usted quiere partir de una configuración que alguien ha preparado, o guardar la suya con un nombre. La biblioteca muestra las dos cosas, y puede mirar dentro de cada una antes de tomar nada.

**Pasos**

1. Active **Biblioteca de espacios** en [Funciones](app:/features).
2. Abra [Espacio](app:/workspace-settings?section=tools), vaya a **Plantillas y datos** y toque **Biblioteca de espacios**.
3. En **Partir de la biblioteca** encuentra lo que trae la app y lo que otros le ofrecen. En **Sus plantillas** encuentra lo que usted guardó.
4. Toque **Ver el contenido** en una tarjeta. Lee lo que trae la configuración, y **Todos los ajustes** los nombra uno por uno.

**Conviene saber**

- Una tarjeta dice cuántas plantas, mesas y asientos vienen con ella, o **Sin plano**. Debajo lee una descripción y quién puede verla.
- Mirar no cambia nada en su espacio.
- Quien puede abrir los ajustes del espacio ve la biblioteca. Solo un propietario o un copropietario activo guarda, toma y comparte.

**Véase también:** [Guardar este espacio como plantilla](help:user.workspace.export.library-save) · [Tomar una configuración de la biblioteca](help:user.workspace.export.library-take) · [Compartir una configuración](help:user.workspace.export.library-share)

<!-- anchor: user.workspace.export.library-save -->
### Guardar este espacio como plantilla

**Público:** Propietario · Copropietario

Usted quiere conservar la forma en que está configurado su espacio, para una segunda casa o para alguien que empieza.

**Pasos**

1. En la [biblioteca](app:/library), toque **Crear plantilla**.
2. Escriba un **Nombre de la plantilla**.
3. En **Lo que viaja**, desmarque las partes que deben quedarse con usted.
4. Lea lo que figura en **Nunca se publica**, y los nombres que viajan con el plano.
5. Elija en **Quién puede verla** y toque **Guardar**.

**Conviene saber**

- Sus precios viajan. Un espacio que cuenta en otra moneda no los toma.
- Las personas no viajan nunca, ni lo que reservaron o compraron, ni quién da una clase. Su dirección, sus números fiscales y legales, sus datos bancarios, sus sedes, sus diseños de documentos y los enlaces a sus documentos también se quedan con usted. Los **Textos de invitación** solo viajan si usted los marca.
- Cuando un texto nombra a una persona o contiene una dirección, un número o una cuenta, no se guarda nada. La app dice dónde está: quítelo allí y guarde de nuevo.
- Guardar de nuevo con el mismo nombre crea la versión siguiente, en lugar de la anterior. Quién puede verla no cambia, salvo que lo modifique en **Quién puede verla**.

**Véase también:** [Compartir una configuración](help:user.workspace.export.library-share) · [Exportar el espacio (XML)](help:user.workspace.export.space-xml)

<!-- anchor: user.workspace.export.library-take -->
### Tomar una configuración de la biblioteca

**Público:** Propietario · Copropietario

Usted quiere usar una configuración preparada sin perder lo que tiene. Una vista previa muestra primero cada parte, y usted decide.

**Pasos**

1. En la [biblioteca](app:/library), toque **Ver los cambios** en la tarjeta.
2. Lea el estado de cada parte: **Nuevo**, **Cambia lo que tiene**, **Ya es igual** o **Requiere atención**.
3. Marque lo que quiera. Lo nuevo ya está marcado. Lo que cambiaría algo que tiene no lo está, ni tampoco una parte que usted cambió aquí: indica **Personalizado aquí**.
4. Toque el botón que cuenta sus cambios. Para los precios y los roles, la app pregunta una vez más.

**Conviene saber**

- Lo que usted creó con el mismo nombre queda como está, y la vista previa lo nombra.
- Cuando cambió el nombre o quitó algo que trajo una versión anterior, la vista previa lo nombra en «Renombrado o quitado aquí». Marque esa parte y llega de nuevo, junto a lo que ya tiene.
- Una función que usted usa no se desactiva nunca. Lo que la configuración tiene activado se activa.
- Encima del botón, la app dice lo que no llega: los precios en otra moneda y los tipos de IVA de otro país. Las cosas en sí llegan; elija después su tipo de IVA.
- Lo que llega sin precio queda desactivado hasta que usted fije uno. Después, **No aplicado** nombra lo que no llegó, y **Aún por hacer aquí** lo que queda por hacer.
- Cuando hay una versión más nueva, la tarjeta lo dice y nombra la versión que usted usa. **Ver las novedades** abre la misma vista previa: nada se actualiza solo. Un lugar que tiene otro nombre en la versión nueva llega junto al antiguo.

**Véase también:** [Biblioteca de espacios](help:user.workspace.export.library) · [Importar el espacio (XML)](help:user.workspace.export.space-import)

<!-- anchor: user.workspace.export.library-share -->
### Compartir una configuración

**Público:** Propietario · Copropietario

Usted quiere que otros trabajen como usted: una persona, una empresa con la que está vinculado o todas las casas de su organización.

**Pasos**

1. En la [biblioteca](app:/library), abra el menú de la configuración en **Sus plantillas** y elija **Personas que invito**. La app muestra lo que contiene y le pide que confirme.
2. Abra otra vez el menú y toque **Compartir…**.
3. Escriba una **Dirección de e-mail** y toque **Invitar**, toque una empresa en **Empresas vinculadas**, o active «Todas las casas de» con el nombre de su organización.
4. Para retirarla, toque la cruz junto al nombre, o desactive las casas.

**Conviene saber**

- Con **Solo yo** nadie más la lee, aunque haya nombres en la lista. La ventana lo dice y ofrece abrirla. Con **Todos (la biblioteca)** puede leerla cualquiera que inicie sesión aquí.
- Una persona invitada la lee en cuanto inicia sesión con esa dirección. En una empresa vinculada y en las casas la lee quien las configura. Un propietario o un copropietario activo puede tomarla allí.
- Cuando termina el vínculo o una casa deja la organización, el acceso termina enseguida. Lo que se tomó antes se queda.
- Lo que otros tomaron es suyo. Cuando usted guarda una versión nueva, su biblioteca se lo dice, y ellos deciden.

**Véase también:** [Guardar este espacio como plantilla](help:user.workspace.export.library-save) · [Organización](help:user.workspace.settings.organisation)

<!-- anchor: user.workspace.export.config-pdf -->
### Exportar la configuración (PDF)

**Público:** Propietario · Administrador/a con el permiso

Usted quiere un documento con todos los parámetros, para leerlo, firmarlo o entregarlo a un contable.

<p><img src="images/user-workspace-export-reports.es.jpg" width="280"></p>

**Pasos**

1. Abra [Informes](app:/reports?section=documents) y elija **Documentos del espacio**.
2. Toque **Exportar configuración (PDF)**.

**Conviene saber**

- Es una instantánea completa de los ajustes, los miembros y el plano. Es un registro, no una copia de seguridad: solo el XML se puede volver a importar.

**Véase también:** [Exportar el espacio (XML)](help:user.workspace.export.space-xml)

<!-- anchor: user.workspace.export.workspace-report -->
### Informe del espacio

**Público:** Propietario · Administrador/a con el permiso

Usted quiere el espacio como documento: sus lugares, precios y reglas.

**Pasos**

1. Abra [Informes](app:/reports?section=documents) y elija **Documentos del espacio**.
2. Toque **Informe del espacio**.

**Conviene saber**

- Lo genera la plantilla de espacio del editor de informes, de modo que su aspecto sigue el diseño que haya elegido.

**Véase también:** [Exportar la configuración (PDF)](help:user.workspace.export.config-pdf)

<!-- anchor: user.workspace.export.space-qr -->
### Códigos QR de espacios (PDF)

**Público:** Propietario · Administrador/a con el permiso

Usted quiere una tarjeta QR en cada asiento, mesa, oficina y planta, para que la gente reserve o registre su llegada escaneándola.

**Pasos**

1. Abra [Informes](app:/reports?section=documents) y elija **Documentos del espacio**.
2. Toque **Códigos QR de espacios (PDF)**.
3. Elija **Tamaño de la tarjeta**, **Tamaño del código QR** e **Información en la tarjeta**, y toque **Guardar**.
4. Imprima, recorte y pegue cada tarjeta en su lugar.

**Conviene saber**

- Necesita la función **Códigos QR de espacios**.
- Escanear una tarjeta abre la misma hoja que muestra el quiosco.

**Véase también:** [Una tableta de pared para registrar la llegada](help:user.kiosk.mode)

<!-- anchor: user.workspace.export.excel -->
### Exportar los datos (Excel)

**Público:** Propietario · Administrador/a con el permiso

Usted quiere sus cifras en una hoja de cálculo para su propio análisis.

**Pasos**

1. Abra [Informes](app:/reports?section=documents) y elija **Documentos del espacio**.
2. Toque **Exportar datos (Excel)**.

**Conviene saber**

- Llega como un único ZIP: un libro con una pestaña para reservas, pagos, facturas, miembros y el plano, un manifiesto que cuenta las filas y los archivos guardados del espacio.
- El original de cada factura electrónica recibida está sin cambios, como XML o PDF, en la carpeta **e-invoices-received** del ZIP. Si alguno no se pudo leer, el archivo **manifest.json** lo nombra y dice por qué.
- Necesita la función **Exportación de datos (Excel)** y el permiso de exportar datos. Es solo una exportación: nada la vuelve a leer.

**Véase también:** [Exportar el espacio (XML)](help:user.workspace.export.space-xml)

<!-- anchor: user.workspace.sites -->
### Sedes

**Público:** Propietario · Administrador/a

Usted dirige más de una dirección y quiere que cada planta y cada miembro pertenezcan a la correcta.

**Pasos**

1. Active **Sedes** en [Funciones](app:/features).
2. Abra [Sedes](app:/settings/sites) y toque **Añadir una sede**.
3. Rellene **Nombre de la sede**, **Calle y número**, **Código postal**, **Ciudad** y **País**. El formulario empieza con la dirección de su empresa: cámbiela por la de la sede. Solo el nombre es obligatorio.
4. Guarde y elija después las plantas que le pertenecen. **¿Desde cuándo?** pregunta el día en que la planta cambia de sede; se propone hoy.

**Conviene saber**

- **Sedes** no necesita plazas: un estudio o una tienda con una segunda dirección también la activa. Solo un negocio con plazas tiene niveles que elegir.
- La sede predeterminada lleva la dirección del espacio. La sede de origen de un miembro es la dirección que figura en sus documentos.
- Una planta se queda en su sede si dos contratos de alquiler en vigor fueran a cubrir entonces el mismo lugar. Dé primero al lugar un último día en uno de los contratos: véase [Los lugares que incluye un contrato de alquiler](help:user.money.purchases.lease.places).
- Lo anterior a ese día se queda en la sede antigua: sus costes y sus reservas. **Sedes anteriores**, debajo de la planta, nombra cada una con sus días.
- Una planta cambia de sede hoy o en un día pasado, nunca en un período cerrado de los libros. El rechazo indica el primer día abierto.
- **Conocido desde** significa que la sede anterior a ese día no se registró. Los costes de un día anterior figuran en la primera sede conocida.
- **Eliminar esta sede** devuelve sus plantas y miembros a la sede predeterminada.
- Una sede que es su propia entidad legal puede llevar su propio registro y número de IVA.
