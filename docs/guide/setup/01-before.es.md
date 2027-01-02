<!-- anchor: setup.before.overview -->
## Antes de empezar

Un poco de preparación le ahorra lo que más cuesta después: volver a escribirlo todo y las decisiones que ya no se pueden deshacer. Este capítulo muestra qué hace DesKilo, qué necesita realmente para abrir y qué conviene tener a mano.

En este capítulo:
- [Qué puede hacer DesKilo](help:setup.before.what)
- [Qué es necesario y qué es opcional](help:setup.before.necessary)
- [Un espacio de prueba o uno real](help:setup.before.environment)
- [Partir de una plantilla o de cero](help:setup.before.template)
- [Qué preparar](help:setup.before.prepare)
- [Decisiones difíciles de deshacer](help:setup.before.permanent)
- [Quién hace qué](help:setup.before.who)

<!-- anchor: setup.before.what -->
### Qué puede hacer DesKilo

**Público:** Propietario · Copropietario

Usted quiere ver el conjunto antes de elegir nada. DesKilo agrupa sus funciones en nueve procesos; la pantalla **Funciones** muestra una tarjeta por proceso con su estado.

<p><img src="images/setup-before-processes.es.jpg" width="280"></p>

*Los nueve procesos, en palabras sencillas*

| Proceso | Qué ofrece a un miembro |
|---|---|
| **Espacio y acceso** | Una puerta de entrada: unirse con el ID del espacio, un rol, una credencial. |
| **Gestión de espacios** | Un lugar que se parece al real: plantas, salas, mesas, horarios de apertura. |
| **Reservas y uso** | Reservar una mesa o una sala, entrar y salir, ver qué está libre. |
| **Calendario y coordinación** | Un calendario, mensajes y solicitudes que alguien confirma. |
| **Ofertas para miembros** | Un plan, precios de servicios y acuerdos. |
| **Facturación y pagos** | Un estado de cuenta, facturas, pago, recordatorios, IVA. |
| **Documentos e información** | Documentos para leer, informes para imprimir, sus propios datos para exportar. |
| **Operaciones y administración** | Un espacio con sus propios colores y sus propias palabras. |
| **Integraciones y automatización** | Notificaciones y documentos entregados a través de servicios externos. |

**Conviene saber**

- Un espacio nuevo arranca con un conjunto sensato de funciones activadas; no tiene que decidir una por una. Desactivar una función solo detiene lo nuevo y no borra nada.
- Una función que depende de otra la activa consigo, tras una pregunta que nombra todo lo que se activa. Véase [Un interruptor de función](help:user.features.switch).
- Las funciones marcadas como alfa piden su consentimiento al activarlas. Las funciones en beta llevan una pequeña marca y no preguntan nada.

**Véase también:** [Activar y desactivar funciones](help:user.features.processes)

<!-- anchor: setup.before.necessary -->
### Qué es necesario y qué es opcional

**Público:** Propietario · Copropietario · Administrador/a

La guía de configuración sigue en el menú, en **Configurar el espacio** > **Configurar el espacio**. Nombra el primer objetivo de su empresa y los pasos previos, dos como máximo, con una línea como «1 de 2 hechos». Solo estos hacen falta para empezar. Lo que puede esperar está en **Más tarde** y lo terminado, en **Hecho**. Una vez alcanzado el objetivo, su título desaparece. **Revisar y abrir** muestra qué está listo y qué queda por hacer. Véase [el primer objetivo de cada tipo de negocio](help:user.start.questionnaire).

La guía dice también si esa primera reserva o factura es realmente posible. Una frase como **Ya puede recibir su primera reserva.** significa que DesKilo acaba de comprobarlo. Si no, la guía nombra lo único que falta, por ejemplo **Todas las clases están completas.**, con el botón a la página donde lo resuelve. **No se pudo comprobar** significa que nadie lo sabe por ahora, así que no es un sí: toque **Reintentar**. La misma frase está en el resumen y en **Revisar y abrir**.

