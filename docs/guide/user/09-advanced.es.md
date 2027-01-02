<!-- anchor: user.advanced.overview -->
## Avanzado

**Público:** Propietario · Operador/a

Lo que rodea al trabajo diario: la cara de pruebas de un espacio y la real, los asistentes, el grabador de tareas y sus visitas guiadas, la demo, las aplicaciones de cada dispositivo y qué hacer cuando algo no funciona.

En este capítulo:
- [Un espacio tiene dos caras](help:user.advanced.environments) · [Entre en una cara](help:user.advanced.enter-environment) · [Un espacio de prueba](help:user.advanced.test-space) · [Quién puede desplegar](help:user.advanced.deploy-permissions) · [Despliegue entre las caras](help:user.advanced.deploy) · [Situación del espacio y archivo del ejercicio](help:user.advanced.status-archive)
- [Su propio servidor](help:user.advanced.own-server) · [Cuando una instalación exige una aplicación más reciente](help:user.advanced.app-floor) · [Publicar una nueva versión](help:user.advanced.releases)
- [Asistentes](help:user.advanced.assistants) · [Conecte un asistente](help:user.advanced.assistants-connect) · [Aprobaciones](help:user.advanced.assistants-approve) · [Qué pueden hacer los asistentes](help:user.advanced.assistants-policy) · [Informes de error](help:user.advanced.error-reports)
- [El grabador de tareas](help:user.advanced.recorder) · [Grabe una tarea](help:user.advanced.recorder-record) · [Revise una grabación](help:user.advanced.recorder-review) · [Cree una guía](help:user.advanced.guide-make) · [Siga una guía](help:user.advanced.guide-play) · [El menú circular](help:user.advanced.guide-circle) · [Edite una guía](help:user.advanced.guide-edit) · [Privacidad de las grabaciones](help:user.advanced.recorder-privacy)
- [El espacio de demostración](help:user.advanced.demo) · [Modo grabación](help:user.advanced.filming)
- [Plataformas](help:user.advanced.platforms) · [Detalles de soporte](help:user.advanced.support) · [Cuando algo no funciona](help:user.advanced.troubleshooting)
- [Las palabras de la aplicación](help:user.advanced.glossary) · [Accesibilidad y teclado](help:user.advanced.accessibility) · [Más ayuda](help:user.advanced.help)

<!-- anchor: user.advanced.environments -->
### Un espacio tiene dos caras

**Público:** Propietario

Quiere un lugar donde probar cosas sin tocar las reservas y facturas reales. Un espacio puede venir en pareja: una cara de pruebas y una cara real, con el mismo nombre.

<p><img src="images/user-advanced-environments.es.jpg" width="280"></p>

**Pasos**

1. Al crear un espacio, deje marcada la opción **Crear la pareja prueba y real**. Ambas caras son suyas desde el primer segundo.
2. ¿Ya tiene un espacio suelto? Abra [Ajustes](app:/settings), vaya a **Gobernanza** y pulse **Crear su gemelo**. La configuración se copia una sola vez.
3. A partir de ahí, las dos caras son independientes. Solo un despliegue traslada algo de una a otra.

**Conviene saber**

- La cara de prueba se llama **Prueba — para ensayar**. La cara real es **Real — las facturas se deben**.
- Todo documento impreso en la cara de prueba lleva una marca de agua, para que no pueda confundirse con uno real.
- **Crear su gemelo** solo aparece cuando la función **Pares de entornos** está activada, y solo para el propietario o un copropietario. El despliegue entre los lados corresponde a quienes tienen los permisos de despliegue.
- Los miembros, las reservas, las facturas y los pagos nunca se copian entre las caras.

**Véase también:** [Entre en una cara](help:user.advanced.enter-environment) · [Un espacio de prueba](help:user.advanced.test-space)

<!-- anchor: user.advanced.enter-environment -->
### Entre en la cara real o en la de pruebas

**Público:** Todos

Quiere abrir un espacio por la cara que necesita. Su cuenta ve las dos caras de una pareja, cada una con su propio botón.

**Pasos**

1. Abra [Mis lugares](app:/me/spaces) y busque el negocio.
2. Pulse **Abrir** para la cara real, o **Abrir el negocio de prueba** para la cara donde practicar.
3. O abra [Perfiles](app:/profiles): la pareja es una sola tarjeta. Púlsela y después **Elegir un entorno** entre **Prueba** y **Real**.

**Conviene saber**

- Una cara a la que no puede entrar aparece atenuada y no hace nada.
- Quien es miembro de la cara real lo es siempre también de la cara de pruebas.
- Las reservas y las facturas de la cara de pruebas son para practicar. **Yo** señala cada negocio con datos de prueba y nunca suma sus facturas a lo que usted debe.

**Véase también:** [Quién puede desplegar](help:user.advanced.deploy-permissions)

<!-- anchor: user.advanced.test-space -->
### Para qué sirve un espacio de prueba

**Público:** Propietario

Está a punto de cambiar precios, reglas o el plano y quiere ver antes el efecto. Hágalo en el espacio de prueba.

**Pasos**

1. Entre en la cara de pruebas con **Abrir el negocio de prueba**, en [Mis lugares](app:/me/spaces).
2. Configure, importe un archivo de espacio, invite a un colega, emita una factura de ensayo, mueva puestos, imprima.
3. Cuando esté bien, [despliéguelo en la cara real](help:user.advanced.deploy).

**Conviene saber**

- El interruptor **Tipo de espacio** en [Ajustes](app:/settings) (bajo **Gobernanza**) indica de qué clase es un espacio. Solo lo ven el propietario y los copropietarios.
- Declarar real un espacio plantea **¿Declarar real este espacio?**: el banner desaparece y los documentos pierden su marca de agua. Las facturas ya emitidas conservan la marca de agua que tenían.
- Declárelo real solo cuando las facturas que salen del espacio se deban realmente.
- **Decidir como segunda persona (lado de prueba)**: en un lado de prueba que nunca fue real, su propietario toma las decisiones que esperan a una segunda persona: una solicitud, una factura de proveedor, un pago, un crédito, un abono. La página dice quién decidiría en el lado real, y el historial indica que se decidió en solitario en el lado de prueba. Un espacio que fue real sigue pidiendo a su segunda persona, también después de pasarlo a prueba.
- Una factura, un recordatorio o un pedido que usted envía por correo desde el lado de prueba le llega a usted, nunca al cliente ni al proveedor. Su asunto empieza por [Test], y la página lo dice antes de enviar. Una notificación del lado de prueba dice al principio que es una prueba.
- Bajo el interruptor **Tipo de espacio**, el lado de prueba de un par dice qué contiene. **Mostrar aquí nombres inventados** sustituye en la pantalla los nombres, las direcciones y las fotos por otros inventados, solo en este lado; nada de lo guardado cambia.
- Al invitar a alguien, puede elegir si también accede al espacio real: **Dar también acceso al espacio real**. En ambos casos se une al espacio de prueba.

**Véase también:** [Un espacio tiene dos caras](help:user.advanced.environments)

<!-- anchor: user.advanced.deploy-permissions -->
### Quién puede desplegar y entrar en la cara real

**Público:** Propietario · Copropietario

Usted decide quién puede tocar la cara real. Tres permisos de la matriz de roles lo controlan.

**Pasos**

1. Abra [Roles](app:/roles).
2. Busque **Entrar en el espacio real**, **Desplegar en el lado de prueba** y **Desplegar en el lado real**.
3. Active cada uno para los roles que lo necesiten.