Cuando todo lo necesario está hecho, **Revisar y abrir** tiene el botón **Abrir**. Una empresa de prueba sin lado real se convierte ella misma en la real: DesKilo pregunta **¿Declarar real este espacio?** y, tras su sí, la página dice **Esta empresa está abierta.** Solo puede hacerlo el propietario o un copropietario.

- Los datos de ejemplo tienen que irse antes. Mientras los haya, la página lo dice y tiene **Borrar los datos de ejemplo** en lugar del botón. Antes pregunta, con el número de miembros, reservas y pagos que se van; los suyos se quedan.
- Una empresa que tuvo alguna vez una fecha elegida sigue siendo de prueba. Empiece de verdad con una nueva.
- En una pareja, el lado de prueba sigue siendo de prueba. **Abrir** le lleva al lado real, donde elige en [Despliegue](app:/deployment) qué copiar. Si **Despliegues** está desactivado allí, toque antes **Activar**.

Usted quiere conocer el camino más corto hacia un espacio que se pueda reservar. La aplicación mantiene una lista de preparación llamada **Configuración de este espacio** y, en la pantalla Reservar, dice a los propietarios **Antes de que alguien pueda reservar aquí** qué falta.

*Lo que debe existir antes de la primera reserva*

1. **Días de apertura, zona horaria y moneda**: una zona horaria, una moneda y al menos un día de apertura.
2. **Puestos reservables en el plano**: al menos un asiento.
3. **Roles y quién valida las solicitudes**: solo cuenta cuando una regla de validación, de cualquier tipo, exige más validadores de los que tiene el espacio. Una regla que pida dos aprobaciones cuando usted está solo en el espacio dejaría las solicitudes esperando para siempre.
4. **Lo que pueden hacer los miembros**: los miembros tienen **Reservar y usar las reservas**. Un espacio nuevo no les concede nada, así que un miembro que se une no puede reservar hasta que usted lo marque en [Roles](app:/roles).

Una fila más, **Servidor y versión de la base de datos**, solo bloquea cuando el servidor va por detrás de esta aplicación; entonces espera al operador del servidor. Y mientras **Facturas** está activada, **La identidad legal y la dirección del espacio** también es obligatoria: la lista la marca como **Necesario antes de facturar**, porque sin ella no se puede emitir ninguna factura.

*Lo que es opcional y puede dejarse para más tarde*

- **Planes de membresía y tarifas**
- **Invitar a los primeros miembros**
- **Cómo pagan los miembros**
- **Exportación y recuperación**
- **Datos que necesitan sus funciones (identidad, banco, plataformas)**
- **Una primera reserva**

Cada uno de estos pasos puede aplazarse con **Más adelante** y recuperarse después; la lista indica si un paso está **Por configurar**, **Listo**, **No es necesario aquí** o **A la espera de otra persona**. Existen otros dos estados: **Aún no verificado** (**Exportación y recuperación** pasa a Listo solo tras una exportación real en los últimos 90 días) y una fila que no se pudo leer.

**Conviene saber**

- La lista nombra quién actúa: **Usted**, **El operador del servidor** o **Un administrador de la base de datos**.
- Opcional no significa poco importante: los datos bancarios, un proveedor de pagos o una sede son datos que necesitan sus funciones, y la lista los nombra.
- Si activa la facturación sin identidad legal, la aplicación se lo permite; la lista y [Lo que le necesita](help:user.collaborate.attention) la nombran, y la emisión de una factura se rechaza indicando qué falta.

**Véase también:** [Revisar su espacio](help:setup.place.check) · [La tarjeta Primeros pasos y los consejos](help:user.start.get-started)

<!-- anchor: setup.before.environment -->
### Un espacio de prueba o uno real

**Público:** Propietario · Copropietario · Operador/a

Usted quiere probar sin consecuencias y después llevar el espacio real. Un espacio puede ser de prueba, real, o un par vinculado con el mismo nombre.

<p><img src="images/setup-before-environment.es.jpg" width="280"></p>

| Opción | Elíjala cuando | Qué ocurre |
|---|---|---|
| **Un espacio de prueba** | Está aprendiendo. | Cada pantalla y cada documento indica que es una prueba: los documentos llevan una marca de agua. Sin facturación real. |
| **Un espacio real** | Ya conoce sus ajustes. | Las facturas que emite son exigibles. |
| **Un par vinculado de prueba y real** | Quiere ensayar los cambios antes de que los vean los miembros reales. | Dos espacios, ambos suyos. Solo un despliegue traslada la configuración de uno a otro; los miembros, las reservas, las facturas y los pagos nunca viajan. |

**Conviene saber**

- El selector empieza en la opción de prueba.
- El entorno es una declaración del propietario; quien tenga el permiso de configuración (el propietario siempre) puede cambiarlo más tarde, y las facturas ya emitidas conservan la marca de agua que llevaban, así que empiece con un espacio de prueba si tiene dudas.
- Para practicar sin un espacio propio, utilice el espacio de demostración.

**Véase también:** [Un espacio tiene dos caras](help:user.advanced.environments) · [Crear un espacio](help:user.start.create) · [Un espacio de prueba](help:user.advanced.test-space)

<!-- anchor: setup.before.template -->
### Partir de una plantilla o de cero

**Público:** Propietario

Usted quiere una ventaja inicial sin quedar atado a las decisiones de otros. Donde se reservan plazas, la pantalla **Su plano** muestra cada plano como una imagen. **Plano vacío** va primero y es el que está elegido: consérvelo para dibujar sus propias salas, o toque un plano ya preparado como *Un pequeño espacio*. Un negocio sin plazas encuentra en su lugar, en la pantalla **Su punto de partida**, la configuración hecha para su actividad: un estudio de yoga, por ejemplo, encuentra *Estudio de yoga y movimiento*. **Empezar vacío** va primero y es lo que está elegido. **Ver el contenido** muestra todo lo que trae una configuración antes de que la tome, y **Mostrar todo** muestra las de otras actividades.

<p><img src="images/setup-before-template.es.jpg" width="280"></p>

*Las plantillas incluidas*

| Plantilla | Qué configura |
|---|---|
| Un pequeño espacio | Dos plantas, cuatro mesas, ocho asientos y nada más: lo justo para reservar, escanear y explorar desde el primer minuto. |
| Association de coworking (France) | Medias jornadas de 7:00 a 13:00 y de 13:00 a 19:00, de lunes a viernes, días festivos, membresías al 50 % y al 100 %, dos bonos prepago de medias jornadas (10 y 20), roles de junta (tesorero, secretario, responsable de sala), un calendario para las validaciones y dos plantas listas para reservar. Solo se renombran tres palabras (Place, Étage, Réservations). El idioma y la situación de IVA los indica usted. Se propone en Francia; en otros países está en **Mostrar todo**, y sus precios en euros quedan fuera si usted cuenta en otra moneda. El nombre de la plantilla es francés en todos los idiomas de la aplicación. |
| Estudio de yoga y movimiento | Una sala, tres clases, un curso para principiantes, clases particulares, una clase de prueba y un bono de diez clases. |
| Consulta con cita previa | Una sala de tratamiento, primera cita y cita de seguimiento, una cita más larga, una por vídeo y una serie de seis tratamientos. |
| Peluquería | Dos sillones y cinco citas, del corte al color, abierta de martes a sábado. |
| Tienda pequeña | Tres grupos de artículos, cinco artículos, una caja de doce para las compras, abierta de lunes a sábado. |
| Empresa de servicios | Primera visita, desplazamiento, horas de trabajo y mantenimiento regular, con presupuestos y facturas. |
| Profesional autónomo | Primera reunión, horas, jornadas, un taller y trabajo a precio cerrado, con presupuestos y facturas. |