**Conviene saber**

- Los propietarios y copropietarios tienen los tres. Los administradores tienen **Desplegar en el lado de prueba** y **Entrar en el espacio real**. Los miembros no tienen ninguno hasta que usted se lo conceda.
- Quien puede desplegar en la cara real puede desplegar siempre en la de prueba.
- Un rol solo entra en la cara real mientras tenga **Entrar en el espacio real**: en caso contrario se rechaza una invitación o una incorporación a la cara real, y la aplicación dice por qué.

**Véase también:** [La matriz de roles](help:user.roles.matrix) · [Despliegue entre las caras](help:user.advanced.deploy)

<!-- anchor: user.advanced.deploy -->
### Despliegue entre las dos caras

**Público:** Propietario · Copropietario · Administrador/a

Ha dejado lista la configuración en una cara y quiere que la otra la tenga.

**Pasos**

1. Colóquese en la cara en la que quiere escribir y abra [Ajustes](app:/settings) → **Gobernanza** → [Despliegue](app:/deployment).
2. Marque lo que debe viajar. Las entidades se agrupan en **Configuración**, **Datos maestros** e **Informes**; lo que una entidad **necesita** se marca con ella.
3. Pulse **Traer desde Real…** (desde la cara de prueba) o **Traer desde Prueba…** (desde la cara real).
4. Lea la vista previa: **Lo que cambia en el lado real**, o en el de prueba. Cuando ambas caras coinciden, dice **Sin cambios**.
5. Confirme. La pregunta nombra la cara en la que se escribe: **¿Desplegar en este negocio de prueba?** o **¿Desplegar en este negocio real?**

**Conviene saber**

- Un despliegue entra siempre en la cara en la que usted está. No se puede empujar nada a la otra cara por error.
- La vista previa nombra cada fila que no llega, con el motivo; después del despliegue lo lee otra vez.
- Cada despliegue queda en el **Diario**. **Deshacer** en el último devuelve lo que la cara tenía antes.
- Los planos se fusionan: lo que solo tiene esta cara se conserva, porque un puesto puede tener una reserva. Las etiquetas de credencial nunca viajan.
- Los miembros, las reservas, las facturas, los pagos, los eventos y las credenciales nunca viajan.
- La entrada solo se muestra cuando la función **Despliegues** está activada, el espacio tiene gemelo y usted tiene un permiso de despliegue.

**Véase también:** [Quién puede desplegar](help:user.advanced.deploy-permissions)

<!-- anchor: user.advanced.status-archive -->
### Situación del espacio y archivo del ejercicio

**Público:** Propietario · Administrador/a · Administrador/a de facturación

Quiere ver de un vistazo lo que el espacio ha facturado y cobrado, y un archivo completo del año para sus registros.

**Pasos**

1. Abra [Situación del espacio](app:/money/status). Elija los meses en **Desde** y **Hasta**.
2. Lea **Facturado**, **Abonos descontados**, **Pagos conciliados**, **Pagos recibidos**, **Gastos reembolsados**, **Gastos repartidos** y **Créditos concedidos**; **Neto** lo resume. Pulse la impresora para **Imprimir la situación**.
3. Para el archivo anual, elija **Archivo del ejercicio (zip)** en las exportaciones de facturas.

**Conviene saber**

- **Facturado** es lo que dice también cualquier otra página para estos meses: los abonos ya están descontados y aparecen al lado.
- **Neto** no es un beneficio ni un saldo bancario. Los pagos conciliados y los recibidos se solapan, así que no los sume.
- La situación aparece cuando la función **Situación del espacio** está activada.
- Un espacio de prueba produce archivos marcados DEV: no son la contabilidad real.

**Véase también:** [Informe del espacio](help:user.workspace.export.workspace-report)

<!-- anchor: user.advanced.own-server -->
### Gestione su propio servidor

**Público:** Operador/a · Propietario

Quiere los datos de su comunidad en un servidor que usted controle, o pertenece a una organización que gestiona uno.

**Pasos**

1. Lea cómo se configura un servidor en [Cómo gestionar el suyo](help:user.backend.how).
2. En cada dispositivo, apunte la aplicación hacia él: [Su propio servidor](help:user.backend.server).
3. Compruebe en [Privacidad y cuenta](app:/me/account) → **Servidores conectados**: enumera los servidores que usa esta cuenta.

**Conviene saber**

- La aplicación apunta a un solo servidor para iniciar sesión; **Este dispositivo usa** indica cuál. Los demás servidores a los que pertenece aparecen en **Servidores conectados**.
- Una invitación solo se comprueba en su propio servidor, así que únase a un espacio mientras la aplicación apunte al servidor que la emitió.
- Un operador puede activar los asistentes para toda la instalación; véase [Aprobaciones](help:user.advanced.assistants-approve).

**Véase también:** [Su propio servidor](help:user.backend.server)

<!-- anchor: user.advanced.app-floor -->
### Cuando una instalación exige una aplicación más reciente

**Público:** Operador/a · Propietario

Una instalación puede indicar que solo se use con ella una aplicación más reciente. Quiere saber cuándo está justificado y qué verán sus probadores y miembros.

**Pasos**

1. Suba el mínimo solo cuando una aplicación antigua sería errónea y no simplemente incompleta: una corrección de seguridad o un cambio en el significado de los datos guardados. Que falte una función no es motivo.
2. Súbalo en un cambio aparte y solo cuando la aplicación más reciente lleve disponible para todos los probadores y miembros el periodo de soporte. Los probadores de la instalación de referencia quedan bloqueados en cuanto se sube el mínimo.
3. Avise antes a las personas de qué aplicación instalar y dónde: la tienda de la que la instalaron, la página de versiones o recargando la aplicación web.
4. Después, abra la aplicación en un dispositivo antiguo y compruebe que aparece **Esta aplicación necesita una actualización**.

**Conviene saber**

- Una aplicación por debajo del mínimo ve una sola pantalla, **Esta aplicación necesita una actualización**, con cómo actualizar en su plataforma, **Comprobar de nuevo**, **Ajustes del servidor** y **Cerrar sesión**. La ayuda, la privacidad y la demo siguen abiertas.
- El mínimo pertenece a una instalación: la misma aplicación sigue funcionando en todas las demás instalaciones de la persona. Cuando solo la instalación de una empresa rechaza la aplicación, solo esa empresa muestra la pantalla, que entonces ofrece también **Volver a Yo**; sus demás empresas siguen abiertas.
- Si no se puede leer el mínimo, la aplicación no se bloquea. Un rechazo ya leído se mantiene hasta que una respuesta más reciente lo levante, y la aplicación vuelve a preguntar al regresar.
- El mínimo es una cortesía para las aplicaciones que lo conocen, no un cerrojo: las reglas de dinero y permisos las decide el servidor, sea cual sea la aplicación.

**Véase también:** [Gestione su propio servidor](help:user.advanced.own-server) · [Plataformas](help:user.advanced.platforms)

<!-- anchor: user.advanced.releases -->
### Publicar una nueva versión: primero el servidor

**Público:** Operador/a

Usted gestiona una instalación y llega una nueva versión de la aplicación. El servidor siempre se actualiza antes que la aplicación, y una aplicación antigua nunca queda fuera sin aviso.

**Pasos**