**Conviene saber**

- Una plantilla nunca incluye su identidad legal, sus datos bancarios, sus sedes, sus invitaciones ni los enlaces a documentos: eso es cosa suya, y la lista de preparación lo nombra (la identidad legal, con **Facturas** activada, como un ámbito propio).
- Un espacio creado con una plantilla puede tener la facturación activada y nada con lo que emitir hasta que añada la identidad.
- Aplicar una plantilla a un espacio que ya tiene tarifas sustituye sus tramos de cuota: úsela en un espacio nuevo.
- Las seis configuraciones hechas para una actividad se escriben en el idioma en el que usted crea el espacio. Después puede cambiar todos los nombres.
- No contienen ningún precio ni ninguna persona. Lo que no tiene precio queda desactivado hasta que fije uno, y al final de la creación usted lee lo que queda por hacer: sus precios, y quién da las clases o atiende las citas.
- Cada configuración funciona en cada país. Si la aplicación no conoce los días festivos del suyo, lo dice al final y le lleva a los días de apertura; los días de cierre de otro país quedan fuera y se nombran.
- Usada en un negocio que ya existe, una configuración no cambia ni su situación de IVA confirmada ni su idioma.
- También puede tomar una más tarde, en la [biblioteca de su espacio](help:user.workspace.export.library). Lo que ya tiene con el mismo nombre queda como está, con su precio.
- Cuando hay una versión más nueva de lo que tomó, la biblioteca lo dice. Nada se actualiza solo.

**Véase también:** [Crear un espacio](help:user.start.create) · [Biblioteca de espacios](help:user.workspace.export.library)

<!-- anchor: setup.before.prepare -->
### Qué preparar

**Público:** Propietario

Usted quiere tener los datos a mano para que configurar lleve minutos y no días. Reúna primero lo siguiente.

**Antes de empezar**

- [ ] La **identidad legal**: asociación o empresa, razón social, dirección, números de registro y de IVA si los tiene.
- [ ] Un contable (o alguien que confirme las decisiones fiscales): las facturas y el IVA son lo que conviene revisar con un profesional.
- [ ] Una idea de tarifa: gratuita, una membresía fija, o un porcentaje de días con una cuota mensual.
- [ ] Los **datos bancarios** a los que pagarán los miembros (IBAN y BIC, o el método habitual en su país).
- [ ] Una lista de las primeras personas: nombres y direcciones de correo, y quién aprobará las solicitudes.
- [ ] Un croquis del plano: plantas, salas, cuántas mesas y asientos, y si se puede reservar una sala entera.
- [ ] Sus días y horas de apertura, y los días en que cierra.

**Conviene saber**

- Puede abrir sin la identidad legal ni los datos bancarios; los necesitará antes de la primera factura.
- Haga primero el croquis en papel. La aplicación dibuja plantas, salas, mesas y asientos; es más rápido introducir un plano que ya ha pensado.

**Véase también:** [Responder a las preguntas de configuración en la aplicación](help:setup.features.profiles)

<!-- anchor: setup.before.permanent -->
### Decisiones difíciles de deshacer

**Público:** Propietario · Copropietario

Usted quiere saber en qué decisiones conviene ir despacio. La mayoría de los ajustes se pueden cambiar cualquier día. Estos no, o no limpiamente.

> **Atención** Una factura emitida no cambia nunca, y su número no se reutiliza. Si se equivoca, corrige con una anulación, una nota de crédito o una solicitud de reembolso, no con una edición.