1. Actualice primero el servidor: aplique sus nuevas migraciones y después sus funciones. Para los miembros no cambia nada: una aplicación ya instalada sigue funcionando, porque el servidor solo añade.
2. Publique la aplicación. Antes de cualquier subida, el tren de publicación lee la instalación a la que entrega y se detiene, nombrando las migraciones que faltan, cuando la instalación va por detrás, rechaza la nueva aplicación o no se puede leer. Una vez publicada la aplicación, la versión del servidor indica en ella *Actualizado*, y una aplicación antigua indica *El servidor es más reciente que esta app: actualice la app cuando pueda*.
3. Registre el día en que la nueva aplicación está disponible en cada canal: [Perfiles](app:/profiles) → **Todos los espacios (operador de la plataforma)** → **Disponibilidad de las aplicaciones** → **Añadir un justificante**, un justificante por canal, con su prueba. Los canales que cuentan son los prometidos en **Ajustes de la plataforma (valores por defecto)** → **Técnico**.
4. Lea la elevación más temprana en **Disponibilidad de las aplicaciones**: el día en que la aplicación quedó disponible en el último canal prometido, más el **Plazo de soporte de las aplicaciones antiguas**. Mientras un canal prometido no tenga justificante, el número indica *Aún no toca* con los canales que faltan.
5. A partir de ese día, eleve la aplicación más antigua que acepta la instalación, en una migración propia que llame primero a `public.app_floor_raise_check(<número>)`. Antes de ese día, o mientras un canal prometido no tenga justificante, la migración se rechaza (DKY01) y no se aplica nada de ella. Una aplicación por debajo del nuevo mínimo muestra **Esta aplicación necesita una actualización** con cómo actualizarla en su plataforma; no se pierde nada de lo que el miembro introdujo.

**Conviene saber**

- Una aplicación más reciente que su servidor indica *Necesita una actualización: esta app necesita el esquema …*. Es el caso que evita el orden «primero el servidor».
- Para deshacer una elevación, vuelva a bajar la aplicación más antigua aceptada, o quite el límite, en una nueva migración: una aplicación bloqueada vuelve a funcionar en su próximo inicio o al volver al primer plano.
- El tren de publicación solo lee la instalación: no aplica ninguna migración ni cambia quién puede publicar.
- Nunca eleve la aplicación más antigua aceptada en la migración que necesita la nueva aplicación: los probadores de esa instalación quedarían bloqueados en cuanto se aplique.

**Véase también:** [Gestione su propio servidor](help:user.advanced.own-server) · [Disponibilidad de las aplicaciones](help:user.advanced.app-availability)

<!-- anchor: user.advanced.app-availability -->
### Disponibilidad de las aplicaciones

**Público:** Operador/a

Usted gestiona la instalación y registra desde cuándo cada aplicación está disponible en cada canal en el que la promete. El día en que se puede elevar la aplicación más antigua aceptada se cuenta desde estos justificantes.

<!-- image: user-advanced-app-availability -->

**Pasos**

1. Abra [Perfiles](app:/profiles) → **Todos los espacios (operador de la plataforma)** → **Disponibilidad de las aplicaciones**. Arriba figuran los canales prometidos y el plazo de soporte.
2. Cuando una aplicación esté disponible en un canal, toque **Añadir un justificante** e introduzca su **Número de compatibilidad**, el **Canal**, **Disponible desde** (hoy como muy tarde, contado en UTC) y la **Prueba**: una ficha de tienda, una página de versión o un commit servido.
3. Bajo cada número de compatibilidad, del más reciente al más antiguo, lea sus justificantes y, o bien *Elevación del mínimo como pronto* con su fecha, o bien *Aún no toca* con los canales prometidos que no tienen justificante de ese número ni de uno más reciente.
4. Para rectificar un justificante, toque **Corregir** en él: el mismo formulario, con su número y su canal, registra un justificante nuevo que nombra el que corrige.

**Conviene saber**

- Solo el propietario de la plataforma lee y registra los justificantes.
- La elevación más temprana es el día en que una aplicación de ese número o de uno más reciente quedó disponible en el último canal prometido, más el plazo de soporte.
- Un justificante nunca se modifica ni se elimina. De los justificantes de un mismo número y canal cuenta el día más tardío, así que una corrección nunca adelanta la elevación.
- Los canales prometidos son los ajustes de **Técnico** en **Ajustes de la plataforma (valores por defecto)**. Sin ninguno prometido, no se calcula ningún día y una migración que eleva el mínimo siempre se rechaza.

**Véase también:** [Publicar una nueva versión: primero el servidor](help:user.advanced.releases)

<!-- anchor: user.advanced.assistants -->
### Asistentes: qué son

**Público:** Todos

Un asistente de IA como Claude o ChatGPT puede consultar y reservar cosas por usted en DesKilo. Actúa como usted, solo en los espacios y para las acciones que usted apruebe.

<p><img src="images/user-advanced-assistants-policy.es.jpg" width="280"></p>

**Pasos**

1. Abra [Asistentes](app:/assistants). **Su situación aquí** enumera lo que aún le falta: **Inicio de sesión con Google**, **Identidad para asistentes**, **Aprobación de la base de datos**, **Oferta del espacio de trabajo**, **Su rol**, **Su consentimiento**, **Servidor**.
2. Recorra la lista de arriba abajo; cada línea indica quién da el siguiente paso.

**Conviene saber**

- Participan varias personas: usted, el propietario o un administrador del espacio, un administrador de la base de datos y el operador de la instalación. Ninguna persona sola puede abrirlo todo.
- Activar los asistentes no concede nada a nadie por sí solo.
- Bajo **Asistentes conectados** ve lo que está conectado y puede **Desconectar** cada uno. **Su uso de asistentes hoy** cuenta **Solicitudes**, **Rechazadas**, **Aplicadas** y **Pendiente de validación**.

**Véase también:** [Conecte un asistente](help:user.advanced.assistants-connect)

<!-- anchor: user.advanced.assistants-connect -->
### Conecte un asistente

**Público:** Miembro · Administrador/a · Propietario

Quiere que su asistente trabaje con sus propias reservas y su cuenta.

**Pasos**

1. Abra [Conectar un asistente](app:/assistants/connect). Bajo **Antes de conectar**, cada línea debería decir **Hecho**.
2. Bajo **¿Qué asistente usa?**, elija **Claude**, **Claude Code**, **ChatGPT**, **Cursor**, **VS Code** u **Otro**. Copie **Su dirección de DesKilo para asistentes** en él como indican los pasos.
3. Inicie sesión cuando el asistente se lo pida y elija después este espacio y lo que el asistente puede hacer en él.
4. Pulse **Probar la conexión** y pregunte a su asistente: «Con DesKilo, ¿cuáles son mis reservas de esta semana?»

**Conviene saber**

- El propio asistente le pide que apruebe el espacio y cada tipo de operación; nada se elige por usted.
- Conectar requiere la función **Interfaz MCP** en el espacio. Si está desactivada, la pantalla le envía a Asistentes.
- ¿No funciona? **Probar la conexión** indica qué está esperando aún.
- **Desconectar** elimina el asistente de todos los espacios de esta base de datos. Lo que ya leyó no se recupera.
- Si su negocio ofrece clases o citas, su asistente puede listarlas, reservar una para usted (o apuntarle a su lista de espera), cancelar su reserva y listar sus reservas y bonos. Solo actúa por usted, con las mismas reglas que la app: una clase aún no abierta, una completa sin lista de espera o una que nada de lo que usted tiene paga se rechaza, con el motivo. Si en una clase se participa bajo solicitud, su asistente puede enviar su solicitud, con un mensaje breve si lo desea, y retirarla mientras espera; solo el negocio la acepta o la rechaza, nunca un asistente.
- Si usted puede leer la lista de inscritos o registrar llegadas, su asistente también puede hacerlo por usted: listar las clases y las citas de su día, ver quién está inscrito en una clase, registrar la llegada de una persona, marcar a una persona como no presentada y añadir a una persona sin reserva. Si usted pide citas para clientes, puede buscar a uno de sus clientes por su nombre y pedirle una cita. Pide los mismos derechos que la app y da los mismos motivos cuando rechaza. Un cliente nuevo solo se crea después de que usted lo confirme en la app. Si usted reserva salas, puede reservar una para usted, para el negocio o para su propio trabajo, una vez que lo confirme en la app.