| Decisión | Cuándo pasa a ser definitiva | Qué hacer en su lugar |
|---|---|---|
| Formato y secuencia del número de factura | El siguiente número puede subirse, nunca bajarse. Tras la primera factura ya no se puede imprimir menos de la fecha que muestra la serie. | Previsualice el formato, consulte a su contable y después emita. |
| El mes de una factura emitida | Una vez facturado el mes de un miembro queda bloqueado; los días de cierre y las importaciones de días festivos lo omiten. | Fije los días de cierre antes de fin de mes. |
| Régimen de IVA y tipos | Los tipos se versionan por fecha y nunca se editan; una declaración de IVA presentada no se vuelve a calcular. | Añada un tipo nuevo desde una fecha; decida el régimen con su contable. |
| País, moneda, zona horaria | Los importes se guardan como números, sin conversión. En cuanto el espacio ha emitido un documento o registrado dinero, el servidor rechaza cualquier cambio de moneda o de país. La zona horaria nunca se bloquea, pero cada día se cuenta en ella. | Elíjalos bien desde el primer día; véase [Construir el lugar](help:setup.place.overview). |
| Sustitución del plano | Se rechaza importar un plano cuando ya hay reservas. | Edite las plantas y las salas una por una en el editor. |
| ID del espacio | Es lo que escriben los miembros y lo que señalan los códigos QR impresos. Puede cambiarlo (de 4 a 20 letras o cifras) con **Cambiar el ID del espacio**, pero el ID antiguo deja de funcionar de inmediato. | Elija un ID corto y fácil de recordar antes de imprimir nada; cámbielo pronto si debe hacerlo. |
| Prueba o real | Un espacio real emite facturas exigibles; los documentos de prueba llevan marca de agua. | Empiece en un espacio de prueba y despliegue cuando esté listo. |
| Una regla que exige más validadores de los que tiene | Las solicitudes esperan para siempre. | Cuente sus validadores antes de exigir dos. |

**Conviene saber**

- Desactivar una función nunca borra datos.
- Eliminar una planta elimina todas las oficinas, mesas y asientos que contiene.

**Véase también:** [Dinero](help:setup.money.permanent)

<!-- anchor: setup.before.who -->
### Quién hace qué

**Público:** Propietario · Copropietario · Administrador/a · Operador/a

Usted quiere saber a quién acudir para cada cosa. Pueden intervenir tres personas, y la lista de preparación las nombra.

| Quién | Qué hace |
|---|---|
| **Propietario** (y *Copropietario*) | Todo lo del espacio: plantas, horarios, funciones, roles, tarifas, identidad legal, invitaciones, despliegues. Los copropietarios tienen todos los permisos por defecto; el propietario decide lo que pueden hacer los administradores. |
| *Operador/a* | Gestiona la instalación: el servidor y sus secretos, y las actualizaciones de la base de datos. Es necesario para que funcionen las notificaciones push y para todo lo que la lista de preparación llama **A la espera de otra persona**. |
| *Administrador/a de la base de datos* | Aprueba el acceso de un miembro para los asistentes. |

**Conviene saber**