**Véase también:** [Aprobaciones](help:user.advanced.assistants-approve)

<!-- anchor: user.advanced.assistants-approve -->
### Aprobaciones y confirmaciones de los asistentes

**Público:** Propietario · Operador/a

Los asistentes se aprueban por capas, para que una persona no pueda activar uno por sí sola.

**Pasos**

1. El propietario del espacio (o quien gestione las integraciones) abre [Configuración de asistentes](app:/settings/assistant-setup) y la recorre: **Activar asistentes en este espacio de trabajo**, **Elegir qué pueden hacer los asistentes**.
2. Cada miembro lo pide una vez: **Solicitar aprobación**. Un administrador de la base de datos decide en [Aprobaciones de asistentes](app:/database/assistant-approvals) con **Aprobar** o **Rechazar**.
3. El operador de la instalación abre [Instalación: asistentes](app:/installation/assistants) y pulsa **Activar para todos los espacios**. La página enumera también los **Administradores de la base** y los **Clientes de asistente**, cada uno **Aprobado**, **Bloqueado** o **Pendiente de aprobación**.
4. Cuando un asistente envía una solicitud de gran impacto, se le pregunta: **Confirmar una solicitud del asistente**. **Confirmar** le permite enviar esa solicitud exacta una vez; **Rechazar** no hace nada.

**Conviene saber**

- Las aprobaciones y los cambios de la instalación requieren su segundo factor.
- La aprobación caduca; la pantalla le indica los días que quedan y usted vuelve a pedirla.
- Una solicitud confirmada sigue estando sujeta a las reglas de validación del espacio.
- Si no hay otro administrador de la base de datos, el operador aprueba el acceso, con un motivo, durante un máximo de 30 días.
- En **Dirección del visitante**, el operador indica qué cabecera de la petición da la dirección de un visitante de la búsqueda de disponibilidad: **Detrás de Cloudflare**, **Proxy propio** o **Ninguna**. El límite por visitante solo lee esa cabecera; con **Ninguna**, solo se aplica el tope de cada negocio.

**Véase también:** [Qué pueden hacer los asistentes](help:user.advanced.assistants-policy)

<!-- anchor: user.advanced.assistants-policy -->
### Qué pueden hacer los asistentes en un espacio

**Público:** Propietario · Administrador/a

Usted decide qué servicios ofrece un espacio a los asistentes.

**Pasos**

1. Abra [Acceso de asistentes](app:/settings/assistants).
2. Active **Ofrecer servicios de asistente**.
3. Bajo **Registros sobre los que puede actuar un asistente**, elija **Solo registros propios** o **Todo el espacio**.
4. Marque las operaciones, por grupos: **Reservas y cuenta propias**, **Finanzas**, **Solicitudes de membresía**, **Validaciones**, **Configuración del espacio**, **Clases, citas y clientes**.
5. Pulse **Guardar**.

**Conviene saber**

- Las operaciones se leen como «Ver plazas libres», «Reservar una plaza por usted», «Registrar su entrada» o «Cancelar sus reservas que aún no han empezado».
- Los asistentes reciben respuestas minimizadas. **Detalles opcionales** permite autorizar más; cada persona sigue eligiendo por sí misma.
- Los asistentes ya conectados solo reciben servicios nuevos cuando cada persona vuelve a aprobar.
- Active primero la función **Interfaz MCP** en [Funciones](app:/features). Viene desactivada por defecto.
- Es para quienes tienen el permiso de integraciones; los propietarios siempre lo tienen.

**Véase también:** [Un interruptor de función](help:user.features.switch)

<!-- anchor: user.advanced.error-reports -->
### Informes de error

**Público:** Operador/a

Usted opera la instalación y quiere ver qué falló en las apps conectadas a ella.

<!-- image: user-advanced-error-reports -->

**Pasos**

1. Abra [Instalación: asistentes](app:/installation/assistants).
2. Toque **Informes de error**. Los más recientes van primero.
3. Toque un informe para leer su pila, ocultada por la app. **Informes anteriores** lee los siguientes.

**Conviene saber**

- Un informe lleva como título el nombre que el programa da a la parte que falló; una app anterior no envía ninguno y entonces aparece allí el tipo de error. Debajo están el tipo de error y el lugar de la app, la versión de la app, la plataforma, la hora y su código. Nunca lleva lo que una persona escribió, una dirección de correo, el nombre de una persona ni una clave.
- **Buscar un número** muestra el informe del número que alguien le leyó. El mismo fallo dentro de una hora envía un solo informe y conserva su número. Si no hay informe, la persona desactivó los informes, usa una app anterior o el informe ya no se conserva. Si falló una función del servidor, la línea está también en su registro: el identificador de la solicitud empieza allí por el número.
- Solo el operador de la instalación los lee; las empresas de la instalación nunca los ven.
- En los ajustes, **Informes de error por persona y hora**, **Tamaño máximo de un informe de error** y **Conservar los informes de error durante** fijan cuántos llegan, su tamaño y cuánto tiempo. Cada persona puede desactivar los informes en su dispositivo.

**Véase también:** [Enviar informes de error](help:user.privacy.error-reports)

<!-- anchor: user.advanced.diagnostics -->
### Diagnóstico

**Público:** Operador/a

Usted gestiona la instalación y quiere ver, en un solo lugar, qué falló en las apps y en qué se va el tiempo de cada formulario.

**Pasos**

1. Abra **Lugares**. Como operador de la instalación verá **Diagnóstico** junto a **Crear un negocio**.
2. **Errores** lista los informes de error, primero los más recientes, como en Informes de error.
3. **Rendimiento** lista los formularios abiertos en el periodo elegido (el último día, la última semana o las dos últimas), primero los más lentos: cuántas veces se abrió cada uno, cuánto tardó normalmente en mostrarse y cuánto tardaron las aperturas lentas.
4. Toque un formulario para ver en qué se fue su tiempo: los datos que cargó, las llamadas al servidor, las tareas como un PDF y los fotogramas lentos, cada uno con su total, su caso lento y el más largo, y luego las esperas más largas del formulario.
5. **Empresas** muestra lo lleno que está el servidor: cuántas empresas tiene y cuántas admite, el tamaño de la base de datos, las personas con una cuenta y las tablas más grandes. **Cambiar el límite** fija el número y, con **Admitir nuevas empresas**, cierra o abre el servidor. Le pide su segundo factor. Debajo, **Otros servidores con los que trabaja este servidor** nombra los servidores cuyas empresas pueden conectarse con las de aquí: **Añadir servidor** y **Quitar servidor** cambian la lista. **Ejemplos para visitantes** deja que cualquiera mire empresas inventadas: [Mostrar empresas inventadas a los visitantes](help:user.advanced.visitors).
6. **Tareas** muestra lo que el servidor hace por sí mismo, cuándo se ejecutó cada tarea por última vez y qué está atascado: [Las tareas de la instalación](help:user.advanced.jobs).