- En una instalación compartida, el operador suele ser el de la plataforma, no usted.
- Los administradores actúan dentro de los permisos que les dio el propietario en la [matriz de roles](help:user.roles.matrix).
- Si una sección dice **El operador del servidor**, la aplicación no puede hacerlo desde su pantalla.
- Si usted tiene su propio servidor y una empresa de allí quiere conectarse con una empresa en otro servidor, su servidor necesita primero un secreto y dos funciones: [los pasos para operadores](https://github.com/fdittgen-png/deskilo/blob/master/docs/guides/OPERATIONS.md#businesses-on-other-servers-the-messages-between-two-servers) (en inglés). Después, el operador de cada servidor indica el otro en [Diagnóstico](help:user.advanced.diagnostics), en **Empresas**. Lo que hacen luego las empresas está en [Conectarse con una empresa en otro servidor](help:user.money.customers.other-server).
- Si el servidor hace su trabajo habitual, como los recordatorios y las facturas, se ve en Diagnóstico, en **Tareas**: [Las tareas de la instalación](help:user.advanced.jobs).

**Véase también:** [Decida quién puede hacer qué](help:user.roles.matrix) · [Permisos de despliegue](help:user.advanced.deploy-permissions)

<!-- anchor: setup.owner.move -->
### Trasladar un negocio a otro servidor

**Público:** Propietario · Operador/a

Un negocio puede ir entero a otro servidor DesKilo, con todo lo que contiene. El propietario da su acuerdo en la aplicación; los operadores de los dos servidores lo llevan a cabo.

| Quién | Qué hace |
|---|---|
| **Operador del nuevo servidor** | Prepara un lugar para este único negocio y da al propietario una línea de texto. |
| **Propietario** | Da su acuerdo para el nuevo servidor en la aplicación. |
| **Operador del servidor antiguo** | Pone el negocio en reposo y hace la última copia. |
| **Operador del nuevo servidor** | Instala la copia y devuelve un recibo. |
| **Operador del servidor antiguo** | Deja ir el negocio con ese recibo. |
| **Propietario** | Lee el código en la misma página y lo da al operador del nuevo servidor, que inicia el negocio con él. |
| **Miembros** | Cada uno lee un código en el servidor anterior y lo escribe en el nuevo en **Ya era miembro**. |

Un negocio con miembros aún no se traslada.

**Cuando alguien no puede leer un código en el servidor anterior**

En la página **Trasladar a otro servidor** el propietario ve a las personas del negocio y quién ha venido. Junto a cada persona que no ha venido está **Código nuevo**. Este código sirve una sola vez, solo para esa persona y durante siete días; uno más reciente lo anula. La aplicación lo muestra una sola vez: entrégueselo usted mismo a la persona, no en un grupo. La persona lo escribe en la misma página **Ya era miembro**. La lista indica que ha venido sin un código del servidor anterior. Las estrellas, los favoritos y otras cosas personales esperan hasta que la persona escriba también su código del servidor anterior.

**Cuando ha venido la persona equivocada**

1. Pulse **Terminar la afiliación** junto a esa persona. Es posible durante treinta días después de su llegada.
2. Lea lo que ocurre: la cuenta pierde el negocio de inmediato, en todos los dispositivos y para todos los asistentes. También termina lo que había conectado, como dispositivos, invitaciones enviadas y las credenciales de la ficha del miembro. Cree credenciales nuevas para la persona correcta.
3. Escriba el motivo. Queda en el historial debajo de la lista.
4. Cree un código nuevo para la persona correcta. Los códigos anteriores de esta ficha no vuelven a servir, y lo personal del servidor anterior no volverá nunca.

**Otra persona tiene el código de esta persona** junto a un nombre significa que otra cuenta ha escrito el código correcto del servidor anterior. Pregunte quién ha venido y termine la afiliación si era la persona equivocada.

**Los datos antiguos en el servidor anterior**

Después de la mudanza los datos se quedan en el servidor anterior hasta que el propietario acepta que se borren. En **Diagnóstico**, **Empresas**, el operador encuentra la lista **Negocios que se han mudado**: cuándo se mudó cada uno, el tamaño de la última copia, cómo va la pregunta y qué la impide. **Preguntar de nuevo al propietario** hace que la pregunta llegue ahora. Solo el propietario puede decir sí, y ningún botón borra nada aquí.

**Cuando restaura una copia de seguridad del servidor anterior**

- Un negocio que se había mudado puede estar de nuevo aquí. **Ejecutar la comprobación de seguridad** dice entonces **Un negocio que se había mudado está de nuevo aquí** y nombra la dirección donde está ahora. El servidor lo pone en reposo la noche siguiente y pregunta de nuevo a su propietario. La lista también lo dice.
- Una copia anterior a la mudanza no sabe nada de ella. Ponga usted mismo el negocio en reposo antes de dejar entrar a nadie.

**Véase también:** [Los pasos del propietario](Guia-de-usuario#trasladar-un-negocio-a-otro-servidor)