**Conviene saber**

- Los tiempos solo llegan de las empresas que activaron **Tiempos de los formularios**, y solo de las personas cuyo interruptor de Privacidad permite los informes de error.
- Un tiempo nombra el formulario por su patrón de dirección y lo que esperó por su nombre, nunca un identificador, un valor escrito, una dirección de correo o un nombre; la instalación los limpia de nuevo antes de guardarlos.
- En los ajustes, **Tiempos de formularios por persona y hora**, **Tiempo de formulario más corto conservado**, **Conservar los tiempos de formularios** y **Tiempos de formularios por envío** fijan cuántos llegan y durante cuánto tiempo.
- Un servidor admite 50 empresas mientras usted no cambie el número; una empresa y su copia de prueba cuentan como una. Recibe un aviso al 80 por ciento y cuando el servidor está lleno. Un número menor o un servidor cerrado solo impide nuevas empresas: las que existen siguen funcionando.

**Véase también:** [Informes de error](help:user.advanced.error-reports)

<!-- anchor: user.advanced.jobs -->
### Las tareas de la instalación

**Público:** Operador/a

Su servidor hace una parte del trabajo por sí mismo, a horas fijas: recordatorios de pago, facturas pendientes, plazas libres para la lista de espera. Usted quiere ver que lo hace y saber qué hacer cuando no.

**Pasos**

1. Abra **Diagnóstico** y luego **Tareas**. Las que alguien debe mirar están en **Para revisar**, las demás en **Nada que hacer**. Cada una dice qué hace, cuándo se ejecutó por última vez y, si lleva la cuenta, cuánto ha hecho. Una empresa de prueba cuya fecha elegida se quedó parada en un día aparece encima; púlsela para abrir su página de la fecha.
2. Busque en esta tabla lo que dice la tarea:

| Lo que dice | Lo que significa | Qué hacer |
|---|---|---|
| **Este servidor no hace nada por sí mismo** | La base de datos no tiene planificador, la parte que inicia las tareas a su hora. Se llama pg_cron. | Actívelo (paso 3) y luego registre las tareas (paso 4). |
| **Sin programar** | El planificador no conoce esta tarea, por ejemplo porque se activó después de instalar el servidor. | Registre las tareas que faltan (paso 4). |
| **Desactivada en el planificador** | Alguien puso la tarea en pausa. | Actívela de nuevo (paso 5), salvo que sea intencionado. |
| **Con retraso** | Durante el doble del intervalo previsto no empezó ninguna ejecución. | Una sola tarea: quizá sigue en marcha una ejecución larga, vuelva a mirar una hora más tarde. Varias tareas: el planificador está parado, reinicie la base de datos en su panel. |
| **falló y lo deshizo todo** | La última ejecución se interrumpió y no quedó nada de lo que había empezado. | La siguiente ejecución lo intenta de nuevo. Si también falla, lea el registro de la base de datos a la hora indicada (panel de Supabase, Logs, Postgres): allí está el error completo. |
| **atascado** o **atascados** | La tarea hizo todo lo demás. Estos registros los intenta de nuevo en cada ejecución. | Toque la tarea: cada registro muestra su tipo, el motivo y un identificador para copiar. Diga a la empresa qué hay que corregir. Si el motivo remite al registro de la base de datos, mire allí a la hora de la última ejecución. |
| **Su función del servidor falló por última vez el** | El planificador entregó el trabajo y la función de su servidor respondió con un fallo. | La siguiente ejecución lo intenta de nuevo. Si la hora avanza con cada ejecución, abra el registro de las funciones del servidor (panel de Supabase, Edge Functions, Logs) y busque el número: el identificador de la solicitud empieza por él. |
| **Sin configurar en este servidor** | La tarea llama a una función de su servidor, y falta su dirección o su secreto. No es un fallo mientras nadie la use. | Para usarla, siga [los pasos para operadores](https://github.com/fdittgen-png/deskilo/blob/master/docs/guides/OPERATIONS.md#the-jobs-of-the-installation) (en inglés). |

3. Para activar el planificador: panel de Supabase, Database, Extensions, pg_cron. Todos los proyectos de Supabase lo tienen. En un servidor Postgres propio, pg_cron debe estar instalado antes e iniciarse con el servidor. Las siguientes ejecuciones hacen entonces lo pendiente: salen los recordatorios y las facturas que esperaban.
4. Para registrar las tareas que faltan, ejecute esto en el editor SQL. Las tareas que ya están quedan como están: `select cron.schedule(j.job, j.schedule, j.command) from public.scheduled_jobs() j where not exists (select 1 from cron.job c where c.jobname = j.job);`
5. Para activar de nuevo las tareas en pausa, ejecute esto en el editor SQL: `select cron.alter_job(jobid, active := true) from cron.job where jobname like 'deskilo-%' and not active;`

**Conviene saber**

- La página no nombra ninguna empresa ni persona, solo identificadores. El servidor la niega a todos menos a su operador.
- Sin planificador, una parte del trabajo se hace cuando alguien abre Finanzas; la tarea dice entonces **Se hace cuando alguien abre Finanzas**. Las demás esperan.
- **archivos encontrados, nada eliminado** no es un fallo: la limpieza solo informa de los archivos que no pertenecen a ninguna factura.
- Una tarea con un nombre técnico en lugar de una frase viene de un servidor más nuevo que su aplicación. Actualice la aplicación.
- La comprobación del servidor informa de lo mismo: **Ejecutar la comprobación de seguridad** en la aplicación, o `dart run tool/instance.dart doctor` en un terminal.

**Véase también:** [Diagnóstico](help:user.advanced.diagnostics) · [Quién hace qué](help:setup.before.who)

<!-- anchor: user.advanced.visitors -->
### Mostrar empresas inventadas a los visitantes

**Público:** Operador/a

Quien piensa en usar DesKilo quiere ver una empresa en marcha antes de abrir una cuenta. Puede dejar que cualquiera mire empresas inventadas en su servidor. Los visitantes ven cada página, como propietario o como miembro, y no pueden cambiar nada.

**Pasos**

1. Cree las empresas como empresas de prueba, solo con personas inventadas. Cada dirección de correo tiene que acabar en `.example`, `.test` o `.invalid`, o en `example.com`, `example.net` o `example.org`. El servidor rechaza una empresa que tenga otra dirección y dice dónde está.
2. Escriba el archivo del escenario. Nombra las empresas, dice en hasta cinco idiomas qué hace cada una y contiene el país, la moneda, la zona horaria y los días. Parta de [este ejemplo](https://github.com/fdittgen-png/deskilo/blob/master/docs/examples/island-harbour.scenario.json); [los pasos para operadores](https://github.com/fdittgen-png/deskilo/blob/master/docs/guides/OPERATIONS.md#examples-for-visitors) explican cada línea (en inglés).
3. Abra **Diagnóstico** y luego **Empresas**. En **Ejemplos para visitantes** pulse **Cargar un escenario** y elija el archivo.
4. En **En reposo** ponga cada empresa en reposo, con **Otro motivo**. Tiene que llamarse igual que en el archivo.
5. En **Podrían mostrarse** pulse **Mostrar a los visitantes** junto a la empresa, lea qué significa y confirme.
6. Mire la entrada de la empresa. **Abierta a los visitantes desde** y un día: los visitantes entran. **Aún cerrada**: trata con una empresa que no se muestra, y una factura la nombraría. Muestre también las empresas indicadas.

**Conviene saber**

- **Retirar** cierra una empresa al momento, también para los visitantes que están dentro. Sigue en reposo y puede mostrarla de nuevo.
- Para cambiar algo en una empresa, despiértela en **En reposo**. Con eso se retira a los visitantes. Después vuelva a ponerla en reposo y muéstrela otra vez.
- En **Visitantes** lee cuántos vinieron cada uno de los últimos días. El servidor no guarda ninguna dirección.
- En los ajustes, **Visitas de los ejemplos por día**, **Visitas de los ejemplos por visitante y día**, **Minutos que dura una visita de los ejemplos** y **Llamadas de visitantes atendidas a la vez** mantienen el servidor rápido para sus empresas. Con 0 visitas por día no entra nadie. **Los buscadores pueden mostrar los ejemplos** está desactivado hasta que usted lo active.
- Quien lleva el servidor no puede ser el propietario ni el miembro con cuyos ojos miran los visitantes.
- Quien ha iniciado sesión en su servidor encuentra los ejemplos también en Yo, en [Mis lugares](app:/me/spaces).

**Véase también:** [Diagnóstico](help:user.advanced.diagnostics)

<!-- anchor: user.advanced.recorder -->
### El grabador de tareas y las visitas guiadas

**Público:** Todos

Quiere mostrar a alguien cómo se hace una tarea, o que se lo muestren. Grabe la tarea una vez, conviértala en una guía y sígala paso a paso en la aplicación real.

<p><img src="images/user-advanced-wizard.es.jpg" width="280"></p>

**Pasos**

1. Abra el [Asistente de tareas](app:/task-wizard): en el menú en una pantalla ancha, o bajo **Ayuda** en [Privacidad y cuenta](app:/me/account).
2. **Guías** contiene sus propias guías y las que vienen con la aplicación, como **Reservar un puesto**.
3. **Grabaciones** enumera las tareas que ha grabado, y **Grabar una tarea** inicia una nueva.
4. **Herramientas** abre un archivo de tarea sin necesidad de cuenta.

**Conviene saber**

- Todo permanece en su dispositivo hasta que lo exporte.
- El grabador de tareas es una función (**Grabador de tareas**). Cuando está desactivada, el asistente de tareas no aparece en los menús.
- Debe haber iniciado sesión para grabar o seguir una guía.

**Véase también:** [Grabe una tarea](help:user.advanced.recorder-record) · [Siga una guía](help:user.advanced.guide-play)

<!-- anchor: user.advanced.recorder-record -->
### Grabe una tarea

**Público:** Todos

Quiere capturar lo que hace, para que pueda convertirse en un documento o en una guía.

<p><img src="images/user-advanced-record.es.jpg" width="280"></p>

**Pasos**

1. En el [Grabador de tareas](app:/task-recorder), lea **Antes de grabar**.
2. Pulse **Empezar a grabar**.
3. Haga la tarea como de costumbre, en cualquier pantalla del espacio o de [Yo](app:/me).
4. Use la barra que muestra **Grabando** para **Pausar**, **Reanudar**, **Añadir una nota** o **Detener**.

**Conviene saber**

- Una grabación dura hasta 500 pasos o 30 minutos, y se borra del dispositivo a los 30 días. Un archivo que haya exportado queda donde lo guardó. Se borra la próxima vez que se inicia la aplicación, no mientras mira la lista. Una grabación que no se puede leer queda en la lista hasta que la elimine.
- Cada paso nombra la pantalla, la acción y lo que respondió la aplicación, como **Reservado** o **Rechazado**.
- El inicio de sesión, el pago, los mensajes y otras pantallas protegidas dejan solo una marca.
- Si cambia a otra cuenta o espacio, la grabación termina.
- También se graba la página de un presupuesto, un pedido, un artículo o una factura. La grabación dice que había un presupuesto abierto, nunca cuál.

**Véase también:** [Privacidad de las grabaciones](help:user.advanced.recorder-privacy)

<!-- anchor: user.advanced.recorder-review -->
### Revise, edite y exporte una grabación

**Público:** Todos

Quiere comprobar lo que se capturó antes de compartirlo.

**Pasos**

1. En el [Asistente de tareas](app:/task-wizard), pulse una grabación en **Grabaciones**.
2. Lea los pasos. Pulse **Dejar fuera de la exportación** en cualquier paso que no desee; **Volver a incluir** lo recupera.
3. Mire **Lo que contendrá el archivo**.
4. Elija **Exportar un archivo**, **Exportar un paquete de tarea** o **Exportar como documento de Word**.

**Conviene saber**

- Dejar un paso fuera cambia solo la exportación. La grabación del dispositivo no cambia.
- Para leer un archivo de otra persona, use **Abrir un archivo de tarea** en el [Banco de trabajo de tareas](app:/task-workbench). No se sube nada y no hace falta cuenta.
- Un archivo dañado o creado por una versión más reciente se rechaza con un mensaje claro.
- **Borrar de este dispositivo** elimina la grabación; los archivos exportados no se tocan.

**Véase también:** [Cree una guía](help:user.advanced.guide-make)

<!-- anchor: user.advanced.guide-make -->
### Cree una guía a partir de una grabación

**Público:** Todos

Quiere que otras personas sigan una tarea que usted grabó.

**Pasos**

1. En el [Asistente de tareas](app:/task-wizard), pulse **Crear una guía** junto a una grabación. O elija **Añadir una guía** → **Desde una de mis grabaciones** o **Desde un archivo o paquete de tarea**.
2. Revise el borrador. Cada paso está escrito tal como lo verá el lector.
3. Póngale un nombre en **Nombre de la guía**.
4. Pulse **Añadir a mis guías**.

**Conviene saber**

- La guía se conserva en su dispositivo bajo **Guías**. Una guía se puede editar o eliminar: **Eliminar esta guía** no toca su grabación.
- Una guía admite como máximo 100 pasos. Si la grabación tiene más, la aplicación indica cuántos y usted elige los que incluye en **Elegir los pasos**. La grabación los conserva todos.
- Si algo se rechazó y usted lo repitió, la guía lo pide una sola vez.
- Un paso que reserva espera la respuesta real. No se hace nada por el lector.
- **Guardar la guía** la escribe en un archivo que puede entregar.

**Véase también:** [Edite una guía](help:user.advanced.guide-edit)

<!-- anchor: user.advanced.guide-play -->
### Siga una guía

**Público:** Todos

Quiere que le acompañen en una tarea sobre las pantallas reales.

**Pasos**

1. En el [Asistente de tareas](app:/task-wizard), pulse **Iniciar la guía** junto a una de las guías.
2. Un panel muestra Paso 1 de … y lo que hay que hacer, por ejemplo «Toque “Reservar”.» o «Rellene “…” y salga del campo.»
3. Pulse **Abrir y resaltar** para ir a la pantalla correcta y ver el control marcado.
4. Haga usted mismo el paso. La guía lo detecta y avanza. En un paso de lectura, pulse **Hecho**.

**Conviene saber**

- Use **Atrás** y **Omitir**, y abra **Todos los pasos** para ver cada uno como **Pendiente**, **Esperando**, **Hecho**, **Confirmado** u **Omitido**.
- Un paso opcional ofrece **Omitir**; cualquier otro, **Seguir sin este paso**. Puede trabajar en otro orden: un paso que la guía no vio es **No visto**, y al final se dice cuántos quedaron sin hacer.
- Un paso que reserva espera la respuesta: **Esperando el resultado…**. Si se rechaza, la guía dice qué probar; si no llegó respuesta, le pide que lo compruebe antes de volver a intentarlo.
- Un paso sobre un elemento concreto le pide que lo abra, por ejemplo «Abra el presupuesto deseado.», y su botón abre la lista. Una vez abierto, la guía permanece en él.
- Si ha escrito algo sin guardarlo, la guía pregunta antes de abrir otra página.
- **Detener la guía** la termina. No se deshace nada.
- La guía pertenece al espacio donde hizo su primer paso. En otro se pausa y nombra los dos; vuelva y pulse **Reanudar**. También se pausa cuando cambia la cuenta o se desactiva el grabador de tareas.

**Véase también:** [El menú circular](help:user.advanced.guide-circle)

<!-- anchor: user.advanced.guide-circle -->
### El menú circular

**Público:** Todos

Necesita toda la pantalla para trabajar, pero quiere tener la guía a mano. Minimícela.

**Pasos**

1. En el panel de la guía, pulse **Minimizar la guía**. Se reduce a un pequeño círculo.
2. Pulse el círculo para ver un menú: Mostrar la guía (paso … de …), **Abrir y resaltar**, un botón a la página del paso, **Hecho**, **Omitir**, **Atrás**, **Reanudar** y **Detener la guía**.
3. Elija Mostrar la guía para abrir de nuevo el panel.

**Conviene saber**

- El menú solo ofrece lo que tiene sentido ahora: **Reanudar** solo en pausa, **Hecho** solo en un paso de lectura.
- **Cerrar** en el panel lo oculta; la guía en sí se queda donde estaba.
- Abrir y resaltar le lleva a la página del paso y señala el control; el botón de página le lleva solo a la página.

**Véase también:** [Siga una guía](help:user.advanced.guide-play)

<!-- anchor: user.advanced.guide-edit -->
### Edite o repare una guía

**Público:** Todos

Una guía se lee mal, o un paso apunta a la página equivocada. Corríjalo en el borrador.

**Pasos**

1. En el [Asistente de tareas](app:/task-wizard), pulse **Editar** junto a su guía.
2. En un paso, pulse **Escribir el texto** y escriba su propio texto.
3. Bajo **Destino del paso**, elija la página a la que se refiere el paso. Pulse **Abrir y resaltar** para comprobarlo.
4. Con los botones de un paso puede subirlo o bajarlo, añadir una nota debajo, unirlo con el paso siguiente o eliminarlo. En **Si se rechaza**, escriba qué hacer entonces. **Deshacer** revierte el último cambio.
5. Active **El lector puede omitirlo** en un paso opcional.
6. Pulse **Guardar los cambios**.

**Conviene saber**

- Al salir con cambios se pregunta primero. Iniciar la guía o mostrar un paso conserva sus cambios: el [asistente de tareas](app:/task-wizard) los muestra en **Aún sin guardar**. Al cerrar la aplicación se pierden; guárdelos al terminar.
- Un paso marcado como **Una instrucción aún por escribir** necesita sus palabras. **Un paso que el grabador no puede describir** y **Haga este paso usted mismo** los hace el lector.
- Los pasos en pantallas protegidas, como el pago, piden al lector que los haga a solas.
- No puede hacer que una guía espere un resultado que su acción no tiene; esa parte es fija.
- Una guía que nombra pasos que esta versión no conoce se puede leer, pero no seguir.

**Véase también:** [Cree una guía](help:user.advanced.guide-make)

<!-- anchor: user.advanced.recorder-privacy -->
### Qué conserva una grabación

**Público:** Todos

Quiere saber exactamente qué no deja rastro.

**Pasos**

1. Abra el [Grabador de tareas](app:/task-recorder).
2. Lea **Antes de grabar**.
3. Deje desactivado **Capturar valores (para informes de problemas)** salvo que se lo pida un desarrollador.

**Conviene saber**

- Normalmente una grabación nunca conserva lo que escribe, los nombres, los importes, los mensajes, los códigos ni las contraseñas.
- Con **Capturar valores** activado, conserva también lo que escribe y elige, para que un desarrollador pueda reproducir un problema. Las contraseñas, los datos de pago, las direcciones de correo y los números de teléfono siguen sin conservarse nunca. Al exportarla se le pregunta **Esta grabación contiene valores**.
- No se sube nada: usted decide qué exportar.
- Comparta un archivo solo con las personas que deban ver lo que usted introdujo.

**Véase también:** [Grabe una tarea](help:user.advanced.recorder-record)

<!-- anchor: user.advanced.demo -->
### El espacio de demostración

**Público:** Todos

Quiere echar un vistazo antes de comprometerse. La demo es un espacio inventado, abierto a cualquiera, sin cuenta.

**Pasos**

1. En la pantalla de inicio de sesión, pulse **Explorar el espacio de demostración**.
2. Lea la breve nota y pulse **Empezar**.
3. Pulse **Ver como** en la franja superior: se despliegan los cuatro puntos de vista, **Propietario**, **Administrador/a**, **Miembro** y **La tableta del quiosco**, con el actual marcado. Elija uno para ver el mismo espacio a través de él.
4. Pulse **Reiniciar la demo** y confirme para devolverla a como empezó (lo que hizo allí se pierde), o pulse **Salir de la demo**.

**Conviene saber**

- Todo es inventado: las personas, las reservas y las facturas. Nada llega a un espacio real y nada sale de su dispositivo.
- Un banner dice **Demo** en cada pantalla.
- Al cerrar la aplicación se olvida la sesión.
- La oferta solo se muestra cuando la función **El espacio de demostración** está activada.

**Véase también:** [Modo grabación](help:user.advanced.filming)

<!-- anchor: user.advanced.filming -->
### Modo grabación

**Público:** Propietario

Debe mostrar su espacio real —en un vídeo, una imagen o una charla— sin mostrar a sus miembros.

**Pasos**

1. Abra [Funciones](app:/features) y busque **Modo grabación**.
2. Actívelo. Un banner dice **Modo grabación — personas inventadas** en cada pantalla.
3. Grabe. Cuando termine, desactívelo de nuevo.

**Conviene saber**

- Cada nombre, correo, teléfono, dirección y fotografía se convierte en una persona inventada, la misma en todas partes. El plano, las reservas y las cifras siguen siendo reales.
- Mientras está activado, los formularios de identidad se niegan a guardar, para que los datos inventados no sobrescriban los reales.
- No puede ocultar lo que alguien haya escrito, como un mensaje o la etiqueta de un puesto. Lea la pantalla antes de grabar.
- Para una imagen que no necesita ser de este espacio, use [la demo](help:user.advanced.demo).

**Véase también:** [Un interruptor de función](help:user.features.switch)

<!-- anchor: user.advanced.platforms -->
### DesKilo en sus dispositivos

**Público:** Todos

Quiere usar DesKilo allí donde trabaja. La misma cuenta y los mismos datos le siguen.

**Pasos**

1. **Android:** únase a la prueba cerrada en Google Play.
2. iPhone y iPad: únase a la beta mediante TestFlight.
3. Ordenador: una imagen de disco para macOS o un instalador para Windows desde la página de versiones; o simplemente abra la aplicación web.
4. **Navegador:** abra la dirección que publica su espacio. No hay nada que instalar.

**Conviene saber**

- Un puesto reservado en un teléfono aparece en una pestaña del navegador un momento después.
- La imagen de disco para macOS de la página de versiones está firmada y notarizada por Apple; ábrala con normalidad.
- El instalador de Windows no está firmado: Windows SmartScreen avisa de un editor desconocido; elija Más información y luego Ejecutar de todas formas.
- La lectura de una etiqueta de silla funciona en navegadores Chromium en Android (hacen falta HTTPS y un toque); las aplicaciones de Android y de iPhone leen las etiquetas directamente.
- Una compilación sin servicios de Google y sin notificaciones push en la nube está preparada para F-Droid; si ya puede instalarse desde F-Droid lo indica la [página de estado de F-Droid](https://github.com/fdittgen-png/deskilo/blob/master/docs/guides/fdroid.md#status). En ella, las notificaciones son locales y la bandeja de entrada es la fuente de verdad.
- Las actualizaciones llegan por el canal desde el que instaló: Google Play, TestFlight, la página de versiones o recargando la aplicación web.

**Véase también:** [Su credencial](help:user.profile.settings.badge)

<!-- anchor: user.advanced.support -->
### Detalles de soporte

**Público:** Todos

Se pone en contacto con soporte y quiere enviar lo que les ayuda, sin exponer nada privado.

<p><img src="images/user-advanced-support.es.jpg" width="280"></p>

**Pasos**

1. Abra [Ayuda](app:/help) y pulse el icono de soporte (**Detalles de soporte**).
2. Elija **Última hora** o **Últimas 24 horas**.
3. Pulse **Preparar vista previa** y lea lo que contiene: Vista previa: … bytes.
4. Pulse **Guardar** y envíe el archivo.

**Conviene saber**

- Solo se incluyen recuentos de eventos acotados y comprobaciones conocidas. Se excluyen las identidades, las direcciones de servidor, las credenciales, los registros de negocio y los logs en bruto.
- Un archivo compartido no se puede revocar.
- Si el contexto ha cambiado, la pantalla le pide preparar una nueva vista previa.
- Un operador puede ejecutar `doctor --support-json` para la parte del servidor.

**Véase también:** [Cuando algo no funciona](help:user.advanced.troubleshooting)

<!-- anchor: user.advanced.troubleshooting -->
### Cuando algo no funciona

**Público:** Todos

Algo parece ir mal. Pruebe esto, por orden.

**Pasos**

1. Busque un mensaje en la pantalla; la mayoría dice qué hacer. «Algo salió mal. Inténtalo de nuevo.» merece un reintento.
2. Compruebe que está en la cara que cree: **Abrir** o **Abrir el negocio de prueba** en [Mis lugares](app:/me/spaces).
3. Compruebe [Funciones](app:/features): una función que falta en el menú suele ser una función desactivada. Solo un propietario puede cambiarla.
4. Compruebe el servidor en [Su propio servidor](help:user.backend.server): **Este dispositivo usa** lo nombra.
5. Prepare los [Detalles de soporte](help:user.advanced.support) y envíelos.

**Conviene saber**

- Lo que ve depende de su rol: una pantalla ausente puede ser un permiso. Pregunte a su propietario.
- Los administradores pueden activar el **Modo desarrollador** bajo **Avanzado** en [Ajustes](app:/settings). Añade una pantalla de [Desarrollador](app:/developer) donde **Exportar registro** y **Vaciar registro** ayudan a soporte. Se aplica a todos los miembros del espacio.
- También puede informar de un error desde la sección Acerca de de la aplicación: **Informar de un error / sugerir una función**.
- Una guía atascada en **Esperando el resultado…** significa que no llegó respuesta: compruebe el resultado antes de volver a intentarlo.

**Véase también:** [Detalles de soporte](help:user.advanced.support)

<!-- anchor: user.advanced.glossary -->
### Las palabras de la aplicación

**Público:** Todos

Las palabras que más se encuentra y qué significan aquí.

| Palabra | Qué significa |
|---|---|
| **Espacio de trabajo** (también llamado espacio) | Un lugar gestionado por una comunidad: su plano, sus miembros, sus reglas y su dinero. Puede pertenecer a varios. |
| **Yo** | Su propia cuenta: perfil, mensajes, espacios y ajustes, en todos sus espacios. |
| **Plano** | O bien el plano de planta desde el que reserva, o bien un plan de membresía; véase **Miembros y planes**. |
| **Planta** | Un piso o zona del plano. Una planta se puede reservar entera cuando la función está activada. |
| **Mesa** | Un puesto reservable. Las oficinas y las salas agrupan mesas. |
| **Media jornada** | La unidad en la que se cuentan las reservas y las suscripciones. |
| **Validación** | Una regla que dice que una acción necesita una o más confirmaciones antes de contar. |
| **Eventos** | El flujo de lo ocurrido, con las decisiones que le esperan arriba. |
| **Quiosco** | Una tableta compartida en la puerta donde las personas registran su entrada con una credencial. |
| **Función** | Una funcionalidad que el propietario activa o desactiva para todo el espacio. |
| **Rol** | Lo que una persona puede hacer en un espacio. Los permisos se definen por rol. |
| **Entorno** | La cara de prueba o la real de un espacio. |
| **Gemelo** | La otra cara de una pareja. |
| **Despliegue** | Trasladar la configuración de una cara de una pareja a la otra. |
| **Asistente** | Una herramienta de IA conectada a su cuenta, que actúa solo como usted permita. |
| **Operador** | La persona que gestiona la instalación con la que habla la aplicación. |

**Conviene saber**

- Los propietarios pueden cambiar las palabras que usa un espacio en **Vocabulario**; la aplicación muestra entonces las del propio espacio.

**Véase también:** [Vocabulario](help:user.workspace.settings.wording)

<!-- anchor: user.advanced.accessibility -->
### Accesibilidad y teclado

**Público:** Todos

Quiere que la aplicación se adapte a su forma de trabajar.

**Pasos**

1. Elija un aspecto en [Ajustes](app:/settings): **Tema**, **Idioma**, **Números y fechas**.
2. Para pantallas más tranquilas, active el ajuste de movimiento reducido de su dispositivo.
3. En un ordenador, pulse Escape en un asistente para retroceder.

**Conviene saber**

- El ajuste de movimiento reducido del dispositivo siempre prevalece sobre la función **Animaciones de la interfaz**; un propietario también puede desactivar esa función.
- Salir de un asistente con cambios sin guardar pregunta antes: **Seguir editando** o **Descartar**.
- Los controles llevan etiquetas de texto, de modo que un lector de pantalla los anuncia.
- En la web y en un ordenador, una ventana ancha muestra el menú junto al contenido.

**Véase también:** [Tema](help:user.profile.settings.theme) · [Idioma de la aplicación](help:user.profile.settings.language)

<!-- anchor: user.advanced.help -->
### Dónde obtener más ayuda

**Público:** Todos

Se ha atascado en un campo o en una pantalla.

**Pasos**

1. Pulse el **?** junto a un campo: la guía se abre en ese campo.
2. Abra [Ayuda](app:/help) para toda la guía; **Índice** salta a un capítulo.
3. Los consejos de una pantalla se pueden descartar con **Ocultar consejo**; **Consejo siguiente** y **Consejo anterior** los recorren, y **Más información** abre la guía.
4. Para volver a ver los consejos descartados, use **Volver a mostrar los consejos de ayuda** en sus ajustes.

**Conviene saber**

- La guía funciona sin conexión, en su idioma.
- Su administrador puede responder preguntas sobre su espacio; los Detalles de soporte ayudan cuando se trata de la aplicación.

**Véase también:** [Restaurar los consejos](help:user.profile.settings.restore-hints) · [Detalles de soporte](help:user.advanced.support)
