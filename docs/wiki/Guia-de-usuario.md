# Guía de usuario

**DesKilo — tu espacio, en común.** *Otros idiomas: [English](User-Guide) · [Français](Guide-utilisateur) · [Deutsch](Benutzerhandbuch) · [Italiano](Guida-utente).*

<!-- anchor: user.guide.about -->
## Empresas independientes, personas conectadas

DesKilo es un ERP configurable para autónomos, tiendas de alimentación, comercios, estudios de yoga y fitness, escuelas de idiomas, coworking, alquileres, aparcamientos y pequeñas organizaciones con sedes en distintos países. Un espacio de trabajo representa una empresa, con sedes y recursos opcionales. El espacio personal Me conecta actividades entre empresas sin fusionar sus datos ni permisos. Según la configuración, las empresas gestionan clases, reservas, compras, existencias, ventas en caja y finanzas.

- **Saber dónde sentarse.** Un plano vivo del espacio, reservas por medias jornadas o por horas, entrada y salida, un calendario compartido.
- **Saber lo que se debe.** Una cuenta honesta por miembro: cuota, días extra, gastos comunes, pagos, extractos y facturas — las mismas cifras para el miembro y para quien dirige el espacio.
- **Hacerlo a su manera.** Roles, aprobaciones, horarios, precios, vocabulario y colores los decide usted, en unas pocas pantallas, sin una plataforma de propietario de por medio.
- **Formar parte de una red.** Una sola cuenta personal le acompaña a todos los espacios a los que se une; los espacios que quieren ser encontrados publican una página, y las personas pueden escribirse en privado.

DesKilo es software libre (AGPL-3.0). Funciona en teléfono, tableta, ordenador y navegador, habla español, inglés, francés, alemán e italiano, y mantiene portables los datos de su comunidad: use el servicio alojado o ponga en marcha usted mismo el servidor.

<!-- anchor: user.guide.start-your-own -->
## Cree su propio espacio

No necesita un edificio, un plan de negocio ni un equipo informático para empezar. Unas mesas en una trastienda, la sala de reuniones de una asociación, dos plantas sobre un café: donde la gente se reúne para trabajar, DesKilo le da un plano que reservar, reglas que acuerdan entre todos y una cuenta que nadie tiene que llevar en una hoja de cálculo.

En unos veinte minutos puede tener un espacio al que la gente pueda unirse: un nombre, un plano, horarios y alguien que diga que sí. El dinero, las facturas, un quiosco en la puerta y un aspecto propio llegarán después — cuando los quiera, en el orden que le convenga. Pruebe primero todo en el espacio de demostración, que no es de nadie y no cuesta nada, y siga luego la [Guía de puesta en marcha](Guia-de-puesta-en-marcha#cómo-usar-esta-guía) desde el primer paso hasta la primera reserva.

> **Consejo** Abra la demo, cambie entre la propietaria, un administrador y un miembro, y reserve un puesto. Diez minutos ahí le dirán más que cualquier descripción.

<!-- anchor: user.guide.join -->
## Únase al proyecto

DesKilo se construye a la vista de todos, por una pequeña comunidad, y hay sitio para usted:

- **Pruébelo y cuéntenos.** Instale la aplicación (la web no necesita nada; la prueba cerrada de Android y la beta de iPhone en TestFlight están abiertas a probadores) y díganos qué le sorprende.
- **Comparta lo que sabe.** Llevar un espacio de coworking enseña cosas que ningún desarrollador sabe. Cuéntenos qué necesita su comunidad y qué se le puso por delante.
- **Traduzca y mejore las guías.** Esta guía y la Guía de puesta en marcha son archivos de texto en cinco idiomas, con capturas que un solo comando vuelve a hacer; una corrección es un cambio pequeño.
- **Construya.** El código, la hoja de ruta y las incidencias abiertas son públicos, con las convenciones que necesita quien se incorpora.
- **Aloje.** Ponga en marcha su propio servidor para su comunidad, o pida usar el despliegue de referencia.

[El proyecto en GitHub](https://github.com/fdittgen-png/deskilo) · [Abrir la aplicación web](https://fdittgen-png.github.io/deskilo/) · [Prueba cerrada de Android](https://play.google.com/apps/testing/de.deskilo.app) · [Beta de iPhone](https://testflight.apple.com/join/RgFX9zBe)

<!-- anchor: user.guide.how-to-read -->
## Cómo usar esta guía

**Público:** Todos

Cada sección responde a una pregunta — *«¿cómo hago…?»* — y empieza por las personas a las que va dirigida, para que pueda saltarse lo que no le concierne. Las capturas proceden del espacio de demostración, *Atelier du Marché*, cuyas personas y cifras son inventadas.

*Elija su camino*

| Usted es… | Empiece aquí |
|---|---|
| Nuevo en DesKilo | [Primeros pasos](#primeros-pasos) |
| Un miembro que reserva puestos | [Reservar](#reservar) · [Dinero](#finanzas) |
| Un administrador | [Colaborar](#colaborar-miembros-solicitudes-mensajes-y-la-red-más-amplia) · [Miembros y planes](#miembros-planes-y-facturación) |
| Un propietario que configura su espacio | [Su espacio](#su-espacio-configurado-por-usted-ajustes-del-espacio) · [Facturación](#miembros-planes-y-facturación) · [Impuestos y facturas](#impuestos-facturación-y-contabilidad) |
| Quien gestiona una instalación | [Avanzado](#avanzado) |

**Conviene saber**

- En la aplicación, cada `?` junto a un campo abre esta guía en ese campo.
- La línea «Público» indica el grupo más reducido al que va dirigida: *Miembro*, *Administrador/a*, *Propietario*, *Copropietario*, *Administrador/a de facturación* u *Operador/a*. Lo que ve en la aplicación depende de su rol y de las funciones que active su propietario.
- El texto azul es un enlace: a otra sección o a la propia pantalla.

<!-- anchor: user.start.overview -->
## Primeros pasos

DesKilo es el lugar donde una comunidad que comparte un espacio de trabajo reserva sus puestos, gestiona sus membresías y salda lo que se debe. Este capítulo le lleva desde el primer arranque hasta un espacio en el que ya puede trabajar.

En este capítulo:
- [Qué es DesKilo y quién hace qué](#qué-es-deskilo-y-quién-hace-qué)
- [Crear una cuenta o iniciar sesión](#crear-una-cuenta-o-iniciar-sesión)
- [Restablecer una contraseña olvidada](#restablecer-una-contraseña-olvidada)
- [Explorar el espacio de demostración](#explorar-el-espacio-de-demostración)
- [Unirse a un espacio](#unirse-a-un-espacio)
- [Crear un espacio](#crear-un-espacio)
- [Buscar un espacio](#buscar-un-espacio)
- [Yo: su día y sus lugares](#yo-su-día-y-sus-lugares)
- [Mantener sus lugares en orden](#mantener-sus-lugares-en-orden)
- [Perfiles: una cuenta, varios espacios](#perfiles-una-cuenta-varios-espacios)
- [Orientarse en la app](#orientarse-en-la-app)
- [La tarjeta Primeros pasos y los consejos](#la-tarjeta-primeros-pasos-y-los-consejos)
- [Configurar un negocio con la guía de configuración de la aplicación](#configurar-un-negocio-con-la-guía-de-configuración-de-la-aplicación)

<!-- anchor: user.start.what-is -->
### Qué es DesKilo y quién hace qué

**Público:** Todos

Usted quiere saber para qué sirve la app y qué puede hacer en ella. DesKilo responde a tres preguntas cotidianas de un espacio compartido: dónde puedo trabajar, qué debo y quién tiene que aprobar esto. Alrededor de los espacios está **Yo**, su propia cuenta, que le acompaña a cada espacio al que pertenece.

[Simulación en inglés](https://deskilo-studio-network.lively-yak-9409.chatgpt.site/?guide=es-overview) · Explora Willow Yoga. Selecciona a Sam para ver su calendario personal y después Willow Yoga para ver qué gestiona el estudio.

<p><img src="images/user-roles-matrix.es.b8fa17aa9.jpg" width="280"></p>

Dentro de un espacio, lo que puede hacer depende de su rol. Los roles se suman: todos son miembros y los demás roles se añaden encima.

| Rol | Para qué sirve |
|---|---|
| Miembro | Reservar puestos, entrar y salir, escribir mensajes y seguir su propio dinero. |
| Administrador/a | Todo lo que hace un miembro, además de actuar por otros miembros y aprobar solicitudes, en la medida en que el propietario lo haya permitido. |
| Propietario | Todo: el plano, los precios, los roles y los ajustes del espacio. Un espacio conserva siempre al menos un propietario. |
| Copropietario | Un copropietario activo tiene ya los permisos del propietario. Un sucesor, el tipo pasivo, toma el relevo cuando el propietario se va o le promueve. |
| Dispositivo quiosco | Una tableta en la pared que muestra el plano. Los miembros actúan en ella con su credencial. |

**Pasos**

1. Abra [Ajustes](https://fdittgen-png.github.io/deskilo/#/settings), que se llama **Mi cuenta** cuando usted no administra nada.
2. Elija **Lo que puede hacer aquí**.
3. Lea qué rol le da cada capacidad. Un miembro ve **Como todos los miembros**; un administrador ve además **Del rol Administrador/a**.

**Conviene saber**

- El propietario decide en la matriz de roles lo que pueden hacer los administradores y los demás roles, así que dos espacios pueden ser distintos.
- Un espacio puede tener otros roles además de estos, por ejemplo uno para la facturación. Aparecen en la misma lista.
- No existe ninguna invitación que convierta a alguien en propietario: solo un propietario existente concede la propiedad.

**Véase también:** [La matriz de roles](#la-matriz-de-roles) · [Unirse a un espacio](#unirse-a-un-espacio)

<!-- anchor: user.start.paths -->
### Tres recorridos por esta guía

**Público:** Todos

No necesita leerlo todo primero. Elija el recorrido que corresponde a lo que quiere hacer ahora: cada paso es una sección de esta guía, en el orden en que la necesita.

| Recorrido | Pasos, en orden | Terminado cuando |
|---|---|---|
| Primera vez como miembro | [Crear una cuenta o iniciar sesión](#crear-una-cuenta-o-iniciar-sesión) → [Unirse a un espacio](#unirse-a-un-espacio) → [Reservar una plaza](#reservar-una-plaza) → [Consulte su extracto](#consulte-su-extracto) → [Registrar la llegada y la salida](#registrar-la-llegada-y-la-salida) | Ha reservado, sabe lo que cuesta y ha registrado su entrada y su salida. |
| Poner un espacio en servicio | [Unos pocos lugares compartidos](Guia-de-puesta-en-marcha#unos-pocos-lugares-compartidos) → [Dibujar salas, mesas y asientos](#dibujar-salas-mesas-y-asientos) → [Horario de trabajo](#horario-de-trabajo) → [Límites de reserva](#límites-de-reserva) → [Invite a un miembro](#invite-a-un-miembro) → [La pestaña Calendario](#la-pestaña-calendario) | Un miembro al que invitó ha reservado y usted ve la reserva. |
| El primer cierre de mes | [La facturación de un vistazo](#la-facturación-de-un-vistazo) → [Lo que emite la aplicación y lo que queda en manos de su gestor](#lo-que-emite-la-aplicación-y-lo-que-queda-en-manos-de-su-gestor) → [El asistente de cierre mensual](#el-asistente-de-cierre-mensual) → [Reclamar y saldar facturas abiertas](#seguir-una-factura) → [Exportaciones contables](#exportaciones-contables) | El mes está facturado dentro de lo que admite la aplicación, los pagos están conciliados y el archivo está en manos de su gestor. |

**Conviene saber**

- Un espacio pequeño solo necesita los dos primeros recorridos. La facturación, el IVA y las funciones avanzadas pueden esperar a que el espacio las necesite, y desactivar una función no borra nada.
- La guía de puesta en marcha explica el porqué y el orden para un espacio nuevo; esta guía explica los gestos.

**Véase también:** [Qué es DesKilo y quién hace qué](#qué-es-deskilo-y-quién-hace-qué) · [El orden para activar las cosas](Guia-de-puesta-en-marcha#el-orden-para-activar-las-cosas)

<!-- anchor: user.start.account -->
### Crear una cuenta o iniciar sesión

**Público:** Todos

Usted quiere entrar, ya sea la primera vez o la centésima. Una sola cuenta sirve en todos los espacios a los que se una en el mismo servidor.

<p><img src="images/user-start-account.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. Abra la app. La pantalla de inicio de sesión le pide su **Correo electrónico** y su **Contraseña**.
2. Para iniciar sesión, toque **Iniciar sesión**.
3. Para crear una cuenta nueva, toque **¿Es nuevo aquí? Cree una cuenta**, añada un **Nombre visible** y toque **Crear cuenta**. La contraseña debe tener al menos 8 caracteres.
4. Si el servidor lo ofrece, toque **Google**, debajo de **o continuar con**.
5. Algunos servidores le piden confirmar antes su dirección. La pantalla **Revise su correo** indica que se ha enviado un enlace: ábralo en este dispositivo. Si no llega nada, mire en la carpeta de correo no deseado o toque **Volver a enviar el correo**.

<p><img src="images/user-start-account--create.es.b8fa17aa9.jpg" width="280"></p>

**Conviene saber**

- El botón del ojo junto a la contraseña muestra u oculta lo que escribe.
- La primera vez que inicie sesión, se le pedirá que lea y acepte las condiciones de privacidad antes de que se abra nada más.
- Una cuenta nueva sin espacio llega a [Yo](https://fdittgen-png.github.io/deskilo/#/me), donde puede buscar, unirse a un espacio o crear uno.
- **Unirse con invitación** en la pantalla de inicio de sesión recuerda el motivo de su visita: usted crea su cuenta y después pega su invitación.

**Véase también:** [Restablecer una contraseña olvidada](#restablecer-una-contraseña-olvidada) · [Unirse a un espacio](#unirse-a-un-espacio) · [Tus datos, tus derechos](#tus-datos-tus-derechos)

<!-- anchor: user.start.identity -->
### Su cuenta, sus espacios y su servidor

**Público:** Todos

Quiere saber qué le acompaña de un espacio a otro y por qué la aplicación a veces le pide que vuelva a iniciar sesión. Esta guía usa cuatro palabras, siempre en el mismo sentido:

| Palabra | La pregunta que responde | Qué es |
|---|---|---|
| Cuenta | ¿Quién soy? | Su correo, su contraseña, su nombre y sus ajustes personales. Reside en un servidor. |
| Membresía | ¿Qué puedo hacer en este espacio? | Su rol, su plan, sus reservas y su dinero en un espacio. Cada espacio fija sus propias reglas. |
| Servidor | ¿Dónde se guarda este espacio? | La instalación que almacena el espacio: el servidor de referencia compartido, o uno que una organización gestiona por su cuenta. |
| Sesión | ¿He iniciado sesión aquí? | Su inicio de sesión en este dispositivo, en un solo servidor a la vez. |

**Conviene saber**

- Una cuenta cubre todos los espacios del mismo servidor: unirse a otro espacio allí añade una membresía, no una cuenta.
- Un espacio guardado en otro servidor necesita una cuenta en ese servidor. Abrirlo cambia de servidor y le pide que inicie sesión allí; su cuenta en el primer servidor queda como está.
- Cambiar de servidor cierra su sesión, porque su cuenta reside en el servidor que deja.

**Véase también:** [Crear una cuenta o iniciar sesión](#crear-una-cuenta-o-iniciar-sesión) · [Yo: su día y sus lugares](#yo-su-día-y-sus-lugares) · [Su propio servidor](#su-propio-servidor)

<!-- anchor: user.start.forgot-password -->
### Restablecer una contraseña olvidada

**Público:** Todos

Usted no recuerda su contraseña. Recibe por correo un código de un solo uso y lo utiliza para establecer una nueva. No hay ningún enlace que pulsar, de modo que funciona incluso donde los enlaces no abren la app.

<p><img src="images/user-start-forgot-password.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. En la pantalla de inicio de sesión, toque **¿Ha olvidado la contraseña?**.
2. Escriba su **Correo electrónico** y toque **Enviar código**.
3. Abra el correo y copie el código.
4. Escríbalo en **Código del correo**, elija una **Nueva contraseña** y toque **Establecer nueva contraseña**.

**Conviene saber**

- El mensaje **Contraseña actualizada — ha iniciado sesión.** confirma que todo ha ido bien; no tiene que volver a iniciar sesión.
- Un código no válido o caducado se rechaza: pida uno nuevo.
- Si el código se acepta pero la contraseña no se guarda, toque **Volver a guardar la nueva contraseña**.

**Véase también:** [Crear una cuenta o iniciar sesión](#crear-una-cuenta-o-iniciar-sesión)

<!-- anchor: user.start.demo -->
### Explorar el espacio de demostración

**Público:** Todos

Usted quiere echar un vistazo antes de comprometerse a nada. La demo es un espacio inventado, Atelier du Marché: las personas, las reservas y las facturas son ficticias, nada de lo que haga llega a un espacio real y no hace falta ninguna cuenta.

<p><img src="images/user-start-demo.es.bee5c9eb1.jpg" width="280"></p>

**Pasos**

1. En la pantalla de inicio de sesión, toque **Explorar el espacio de demostración**.
2. Lea la nota y toque **Empezar**.
3. Toque **Ver como** en la franja superior para elegir desde qué papel mira: **Propietario**, **Administrador/a**, **Miembro** o **La tableta del quiosco**, la tableta de pared donde los miembros registran su llegada. Los cuatro se despliegan en la franja, con el actual marcado.
4. Toque **Reiniciar la demo** y confirme para dejarlo todo como estaba al principio: lo que hizo allí se pierde.
5. Toque **Salir de la demo** cuando termine.

<p><img src="images/user-start-demo--bar.es.bee5c9eb1.jpg" width="280"></p>

**Conviene saber**

- La franja lleva la marca **Demo** y permanece encima de todas las pantallas, de modo que no se puede confundir con un espacio real.
- Ver la misma pantalla como propietario, como administrador y como miembro es la forma más rápida de aprender lo que puede hacer cada rol.
- La demo se queda en este dispositivo. Salir de ella no crea ninguna cuenta.
- **Descubrir** en Yo muestra el espacio de demostración, sus dos vecinos inventados Le Quai Numérique y La Fabrique des Halles, y los demás lugares de la demo. Lea una página y sus **Planes y precios**, pida unirse o escriba a los anfitriones con **Enviar un mensaje**: responde la demo y nadie real recibe nada. Como propietario o administrador, **Mensajes** contiene la solicitud de visita de una desconocida para contestar.

**Véase también:** [Qué es DesKilo y quién hace qué](#qué-es-deskilo-y-quién-hace-qué) · [Crear una cuenta o iniciar sesión](#crear-una-cuenta-o-iniciar-sesión)

<!-- anchor: user.start.join -->
### Unirse a un espacio

**Público:** Todos

Le han dado un identificador de espacio, un código QR o un mensaje de invitación, y quiere entrar. Usted solicita unirse como miembro y un administrador le da acceso.

<p><img src="images/user-start-join.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. Inicie sesión, abra [Mis lugares](https://fdittgen-png.github.io/deskilo/#/me/spaces) y elija **Unirse con un código**. Con una cuenta nueva, encontrará **Tengo un código de invitación** en la primera página. Desde la pantalla de inicio de sesión, **Unirse con invitación** le lleva allí en cuanto tenga una cuenta.
2. En **Bienvenido a DesKilo**, deje seleccionado **Unirse a un espacio**.
3. Escriba el identificador del espacio en **Código de invitación**, o pegue el mensaje de invitación completo: el identificador se encuentra solo. **Pegar** lo lee del portapapeles y **Escanear código QR** abre la cámara ante un código impreso.
4. Toque **Revisar invitación**. La tarjeta **Revise antes de unirse** indica el espacio, su servidor, el rol que se ofrece y si un administrador debe aprobar.
5. Toque **Unirse al espacio**.

**Conviene saber**

- Hasta que un administrador lo apruebe, verá **Membresía del espacio pendiente de aprobación**. **Comprobar de nuevo** lo actualiza, y sus demás espacios y su cuenta siguen disponibles.
- Usted se une exactamente con el rol que lleva la invitación. El identificador del espacio siempre une como miembro; un código personal de administrador une una sola vez, como administrador.
- Un código caducado o sustituido se explica en pantalla: pida uno vigente a quien se lo envió.
- En un navegador la cámara no puede escanear: escriba el identificador o pegue el mensaje.
- Si la tarjeta indica otro servidor, **Usar este servidor** cambia este dispositivo a ese servidor.

**Véase también:** [El ID del espacio](#el-id-del-espacio) · [Yo: su día y sus lugares](#yo-su-día-y-sus-lugares)

<!-- anchor: user.start.create -->
### Crear un espacio

**Público:** Todos

Usted lleva un pequeño negocio o dirige una comunidad y quiere un espacio propio. Se convierte en su propietario de inmediato. La aplicación pregunta una cosa por pantalla: el nombre, el lugar, a qué se dedica, cómo trabaja, su plano si se reservan plazas con usted, y lo muestra todo una última vez antes de crear nada.

<p><img src="images/user-start-create.es.b03cfc0ae.jpg" width="280"></p>

**Pasos**

1. Abra [Crear un espacio](https://fdittgen-png.github.io/deskilo/#/onboarding), o elija **Crear un negocio** en el menú de los tres puntos de [Mis lugares](https://fdittgen-png.github.io/deskilo/#/me/spaces).
2. Responda a cada pantalla y toque **Siguiente**. Las partes de abajo dicen qué pregunta cada una; **Atrás** conserva lo que ha introducido.
3. En la última pantalla, lea lo que se va a crear y toque **Crear espacio**.

**Conviene saber**

- El selector empieza en **Un espacio de prueba**, que es seguro para probar: todas las pantallas y documentos lo indican y no hay facturación real. Uno real emite facturas que se deben.
- El par le da dos espacios con el mismo nombre, uno para probar y otro real. Usted es propietario de ambos.
- Si la respuesta se pierde por el camino, la app conserva sus datos y ofrece **Reintentar tal cual**, de modo que nunca crea el espacio dos veces.
- El nuevo espacio se abre en cuanto existe. Su configuración se explica en los capítulos para propietarios.
- Un servidor puede estar lleno o cerrado a nuevas empresas. El primer paso se lo dice entonces: pregunte al operador del servidor o conecte otro servidor.

**Véase también:** [Configurar un negocio con la guía de configuración de la aplicación](#configurar-un-negocio-con-la-guía-de-configuración-de-la-aplicación) · [El ID del espacio](#el-id-del-espacio)

<!-- anchor: user.start.create.name -->
#### Nombre

Escriba el **Nombre del espacio**. **Usar los ajustes propuestos** conserva el país, la moneda y la zona horaria que propone la aplicación y lleva directamente a **¿A qué se dedica?**: eso solo puede responderlo usted.

<!-- anchor: user.start.create.where -->
#### Dónde

Elija el **País**; la **Moneda** y la **Zona horaria** lo siguen, y usted puede cambiarlas. En **Qué crear**, elija **Un espacio de prueba**, **Un espacio real** o **Un par vinculado de prueba y real**.

<p><img src="images/user-start-create--where.es.b03cfc0ae.jpg" width="280"></p>

<!-- anchor: user.start.create.kind -->
#### ¿A qué se dedica?

Elija la actividad que mejor le describe. Una tienda indica también de qué tipo es. Si hace más de una cosa, abra **También hacemos …** y marque las demás: cada una trae sus propias preguntas.

<p><img src="images/user-start-kind.es.b03cfc0ae.jpg" width="280"></p>

<!-- anchor: user.start.create.work -->
#### ¿Cómo trabaja?

Las preguntas vienen rellenadas con lo habitual para su actividad. Cambie lo que sea diferente. La tabla dice qué se pregunta a cada actividad; **Cobra IVA** se pregunta a todas, en un país que tiene IVA.

<p><img src="images/user-start-work.es.b03cfc0ae.jpg" width="280"></p>

| Actividad | Qué se le pregunta, además del IVA |
|---|---|
| Espacio de coworking | Ofrece clases o citas · Emite facturas · Los miembros le deben dinero (alquiler, bonos, extras) · Vende en el mostrador |
| Estudio | Se reservan plazas con usted · Emite facturas · Los miembros le deben dinero (alquiler, bonos, extras) · Vende en el mostrador |
| Consulta | Nada más |
| Salón | Emite facturas · Vende en el mostrador · Tiene mercancía en existencias |
| Profesional independiente | Ofrece clases o citas · Hace presupuestos · Recibe pedidos · Lleva proyectos para clientes |
| Tienda | Emite facturas · Vende en el mostrador · Hace presupuestos · Recibe pedidos · Tiene mercancía en existencias |
| Empresa de servicios | Ofrece clases o citas · Hace presupuestos · Recibe pedidos · Lleva proyectos para clientes · Tiene mercancía en existencias |
| Asociación | Ofrece clases o citas · Emite facturas · Los miembros le deben dinero (alquiler, bonos, extras) · Vende en el mostrador |

**Vende en el mostrador** solo se pregunta en un país cuyas normas de caja conoce la aplicación. Cuando no queda nada que preguntar, esta pantalla no aparece.

Si responde que sí a **Cobra IVA**, el tipo habitual de su país pasa a ser el suyo. Si responde que no, empieza como pequeña empresa por debajo del límite de su país, una asociación como fuera del IVA, y sus facturas imprimen la frase de ese motivo. El paso **Identidad legal** de la [guía de configuración](#configurar-un-negocio-con-la-guía-de-configuración-de-la-aplicación) le muestra la frase antes de la primera factura y le permite dar otro motivo.

<!-- anchor: user.start.create.plan -->
#### Su plano

Esta pantalla solo aparece donde se reservan plazas: en un espacio de coworking y en un negocio que responde que sí a **Se reservan plazas con usted**. Cada plano es una imagen. **Plano vacío** va primero y es el que está elegido; toque otro plano para partir de él. **Ver el contenido** muestra lo que trae un plano.

<p><img src="images/user-start-plan.es.b03cfc0ae.jpg" width="280"></p>

<!-- anchor: user.start.create.confirm -->
#### Confirmar

Lea el nombre, el lugar, la actividad, su respuesta sobre el IVA, el plano y las listas **Se activa** y **Sigue desactivado**. **Cambiar**, junto al nombre, el lugar o la actividad, le lleva de vuelta a esa pantalla, y **Siguiente** le trae de nuevo aquí. No se crea nada hasta que toque **Crear espacio**.

<p><img src="images/user-start-confirm.es.b03cfc0ae.jpg" width="280"></p>

<!-- anchor: user.start.find -->
### Buscar un espacio

**Público:** Todos

Usted no tiene ningún código pero quisiera encontrar un lugar cercano. Los negocios que publican una página aparecen en un directorio público.

<p><img src="images/user-start-find.es.bee5c9eb1.jpg" width="280"></p>

**Pasos**

1. Toque **Buscar un lugar** en la pantalla de inicio de sesión, o abra [Descubrir](https://fdittgen-png.github.io/deskilo/#/me/discover) en Yo.
2. Escriba una ciudad, un servicio o un nombre en el campo de búsqueda de arriba.
3. Elija un tipo de negocio en la línea de debajo, o deje **Todos los tipos**. Al final de la línea de encima, **Guardados** muestra solo los lugares que ha guardado, y **Filtros** acota por instalaciones y accesibilidad.
4. Alterne entre **Lista** y **Mapa**.
5. Toque un lugar para leer su página pública. En una pantalla ancha se abre junto a la lista. Las acciones disponibles dependen de lo que admita el negocio; **Pedir unirme** solicita la adhesión y **Entrar** abre un negocio al que ya pertenece.

Un lugar muestra su imagen, su ubicación y su tipo de negocio. Su página agrupa los datos publicados: el resumen, los equipamientos, la accesibilidad, los horarios habituales, la información adicional y las opciones de contacto. **No publicado** significa desconocido: no indica que falte un equipamiento ni que el lugar sea inaccesible. Los horarios usan la zona horaria del negocio y no garantizan disponibilidad actual. Si falla la actualización, un aviso identifica los datos conservados y **Reintentar** consulta de nuevo la misma fuente.

**Filtros** acota Descubrir según lo que publican los negocios: instalaciones y accesibilidad, junto con el tipo de negocio y las palabras escritas. Elija los datos que necesita; un negocio solo aparece si los publica todos. Un negocio que no publica nada sobre un dato no aparece para él, porque lo no publicado es desconocido. Si un directorio no puede filtrar por estos datos, un aviso dice que no se le ha preguntado: sus negocios faltan en el resultado, no están ausentes de él. Su búsqueda, sus filtros y su selección se conservan al abrir una página y volver, o al pasar a otra página de Yo y regresar.

**Conviene saber**

- Solo se muestran los negocios que han decidido ser visibles. En la demo, el mapa muestra el espacio de demostración y dos vecinos inventados; sus páginas, una solicitud para unirse y un mensaje a sus anfitriones se quedan dentro de la demo.
- Puede mirar sin una cuenta; para unirse hace falta una.

**Véase también:** [Unirse a un espacio](#unirse-a-un-espacio)

<!-- anchor: user.me.home -->
### Yo: su día y sus lugares

**Público:** Todos

Usted quiere ver en un solo sitio qué viene después, qué le espera y qué debe, en todos los negocios a los que pertenece. **Yo** es solo suyo. Nunca adopta el aspecto de un negocio; cada negocio conserva el mismo color en todas las páginas de Yo.

<p><img src="images/user-me-home.es.bee5c9eb1.jpg" width="280"></p>

**Pasos**

1. Abra [Yo](https://fdittgen-png.github.io/deskilo/#/me). Empieza en **Hoy**. **A continuación** muestra la reserva o la clase que viene primero, con el color del negocio, y debajo las clases en las que está en lista de espera.
2. Lea **Le espera**: las facturas por pagar, las solicitudes pendientes y los mensajes sin leer, cada uno con el botón que lo resuelve. **Dinero** suma lo que tiene que pagar, con un total por moneda; **Mis finanzas** lo detalla. Toque el ojo para mostrar las sumas; se ocultan de nuevo en cuanto sale de la aplicación.
3. Abra [Mis lugares](https://fdittgen-png.github.io/deskilo/#/me/spaces) para entrar en un negocio. Toque **Abrir**, o **Abrir el negocio de prueba** para practicar en su lado de prueba. La pantalla se llena con el color, el motivo y el logotipo del negocio, y después el negocio se abre. La búsqueda reduce sus lugares por el nombre y dice cuántos muestra; si no encuentra ninguno, **Buscar en Descubrir** pregunta allí por las mismas palabras.
4. Para añadir un lugar, elija **Unirse con un código** arriba, o **Crear un negocio** en el menú de los tres puntos.

<p><img src="images/user-me-home--card.es.bee5c9eb1.jpg" width="280"></p>

**Yo** tiene cinco páginas: **Hoy**, **Calendario**, **Mis lugares**, **Mensajes** y **Descubrir**. Lo que le concierne como persona está detrás de su foto, en **Su cuenta**: **Mis datos**, **Privacidad y cuenta**, y **Ayuda y asistente**. Todas las páginas están hechas igual: arriba, el nombre de la página y sus botones; debajo, una o dos líneas que acotan lo que ve; y después, las entradas. Toque una entrada para leerla. En una pantalla ancha se abre junto a la página; en un teléfono, encima de ella.

**Conviene saber**

- Mientras un negocio tiene abierto el registro, **Registrarse** aparece junto a la reserva o la clase en **A continuación**. Si el negocio lo rechaza (demasiado pronto, o el equipo le marcó como no presentado), el mensaje dice por qué.
- Si pertenece a varios negocios, **Le espera** nombra también cada uno en el que algo le espera: cuántas cosas hay por decidir y desde cuándo. **Abrir** lleva a la lista de ese negocio. Un negocio de prueba lo indica y va al final.
- El número junto a un lugar cuenta lo que le espera allí. Un lugar donde su solicitud sigue abierta muestra **Solicitud enviada · esperando respuesta** en vez de su rol.
- Un lugar que está en otro servidor aparece bajo el nombre de ese servidor y se abre allí, con la cuenta que usted tiene en él.
- Una empresa aparece en un cuadrado de esquinas redondeadas, una persona en un círculo. Una empresa de otro servidor muestra solo las primeras letras de su nombre, nunca su imagen (véase [Icono de la empresa](#icono-de-la-empresa)).

**Véase también:** [Mantener sus lugares en orden](#mantener-sus-lugares-en-orden) · [Perfiles: una cuenta, varios espacios](#perfiles-una-cuenta-varios-espacios)

<!-- anchor: user.me.organise -->
### Mantener sus lugares en orden

**Público:** Todos

Usted pertenece a varios negocios y quiere su propio orden. Los corazones, los grupos, las estrellas y el orden son solo suyos: ningún negocio los ve.

<p><img src="images/user-me-organise.es.bee5c9eb1.jpg" width="280"></p>

**Pasos**

1. Abra [Mis lugares](https://fdittgen-png.github.io/deskilo/#/me/spaces) y toque los tres puntos de un lugar.
2. Elija **Añadir a favoritos**: el lugar pasa a **Favoritos**.
3. Elija **Mover a un grupo…** para archivarlo en otro grupo. **Nuevo grupo** también está ahí, y en el menú de los tres puntos de la parte superior de la página.
4. Elija **Mi valoración** y dé de una a cinco estrellas, o **Sin valoración** para borrarlas.
5. Escriba en **Buscar mis lugares** para encontrar uno. El botón de orden ofrece **Mi orden**, **Usados recientemente**, **Mejor valorados** y **A–Z**; con **Todos**, **Activos**, **Solicitudes y visitas** y **Pasados** elige cuáles ve.

<p><img src="images/user-me-organise--favourite.es.bee5c9eb1.jpg" width="280"></p>

**Conviene saber**

- Mientras no mueva usted ningún lugar, la lista muestra primero los que usó más recientemente. Su primer movimiento conserva el orden que ve y lo convierte en **Mi orden**.
- En **Mi orden**, mantenga pulsado un lugar durante un segundo para arrastrarlo, o use **Subir** y **Bajar** en su menú.
- Toque el nombre de un grupo para plegarlo. Los grupos que haya creado pueden renombrarse o eliminarse desde su menú; **Favoritos** y **Otros** siempre están ahí.
- **Salir de este lugar** está al final del menú de cada lugar. Usted deja de ser miembro; las reservas, las facturas y los mensajes se quedan en el negocio. Los propietarios transmiten antes el negocio.

**Véase también:** [Perfiles: una cuenta, varios espacios](#perfiles-una-cuenta-varios-espacios) · [Borrar mis datos](#borrar-mis-datos)

<!-- anchor: user.me.calendar -->
### Su calendario

**Público:** Todos

Un solo calendario reúne las fechas de todas las empresas con las que está vinculado: sus reservas y las clases a las que asiste o que imparte, las solicitudes pendientes y las decisiones tomadas, y las facturas y recordatorios que una empresa le ha enviado, aunque no sea miembro. Siempre está ahí. Si no lo usa, ocúltelo para usted en [Privacidad y cuenta](https://fdittgen-png.github.io/deskilo/#/me/account), en **Lo que muestra Yo**: en el mismo lugar se ocultan **Reuniones compartidas**, **Exportación y suscripción del calendario**, **Descubrir** y **Mensajes**. Una función oculta desaparece de su menú y sus páginas en todos sus dispositivos y vuelve tal como estaba cuando la muestra de nuevo. **Hoy**, **Mis lugares** y **Mis datos**, donde están las facturas recibidas, siempre permanecen.

[Simulación en inglés](https://deskilo-studio-network.lively-yak-9409.chatgpt.site/?guide=es-calendar) · Sam reserva un escritorio a las 9:00 e imparte yoga a las 18:00. Compara su calendario con la reserva que ve North Desk.

<p><img src="images/user-me-calendar.es.bee5c9eb1.jpg" width="280"></p>

**Pasos**

1. En Yo, abra el [Calendario](https://fdittgen-png.github.io/deskilo/#/me/calendar).
2. Elija **Día**, **3 días**, **Semana** o **Mes**, como **Calendario** o como **Lista**, y avance con las flechas o **Hoy**.
3. Cada fecha nombra su empresa, con el color de esta. Una reunión que usted aún no ha respondido lleva **Aún sin confirmar**, una anulada **Cancelado**.
4. Acote las fechas a un negocio (o **Todos los negocios**) y con **Reservas y presencia**, **Avisos y mensajes** o **Finanzas**. Sus solicitudes y las decisiones tomadas solo aparecen en **Avisos y mensajes**.
5. Toque una fecha para leer su empresa, su hora y, para un documento recibido, su número y su importe, y ábrala desde allí: en su empresa, o en **Mis finanzas** cuando se la envió otra empresa.

Una clase que usted dirige aparece una vez, como **Clase que imparte** o **Clase que organiza**. En una empresa cuyos proyectos puede leer, aparecen también sus fechas: el trabajo con hora, a esa hora; el demás trabajo y el primer y el último día de un proyecto, al principio del día, como **Todo el día**, **Primer día** o **Último día**. Cada una indica el título y la empresa, nunca un importe ni un cliente. **Proyectos** limita el calendario a ellas, y al abrir una se llega al proyecto en su empresa. La dirección de su calendario transmite esos días como fechas sin hora, y los omite mientras solo muestra cuándo está ocupado.

El trabajo que le han encargado en un proyecto y el tiempo que ha registrado están en su calendario aunque no lea los proyectos del negocio: con la hora o el día, el lugar, el título y el negocio. El tiempo que espera una decisión se muestra; el rechazado, no. Al abrirlo llega a su página **Tiempo**. Su calendario contiene también cada factura de la que se ocupa por otra persona, en cada negocio, y dice de quién es. El día de vencimiento dice lo que **queda por pagar**, que un pago espera aprobación o que no queda nada por pagar. Al abrirlo se muestra esa factura en sus finanzas. Su dirección de calendario no transmite ni el importe ni el nombre.

**Mover una reunión.** Arrastre una reunión que usted organiza a su nueva hora, o tire de su final; se pregunta de nuevo a cada invitado. En el teléfono, manténgala pulsada hasta que se levante y muévala después. Cualquier otra fecha se mueve en su empresa. Con el teclado, T va a hoy, D, W y M eligen el día, la semana y el mes, y A la lista; las flechas van de fecha en fecha e Intro abre una.

**Su calendario en otro lugar.** **Guardar como archivo de calendario**, en el menú de los tres puntos de arriba, guarda las fechas en pantalla como un archivo de calendario (.ics) que Outlook, Calendario de Apple o Google Calendar importan, cada fecha completa. Para mantener otro calendario al día, elija allí **Suscribirse desde otro calendario** y toque **Crear mi dirección**: muestra **Solo horas ocupadas** (cuándo está ocupado, con la palabra «Ocupado», y nada más), salvo que elija **Cada fecha completa**. La dirección se muestra una sola vez: **Copiar la dirección** y añádala como suscripción en su otro calendario. Sigue lo que cambia aquí. **Nueva dirección** la sustituye (la actual deja de funcionar) y **Eliminar la dirección** la termina. Pasar una dirección en uso a todos los detalles, crear una dirección nueva o eliminarla pide confirmación antes, diciendo qué cambia.

**Reuniones.** Para reunirse con personas fuera de cualquier negocio, toque **Nueva reunión** arriba: indique **Qué**, el **Día**, cuándo **Empieza** y **Termina**, **Dónde** o un **Enlace para unirse** (una dirección que empieza por https://), una **Nota**, e **Invitar a personas**. Puede invitar a las personas con quienes comparte un negocio y que lo permiten. La reunión entra en el calendario de cada invitado, que la abre para **Aceptar** o **Rechazar**; una reunión rechazada sale de su calendario. Abra una reunión que organiza para ver la respuesta de cada invitado, para **Cambiar la reunión** (una nueva hora pregunta de nuevo a cada invitado) o para **Cancelarla**: sigue en el calendario de cada invitado, marcada **Cancelada**, hasta que el invitado la rechace. Un invitado ve a los demás invitados cuyo nombre puede ver, y solo el número de los demás. Su dirección de suscripción lleva las reuniones que organiza o ha aceptado. Una reunión que pasa de medianoche o dura varios días termina el día elegido en **Termina el**, una semana como máximo.

**Clases.** En Yo › **Descubrir**, **Clases** muestra las clases que puede reservar, una semana cada vez, como **Lista** o como **Calendario**. **Filtros** las reduce a una clase, un profesional o un nivel, cuando hay donde elegir. **Reservar** reserva su plaza al instante; la confirmación nombra el negocio, la hora en la zona horaria de ese negocio y hasta cuándo la cancelación es gratuita, y **Añadir al calendario de este dispositivo** guarda la clase como archivo de calendario. Toque una clase para leerlo todo sobre ella y para guardarla de nuevo. **Cancelar la reserva** dice primero qué clase, en qué negocio y cuándo.

**Sus clases en su lista.** En [Mis datos](https://fdittgen-png.github.io/deskilo/#/me/data?view=reservations) › **Reservas**, sus clases aparecen bajo sus reservas de plazas, en **Clases**. **Próximas**, **Pasadas** y **Canceladas**, el periodo y el negocio acotan unas y otras. Cada clase muestra su día y sus horas en la zona horaria de su negocio, quién la imparte, dónde, y en qué punto está usted: reservada (con hasta cuándo la cancelación es gratuita), su número en la lista de espera, una plaza guardada para usted hasta una hora, **Asistida** o **Perdida**. Toque una clase para leerla y para usar **Cancelar la reserva** o **Renunciar**; **Aceptar la plaza** está en la propia clase. Cada uno de estos botones actúa en el negocio del que se leyó la clase, tras decir qué clase, en qué negocio y cuándo; **Mantener mi plaza** no cambia nada. Si el negocio lo rechaza, la clase dice por qué con **Reintentar**; si la respuesta no llegó, **Enviar de nuevo** envía la misma solicitud, nunca una segunda reserva. Un negocio cuyas clases no se han podido leer lo dice con **Reintentar**. Con un lector de pantalla, cada botón nombra su clase, su día, su hora y su negocio.

<p><img src="images/user-me-reservations.es.bee5c9eb1.jpg" width="280"></p>

**Conviene saber**

- Una factura recibida muestra su número y su importe. No se muestra nada más de esa empresa.
- Un archivo de calendario y la dirección de su calendario no contienen solicitudes ni decisiones.
- Solo usted lee su calendario. Un asistente que actúa por usted no lo lee.
- Un asistente que actúa por usted no puede crear, cambiar ni responder a una reunión.
- Si las fechas no pueden leerse, el calendario lo dice y ofrece **Reintentar**.

**Véase también:** [Mantener sus lugares en orden](#mantener-sus-lugares-en-orden)

<!-- anchor: user.sessions.absences -->
### Ausencias

**Público:** Miembro

**Pasos**

1. En **Yo**, abra el [Calendario](https://fdittgen-png.github.io/deskilo/#/me/calendar), toque los tres puntos de arriba y elija **Ausencias**. Quien da clases encuentra lo mismo en la semana de la página de asistencia.
2. Toque **Pedir una ausencia**, elija los días, o la mañana o la tarde de un día, y un motivo. Envíe la petición.
3. Si no puede venir ahora, toque **Avisar de que falto desde ahora**. Vale enseguida y no tiene final hasta que toque **He vuelto**.
4. Lea cómo está cada petición. **Prolongar la ausencia** pide más días, **Retirar** anula lo que no ha empezado.

**Conviene saber**

- Una petición sin respuesta no está aprobada. La página lo dice.
- Solo usted y quien decide leen el motivo. Las demás personas que planifican ven la palabra «ausente».
- Una ausencia no cambia ninguna clase por sí sola. Quien planifica encuentra las sesiones sin profesor entre lo que le espera y abre la lista desde ahí.
- Quién decide se fija en las aprobaciones, en **Ausencia de un miembro**.

<!-- anchor: user.sessions.my-fees -->
### Mis honorarios

**Público:** Miembro

Un profesional independiente lee aquí lo que le han reportado sus sesiones de un mes, en cuanto la empresa ha confirmado la liquidación.

**Pasos**

1. En **Yo**, abra el [Calendario](https://fdittgen-png.github.io/deskilo/#/me/calendar), toque los tres puntos de arriba y elija **Mis honorarios**. La opción aparece cuando se confirma una liquidación con sus sesiones.
2. Lea cada mes, el más reciente primero: cada sesión con su día, servicio, minutos, asistencia, tarifa y honorarios, y el total. Una sesión anulada figura a 0. Los ajustes y las correcciones indican a qué se deben.

**Conviene saber**

- Usted lee solo sus propias líneas: nada de otro profesional ni ninguna cifra de la empresa.
- Si algo no es correcto, dígaselo a la empresa. Un mes confirmado no cambia: la corrección figura en la siguiente liquidación.

<!-- anchor: user.profile.profiles -->
### Perfiles: una cuenta, varios espacios

**Público:** Todos

Una cuenta puede pertenecer a muchos espacios. Cada espacio le da allí un perfil: su rol y sus propios datos. La lista de perfiles los muestra todos y decide con cuál se abre la app.

<p><img src="images/user-profile-profiles--row.es.b7202cc01.jpg" width="280"></p>

**Pasos**

1. Abra [Perfiles](https://fdittgen-png.github.io/deskilo/#/profiles), o elija **Gestionar los negocios de este servidor** en el menú de los tres puntos de [Mis lugares](https://fdittgen-png.github.io/deskilo/#/me/spaces).
2. Lea cada fila: el nombre del espacio, su rol allí y el entorno en el que está.
3. Toque una fila para cambiar a ese perfil. La marca de verificación indica el **Perfil activo**. La próxima vez la app se abrirá con él, en todos sus dispositivos.
4. Para que la aplicación abra primero un perfil sin cambiar ahora a él, toque la casa (**Abrir primero**); se rellena y dice **Se abre primero**. Un segundo toque lo quita.
5. Para añadir otro, únase a un negocio o cree uno desde [Mis lugares](https://fdittgen-png.github.io/deskilo/#/me/spaces).

**Conviene saber**

- Un espacio con gemelo de prueba muestra una sola fila que se despliega en dos opciones, **Negocio de prueba** y **Negocio real**. Toque la que quiera; la marca de verificación la sigue.
- Todo lo que ve en la app pertenece al espacio activo.
- Su cuenta, su foto y su idioma no forman parte de un perfil: están en Yo y son los mismos en todas partes.

**Véase también:** [Yo: su día y sus lugares](#yo-su-día-y-sus-lugares) · [Unirse a un espacio](#unirse-a-un-espacio)

<!-- anchor: user.start.navigation -->
### Orientarse en la app

**Público:** Todos

Usted está en un espacio y quiere llegar a una pantalla. Todo está en un único menú, y unos pocos botones se encuentran arriba.

<p><img src="images/user-start-navigation--menu.es.bb6f8a2ed.jpg" width="280"></p>

**Pasos**

1. Toque el botón ☰ de la parte superior izquierda. El menú se abre con el nombre de su espacio, **Volver a Yo** y los destinos diarios: **Reservar**, **Calendario**, **Miembros**, **Mis finanzas**.
2. Toque un destino para abrirlo. Un número azul a su lado cuenta lo que le espera allí.
3. En **Gestionar**, abra **Informes**, **Miembros y acceso**, **Ventas y cobros**, **Tesorería y contabilidad** o **Configurar el espacio** para ver las herramientas de administración que su rol permite. Un grupo lista sus páginas del día a día directamente bajo su nombre; lo que se consulta espera en **Informes** y lo que se configura en **Configuración**, un nivel más abajo. El número junto a **Informes** o **Configuración** cuenta sus páginas. Un grupo muestra todas sus páginas, también la de una de sus actividades principales: **Caja** está también en **Ventas y cobros**, **Horario** en **Clases y citas**. Solo una de las dos filas se resalta: la del grupo mientras el grupo está abierto, si no la de la actividad principal. Solo hay un grupo abierto a la vez: al abrir otro se cierra el que estaba abierto, salvo si contiene la página en pantalla.
4. Abajo, en **Este espacio**, **Asistente de tareas**, **Biblioteca de documentos**, **Privacidad y datos** y **Ajustes** siempre están a mano.
5. Toque el avatar de la parte superior derecha, o **Volver a Yo**, para salir del espacio y volver a [Yo](https://fdittgen-png.github.io/deskilo/#/me).

<p><img src="images/user-start-navigation--groups.es.bb6f8a2ed.jpg" width="280"></p>

**Conviene saber**

- Los destinos aparecen y desaparecen según las funciones que el propietario haya activado y según su rol. Un miembro sin más no ve ninguno de los grupos de administración.
- El menú y la barra empiezan por sus actividades principales, en el orden en que trabaja su rol: un miembro empieza por **Reservar**, luego el **Calendario** y las clases; el equipo empieza por el **Calendario**, luego **Reservar**, las clases y la caja; los propietarios empiezan por el resumen. Donde el menú muestra también **Clases y citas**, las clases que se reservan se llaman **Reservar una clase**: la página lleva ese nombre y es la primera página del grupo, así que su ruta se lee **Clases y citas › Reservar una clase**. Con **Actividad principal primero** activada, la empresa elige en la configuración cuál va primero para su equipo y para sus miembros.
- Un negocio se abre en la primera de estas actividades, entre por donde entre: desde **Yo**, desde **Mis negocios**, después de crearlo o de unirse a él, o al iniciar la aplicación. Quien dirige un negocio con el resumen activado empieza por el resumen; sin él, por la siguiente actividad que tenga el negocio. Un enlace que usted abre va primero, igual que la última página que dejó en este dispositivo.
- Si su espacio tiene activados los Eventos, **Eventos**, arriba a la derecha (el icono de bandeja con un contador), reúne lo ocurrido y lo que espera su decisión; cuando el Calendario contiene las alertas, use su vista **Alertas**. **Escanear un código de espacio** y **Editar espacio** aparecen en la pantalla Reservar cuando puede usarlos.
- En una ventana ancha, el menú permanece abierto como barra lateral. Una ventana estrecha o un texto ampliado usan el menú ☰.
- En las apps para teléfonos y ordenadores, [Estilo de navegación](#estilo-de-navegación) en Ajustes le permite elegir la barra inferior clásica con el botón redondo **Reservar**. Deslice esa barra hacia abajo para una vista de pantalla completa; deslice hacia arriba, o mantenga pulsado el botón **Reservar**, para recuperarla. Un navegador usa siempre el menú.

<p><img src="images/user-start-navigation--header.es.bb6f8a2ed.jpg" width="280"></p>

<p><img src="images/user-start-navigation--sidebar.es.b5d6c3db6.jpg" width="560"></p>

**Véase también:** [Estilo de navegación](#estilo-de-navegación) · [Yo: su día y sus lugares](#yo-su-día-y-sus-lugares)

<!-- anchor: user.start.workspace-overview -->
### El resumen del espacio

**Público:** Administrador/a · Propietario

Abre el espacio y quiere ver primero lo que le espera, y después las cifras que puede leer.

<!-- image: user-start-workspace-overview -->

**Pasos**

1. Abra [Resumen](https://fdittgen-png.github.io/deskilo/#/workspace-overview).
2. Lea **Pendiente**: lo que le espera, y una línea que cuenta las solicitudes que nadie ha decidido todavía en el espacio. «Nada le espera» significa que no hay nada.
3. Lea **Indicadores clave**: las cuatro cifras que más dicen de su tipo de negocio van primero. Toque un mosaico para abrir el lugar de donde viene su cifra.
4. Toque **Más cifras** para ver las demás, agrupadas en **Capacidad**, **Ventas**, **Compras**, **Tesorería** y **Personas**.
5. Toque **Personalizar** para fijar los mosaicos que quiera, en su orden.
6. Toque **Todos los indicadores** para la página de análisis completa.

**Conviene saber**

- En un negocio sin lugares, la página empieza por **Su negocio**: **Facturar a un cliente**, **Presupuestos**, **Clientes**, **Facturas** y **Yo**, cada uno solo cuando su función está activada y su rol puede usarla.
- Solo ve las cifras que su rol puede leer. Una cifra que no se pudo leer lo dice y ofrece **Reintentar**; una que el espacio no puede conocer muestra **No disponible**. Ninguna de las dos es nunca cero.
- Las cuatro primeras dependen del tipo de negocio elegido:
  - Estudio: **Plazas reservadas en los próximos días**, **Bonos que terminan pronto**, **Facturado**, **Pendiente de cobro**.
  - Consulta y salón: **Próximas citas**, **Pendiente de cobro**, **Facturado**, **Por pagar**.
  - Tienda: **Ventas de hoy**, **Artículos por reponer**, **Por pagar**, **Pendiente de cobro**.
  - Profesional independiente y empresa de servicios: **Facturado**, **Pendiente de cobro**, **Presupuestos abiertos**, **Por pagar**.
  - Asociación: **Membresías activas**, **Pendiente de cobro**, **En espera de una decisión**, **Por pagar**.
  - Espacio de coworking, y negocio sin tipo elegido: **Ocupación de puestos**, **Membresías activas**, **Facturado**, **Pendiente de cobro**.
- Una cifra cuya función está desactivada, que su rol no puede leer o que no tiene respuesta no está entre las cuatro: la siguiente de su tipo de negocio ocupa su lugar. La que no tiene respuesta está en **Más cifras** y dice por qué.
- Los mosaicos que usted fija van antes de las cuatro, y cada uno aparece ahí una sola vez.
- Cómo se cuenta una cifra se lee en la página de análisis, en **Cómo se cuenta**.
- **Membresías activas** cuenta las personas activas con un plan superior a 0 o una membresía del estudio en curso, cada una una vez; el número de personas activas figura debajo. **Cobros vencidos** deja fuera las facturas sin vencimiento probado o en espera y las cuenta aparte. Ambas son cifras de hoy: no se guarda historial.
- **Entradas en el banco** y **Salidas del banco** suman las cuentas de una misma moneda. Con varias cuentas, los traspasos entre sus propias cuentas quedan fuera, y el mosaico lo dice. Dos monedas figuran en dos líneas y nunca se suman. **Parcial** significa que algunos días no tienen extracto.
- **Plazas reservadas, próximos 7 días** cuenta las plazas ocupadas de las clases desde hoy, sin las clases canceladas ni las citas. **Bonos que terminan pronto** cuenta los bonos en curso a los que les quedan pocas clases o pocos días; el mosaico dice cuántos. Cada una abre su lista y solo está si su rol puede abrir esa lista y la función está activada.
- **Personalizar** requiere el derecho a leer las cifras del espacio y el diseñador de informes.
- El propietario activa la página como **Resumen del espacio** entre las funciones. Desactivada, la lista de atención y la página de análisis siguen como están.

**Véase también:** [Orientarse en la app](#orientarse-en-la-app)

<!-- anchor: user.start.get-started -->
### La tarjeta Primeros pasos y los consejos

**Público:** Todos

Usted abre un espacio y no sabe por dónde empezar. La tarjeta **Primeros pasos** le indica un siguiente paso, y unos consejos breves explican cada pantalla.

<p><img src="images/user-start-get-started--card.es.b7202cc01.jpg" width="280"></p>

**Pasos**

1. Abra [Reservar](https://fdittgen-png.github.io/deskilo/#/reserve). La tarjeta **Primeros pasos en** su espacio aparece en la parte superior del plano.
2. Siga la acción que le propone, por ejemplo **Elegir un horario para reservar**.
3. Toque **Ahora no** para guardarla.
4. Para recuperarla, abra el menú de vista de la parte superior del plano, el que dice **Plano**, y elija **Primeros pasos**.

**Conviene saber**

- Para un propietario o un administrador, la tarjeta indica lo que falta antes de que nadie pueda reservar, con **Terminar la configuración**.
- Los consejos son pequeñas tarjetas en cada pantalla. **Ocultar consejo** oculta uno y **Consejo siguiente** muestra otro.
- Puede volver a mostrar todos los consejos ocultados con [Restaurar los consejos](#restaurar-los-consejos).

**Véase también:** [Restaurar los consejos](#restaurar-los-consejos) · [Orientarse en la app](#orientarse-en-la-app)

<!-- anchor: user.start.questionnaire -->
### Configurar un negocio con la guía de configuración de la aplicación

**Público:** Propietario

La guía de configuración lleva su empresa a su primer objetivo, por ejemplo la primera factura, la primera reserva o el primer presupuesto. Antes hay dos pasos como máximo. Todo lo demás puede esperar.

<p><img src="images/user-start-guide-goal.es.b7202cc01.jpg" width="280"></p>

<p><img src="images/user-start-guide-goal--wide.es.b7202cc01.jpg" width="560"></p>

**Pasos**

1. Cree o abra su empresa en la aplicación.
2. Abra **Configurar el espacio** > **Configurar el espacio**. El título nombra su primer objetivo y debajo, si el objetivo tiene pasos, se lee hasta dónde ha llegado: «0 de 2 hechos».
3. El siguiente paso está en una tarjeta. Toque **Continuar**, rellene la página y guarde.
4. Donde la tarjeta muestra **Valores habituales**, la aplicación ha elegido lo que toma la mayoría de las empresas de su tipo. Toque **Conservar** para aceptar o **Cambiar** para poner los suyos.
5. Haga el otro paso del objetivo. La línea dice ahora «1 de 2 hechos».
6. Cuando la tarjeta diga **Ya puede recibir su primera reserva.** o lo mismo sobre otro objetivo, toque su botón. Abre la página donde lo hace: una factura nueva, un presupuesto nuevo, el calendario, el plano, las cuotas o la página donde se registra tiempo.

**Listo** significa que lo primero se puede hacer de verdad ahora. Una frase como **Ya puede recibir su primera reserva.** solo aparece cuando DesKilo acaba de comprobarlo. Si no, la guía nombra lo único que falta, por ejemplo **Todas las clases están completas.**, con el botón a la página donde lo resuelve. **No se pudo comprobar** significa que nadie lo sabe por ahora, así que no es un sí: toque **Reintentar**. La misma frase está en el resumen y en **Revisar y abrir**.

**Elegir otro primer objetivo**

El tipo de su negocio solo sugiere un objetivo. Usted decide.

1. En la guía de configuración, vaya a la tarjeta **¿Qué quiere hacer primero?** y toque **Cambiar**. La tarjeta no aparece cuando no hay otro objetivo que elegir ni una vez alcanzado el objetivo sugerido.
2. Marque un objetivo. **Sugerido** está debajo del que es habitual para su tipo de negocio.
3. Toque **Empezar por esto**. La guía lleva ahora a ese objetivo.

La lista contiene los objetivos cuya función está activada. Elegir un objetivo no activa ninguna función. Dos objetivos necesitan una función que no todas las empresas tienen:

- **Envíe su primer presupuesto** necesita **Presupuestos de clientes**. Su paso es **Identidad legal**, y tiene que haber un cliente.
- **Registre su primer tiempo** necesita **Tiempo de los miembros**. No tiene ningún paso; tiene que haber un proyecto abierto.

Un profesional independiente y una empresa de servicios encuentran estos dos justo después de la factura.

Su elección es también un ajuste: **Valores de los ajustes** > **Negocio** > **Qué hacer primero**. Ahí puede volver a **Lo que conviene al tipo de negocio** o tomar **Ningún objetivo más**.

Cuando alcanza su objetivo, una tarjeta lo dice, por ejemplo **Su primer presupuesto está enviado.**, y ofrece el siguiente. Toque **A continuación: Envíe su primera factura** para seguir, o **Nada más** para una guía sin objetivo. Nada se abre por sí solo.

*El objetivo que la aplicación sugiere a cada tipo de negocio*

| Tipo de negocio | Objetivo sugerido | Sus pasos |
|---|---|---|
| **Espacio de coworking** | Reciba la primera reserva de una plaza | **Puestos en el plano** · **Precios y planes** |
| **Estudio** | Reciba la primera reserva de una clase | **Clases y citas** · **Horario semanal** |
| **Consulta** · **Salón** | Reciba su primera cita | **Clases y citas** · **Profesores y horarios** |
| **Tienda** · **Profesional independiente** · **Empresa de servicios** | Envíe su primera factura | **Identidad legal** · **Cómo le pagan** |
| **Asociación** | Cobre la primera cuota de socio | **Precios y planes** · **Invitar a miembros** |

**Conviene saber**

- Un paso que espera a otro dice a cuál. Si una función está desactivada, sus pasos desaparecen y ocupa su lugar el siguiente objetivo que encaja con su empresa.
- **Más tarde** contiene los pasos que pueden esperar y **Hecho**, los terminados. Ambos están plegados; el número tras el nombre dice cuántos hay.
- Después de **Conservar**, **Deshacer** retira su sí hasta que cierre la aplicación.
- Una vez alcanzado el objetivo, su título desaparece. Los pasos de **Más tarde** siguen ahí para cuando los necesite.
- Abrir un paso no lo termina. Lo que usted guarda, sí.
- Debajo de la lista, **Lo que hace su empresa** cambia las funciones que usa, y **Revisar y abrir** muestra qué está listo, qué queda por hacer y qué es público. **Ajustes avanzados** está plegado debajo.
- En un teléfono, una barra al pie lleva de vuelta a la guía y al paso siguiente. En una ventana ancha, la lista permanece junto a la página del paso.
- Cuando elige el país, en **Nombre, país y zona horaria** o para otra empresa, una frase dice si las facturas, las facturas electrónicas y la declaración de IVA están listas allí. **Más** abre los detalles.
- La guía de puesta en marcha en línea es documentación, no un formulario de configuración aparte.

**Véase también:** [Crear un espacio](#crear-un-espacio) · [Importar el espacio (XML)](#importar-el-espacio-xml)

<!-- anchor: user.reserve.overview -->
## Reservar

Reservar una plaza es el corazón de DesKilo: usted mira el plano de su espacio, elige un día y una hora, toca una plaza libre y confirma. Este capítulo sigue ese camino y después explica lo que ocurre a su alrededor: las reglas con las que se encuentra, entrar y salir, cambiar una reserva y el Calendario, donde se guarda todo lo que tiene fecha.

En este capítulo:
- [El centro Reservar y el plano](#el-centro-reservar-y-el-plano)
- [Orientarse en el plano](#orientarse-en-el-plano)
- [Ver las plazas como lista](#ver-las-plazas-como-lista)
- [Elegir el día y la hora](#elegir-el-día-y-la-hora)
- [Vista Día](#vista-día)
- [Vista Semana](#vista-semana)
- [Vista Mes](#vista-mes)
- [Reservar una plaza](#reservar-una-plaza)
- [La hoja de reserva](#la-hoja-de-reserva)
- [Registrarse ahora cuando ya está allí](#registrarse-ahora-cuando-ya-está-allí)
- [Reservar una mesa, una sala o una planta entera](#reservar-una-mesa-una-sala-o-una-planta-entera)
- [Reservar para otra persona](#reservar-para-otra-persona)
- [Repetir una reserva](#repetir-una-reserva)
- [Las reglas con las que se encuentra al reservar](#las-reglas-con-las-que-se-encuentra-al-reservar)
- [Días de cierre y festivos](#días-de-cierre-y-festivos)
- [Registrar la llegada y la salida](#registrar-la-llegada-y-la-salida)
- [Escanear un código de espacio](#escanear-un-código-de-espacio)
- [Cambiar o cancelar una reserva](#cambiar-o-cancelar-una-reserva)
- [Cuando una reserva está pendiente de confirmación](#cuando-una-reserva-está-pendiente-de-confirmación)
- [La pestaña Calendario](#la-pestaña-calendario)
- [Día, semana, mes y lista en el Calendario](#día-semana-mes-y-lista-en-el-calendario)
- [Mover o alargar una reserva en el Calendario](#mover-o-alargar-una-reserva-en-el-calendario)
- [Decisiones que le esperan en el Calendario](#decisiones-que-le-esperan-en-el-calendario)
- [Filtrar el Calendario](#filtrar-el-calendario)
- [Guardar una reserva en su propio calendario](#guardar-una-reserva-en-su-propio-calendario)

<!-- anchor: user.reserve.hub -->
### El centro Reservar y el plano

**Público:** Miembro · Administrador/a · Propietario

Usted quiere ver qué plazas están libres. El centro Reservar se abre en el plano de una planta de su espacio, dibujado para el día y la hora que está mirando.

<p><img src="images/user-reserve-hub.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. Abra [Reservar](https://fdittgen-png.github.io/deskilo/#/reserve).
2. Lea el plano: cada plaza lleva su nombre, un pequeño símbolo y un color que indica de qué se trata.
3. Toque una plaza para actuar sobre ella. Una plaza libre abre la hoja de reserva; su propia plaza ofrece registrar la llegada y cancelar; la plaza de otra persona le dice quién la tiene y hasta cuándo.
4. La leyenda bajo la fecha explica los colores. Es la misma en el plano y en las vistas Día, Semana y Mes.

| Estado | Qué significa |
|---|---|
| **Libre** | Nadie tiene la plaza en la franja que ha elegido. |
| **Reservada** | Alguien la ha reservado. |
| **Con check-in** | La persona que la reservó ya ha llegado. |
| **Mía** | Es su reserva. |
| **Bloqueada** | La plaza está fuera de servicio, por ejemplo por mantenimiento. |
| **Día cerrado** | El espacio está cerrado ese día (vistas Día, Semana y Mes). |

**Conviene saber**

- Una plaza ocupada muestra quién está allí: una inicial, o una foto cuando la persona ha puesto una y su espacio muestra fotos en el plano. Un pequeño punto verde significa que está usando la app en este momento.
- Una mesa, una sala o una planta entera reservada lo indica en el plano, con el nombre de quien la tiene.
- Algunos espacios muestran menos estados: una plaza reservada y una con llegada registrada se ven igual, y bloqueada aparece como **No disponible**.
- Cuando no se ha podido cargar la última disponibilidad, un aviso dice **Sin conexión** con la hora de los últimos datos y un botón **Reintentar**, porque una plaza que aparece libre puede haberse ocupado desde entonces.

**Véase también:** [Elegir el día y la hora](#elegir-el-día-y-la-hora) · [La hoja de reserva](#la-hoja-de-reserva)

<!-- anchor: user.reserve.plan-levels -->
### Orientarse en el plano

**Público:** Miembro · Administrador/a · Propietario

Usted quiere llegar a la planta, la sala o la mesa que tiene en mente. El plano se puede mover, ampliar y cambiar de una planta a otra.

<p><img src="images/user-reserve-plan-levels.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. Toque el nombre de la planta, arriba a la derecha del plano, por ejemplo **Primera planta**, y elija otra planta. Su elección se conserva para la próxima vez que abra el centro.
2. Amplíe con dos dedos, o con **Acercar** y **Alejar**. Arrastre las barras de desplazamiento de los bordes para moverse.
3. Toque **Ajustar el plano a la pantalla** para volver a ver la planta entera.
4. Lea los nombres de las salas en la esquina de cada una. Toque una plaza dentro de ella para reservarla.

**Conviene saber**

- El selector de planta solo ofrece un menú cuando su espacio tiene más de una planta.
- Una planta, una sala o una mesa que se puede reservar entera muestra su propio botón o un doble toque: véase [Reservar una mesa, una sala o una planta entera](#reservar-una-mesa-una-sala-o-una-planta-entera).

**Véase también:** [Ver las plazas como lista](#ver-las-plazas-como-lista) · [Vista Día](#vista-día)

<!-- anchor: user.reserve.list -->
### Ver las plazas como lista

**Público:** Miembro · Administrador/a · Propietario

Usted prefiere filas a un dibujo, o el plano se lee mal en una pantalla pequeña. La lista muestra las mismas plazas, planta por planta y mesa por mesa.

<p><img src="images/user-reserve-list.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. En [Reservar](https://fdittgen-png.github.io/deskilo/#/reserve), toque **Vista de lista**, el botón junto al menú de vista.
2. Busque la plaza. Cada fila la nombra e indica si está libre, reservada o es suya.
3. Toque **Reservar** en una fila libre para abrir la hoja de reserva.
4. Para volver al dibujo, toque **Vista de plano**.

**Conviene saber**

- La lista sigue el día y la hora que ha elegido, igual que el plano.
- Con los favoritos y las valoraciones activados, cada fila lleva además un corazón (**Añadir a favoritos**) y estrellas.

**Véase también:** [Elegir el día y la hora](#elegir-el-día-y-la-hora) · [La hoja de reserva](#la-hoja-de-reserva)

<!-- anchor: user.reserve.when -->
### Elegir el día y la hora

**Público:** Miembro · Administrador/a · Propietario

Usted quiere reservar para otro día, o para una hora que no es ahora. Las dos filas de controles de la parte superior del centro indican qué mira y cuándo.

<p><img src="images/user-reserve-when.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. Toque la fecha, por ejemplo 14 de mayo, y elija un día en el calendario. Puede mirar hasta un año por adelantado.
2. Elija la hora. Si su espacio reserva por medias jornadas, toque **Mañana**, **Tarde** o **Día completo**. Si reserva por horas o en un intervalo libre, toque la primera hora para fijar **Desde** y la segunda para fijar **Hasta**.
3. Lea la línea bajo los controles: indica el día, el periodo y las horas en la zona horaria del espacio, y en la suya cuando es distinta.
4. Para volver a hoy, toque **Ahora**.

**Conviene saber**

- Los controles que ve dependen de las reglas del espacio: algunos reservan por medias jornadas, otros solo por días enteros y otros a cualquier hora sobre una cuadrícula.
- En un teléfono, los chips de parte del día son pequeños iconos de media jornada o de jornada completa. Mantenga pulsado uno para leer su nombre y sus horas.
- El plano responde a la hora que ha elegido: una plaza que aparece libre lo está durante todo ese tiempo.
- Donde las reservas son por media jornada, el periodo con el que empieza es el habitual, que se fija en [Período de reserva predeterminado](#período-de-reserva-predeterminado).

**Véase también:** [El centro Reservar y el plano](#el-centro-reservar-y-el-plano) · [Reservar una plaza](#reservar-una-plaza)

<!-- anchor: user.reserve.day-view -->
### Vista Día

**Público:** Miembro · Administrador/a · Propietario

Usted quiere ver quién está dónde durante el día, y no solo en un momento. La vista **Día** dispone cada plaza como una fila a lo largo de las horas.

<p><img src="images/user-reserve-day-view.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. En [Reservar](https://fdittgen-png.github.io/deskilo/#/reserve), abra el menú de vista, que al principio dice **Plano**, y elija **Día**.
2. Elija el día con el botón de fecha. Elija una planta con los chips sobre las filas: **Todas las plantas** o una sola.
3. Lea las barras. Cada una es una reserva, con el nombre de quien la tiene; las suyas destacan con el color de **Mía**.
4. Toque un tramo libre de una fila para reservar esa plaza en la hora elegida. Toque su propia reserva para abrir sus detalles; toque la de otra persona para ver quién la tiene y hasta cuándo.

**Conviene saber**

- Un día cerrado se dibuja como cerrado y no se puede reservar.
- El menú del control **Vista** incluye también **Semana** y **Mes**.

**Véase también:** [Vista Semana](#vista-semana) · [Cambiar o cancelar una reserva](#cambiar-o-cancelar-una-reserva)

<!-- anchor: user.reserve.week-view -->
### Vista Semana

**Público:** Miembro · Administrador/a · Propietario

Usted quiere encontrar una mañana o una tarde libre en los próximos días. La vista **Semana** muestra las plazas en vertical y los días de la semana en horizontal.

<p><img src="images/user-reserve-week-view.es.b8fa17aa9.jpg" width="420"></p>

**Pasos**

1. Abra el menú de vista y elija **Semana**.
2. Busque su día. Cada día tiene dos celdas contiguas, la mañana y la tarde. Una celda llena muestra la inicial de quien la tiene.
3. Toque una celda vacía para reservar esa mitad del día en esa plaza.
4. Toque el nombre de un día en la parte superior para saltar a ese día en la vista **Día**.

**Conviene saber**

- Los días cerrados aparecen en gris y llevan una marca de cierre.
- Elija **Todas las plantas** o una sola con los chips sobre la cuadrícula.

**Véase también:** [Vista Día](#vista-día) · [Vista Mes](#vista-mes)

<!-- anchor: user.reserve.month-view -->
### Vista Mes

**Público:** Miembro · Administrador/a · Propietario

Usted quiere saber qué días tienen sitio. La vista **Mes** cuenta las plazas libres de cada día.

<p><img src="images/user-reserve-month-view.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. Abra el menú de vista y elija **Mes**.
2. Lea cada día: el número de plazas libres sobre el total, por ejemplo 6/6. Los días cerrados dicen **Cerrado**.
3. Toque un día para abrirlo en la vista **Día**, donde ve quién ha reservado.

**Conviene saber**

- El recuento abarca todas las plantas del espacio.
- El día de hoy aparece rodeado con un círculo.

**Véase también:** [Días de cierre y festivos](#días-de-cierre-y-festivos) · [Vista Día](#vista-día)

<!-- anchor: user.reserve.book -->
### Reservar una plaza

**Público:** Miembro · Administrador/a · Propietario

Usted quiere una plaza para un día y una hora concretos. Desde el plano bastan unos toques: el día, la hora, la plaza y una confirmación.

[Simulación en inglés](https://deskilo-studio-network.lively-yak-9409.chatgpt.site/?guide=es-desk) · Consulta la reserva del escritorio 14 desde North Desk. El equipo ve la reserva de Sam, pero no la lista de alumnos de Willow Yoga.

**Pasos**

1. Abra [Reservar](https://fdittgen-png.github.io/deskilo/#/reserve) y elija el día y la hora, como se describe en [Elegir el día y la hora](#elegir-el-día-y-la-hora).
2. Elija la planta, si su espacio tiene varias.
3. Toque una plaza libre. La hoja de reserva se abre sobre ella.
4. Revise la línea que nombra la plaza y el periodo, cambie lo que necesite y toque **Reservar**.
5. Un mensaje confirma la reserva. Toque **Detalles** en él para abrir la nueva reserva.

**Conviene saber**

- No se reserva nada hasta que toque **Reservar**.
- Si la plaza se ocupó hace un segundo, la app se lo dice en lugar de reservarla dos veces.
- Si la conexión se corta después de tocar, la pantalla **Su solicitud de reserva** le permite comprobar lo que ha pasado, retomar la misma solicitud o dejarla. Una solicitud nunca se reserva dos veces.
- En un día cerrado, el plano dice **Cerrado este día** y ofrece el siguiente día abierto.

**Véase también:** [La hoja de reserva](#la-hoja-de-reserva) · [Las reglas con las que se encuentra al reservar](#las-reglas-con-las-que-se-encuentra-al-reservar)

<!-- anchor: user.reservations.booking-sheet -->
### La hoja de reserva

**Público:** Miembro · Administrador/a · Propietario

Usted ha tocado una plaza libre y se abre la hoja. Muestra lo que va a reservar y le permite ajustarlo antes de confirmar. La hoja solo propone: las reglas del espacio se comprueban cuando usted confirma.

<p><img src="images/user-reservations-booking-sheet.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. Lea el resumen: el espacio, la planta, la mesa y la plaza, para quién es la reserva, el día, las horas y la repetición.
2. Ajuste el periodo. Con medias jornadas, toque **Mañana**, **Tarde** o **Día completo**. En una cuadrícula horaria, fije **Desde** y **Hasta**; en una cuadrícula por minutos, un control deslizante llamado **Duración** fija la duración. Al mover **Desde**, la duración se mantiene y **Hasta** se mueve también, hasta la reserva siguiente o el final del día.
3. Abra **Más opciones** para repetir la reserva.
4. Si lo desea, añada la plaza a sus favoritos con el corazón, o valórela con las estrellas.
5. Toque **Reservar**.

**Conviene saber**

- Si el periodo elegido no está permitido, una línea roja bajo el periodo explica por qué y **Reservar** permanece en gris.
- Bajo su elección figura lo que usa esta reserva: medias jornadas del plan, por ejemplo «Dentro del plan: 13 de 46 medias jornadas usadas», medias jornadas de un bono, o el importe de lo que queda fuera del plan. Cuando el plan no admite más, se dice en el mismo lugar, con el paso siguiente. Si reserva para otra persona, su nombre va delante. Una repetición lo dice para cada mes.
- Un día se cuenta por el tiempo reservado en él. Usa dos medias jornadas cuando hay reservas que empiezan por la mañana y por la tarde, o cuando el tiempo reservado pasa de una mitad a la otra y es más largo que la mitad más larga de la jornada; si no, una. Con el horario habitual, de 08:30 a 17:30 usa dos medias jornadas y de 11:30 a 12:30, una.
- Cuando falta un dato, por ejemplo porque usted no puede ver los bonos del miembro, la hoja dice que el importe figura en el extracto.
- Si otra reserva sigue en la misma plaza, la hoja indica que el asiento está reservado a partir de esa hora y detiene su reserva allí.
- Los administradores ven **Reservar para** y, para bloquear una plaza, **Gestionar recurso**.
- Cuando el periodo elegido incluye este momento, aparece un interruptor **Registrarse ahora mismo**, desactivado por defecto.

**Véase también:** [Registrarse ahora cuando ya está allí](#registrarse-ahora-cuando-ya-está-allí) · [Repetir una reserva](#repetir-una-reserva) · [Reservar para otra persona](#reservar-para-otra-persona)

<!-- anchor: user.reserve.walk-up -->
### Registrarse ahora cuando ya está allí

**Público:** Miembro · Administrador/a · Propietario

Usted está de pie junto a una plaza libre y quiere ocuparla ahora mismo. En el plano de hoy, la hoja de reserva ofrece dos acciones una junto a otra.

<p><img src="images/user-reserve-walk-up.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. Abra [Reservar](https://fdittgen-png.github.io/deskilo/#/reserve) en hoy, sin haber elegido otra hora, y toque una plaza libre.
2. En la parte superior de la hoja, elija **Reservar** o **Registrarse ahora**.
3. **Reservar** mantiene el periodo que ha elegido. **Registrarse ahora** cambia al periodo actual y le marca como presente.
4. Toque **Registrarse** para confirmar.

**Conviene saber**

- El registro se detiene donde empieza la siguiente reserva de esa plaza, y la hoja se lo indica.
- Un registro espontáneo debe empezar hoy.
- Donde las reservas son por media jornada, el registro termina con la media jornada en curso, o con el día cuando su periodo habitual es el día completo.

**Véase también:** [Registrar la llegada y la salida](#registrar-la-llegada-y-la-salida) · [Las reglas con las que se encuentra al reservar](#las-reglas-con-las-que-se-encuentra-al-reservar)

<!-- anchor: user.reserve.whole-space -->
### Reservar una mesa, una sala o una planta entera

**Público:** Miembro · Administrador/a · Propietario

Usted necesita la mesa entera, la sala entera o toda la planta, para una reunión o para un día. Los espacios configurados para ello pueden reservarse como un todo.

<p><img src="images/user-reserve-whole-space.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. En el plano, toque dos veces la mesa, la sala o la planta vacía. Para una planta también puede tocar **Reservar la planta**, el botón bajo el selector de planta.
2. La hoja nombra el espacio, el periodo y el **Precio por media jornada** cuando lo hay.
3. Toque **Registrarse** para ocuparlo ahora, o **Reservar** para reservarlo en el periodo indicado.
4. En la hoja de reserva que se abre, elija el periodo y toque **Reservar**.

**Conviene saber**

- Un miembro necesita el derecho a reservar espacios enteros; los propietarios y los administradores lo tienen. Sin él, la hoja dice **No tiene permiso para reservar una mesa, oficina o planta entera.**
- Un espacio entero no se puede reservar mientras una de sus plazas esté ocupada en ese periodo, y ninguna plaza se puede reservar mientras su mesa, sala o planta esté reservada como un todo.
- Cuando el propietario pide aprobación, la reserva de un espacio entero bloquea el espacio de inmediato y espera a los validadores; si la rechazan, se cancela.

**Véase también:** [Cuando una reserva está pendiente de confirmación](#cuando-una-reserva-está-pendiente-de-confirmación) · [Escanear un código de espacio](#escanear-un-código-de-espacio)

<!-- anchor: user.reserve.for-someone -->
### Reservar para otra persona

**Público:** Administrador/a · Propietario

Usted quiere reservar una plaza en nombre de un miembro. Los administradores pueden elegir al miembro en la hoja de reserva.

<p><img src="images/user-reserve-for-someone.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. Toque una plaza libre en [Reservar](https://fdittgen-png.github.io/deskilo/#/reserve) para abrir la hoja de reserva.
2. Abra **Reservar para** y elija al miembro.
3. El resumen dice ahora **Reserva para** ese miembro, y el botón cambia a **Enviar para confirmación**.
4. Toque **Enviar para confirmación**. Un mensaje indica **Enviado a** ese miembro **para confirmación**.

**Conviene saber**

- Para una persona sin cuenta, el botón dice **Reservar**: no puede confirmar, así que la reserva vale enseguida y un mensaje dice para quién es.
- El miembro tiene que aceptar antes de que la reserva exista. Encuentra la solicitud en su Calendario y en sus notificaciones.
- Una reserva hecha para otra persona nunca tiene el registro de llegada hecho y no se puede repetir.
- El campo **Reservar para** solo aparece si el propietario permite que los administradores reserven para los miembros. Para una planta entera, el propietario decide quién puede asignarla.

**Véase también:** [Cuando una reserva está pendiente de confirmación](#cuando-una-reserva-está-pendiente-de-confirmación) · [Decisiones que le esperan en el Calendario](#decisiones-que-le-esperan-en-el-calendario)

<!-- anchor: user.reserve.series -->
### Repetir una reserva

**Público:** Miembro · Administrador/a · Propietario

Usted se sienta en la misma plaza todos los martes, o todos los días laborables durante un mes. Una reserva repetida crea todas las fechas de una vez.

<p><img src="images/user-reserve-series.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. Abra la hoja de reserva sobre una plaza libre y el primer día que quiera.
2. Abra **Más opciones**.
3. En **Repetición**, elija **Cada día**, **Cada día laborable** o **Semanalmente**. Por defecto es **No se repite**.
4. Fije **Repetir hasta**, la última fecha. La hoja propone cuatro semanas por delante.
5. Toque **Reservar**. Un cuadro de diálogo le indica cuántas reservas se han creado.

**Conviene saber**

- Las fechas que no se han podido reservar se enumeran en el cuadro de diálogo y se omiten. Las demás se mantienen.
- Para cancelar una reserva repetida, abra una de sus fechas y elija **Cancelar esta ocurrencia** o **Cancelar esta y las siguientes**.
- También puede convertir una reserva única en repetida desde **Cambiar horario** en sus detalles.
- La repetición no se ofrece cuando reserva para otra persona.

**Véase también:** [Cambiar o cancelar una reserva](#cambiar-o-cancelar-una-reserva) · [La hoja de reserva](#la-hoja-de-reserva)

<!-- anchor: user.reserve.policies -->
### Las reglas con las que se encuentra al reservar

**Público:** Miembro · Administrador/a · Propietario

Usted ha intentado reservar y la app ha dicho que no, o se pregunta qué está permitido. Su propietario fija las reglas del espacio; esto es lo que usted ve de ellas.

| Regla | Qué ve |
|---|---|
| Horario de apertura y días abiertos | El plano y las vistas siguen la jornada de trabajo, de 08:00 a 17:00 por defecto, con la división de media jornada a las 12:00. Un día cerrado dice **Cerrado este día**. |
| Fuera del horario de apertura | Depende del espacio. Desactivado: **Las reservas fuera del horario de apertura no están permitidas.** Solo espontáneas: puede registrarse en el momento pero no reservar con antelación. Libre: permitido, nunca se cuenta ni se cobra. De pago: permitido y contado como uso, salvo un día en el que ya tenga una reserva normal. |
| Reservas pasadas | Una reserva en un día que ya ha terminado se rechaza, salvo que el propietario permita reservas pasadas: **Esta reserva está completamente en el pasado.** Antes en el mismo día se registra como una visita pasada. |
| Límites | Una reserva tiene un horizonte máximo (**Demasiado lejos**, 90 días por defecto), una duración mínima y una máxima (**Demasiado corta**, **Demasiado larga**) y termina el día en que empieza. |
| Un solo sitio a la vez | Por defecto puede tener una reserva en un periodo dado: **Ya tiene una reserva en ese periodo**. Un administrador puede permitirle más. |
| Límite de reservas | **Límite de reservas alcanzado** cuando tiene el máximo de reservas abiertas que se le permite. |
| Días de su plan | Cuando se agotan los días de su plan, se aplica el ajuste del propietario para usted: las reservas pueden detenerse, se le puede pedir que compre un paquete o se cobran los días adicionales. La hoja de reserva lo dice antes de que toque **Reservar**. |

**Pasos**

1. Cuando se rechaza un periodo, lea la línea roja bajo él en la hoja de reserva.
2. Cambie el día, la hora o la plaza, o consulte a un administrador.
3. Si sus días están agotados, abra [Dinero](https://fdittgen-png.github.io/deskilo/#/money) para ver su plan y, donde se ofrezca, toque **Solicitar medias jornadas extra**.

**Conviene saber**

- Las mismas reglas se aplican en el plano, en el centro Reservar, en un código escaneado y en el quiosco de pared.
- La app comprueba un periodo antes de ofrecerlo, así que la mayoría de los rechazos aparecen en la hoja y no después de tocar.

**Véase también:** [Políticas de reserva](#políticas-de-reserva) · [Reservas simultáneas](#reservas-simultáneas) · [Límite de reservas](#límite-de-reservas)

<!-- anchor: user.reserve.closed-days -->
### Días de cierre y festivos

**Público:** Miembro · Administrador/a · Propietario

Usted quiere saber por qué no se puede reservar un día. Su espacio está cerrado algunos días de la semana y en los días de cierre que el propietario ha añadido, como los festivos.

<p><img src="images/user-reserve-closed-days.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. Elija el día en [Reservar](https://fdittgen-png.github.io/deskilo/#/reserve). Un día cerrado muestra un aviso, **Cerrado este día**.
2. Toque el atajo del aviso, que dice «Mostrar» y el siguiente día abierto, para ir allí.
3. En **Mes**, los días cerrados dicen **Cerrado**; en **Semana** aparecen en gris con una marca; en **Día** se marcan como cerrados, bajo la entrada de la leyenda **Día cerrado**.
4. En el Calendario, los días cerrados aparecen sombreados, y un día que el propietario cerró por un motivo lo nombra.

**Conviene saber**

- En un día cerrado, las plazas llevan el símbolo de bloqueo y no se pueden reservar ni registrar en ellas la llegada.
- Los festivos aparecen exactamente igual que cualquier otro día de cierre.

**Véase también:** [Vista Mes](#vista-mes) · [Días de cierre](#días-de-cierre) · [Días de apertura](#días-de-apertura)

<!-- anchor: user.reserve.check-in -->
### Registrar la llegada y la salida

**Público:** Miembro · Administrador/a · Propietario

Usted llega a su plaza y, más tarde, se va. Registrarse indica que está allí; salir libera lo que ya no necesita.

<p><img src="images/user-reserve-check-in.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. Abra [Reservar](https://fdittgen-png.github.io/deskilo/#/reserve), busque el día de su reserva y toque su propia plaza, la marcada como **Mía**.
2. Toque **Registrarse**. Si está en gris, le indica cuándo se abre, por ejemplo «El check-in abre el 14 de mayo».
3. Cuando se vaya, toque de nuevo su plaza y toque **Salir**. El resto de la reserva queda liberado de inmediato para los demás.
4. La reserva dice entonces **Completada: salida registrada a las** y la hora.

**Conviene saber**

- El registro se abre 15 minutos antes del inicio, o un paso de cuadrícula antes cuando la cuadrícula es más gruesa. Donde las reservas son por media jornada, por día o por hora real, se abre durante todo el día de la reserva.
- Se cierra cuando termina la reserva: **Esta reserva ha terminado — ya no es posible registrarse.**
- Si todavía tiene un registro activo en otro sitio, salga primero de allí.
- Con el registro y la salida automáticos activados, una reserva en la que nadie registró la llegada ni la salida se completa sola una vez pasada su hora. Sin ellos, una reserva sin registro de llegada dice **Este periodo terminó sin registro de llegada.**
- En un quiosco de pared se registra con su credencial; véase [Su credencial](#su-credencial) y [Registro con credencial NFC](#registro-con-credencial-nfc).

**Véase también:** [Escanear un código de espacio](#escanear-un-código-de-espacio) · [Cambiar o cancelar una reserva](#cambiar-o-cancelar-una-reserva)

<!-- anchor: user.reserve.scan -->
### Escanear un código de espacio

**Público:** Miembro · Administrador/a · Propietario

Usted está ante una mesa, una sala o un asiento que lleva una tarjeta QR, o una silla con una etiqueta NFC. Escanear muestra lo que puede hacer allí, sin buscar en el plano.

<p><img src="images/user-reserve-scan.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. En [Reservar](https://fdittgen-png.github.io/deskilo/#/reserve), toque **Escanear un código de espacio**, el icono del escáner en la parte superior de la pantalla.
2. Apunte la cámara a la tarjeta, o escriba el número impreso en **Código** y toque **Confirmar**. Acerque el teléfono a la etiqueta NFC de una silla cuando el dispositivo lo admita.
3. Para un asiento, elija **Registrarse**, **Reservar** o **Salir**, las mismas acciones que en el quiosco, sin el paso de la credencial.
4. Para una mesa, una oficina o una planta, la hoja muestra su estado, su periodo y su **Precio por media jornada**; toque **Registrarse**, **Reservar** o **Ver en el plano**.

**Conviene saber**

- Si otra persona tiene el espacio, la hoja dice quién y ofrece escribirle un mensaje.
- Un código que no es de este espacio de trabajo dice **No es un código de espacio de este espacio de trabajo.** Un espacio eliminado dice **Este código ya no corresponde a ningún espacio aquí.**
- En un navegador la cámara no está disponible: escriba el código. Una etiqueta NFC solo identifica asientos.
- El icono del escáner solo aparece cuando su espacio usa códigos QR.

**Véase también:** [Reservar una mesa, una sala o una planta entera](#reservar-una-mesa-una-sala-o-una-planta-entera) · [Registrar la llegada y la salida](#registrar-la-llegada-y-la-salida)

<!-- anchor: user.reserve.change -->
### Cambiar o cancelar una reserva

**Público:** Miembro · Administrador/a · Propietario

Sus planes han cambiado. Puede mover una reserva, acortarla, alargarla o cancelarla, siempre que no se haya utilizado.

<p><img src="images/user-reserve-change.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. Abra la reserva: tóquela en la vista **Día** o **Semana**, en el Calendario, o toque **Detalles** en el mensaje que sigue a una reserva.
2. Para una reserva que no ha empezado, toque **Cambiar horario** para elegir otro periodo, o **Cancelar reserva** para eliminarla. En el Calendario también puede [arrastrarla a su nuevo horario](#mover-o-alargar-una-reserva-en-el-calendario).
   Una reserva de asiento ofrece también **Cambiar de lugar**: toque un asiento libre en el plano y la reserva se traslada allí en un solo paso, con su horario. No se cancela nada, así que el lugar que tenía no se pierde por el camino.
3. Para una reserva repetida, elija **Cancelar esta ocurrencia** o **Cancelar esta y las siguientes**.
4. En una reserva con la que ha registrado su llegada, **Quedarse más tiempo** y **Terminar antes** aparecen cuando las reglas del espacio permiten un final posterior o anterior. El inicio no se mueve.
5. Para una reserva ya empezada, con llegada registrada o completada, y si su espacio permite las solicitudes de eliminación, toque **Solicitar eliminación**, indique un motivo si lo desea y toque **Enviar solicitud**.

**Conviene saber**

- **Solicitar eliminación** no elimina nada: un propietario o un administrador decide si solo se olvidó el registro de llegada, en cuyo caso la reserva se mantiene, o si la reserva no se utilizó nunca, en cuyo caso se elimina.
- Un administrador, o quien tenga el derecho de gestionar las reservas, hace lo mismo con la reserva de otra persona: desde el plano, el Calendario o la página del miembro se abre la misma ficha. Indica de quién es la reserva y ofrece **Cambiar horario**, **Cambiar de lugar** y **Cancelar reserva**. Se avisa al miembro. Una reserva alquilada solo se puede cancelar así.
- Si el alquiler de una reserva ya figura en una factura, la aplicación nombra esa factura antes de cancelar la reserva.
- Una reserva que espera una decisión conserva hasta entonces su lugar y su horario. Se puede cancelar.
- Donde las reservas de una mesa entera, una sala o una planta requieren una aprobación, una reserva así no recibe más tiempo: haga una nueva reserva.
- **Ver en el plano** salta a la plaza en el plano.

**Véase también:** [Registrar la llegada y la salida](#registrar-la-llegada-y-la-salida) · [Guardar una reserva en su propio calendario](#guardar-una-reserva-en-su-propio-calendario) · [Repetir una reserva](#repetir-una-reserva)

<!-- anchor: user.reserve.awaiting -->
### Cuando una reserva está pendiente de confirmación

**Público:** Miembro · Administrador/a · Propietario

Una reserva o una solicitud dice **pendiente de confirmación**. No significa que algo haya salido mal: alguien tiene todavía que decir que sí.

**Pasos**

1. Mire qué está esperando: el Calendario lo enumera con las palabras **pendiente de confirmación**, y una decisión dirigida a usted aparece en **Avisos**. La propia reserva muestra **A la espera de una decisión** en el Calendario, en sus reservas y en la página del miembro.
2. Si le toca decidir a usted, toque allí **Aceptar** o la cruz.
3. Si espera a otra persona, no tiene que hacer nada; la respuesta llega como notificación y en el Calendario.

Lo que espera una confirmación:

- Una reserva que un administrador ha hecho para usted: usted la confirma.
- Una reserva de un espacio entero, cuando el propietario pide a los validadores que la aprueben. El espacio permanece bloqueado mientras espera, y un rechazo cancela la reserva.
- Una solicitud para eliminar una reserva que ya ha empezado, tiene la llegada registrada o se ha completado.

**Conviene saber**

- Quién puede validar y cuántos deben estar de acuerdo es una regla del propietario; véase [Reglas de validación](#reglas-de-validación-dominio-por-dominio).
- Una solicitud muestra su avance, por ejemplo 1/2 validaciones, y más tarde su resultado: validada, rechazada, denegada o caducada.

**Véase también:** [Reservar para otra persona](#reservar-para-otra-persona) · [Decisiones que le esperan en el Calendario](#decisiones-que-le-esperan-en-el-calendario)

<!-- anchor: user.reserve.calendar -->
### La pestaña Calendario

**Público:** Miembro · Administrador/a · Propietario

Usted quiere todo lo que tiene fecha en un solo lugar: sus reservas, clases, avisos, mensajes y pagos pendientes. El Calendario muestra cada cosa en su día y a su hora, y cada entrada abre su origen.

<p><img src="images/user-reserve-calendar.es.b800f8256.jpg" width="280"></p>

**Pasos**

1. Abra [Calendario](https://fdittgen-png.github.io/deskilo/#/calendar). **Mi calendario** contiene sus propias fechas; **Plazas** muestra quién tiene cada plaza. Quien planifica las clases tiene además **Clases**.
2. Avance con las flechas, o deslice hacia un lado en el teléfono. **Hoy** le devuelve al día de hoy.
3. Toque una entrada para abrirla: una reserva abre sus detalles, un mensaje su conversación, una factura su hoja.
4. Para reservar, toque un hueco libre en **Plazas**: **Nueva reserva** se abre con la plaza y la hora.

**Conviene saber**

- Todos en el espacio ven las reservas en **Plazas**, porque el plano muestra la ocupación a todos. Los mensajes y el dinero permanecen privados para usted y para las personas que las reglas del espacio permitan.
- Con el permiso de finanzas o de miembros, usted abre el calendario de otro miembro en **Filtros**. Lo que el servidor no permite se nombra encima de los días y nunca parece un día vacío.
- El trabajo de proyecto figura en el Calendario en su día y abre su proyecto: el trabajo con hora, a esa hora; un evento sin hora, al principio de su día. Si usted emite facturas desde Ventas, ve el trabajo de toda la empresa. Los demás miembros de un equipo ven sus propios eventos y tiempos, que llevan a la página **Tiempo**.
- Su espacio puede limitar el Calendario a las reservas o a una lista.

**Véase también:** [Día, semana, mes y lista en el Calendario](#día-semana-mes-y-lista-en-el-calendario) · [Mover o alargar una reserva en el Calendario](#mover-o-alargar-una-reserva-en-el-calendario) · [Guardar una reserva en su propio calendario](#guardar-una-reserva-en-su-propio-calendario)

<!-- anchor: user.reserve.calendar-views -->
### Día, semana, mes y lista en el Calendario

**Público:** Miembro · Administrador/a · Propietario

Usted quiere ver un día, una semana o un mes de un vistazo, o leerlos como lista.

<p><img src="images/user-reserve-calendar-views.es.b800f8256.jpg" width="280"></p>

**Pasos**

1. Elija **Día**, **3 días**, **Semana** o **Mes** encima de los días. Donde hay poco sitio, las opciones están tras el botón **Vista**.
2. Elija la forma: **Calendario** pone las entradas en sus horas, **Lista** las pone una debajo de otra y, en **Plazas**, **Por plaza** da una fila a cada plaza.
3. En **Mes**, toque un día: en el teléfono sus entradas aparecen debajo del mes; en el ordenador se abre el día.
4. Los días y las horas de cierre aparecen sombreados; un día cerrado por un motivo lo nombra.

**Conviene saber**

- Las entradas de una misma hora aparecen una junto a otra. Cuando un día contiene más de las que caben, un número dice cuántas; tóquelo para verlas todas.
- El Calendario muestra también la fecha de vencimiento de un pago y cada gasto programado que vence.
- Con el teclado: T va a hoy, D, W y M eligen día, semana y mes, A la lista. Las flechas van de entrada en entrada e Intro abre una.
- Mantenga pulsada la tecla Ctrl y gire la rueda del ratón para agrandar o reducir las horas.

**Véase también:** [La pestaña Calendario](#la-pestaña-calendario) · [Días de cierre y festivos](#días-de-cierre-y-festivos)

<!-- anchor: user.reserve.calendar-move -->
### Mover o alargar una reserva en el Calendario

**Público:** Miembro · Administrador/a · Propietario

Sus planes han cambiado. Tome la reserva en el Calendario y póngala donde debe estar; por el camino no se cancela nada.

**Pasos**

1. Abra [Calendario](https://fdittgen-png.github.io/deskilo/#/calendar) y muestre los días que necesita.
2. Arrastre la reserva a su nuevo día o a su nueva hora. En el teléfono, manténgala pulsada hasta que se levante y muévala después.
3. Para alargarla o acortarla, tire de su final.
4. Para otra plaza, elija **Por plaza** en **Plazas** y arrastre la reserva a la fila de esa plaza.
5. Un mensaje confirma el nuevo horario. **Deshacer** devuelve la reserva a su sitio.

**Conviene saber**

- Mientras la sostiene, el Calendario dice si cabe. Si la plaza está ocupada o el espacio está cerrado, no cambia nada.
- Usted mueve sus propias reservas. Quien tiene el derecho de gestionar las reservas mueve las de todos; la app pregunta antes, porque se avisa al miembro.
- Una reserva que ha empezado conserva su inicio y su plaza. La que espera una decisión y la que está alquilada se quedan como están.
- Con el teclado: la barra espaciadora toma la reserva, las flechas la llevan, con Mayús solo su final, la barra espaciadora la suelta y Esc la devuelve.

**Véase también:** [Cambiar o cancelar una reserva](#cambiar-o-cancelar-una-reserva) · [Día, semana, mes y lista en el Calendario](#día-semana-mes-y-lista-en-el-calendario)

<!-- anchor: user.reserve.calendar-decisions -->
### Decisiones que le esperan en el Calendario

**Público:** Miembro · Administrador/a · Propietario

Se le ha pedido que confirme algo. El número en **Avisos** del Calendario dice cuántas decisiones le esperan.

<p><img src="images/user-reserve-calendar-decisions.es.b254ff59b.jpg" width="280"></p>

**Pasos**

1. Abra [Calendario](https://fdittgen-png.github.io/deskilo/#/calendar) y elija **Avisos**. Cada decisión en espera es una tarjeta con un texto breve y la fecha en que se envió.
2. Lea la tarjeta. Puede mostrar cuántas validaciones tiene, por ejemplo 1/2 validaciones.
3. Toque **Aceptar** para dar su conformidad, o la cruz para rechazar.

**Conviene saber**

- Una vez respondida, la decisión queda en la lista con su resultado.
- Si su Calendario no tiene **Avisos**, las decisiones aparecen encima de **Mi calendario**, bajo **Por decidir**.

**Véase también:** [Cuando una reserva está pendiente de confirmación](#cuando-una-reserva-está-pendiente-de-confirmación) · [Reglas de validación](#reglas-de-validación-dominio-por-dominio)

<!-- anchor: user.reserve.calendar-filters -->
### Filtrar el Calendario

**Público:** Miembro · Administrador/a · Propietario

Usted solo busca reservas, o una sola sala. **Filtros** muestra lo que necesita y deja fuera el resto.

<p><img src="images/user-reserve-calendar-filters.es.b800f8256.jpg" width="280"></p>

**Pasos**

1. Abra **Mi calendario**, **Plazas** o **Clases** y toque **Filtros**.
2. En **Mi calendario**, elija uno o varios tipos, como **Reservas**, **Clases** o **Pagos por vencer**; **Todos** muestra todos los tipos. En **Plazas**, elija el nivel, el tipo de plaza, el miembro o el estado; en **Clases**, la clase, el profesional o la sala.
3. Lo que ha elegido aparece encima de los días. Toque su cruz para quitarlo. Si viene de un lugar concreto, por ejemplo desde el contrato de alquiler, ahí aparece **Lugar** con su nombre.

**Conviene saber**

- Los tipos que se ofrecen dependen de lo que su espacio tenga activado, por ejemplo las validaciones.
- Con las clases activadas, **Clases** muestra las clases que usted reservó, espera o imparte, con su sala y su hora. Toque una para abrirla.
- Un enlace a la página abre los mismos días en la misma vista.

**Véase también:** [La pestaña Calendario](#la-pestaña-calendario) · [Día, semana, mes y lista en el Calendario](#día-semana-mes-y-lista-en-el-calendario)

<!-- anchor: user.reserve.calendar-file -->
### Guardar una reserva en su propio calendario

**Público:** Miembro · Administrador/a · Propietario

Usted quiere una reserva, o todo lo que hay en la pantalla, en el calendario de su teléfono o de su ordenador. La app escribe un archivo de calendario estándar que Google, Outlook, Apple y otros importan.

<p><img src="images/user-reserve-calendar-file.es.b800f8256.jpg" width="280"></p>

**Pasos**

1. Para una reserva, ábrala y toque **Guardar archivo de calendario**. Lea la vista previa: el **Evento**, **Cuándo**, **Lugar**, **Estado** y el nombre del **Archivo**. Abra **Contenido del archivo** para leer el propio archivo.
2. Toque **Guardar**. La app guarda el archivo, normalmente en su carpeta de descargas, y le dice dónde; ábralo con su calendario.
3. Para todo lo que hay en la pantalla, abra el [Calendario](https://fdittgen-png.github.io/deskilo/#/calendar), elija los días y los filtros y toque **Guardar como archivo de calendario** en el menú encima de los días.

**Conviene saber**

- El archivo de una reserva contiene la hora, el lugar, el nombre del espacio y si la reserva está confirmada o cancelada. Ningún importe, ningún nombre, ninguna dirección de correo. El archivo del Calendario dice lo que dice la pantalla, con nombres e importes.
- Es una instantánea: si una reserva cambia más tarde, un archivo ya guardado no cambia.
- Si la reserva cambió entre la vista previa y **Guardar**, no se escribe nada y la vista previa se actualiza.
- Su propietario puede desactivar esta función.

**Véase también:** [Cambiar o cancelar una reserva](#cambiar-o-cancelar-una-reserva) · [La pestaña Calendario](#la-pestaña-calendario)

<!-- anchor: user.collaborate.overview -->
## Colaborar: miembros, solicitudes, mensajes y la red más amplia

En este capítulo:
- [El directorio de Miembros](#el-directorio-de-miembros) y [la página de un miembro](#la-página-de-un-miembro)
- [Escribir a un miembro](#escribir-a-un-miembro)
- [Eventos y confirmaciones](#eventos-y-confirmaciones), [aceptar o rechazar](#aceptar-o-rechazar-una-solicitud) y [Lo que te espera](#lo-que-te-espera)
- [Reglas de validación, dominio por dominio](#reglas-de-validación-dominio-por-dominio) (administradores y propietarios)
- [Mensajes](#mensajes), [nuevas conversaciones y grupos](#iniciar-una-conversación-o-un-grupo), [solicitudes de mensaje](#solicitudes-de-mensaje) y [bloqueo](#bloquear-a-alguien)
- [Notificaciones](#notificaciones)
- [Descubrir](#descubrir), [su perfil público](#su-perfil-público) y [sus visitas como invitado](#sus-visitas-como-invitado)

<!-- anchor: user.collaborate.directory -->
### El directorio de Miembros

**Público:** Miembro · Administrador/a · Propietario

Usted quiere ver quién está en su espacio, quién está hoy y quién está a punto de llegar.

<p><img src="images/user-collaborate-directory.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. Abra [Miembros](https://fdittgen-png.github.io/deskilo/#/directory) desde el menú (o desde la barra inferior si eligió el estilo de navegación clásico).
2. Lea cada tarjeta: foto o iniciales, nombre, insignia de rol (**Propietario** o **Administrador/a**; los miembros sin más no llevan ninguna), la línea de estado de la persona y dos pequeños chips.
3. Lea los chips. El primero es la reserva: **Presente** con la plaza, **Reservado ahora**, o la siguiente reserva (día, hora, plaza). El segundo dice **En línea**, o cuándo se vio por última vez a la persona.
4. Toque una tarjeta para abrir [la página del miembro](#la-página-de-un-miembro).
5. Tire de la lista hacia abajo para actualizarla.

**Conviene saber**

- Solo se enumeran los miembros activos, por orden alfabético.
- La lista no muestra ninguna dirección de correo. Los administradores y los propietarios encuentran a una persona por su dirección y la leen en la página de esa persona. Los miembros no ven ninguna dirección: entre miembros, el contacto sigue siendo voluntario.
- Los grupos de WhatsApp que son para usted aparecen sobre la lista. Un toque abre el grupo en WhatsApp; en el menú de la línea están **Ya estoy dentro** y **El enlace no funciona**.
- Si dice **Ya estoy dentro**, más adelante se da su nombre a quienes gestionan los grupos cuando el grupo ya no es para usted. DesKilo pregunta antes de anotarlo.

**Véase también:** [La página de un miembro](#la-página-de-un-miembro) · [Escribir a un miembro](#escribir-a-un-miembro)

<!-- anchor: user.collaborate.member-page -->
### La página de un miembro

**Público:** Miembro · Administrador/a · Propietario

Usted quiere saber si un compañero está, cuándo vendrá la próxima vez y cómo localizarle.

<p><img src="images/user-collaborate-member-page.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. Toque una tarjeta en [Miembros](https://fdittgen-png.github.io/deskilo/#/directory).
2. Lea la tarjeta superior: foto, rol, presencia y la línea de estado de la propia persona. Más abajo puede ver desde cuándo es miembro.
3. Lea **Ahora mismo**: si la persona ha registrado su llegada, si tiene una reserva en este minuto o cuándo es su próxima reserva. Toque una reserva para abrirla.
4. Use los botones: **Mensajes**, **Chatear por WhatsApp** y, para los administradores, **Correo**.

**Conviene saber**

- **Contacto** muestra un número de WhatsApp solo cuando la persona ha elegido compartirlo.
- Cuando puede verlas, las cifras de dinero (facturas abiertas, pagos, el mes en curso) figuran en la misma página. Siempre ve las suyas; las de otra persona, solo con el derecho a ver las finanzas.
- Los administradores y los propietarios disponen además de una zona **Gestionar** con **Membresía**, **Reglas de reserva**, **Facturación** y **Tarjetas y acceso**, y cada fila muestra su valor actual.

**Véase también:** [Escribir a un miembro](#escribir-a-un-miembro) · [Las acciones del miembro](#las-acciones-del-miembro)

<!-- anchor: user.collaborate.contact -->
### Escribir a un miembro

**Público:** Miembro · Administrador/a · Propietario

Usted quiere preguntarle algo a un compañero sin salir del espacio.

<p><img src="images/user-collaborate-contact.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. Abra [Miembros](https://fdittgen-png.github.io/deskilo/#/directory), toque una tarjeta para abrir la página del miembro y toque **Mensajes**.
2. Escriba en el campo **Su mensaje**.
3. Toque **Enviar**.

**Conviene saber**

- Los mensajes se leen del más antiguo al más reciente, bajo separadores de día. Una marca bajo su mensaje significa que se ha entregado; una doble marca azul significa que se ha leído.
- Toque los **…** junto a una burbuja para ver las acciones del mensaje (reaccionar con un emoji, destacar, copiar, editar dentro de 15 minutos, reenviar, eliminar). El botón del clip adjunta una reserva o un espacio; la otra persona ve un enlace que lo abre.
- Esto requiere la función **Notificaciones entre miembros** de su espacio.

**Véase también:** [Mensajes](#mensajes)

<!-- anchor: user.collaborate.events -->
### Eventos y confirmaciones

**Público:** Miembro · Administrador/a · Propietario

Usted quiere ver lo que ha ocurrido en el espacio y lo que espera una respuesta.

<p><img src="images/user-collaborate-events.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. Toque **Eventos** en la barra superior (el icono de bandeja con un número), o abra [Eventos](https://fdittgen-png.github.io/deskilo/#/events) desde el menú. La página se abre en **Avisos**.
2. Lea **Por decidir** arriba del todo: las solicitudes que le necesitan. Lo que espera a otra persona está plegado bajo **A la espera de otras personas**; tóquelo para ver a quién.
3. Lea el flujo de debajo. Cada fila dice lo que ha ocurrido; un reloj de arena significa pendiente, una marca verde significa confirmado. Las filas de dinero muestran quién las validó y cuándo.
4. Toque **Filtrar** y acote el flujo con los chips: **Todos**, **Mensajes**, **Reserva**, **Registros**, **Dinero**, **Miembros**, y después **No leídos** o **Leído**.
5. Toque **Tipo**, **Fecha** o **Miembro** junto a **Agrupar por** para plegar el flujo en grupos; toque el símbolo de grupo para volver a la lista plana.

**Conviene saber**

- Se crea un evento cada vez que algo se reserva, se cambia o se cancela, se registra un pago o un gasto, se solicitan medias jornadas extra o una eliminación, cambia un rol o alguien se une.
- Los miembros ven sus propios eventos; los administradores y los propietarios ven los de todos.
- Su filtro se recuerda. El botón Filtrar dice cuántos chips están activos. El número del botón Eventos es lo que usted tiene que decidir más lo nuevo; la página muestra el mismo número.
- **Abrir mi mensajería**, junto al filtro, le lleva a sus [conversaciones](#mensajes).

**Véase también:** [Aceptar o rechazar una solicitud](#aceptar-o-rechazar-una-solicitud) · [Reglas de validación](#reglas-de-validación-dominio-por-dominio)

<!-- anchor: user.collaborate.accept -->
### Aceptar o rechazar una solicitud

**Público:** Miembro · Administrador/a · Propietario

Alguien le ha pedido que confirme algo, y usted quiere responder.

<p><img src="images/user-collaborate-accept.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. Abra [Eventos](https://fdittgen-png.github.io/deskilo/#/events).
2. Busque la solicitud bajo **Por decidir**.
3. Toque **Aceptar**. O toque la cruz roja, escriba un **Motivo (opcional)** y toque **Rechazar**.

**Conviene saber**

- **El motivo de un rechazo** se puede dar en cualquier tipo de solicitud, y puede quedar vacío. Quien lo pidió lo lee junto a su solicitud, igual que todas las demás personas que pueden ver esa solicitud.
- Cuando un administrador hace algo por usted (reserva una plaza, registra su pago), queda pendiente hasta que usted lo confirme. Lo que hace usted por sí mismo nunca necesita su propia confirmación.
- Nadie confirma su propia solicitud: espera a otra persona, o a la excepción de la regla. La única otra excepción: un propietario que es la única persona que puede decidir la decide ([reglas de validación](#reglas-de-validación-dominio-por-dominio)).
- Su propia solicitud en espera dice qué se propuso y **A la espera de:** con los nombres. Si muestra **Retirar**, puede recuperarla mientras no esté decidida: nada cambia y ya no se pregunta a nadie. Una reserva o un gasto se recupera donde usted lo hizo; al cancelar una reserva se retira también su solicitud.
- Si usted es el propietario y nadie más puede decidir, la solicitud ofrece **Decidirlo usted mismo**, y la lista de lo que le espera la muestra. La decisión queda registrada como tomada a solas. Una persona invitada que aún no se ha unido, un miembro en pausa y un miembro sin acceso no cuentan. En cuanto una segunda persona puede decidir, su próxima solicitud la espera.
- En un lado de prueba que nunca fue real, el propietario decide su propia solicitud aunque otra persona pudiera hacerlo: véase [Para qué sirve un espacio de prueba](#para-qué-sirve-un-espacio-de-prueba).
- Una reserva, un pago, un servicio o la eliminación de un registro de uso que usted introduce para una persona con cuenta espera a esa persona, también si está en pausa o se ha ido. La solicitud lo dice, y usted puede recuperarla.
- Tras siete días sin respuesta, un acto que crea o modifica algo (un administrador que reserva por usted, por ejemplo) se confirma automáticamente; una eliminación, un cargo o el tiempo de un miembro en un proyecto caduca en su lugar.
- Una fila puede mostrar un avance como «1/2 validaciones» cuando la regla pide varias.

**Véase también:** [Eventos y confirmaciones](#eventos-y-confirmaciones) · [Validaciones requeridas](#validaciones-requeridas)

<!-- anchor: user.collaborate.attention -->
### Lo que te espera

**Público:** Miembro · Administrador/a · Propietario

Usted quiere un solo lugar que responda: ¿hay algo que me necesite hoy?

**Pasos**

1. Abra [Lo que te espera](https://fdittgen-png.github.io/deskilo/#/attention) desde el menú. En la vista general, **Pendiente** muestra las cinco primeras líneas y dice cuántas tareas son («Se muestran 5 de 6 tareas»); «Ver las 6» abre la lista entera.
2. Lea el resumen de arriba («3 cosas le esperan») y luego las líneas bajo sus títulos: **Dinero que sale**, **Una persona que espera**, **Trabajo que espera**, **Un mes que se cierra**, **Configuración que no hace lo que dice** y, al final, **Para usted**. Cada título indica cuántas líneas tiene. Los retrasos más costosos van primero, y bajo un título va primero lo vencido o lo que lleva más tiempo esperando.
3. Toque una línea para ocuparse de ella: abre la pantalla donde se hace el trabajo.

**Conviene saber**

- Esta pantalla existe solo cuando su espacio ha activado la función **Lo que le espera**; sin ella, la dirección lleva de vuelta a la página de inicio, y la vista general muestra sus primeras líneas sin el botón «Ver las …».
- Una línea representa un tipo de trabajo: «Admitir a 2 personas que piden unirse» es una línea para dos personas, mientras que cada solicitud por confirmar es una línea aparte. Cuando no hay nada en espera, la pantalla dice **Nada le espera**.
- Solo ve el trabajo que puede hacer: una línea requiere que su función esté activada y el permiso de la pantalla que abre. Además de las solicitudes por confirmar y las personas que piden unirse, la lista reúne el dinero (documentos de compra por decidir, plazas de clase aún sin pagar, movimientos bancarios por conciliar, declaraciones de IVA por presentar, informes de liquidación y facturas electrónicas de proveedor por revisar, el «Por hacer» de la facturación), el stock (artículos en su punto de pedido, recuentos por aprobar o hacer, traspasos por recibir) y las personas (solicitudes sobre datos personales, vínculos que otras empresas pidieron).
- **Para usted** reúne su propio trabajo en esta empresa, después de todo lo que la empresa espera: una plaza de clase que se le ofrece, para tomar antes de que termine la oferta (abre las clases); una de sus reservas sin respuesta (abre la página de reservas, que vuelve a preguntar al servidor); sus documentos de esta empresa aún por pagar, y el que vence primero decide dónde se sitúa la línea (abre sus finanzas para esta empresa); las solicitudes de mensaje por aceptar o ignorar (abren sus mensajes); y su acceso a los asistentes que termina pronto. Un miembro sin ningún otro permiso solo ve esta sección.
- Cuando no se pudo leer una parte de la lista, una línea encima de los títulos lo dice («No se pudo leer 1 parte: puede faltar algo»); toque la línea de esa parte para leerla de nuevo. El resto de la lista se muestra igualmente.
- También muestra la configuración pendiente: «Por configurar: …» por cada ámbito obligatorio de la lista de preparación que no está listo (solo para quien configura el espacio), y «… funciones activadas esperan «…»» cuando una función desactivada retiene otras. Un toque abre la pantalla donde se configura, o **Funciones**.

**Véase también:** [Eventos y confirmaciones](#eventos-y-confirmaciones)

<!-- anchor: user.validation.overview -->
### Reglas de validación, dominio por dominio

**Público:** Propietario

Usted decide, para cada tipo de acto, si una persona debe confirmarlo primero y quién.

<p><img src="images/user-validation-overview.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. Abra [Reglas de validación](https://fdittgen-png.github.io/deskilo/#/validation) (también está en Ajustes).
2. Lea los tres grupos: **Dinero**, **Reservas** y **Personas y roles**. Cada uno indica qué permanece sin cambios hasta que se acepta el acto.
3. Lea una tarjeta de izquierda a derecha: alguien lo pide, las personas que pueden validar, entra en vigor. Una tarjeta dice **Hereda la predeterminada** o **Personalizada**.
4. Toque una tarjeta para editar su regla. Toque **Regla predeterminada** para cambiar lo que heredan todas las demás tarjetas.

**Conviene saber**

- Una regla abarca actos como pagos, gastos, servicios, medias jornadas extra, eliminaciones de reservas, reservas, registros tardíos en una clase, sustitutos para una sesión, cambios de rol, nuevos miembros, facturas, reembolsos y cambios de suscripción.
- Cada decisión es un evento: quién decidió, cuándo y sobre qué. Nada se valida en silencio.
- El aviso de la parte superior se aplica a todas las reglas: **Nadie valida lo propio**. Un propietario que es la única persona que puede decidir lo hace, y queda registrado.
- Cada tarjeta dice quién puede decidir ahora: **Pueden decidir ahora:** con los nombres, o **Solo usted: decide lo suyo**. Una regla que pide más personas de las que usted tiene se queda como la escribió, y su tarjeta lo dice, por ejemplo «2 aprobaciones, pero solo 1 persona puede aprobar».
- Necesita el permiso para configurar las reglas de validación; los propietarios siempre lo tienen.

**Véase también:** [Validaciones requeridas](#validaciones-requeridas) · [La matriz de roles](#la-matriz-de-roles)

<!-- anchor: user.validation.required-count -->
### Validaciones requeridas

**Público:** Propietario

Usted elige cuántas personas deben confirmar antes de que el acto siga adelante.

<p><img src="images/user-validation-required-count.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. Toque una tarjeta en [Reglas de validación](https://fdittgen-png.github.io/deskilo/#/validation).
2. Toque el más o el menos junto a **Validaciones requeridas**.
3. Toque **Guardar**.

**Conviene saber**

- Una es el caso habitual; dos es frecuente para el dinero.
- Si pide más validaciones que personas que pueden darlas, la hoja avisa **No hay suficientes validadores elegibles.** y no guarda: una regla que nadie puede cumplir bloquearía el acto para siempre.

**Véase también:** [Quién puede validar](#quién-puede-validar)

<!-- anchor: user.validation.who-may -->
### Quién puede validar

**Público:** Propietario

Usted elige qué personas pueden dar la confirmación.

<p><img src="images/user-validation-who-may.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. Toque una tarjeta en [Reglas de validación](https://fdittgen-png.github.io/deskilo/#/validation).
2. Bajo **Quién valida**, elija **Admins**, **Personas designadas** o **Todos los miembros**.
3. Para **Admins**, deje activado **Los admins pueden validar** y elija **Todos los admins** o toque los nombres de administradores concretos. Desactívelo y solo validan los propietarios.
4. Para **Personas designadas**, elija exactamente a las personas que quiera.
5. Toque **Guardar**.

**Conviene saber**

- El propietario siempre puede validar.
- Una lista nominal es una decisión deliberada: quien más tarde se convierta en administrador no se añade a ella.
- La elección del alcance aparece cuando su espacio tiene activada la función de ámbitos de validación; si no, una regla funciona con los administradores.

**Véase también:** [Se requiere un propietario](#se-requiere-un-propietario)

<!-- anchor: user.validation.owner-required -->
### Se requiere un propietario

**Público:** Propietario

Para algunos actos no basta la aprobación de un administrador.

<p><img src="images/user-validation-owner-required.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. Toque una tarjeta en [Reglas de validación](https://fdittgen-png.github.io/deskilo/#/validation).
2. Active **El propietario siempre debe validar**.
3. Toque **Guardar**.

**Conviene saber**

- Entonces al menos una de las confirmaciones procede de un propietario, diga lo que diga el número requerido. La tarjeta muestra «y el propietario, siempre».

**Véase también:** [Validaciones requeridas](#validaciones-requeridas) · [Un propietario puede confirmar su propia solicitud](#un-propietario-puede-confirmar-su-propia-solicitud)

<!-- anchor: user.validation.owner-self -->
### Un propietario puede confirmar su propia solicitud

**Público:** Propietario

Otras personas podrían decidir y usted, como propietario, quiere resolver de todos modos sus propias solicitudes. Si está solo en su espacio no necesita ningún interruptor: la solicitud ofrece **Decidirlo usted mismo**.

<p><img src="images/user-validation-owner-self.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. Toque una tarjeta en [Reglas de validación](https://fdittgen-png.github.io/deskilo/#/validation).
2. Active **La propiedad puede validar lo propio**.
3. Toque **Guardar**.

**Conviene saber**

- Desactivado, la solicitud de un propietario espera a otra persona, salvo que nadie más pueda decidirla y la regla pida una sola persona: entonces la decide el propietario, y queda registrado. Activado, el propietario la resuelve aunque otra persona pudiera hacerlo.
- Es una excepción solo del propietario: un administrador nunca valida su propio acto.
- El interruptor aparece cuando su espacio tiene activada la función de cadena de validación.

**Véase también:** [Validar automáticamente la solicitud de un propietario](#validar-automáticamente-la-solicitud-de-un-propietario)

<!-- anchor: user.validation.sequential -->
### Una tras otra

**Público:** Propietario

Usted quiere que las confirmaciones se recojan en orden, de modo que la segunda persona vea la decisión de la primera.

<p><img src="images/user-validation-sequential.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. Toque una tarjeta en [Reglas de validación](https://fdittgen-png.github.io/deskilo/#/validation).
2. Active **Una tras otra**.
3. Toque **Guardar**.

**Conviene saber**

- La siguiente validación se solicita cuando la anterior ha pasado, y el rastro de validación numera cada paso.
- Es más lento; úselo cuando el orden importa.
- En las reglas de dinero también puede fijar **Solo por encima de este importe**: los importes menores se aplican de inmediato. El importe está en la moneda de su espacio, con sus decimales. Un texto que no es un importe no se guarda.

**Véase también:** [Validaciones requeridas](#validaciones-requeridas)

<!-- anchor: user.validation.auto-validate-owner -->
### Validar automáticamente la solicitud de un propietario

**Público:** Propietario

Usted no quiere un aviso por una cuestión que ya está cerrada.

<p><img src="images/user-validation-auto-validate-owner.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. En [Reglas de validación](https://fdittgen-png.github.io/deskilo/#/validation), toque la tarjeta **Eliminación de reserva**.
2. Active **Los propietarios eliminan sin validación**.
3. Toque **Guardar**.

**Conviene saber**

- La solicitud de eliminación de un propietario se resuelve entonces por sí sola y queda marcada como **Validado automáticamente** en el flujo, de modo que el rastro no se interrumpe.
- Este interruptor existe solo en la regla **Eliminación de reserva**, y está desactivado por defecto.

**Véase también:** [Validar automáticamente la solicitud de un administrador](#validar-automáticamente-la-solicitud-de-un-administrador)

<!-- anchor: user.validation.auto-validate-admin -->
### Validar automáticamente la solicitud de un administrador

**Público:** Propietario

Usted quiere que los administradores eliminen sus propias reservas sin esperar.

<p><img src="images/user-validation-auto-validate-admin.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. En [Reglas de validación](https://fdittgen-png.github.io/deskilo/#/validation), toque la tarjeta **Eliminación de reserva**.
2. Active **Los admins eliminan sin validación**.
3. Toque **Guardar**.

**Conviene saber**

- Es independiente del interruptor del propietario: todo propietario es también administrador, así que un solo interruptor no podría decir «propietarios sí, administradores no».
- Desactivado por defecto, y solo para eliminaciones de reservas.

**Véase también:** [Validar automáticamente la solicitud de un propietario](#validar-automáticamente-la-solicitud-de-un-propietario)

<!-- anchor: user.collaborate.messages -->
### Mensajes

**Público:** Todos

Usted quiere todas sus conversaciones en una sola lista, sea cual sea el negocio o el servidor al que pertenezcan.

<p><img src="images/user-collaborate-messages.es.bee5c9eb1.jpg" width="280"></p>

**Pasos**

1. Abra [Mensajes](https://fdittgen-png.github.io/deskilo/#/me/messages) en Yo.
2. Lea cada línea: con quién habla, a qué pertenece la conversación (un negocio con su color, «De persona a persona» o «Grupo»), el último mensaje y el contador de no leídos. Primero va lo que ha fijado; después, **Hoy**, **Ayer** y **Antes**.
3. Acote la lista con **Todos**, **No leídos** o **Archivados**, a un solo negocio o a **De persona a persona**. Escriba en **Buscar** para encontrar una conversación o palabras de un mensaje.
4. Mantenga pulsada una línea, o haga clic en ella con el botón derecho del ratón, para **Fijar arriba**, **Silenciar notificaciones**, **Marcar como no leído** o **Archivar**.
5. Toque una línea para abrir la conversación. En una pantalla ancha se abre junto a la lista. Mantenga pulsado un mensaje para **Destacar**, **Reenviar** o copiarlo, y para **Editar** o eliminar los suyos.

**Conviene saber**

- **Destacados**, en el menú de los tres puntos de arriba, enumera los mensajes que ha destacado.
- Las conversaciones de sus otros servidores conectados aparecen en la misma lista, con el servidor indicado.
- Solo las personas de una conversación pueden abrirla; los propietarios y administradores de un negocio no pueden leerla. Los mensajes no están cifrados de extremo a extremo: quien gestiona el servidor donde vive una conversación puede acceder a ella técnicamente. Vea [Sus datos, sus derechos](#tus-datos-tus-derechos).
- Un mensaje que ha escrito muestra una marca cuando se entrega y una doble marca de color cuando se lee. Una conversación archivada conserva su historial. Una silenciada permanece callada, pero se sigue contando.
- Desde el espacio, **Abrir mi mensajería** (en Avisos) conduce hasta aquí.
- En una conversación de dos, **Seguir en WhatsApp** abre WhatsApp con el número de la otra persona, si le deja verlo. Antes usted lee y cambia el texto. DesKilo no sabe lo que escribe allí.
- Una conversación de grupo unida a un grupo de WhatsApp muestra **Seguir en WhatsApp** a las personas para las que es ese grupo. Usted cambia el texto, lo copia y lo pega en el grupo. Los últimos mensajes solo van con él si activa **Llevar los últimos mensajes**. Quien administra la conversación elige el grupo en sus detalles, en **Grupo de WhatsApp**.
- De vuelta en DesKilo puede anotar que siguió allí o escribir lo que se acordó. Sin su respuesta no se escribe nada.
- Si no ve ningún número, puede pedirlo una vez por semana y compartir a la vez el suyo solo con esa persona. **Su número está compartido**, en la conversación, permite retirarlo.

**Véase también:** [Escribir a un miembro](#escribir-a-un-miembro) · [Iniciar una conversación o un grupo](#iniciar-una-conversación-o-un-grupo)

<!-- anchor: user.collaborate.messages-new -->
### Iniciar una conversación o un grupo

**Público:** Todos

Usted quiere escribir a alguien nuevo, o a varias personas a la vez.

<p><img src="images/user-collaborate-messages-new.es.bee5c9eb1.jpg" width="280"></p>

**Pasos**

1. En [Mensajes](https://fdittgen-png.github.io/deskilo/#/me/messages), toque **Nueva conversación**.
2. Escriba un nombre: las personas aparecen desde la primera letra.
3. Toque a la persona; se abre la conversación.
4. Para un grupo, elija **Nuevo grupo** en el menú de los tres puntos de arriba, póngale un **Nombre del grupo**, **Añadir personas** y toque **Crear grupo**.

<p><img src="images/user-collaborate-messages-group.es.bee5c9eb1.jpg" width="280"></p>

**Conviene saber**

- Encuentra a las personas que han elegido ser localizables: cada persona decide en **¿Quién puede escribirme?**.
- En un grupo, toque su nombre para ver los miembros; un administrador puede añadir o quitar personas, cambiarle el nombre o permitir que solo escriban los administradores (**Solo los admins pueden escribir**). Cualquiera puede **Salir del grupo**.
- Un mensaje largo está limitado a 4000 caracteres.
- Un espacio aparece una sola vez. Si usted solo comparte su lado de prueba, su nombre lleva la marca **Prueba**, igual que cada conversación dentro de él.
- Quien gestiona los miembros lee también cuántas personas del espacio no tienen cuenta: no reciben mensajes. **Invitarlas** las muestra en una lista, **Escribir un correo** abre su propio programa de correo con las direcciones en copia oculta.

**Véase también:** [Solicitudes de mensaje](#solicitudes-de-mensaje)

<!-- anchor: user.collaborate.message-requests -->
### Solicitudes de mensaje

**Público:** Todos

Alguien de quien usted no eligió recibir noticias le ha escrito, y usted decide qué ocurre.

**Pasos**

1. Abra [Mensajes](https://fdittgen-png.github.io/deskilo/#/me/messages). **Solicitudes de mensaje** aparece sobre sus conversaciones cuando hay alguna.
2. Lea el primer mensaje.
3. Toque **Aceptar** para convertirlo en una conversación, **Ignorar** para ocultarlo o **Bloquear** para cortar todo contacto.

**Conviene saber**

- La página lo dice claramente: estas personas están fuera de aquellas por las que usted eligió ser localizable, y no se les informa de lo que usted decida.
- Quién puede escribirle primero se fija en [Privacidad y cuenta](https://fdittgen-png.github.io/deskilo/#/me/account), en **¿Quién puede escribirme?**.

**Véase también:** [Bloquear a alguien](#bloquear-a-alguien) · [Quién puede ver mis datos](#privacidad-quién-puede-ver-mis-datos)

<!-- anchor: user.collaborate.block -->
### Bloquear a alguien

**Público:** Todos

Usted quiere que una persona deje de verle y de escribirle.

<p><img src="images/user-collaborate-me-privacy--blocked.es.bee5c9eb1.jpg" width="280"></p>

**Pasos**

1. Toque **Bloquear** en una solicitud de mensaje, o **Bloquear a esta persona** en una conversación.
2. Confirme.
3. Para deshacerlo, abra [Privacidad y cuenta](https://fdittgen-png.github.io/deskilo/#/me/account), vaya a **Personas bloqueadas** y toque **Desbloquear** junto al nombre.

**Conviene saber**

- Un bloqueo funciona en los dos sentidos: ninguno de los dos ve ni alcanza al otro.
- No se informa a la persona.

**Véase también:** [Solicitudes de mensaje](#solicitudes-de-mensaje)

<!-- anchor: user.collaborate.notifications -->
### Notificaciones

**Público:** Todos

Usted quiere saber qué le avisa y, si lo prefiere, desactivar los avisos en este dispositivo.

<p><img src="images/user-collaborate-notifications.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. Abra [Privacidad y datos](https://fdittgen-png.github.io/deskilo/#/privacy).
2. Use el interruptor **Notificaciones push en este dispositivo** para activar o desactivar las notificaciones push.
3. Para silenciar una conversación, manténgala pulsada en [Mensajes](https://fdittgen-png.github.io/deskilo/#/me/messages) y elija **Silenciar notificaciones**.

**Conviene saber**

- Se le avisa de las solicitudes que esperan su confirmación y de los mensajes: en el feed y en la campana, por push cuando su instalación tiene el push configurado y, en la app instalada (no en el navegador), con un recordatorio en su dispositivo 15 minutos antes de una reserva en la que aún no ha registrado su entrada.
- DesKilo no envía correos electrónicos propios: los únicos son los de su cuenta (confirmación de alta, restablecimiento de contraseña).
- La campana y el icono de la app muestran el mismo número: sus confirmaciones pendientes, las novedades que aún no ha abierto y los mensajes sin leer dirigidos a todo el espacio. Los mensajes directos se cuentan en [Mensajes](https://fdittgen-png.github.io/deskilo/#/me/messages).
- Desactivado, la app sigue funcionando; no se envía nada a este dispositivo. No hay interruptores distintos por categoría. Si su sistema bloquea las notificaciones de la app, permítalas en los ajustes del sistema. Un navegador que recibió un no ya no vuelve a preguntar: permítalas en los ajustes de la página, junto a su dirección.

**Véase también:** [Eventos y confirmaciones](#eventos-y-confirmaciones) · [Tus datos, tus derechos](#tus-datos-tus-derechos)

<!-- anchor: user.collaborate.discover -->
### Descubrir

**Público:** Todos

Usted quiere encontrar negocios que se publican a sí mismos y escribir a sus anfitriones.

<p><img src="images/user-collaborate-discover.es.bee5c9eb1.jpg" width="280"></p>

**Pasos**

1. Abra [Descubrir](https://fdittgen-png.github.io/deskilo/#/me/discover) en Yo.
2. Escriba una ciudad, un servicio o un nombre en el campo de búsqueda de arriba, o elija un tipo de negocio en la línea de debajo.
3. Alterne entre **Lista** y **Mapa**. En el mapa, toque una chincheta o deslice las tarjetas para ir de un lugar a otro.
4. Toque un lugar para leer su página pública: descripción, dirección, contactos, sitio web, plano público. En una pantalla ancha se abre junto a la lista.
5. Use **Enviar un mensaje**, el botón de chat junto a un anfitrión, **Pedir unirme** o **Entrar**, según lo que ofrezca el negocio. El marcador guarda un lugar para más tarde: **Guardados** muestra solo esos.

**Conviene saber**

- Solo aparecen los negocios cuyo propietario eligió **Visible en el directorio público**. Si ninguno coincide, la página lo dice y ofrece el camino de vuelta.
- Escribir a alguien o pedir unirse le conecta primero con el servidor de ese negocio, y se lo consulta antes de enviar nada.
- Sus mensajes con personas de otros servidores aparecen en [Mensajes](#mensajes); gestione esos servidores en **Servidores conectados**, dentro de [Privacidad y cuenta](https://fdittgen-png.github.io/deskilo/#/me/account).
- Los propietarios publican su página desde sus ajustes.
- Un negocio de prueba lleva la marca **Prueba**: allí nada se reserva ni se factura de verdad. Un negocio publicado junto con su lado de prueba aparece una sola vez, como el real.

**Véase también:** [Buscar un espacio](#buscar-un-espacio) · [Iniciar una conversación o un grupo](#iniciar-una-conversación-o-un-grupo)

<!-- anchor: user.collaborate.availability-search -->
### Buscar disponibilidad

**Público:** Todos

Quiere saber cuáles de los negocios que lista Descubrir tienen un puesto, una sala, una plaza de aparcamiento o una oficina libre para usted, y comparar sus precios.

**Pasos**

1. Busque en [Descubrir](https://fdittgen-png.github.io/deskilo/#/me/discover) los negocios a los que quiere preguntar.
2. Toque los tres puntos de arriba y elija **Buscar disponibilidad en estos negocios**.
3. Elija **Qué**, **Para cuántas personas** y las fechas (mañana si no las cambia), y toque **Buscar**. Toque **Detener** para quedarse solo con lo que ya ha llegado.
4. Lea la respuesta de cada negocio bajo su nombre: **Disponible**, **Disponible, precio de lista**, **Sin sitio en esas fechas**, **No responde a esta búsqueda**, **No respondió** o **Respuesta caducada: busque de nuevo**.
5. Toque **Abrir** junto a una oferta para leer la página del negocio y reservar allí. Las respuestas siguen abiertas detrás.

**Conviene saber**

- Cada negocio responde por sí mismo. Una búsqueda no reserva nada: el negocio confirma su horario, sus normas y su aprobación cuando reserva.
- Los precios solo se muestran uno al lado del otro cuando son por lo mismo: la misma unidad, lo que se ofrece, para cuántos, quién puede usarlo, el mismo trato fiscal y las tasas. **El más barato** marca el precio presupuestado más bajo aún vigente; una oferta que no puede compararse dice por qué.
- Cuando un negocio no responde, la página dice que la búsqueda está incompleta. Nunca es lo mismo que no haber sitio.
- La instalación decide si se ofrece esta búsqueda.

<!-- anchor: user.collaborate.public-profile -->
### Su perfil público

**Público:** Todos

Usted quiere que las personas ajenas a sus espacios puedan leer unas palabras sobre usted.

<p><img src="images/user-collaborate-me-privacy--public-profile.es.bee5c9eb1.jpg" width="280"></p>

**Pasos**

1. Abra [Privacidad y cuenta](https://fdittgen-png.github.io/deskilo/#/me/account) y vaya a **Quién me ve**.
2. Active **Perfil público** y confirme **Publicar**.
3. Toque **Copiar el enlace** y compártalo.
4. Desactívelo en cualquier momento para retirarlo.

**Conviene saber**

- Cualquiera que tenga el enlace, con sesión iniciada o no, lee su nombre. Su profesión y su presentación solo aparecen mientras **Profesión y biografía** se muestre a **Cualquiera con sesión iniciada**. Los datos de contacto, la presencia y los espacios siguen siendo privados.
- Un enlace a un perfil retirado o desconocido dice **Este perfil no es público.**
- **Cómo me ven los demás** muestra una vista previa de lo que ve cada público.

**Véase también:** [Quién puede ver mis datos](#privacidad-quién-puede-ver-mis-datos)

<!-- anchor: user.collaborate.guest-visits -->
### Sus visitas como invitado

**Público:** Todos

Usted pidió visitar un espacio sin hacerse miembro y quiere seguir esa visita.

**Pasos**

1. Abra [Mis lugares](https://fdittgen-png.github.io/deskilo/#/me/spaces) y vaya a **Mis visitas**. **Solicitudes y visitas** las muestra sin los lugares.
2. Lea cada visita: el negocio, el día, las horas y su estado (**Solicitada**, **Confirmada**, **Rechazada**, **Cancelada** o **Caducada**).
3. Para retirar una que todavía está por llegar, tóquela, elija **Cancelar esta visita** y confirme.

**Conviene saber**

- Una visita no es una membresía: no da ningún rol ni ninguna suscripción.
- La lista aparece solo cuando tiene visitas, y solo donde el espacio tiene activada la función **Visitas de invitados**.

**Véase también:** [Descubrir](#descubrir)

<!-- anchor: user.settings.overview -->
## Ajustes y perfil, y sus datos

Todo lo personal de DesKilo vive en dos lugares: **Yo**, que es suyo en todos los espacios, y **Ajustes**, donde cada espacio guarda lo que es específico de su membresía en él. Lo que es suyo está en una sola página de Yo, [Privacidad y cuenta](https://fdittgen-png.github.io/deskilo/#/me/account), detrás de su foto. Este capítulo recorre ambos y después explica sus derechos de privacidad y la opción de usar su propio servidor.

En este capítulo:
- [Cómo se organizan los Ajustes](#cómo-se-organizan-los-ajustes) y [el interruptor solo para este espacio](#elegir-un-ajuste-solo-para-este-espacio)
- Su cuenta: [foto](#su-cuenta-y-su-foto), [datos personales](#datos-personales), [dirección](#su-dirección), [NIF-IVA](#su-nif-iva), [condiciones de pago](#sus-condiciones-de-pago), [WhatsApp](#su-número-de-whatsapp), [estado](#su-línea-de-estado), [período de reserva predeterminado](#período-de-reserva-predeterminado)
- Su credencial: [la credencial](#su-credencial) y [su PIN](#el-pin-de-su-credencial)
- Cómo se ve y se lee la app: [idioma](#idioma-de-la-app), [tema](#tema), [navegación](#estilo-de-navegación), [números y fechas](#números-y-fechas), [reloj](#reloj), [zona horaria](#mostrar-las-horas-en-mi-zona-horaria), [consejos](#restaurar-los-consejos), [cámara frontal](#cámara-frontal-para-escanear), [cuentas vinculadas](#cuentas-vinculadas)
- Privacidad y sus datos: [quién puede ver mis datos](#privacidad-quién-puede-ver-mis-datos), [quién me ve](#elegir-quién-me-ve), [perfil público](#publicar-un-perfil-público), [exportar](#exportar-mis-datos), [borrar](#borrar-mis-datos), [solicitudes de derechos](#solicitudes-de-derechos), [push](#notificaciones-push-en-este-dispositivo), [informes de error](#enviar-informes-de-error), [sus derechos](#tus-datos-tus-derechos)
- [Su propio servidor](#su-propio-servidor)

<!-- anchor: user.settings.organisation -->
### Cómo se organizan los Ajustes

**Público:** Todos

Usted quiere saber dónde está un ajuste antes de ponerse a buscarlo.

<p><img src="images/user-settings-overview.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. Abra [Ajustes](https://fdittgen-png.github.io/deskilo/#/settings). Si su espacio los llama **Mi cuenta**, es la misma pantalla.
2. Quédese en **Mis ajustes** para todo lo que le concierne a usted. Los propietarios y los administradores ven además **Gestionar espacio**, que contiene la configuración del espacio; los miembros que no administran nada no ven una segunda pestaña.
3. En un teléfono, use los tres atajos bajo las pestañas para saltar: **Mi cuenta**, **Mi membresía**, **Avanzado**. En un ordenador, cada sección es una tarjeta de la página, una al lado de otra: su nombre, una línea sobre su situación (su nombre, su rol) y sus entradas.
4. Abra **Volver a Yo** para regresar a su página Yo.

**Conviene saber**

- **Mi cuenta** es una tarjeta breve: remite a Yo, donde viven su foto, su idioma, su tema y sus inicios de sesión para todos los espacios.
- **Mi membresía** es lo que concierne solo a este espacio: lo que puede hacer aquí, su credencial y su PIN, su estado, su período de reserva predeterminado, sus condiciones de pago y los documentos.
- **Avanzado** empieza cerrado. Concierne a este dispositivo: el servidor, las notificaciones push, la cámara frontal.
- Bajo las secciones también encontrará **Ayuda**, la versión de la app, la política de privacidad y **Cerrar sesión**.

**Véase también:** [El interruptor solo para este espacio](#elegir-un-ajuste-solo-para-este-espacio) · [Su propio servidor](#su-propio-servidor)

<!-- anchor: user.settings.scope -->
### Elegir un ajuste solo para este espacio

**Público:** Todos

Usted quiere el inglés en un espacio y el francés en los demás, o un tema oscuro solo en uno de ellos.

<p><img src="images/user-settings-scope.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. Abra [Ajustes](https://fdittgen-png.github.io/deskilo/#/settings) y mire **Mi cuenta**.
2. Active **Solo para este espacio**. Las filas de idioma, tema y formatos regionales aparecen allí mismo.
3. Cambie lo que quiera. Se aplica solo a este espacio.
4. Para deshacerlo, toque **Usar mis valores predeterminados**.

**Conviene saber**

- Con el interruptor desactivado, usted edita sus valores predeterminados, los que se aplican en todas partes.
- Un ajuste que ha cambiado solo para este espacio aparece en la tarjeta bajo **En este espacio**.
- El interruptor abarca el idioma, el aspecto y los formatos regionales, nada más.

**Véase también:** [Idioma de la app](#idioma-de-la-app) · [Tema](#tema) · [Números y fechas](#números-y-fechas)

<!-- anchor: user.profile.settings.photo -->
### Su cuenta y su foto

**Público:** Todos

Usted quiere que le reconozcan en el directorio, en el plano y en los mensajes.

<p><img src="images/user-profile-settings-photo.es.bee5c9eb1.jpg" width="280"></p>
<p><img src="images/user-profile-settings-photo-sheet.es.bee5c9eb1.jpg" width="280"></p>

**Pasos**

1. Abra [Privacidad y cuenta](https://fdittgen-png.github.io/deskilo/#/me/account) en Yo. Tiene cinco partes: **Perfil**, **Quién me ve**, **Preferencias**, **Conexiones** y **Ayuda**. La línea de arriba lleva a cada una.
2. Toque **Foto**.
3. Elija **Elegir una foto** y seleccione una imagen, o elija **Quitar foto**.

**Conviene saber**

- La fila dice **Toque para añadir una foto** hasta que tenga una y después **Toque para cambiar**.
- Quién ve su foto es decisión suya: véase [Quién me ve](#elegir-quién-me-ve).
- Su cuenta es suya en todos los espacios; su situación en un espacio concreto está en los Ajustes de ese espacio.

**Véase también:** [Perfiles](#perfiles-una-cuenta-varios-espacios) · [Quién me ve](#elegir-quién-me-ve)

<!-- anchor: user.profile.settings.personal-info -->
### Datos personales

**Público:** Todos

Usted quiere que sus facturas y cartas lleven correctamente su nombre y sus datos.

<p><img src="images/user-profile-settings-personal-info.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. Abra [Privacidad y cuenta](https://fdittgen-png.github.io/deskilo/#/me/account) y toque **Datos personales**.
2. Elija un **Tratamiento** si quiere que se imprima uno antes de su nombre y después rellene **Nombre**, **Apellidos**, **Empresa (opcional)**, la dirección, **Teléfono** y **E-mail para documentos**.
3. Compruebe **En sus documentos**, que muestra cómo se imprimirá.
4. Responda a las preguntas que su espacio añada bajo su propio título y después toque **Guardar**.

**Conviene saber**

- Sus apellidos y su ciudad se escriben en mayúsculas, como en el correo oficial.
- Un formulario vacío muestra **Aún sin rellenar**.
- Las respuestas a las preguntas de su espacio son datos personales: forman parte de su exportación y se borran cuando usted deja el espacio.

**Véase también:** [Su dirección](#su-dirección) · [Su NIF-IVA](#su-nif-iva)

<!-- anchor: user.profile.settings.address -->
### Su dirección

**Público:** Todos

Usted quiere que las facturas se envíen al lugar correcto.

<p><img src="images/user-profile-settings-address.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. Abra [Privacidad y cuenta](https://fdittgen-png.github.io/deskilo/#/me/account) y toque **Datos personales**.
2. Rellene **Calle y número**, **Código postal** y **Ciudad**.
3. Elija su **País** y después toque **Guardar**.

**Conviene saber**

- Donde su espacio no usa el formulario de datos personales, la página muestra en su lugar una fila **Dirección** más sencilla con una opción de **País**.
- La dirección se imprime en sus facturas.

**Véase también:** [Datos personales](#datos-personales)

<!-- anchor: user.profile.settings.vat-id -->
### Su NIF-IVA

**Público:** Todos

Usted recibe facturas como empresa y quiere que la factura muestre su número de IVA.

<p><img src="images/user-profile-settings-vat-id.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. Abra [Privacidad y cuenta](https://fdittgen-png.github.io/deskilo/#/me/account) y toque **Datos personales**.
2. Escriba su número en **NIF-IVA (opcional)**.
3. Añada su **Identificador de empresa (opcional)** si tiene uno y después toque **Guardar**.

**Conviene saber**

- Déjelo vacío si es un particular.
- Que una factura lleve IVA o no depende de este número y del país; el espacio aplica sus propias reglas.

**Véase también:** [Datos personales](#datos-personales)

<!-- anchor: user.profile.settings.payment-terms -->
### Sus condiciones de pago

**Público:** Miembro

Usted quiere saber en qué condiciones se le factura.

<p><img src="images/user-profile-settings-payment-terms.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. Abra [Ajustes](https://fdittgen-png.github.io/deskilo/#/settings) y, bajo **Mi membresía**, toque **Condiciones de pago**.
2. Lea la insignia: **Por defecto del espacio**, o **Propias del miembro** si se acordaron condiciones con usted.
3. Lea las condiciones: no puede cambiarlas usted mismo. Para que se cambien, pídaselo a un administrador.

**Conviene saber**

- Un administrador o propietario con el permiso propone un cambio desde su ficha de miembro: **Solicitar un cambio**, solo los campos que hay que cambiar (un campo vacío conserva la redacción del espacio), un **Motivo (opcional)** y después **Enviar solicitud**.
- El espacio fija estas condiciones; un cambio pasa por su validación y se aplica una vez validado.

**Véase también:** [Su NIF-IVA](#su-nif-iva)

<!-- anchor: user.profile.settings.whatsapp -->
### Su número de WhatsApp

**Público:** Todos

Usted quiere que sus compañeros puedan localizarle por WhatsApp, o dejar de compartir el número.

<p><img src="images/user-profile-settings-whatsapp.es.bee5c9eb1.jpg" width="280"></p>

**Pasos**

1. Abra [Privacidad y cuenta](https://fdittgen-png.github.io/deskilo/#/me/account) y toque **WhatsApp**.
2. Escriba su número en **Número de WhatsApp**, con el prefijo del país.
3. Toque **Guardar**. Para dejar de compartirlo, vacíe el campo y guarde.

**Conviene saber**

- Dice **No compartido** hasta que lo fije.
- Quién ve el número se decide en **¿Quién puede ver mis datos de contacto?**, dentro de [Quién me ve](#elegir-quién-me-ve).
- También puede compartir el número con una sola persona, desde su conversación con ella, sea cual sea esa elección. **Compartido con … personas** en [Quién me ve](#elegir-quién-me-ve) las enumera, cada una con **Retirar**.

**Véase también:** [Quién me ve](#elegir-quién-me-ve)

<!-- anchor: user.profile.settings.status -->
### Su línea de estado

**Público:** Miembro

Usted quiere una línea breve junto a su nombre, como «En una llamada · de vuelta a las 14:00».

<p><img src="images/user-profile-settings-status.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. Abra [Ajustes](https://fdittgen-png.github.io/deskilo/#/settings) y, bajo **Mi membresía**, toque **Estado**.
2. Escriba su línea en **Estado**.
3. Toque **Guardar**. Para borrarla, vacíe el campo y guarde.

**Conviene saber**

- Es opcional y breve; el campo le detiene en su límite.
- Los miembros de sus espacios la ven en el directorio de miembros.
- Dice **Sin estado** hasta que escriba una.

**Véase también:** [Quién me ve](#elegir-quién-me-ve)

<!-- anchor: user.profile.settings.default-period -->
### Período de reserva predeterminado

**Público:** Miembro

Usted suele reservar la misma media jornada y quiere tenerla ya elegida.

**Pasos**

1. Abra [Ajustes](https://fdittgen-png.github.io/deskilo/#/settings) y, bajo **Mi membresía**, toque **Período de reserva predeterminado**.
2. Elija **Mañana**, **Tarde**, **Día completo** o **Sin preferencia (día completo)**.

**Conviene saber**

- Solo preselecciona: puede cambiar el período cada vez que reserve.
- La fila solo aparece cuando la configuración de reservas de su espacio ofrece una opción.

**Véase también:** [La hoja de reserva](#la-hoja-de-reserva)

<!-- anchor: user.profile.settings.badge -->
### Su credencial

**Público:** Miembro

Usted quiere una credencial o una tarjeta que le identifique en la puerta o en el quiosco.

<p><img src="images/user-profile-settings-badge.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. Abra [Ajustes](https://fdittgen-png.github.io/deskilo/#/settings) y, bajo **Mi membresía**, toque **Mi credencial**.
2. Toque **Nueva credencial** para obtener su código QR y después **Guardar como PDF** para imprimirlo, o toque **Registrar tarjeta** y acerque su tarjeta RFID o NFC a la parte trasera del dispositivo.
3. Para retirar una credencial, toque **Revocar**.

**Conviene saber**

- Un código QR nuevo se muestra una sola vez: guárdelo de inmediato.
- Una credencial revocada deja de funcionar al instante. Emita una nueva en lugar de buscar la antigua.
- **Inicia mi sesión** está desactivado por defecto: una credencial que registra su llegada no inicia su sesión hasta que lo active, y antes necesita un PIN.
- **Nueva credencial** requiere la función **Credenciales QR** y **Registrar tarjeta** la función **Credenciales RFID / NFC**; su espacio puede ofrecer solo una de ellas.

**Véase también:** [El PIN de su credencial](#el-pin-de-su-credencial)

<!-- anchor: user.profile.settings.badge-pin -->
### El PIN de su credencial

**Público:** Miembro

Usted quiere iniciar sesión escaneando su credencial en lugar de escribir su correo.

<p><img src="images/user-profile-settings-badge-pin.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. Abra [Ajustes](https://fdittgen-png.github.io/deskilo/#/settings) y, bajo **Mi membresía**, toque **Mi PIN**.
2. Elija **Definir un PIN**, introdúzcalo en **Nuevo PIN**, repítalo en **Repítalo** y guarde.
3. Abra **Mi credencial** y active **Inicia mi sesión** en la credencial que quiera.

**Conviene saber**

- La fila dice **Sin PIN todavía** o **PIN definido**.
- Solo usted puede definirlo, y nadie, ni siquiera un propietario, puede volver a leerlo.
- **Cambiar el PIN** lo sustituye; **Eliminar el PIN** desactiva el inicio de sesión con credencial en todas sus credenciales.
- Una credencial le da acceso a su propio espacio. El propietario o administrador de otro espacio inicia sesión con la contraseña, no con la credencial.

**Véase también:** [Su credencial](#su-credencial)

<!-- anchor: user.profile.settings.language -->
### Idioma de la app

**Público:** Todos

Usted quiere la app en su propio idioma.

<p><img src="images/user-profile-settings-language.es.bee5c9eb1.jpg" width="280"></p>

**Pasos**

1. Abra [Privacidad y cuenta](https://fdittgen-png.github.io/deskilo/#/me/account) y toque **Idioma**.
2. Elija un idioma, o **Predeterminado del sistema** para seguir el de su teléfono.

**Conviene saber**

- Se aplica a todos los espacios, a menos que fije uno para un solo espacio con [Solo para este espacio](#elegir-un-ajuste-solo-para-este-espacio).
- Cada idioma está escrito con su propio nombre, de modo que siempre puede encontrar el suyo.

**Véase también:** [Números y fechas](#números-y-fechas)

<!-- anchor: user.profile.settings.theme -->
### Tema

**Público:** Todos

Usted quiere la app más clara o más oscura.

<p><img src="images/user-profile-settings-theme.es.bee5c9eb1.jpg" width="280"></p>

**Pasos**

1. Abra [Privacidad y cuenta](https://fdittgen-png.github.io/deskilo/#/me/account) y toque **Tema**.
2. Elija **Predeterminado del sistema**, **Claro** u **Oscuro**.

**Conviene saber**

- **Predeterminado del sistema** sigue el propio interruptor de claro y oscuro de su teléfono.
- Como el idioma, se puede fijar para un solo espacio.

**Véase también:** [Idioma de la app](#idioma-de-la-app)

<!-- anchor: user.profile.settings.navigation -->
### Estilo de navegación

**Público:** Todos

Usted prefiere la barra inferior, o el menú que conoce de la web.

**Pasos**

1. Abra [Privacidad y cuenta](https://fdittgen-png.github.io/deskilo/#/me/account) y toque **Navegación**.
2. Elija **Por defecto para este dispositivo**, **Clásica: la barra inferior y el botón redondo** o **Menú: la hamburguesa, como en la web**.

**Conviene saber**

- La fila está oculta en la versión web, que usa siempre el menú, y solo aparece cuando su espacio la ofrece.
- Cuando su empresa permite elegir el orden de las actividades principales, la Configuración de un espacio muestra también **Lo que abre su menú**: ponga una de sus actividades principales primero en este dispositivo, o mantenga **Como lo configuró su empresa**.

**Véase también:** [Cómo se organizan los Ajustes](#cómo-se-organizan-los-ajustes)

<!-- anchor: user.profile.settings.regional-formats -->
### Números y fechas

**Público:** Todos

Usted quiere que los importes y las fechas se escriban como usted los lee, sea cual sea el idioma de la app.

<p><img src="images/user-profile-settings-regional-formats.es.bee5c9eb1.jpg" width="280"></p>

**Pasos**

1. Abra [Región y formatos](https://fdittgen-png.github.io/deskilo/#/formats).
2. Toque **Números y fechas** y elija una región, o **Automático** para seguir el idioma de la app.
3. Compruebe la línea de vista previa de arriba: muestra un importe, una fecha y una hora tal como los verá.

**Conviene saber**

- Es independiente del idioma: una app en inglés puede escribir fechas a la francesa.
- Se puede fijar para un solo espacio con [Solo para este espacio](#elegir-un-ajuste-solo-para-este-espacio).
- La fila solo aparece cuando su espacio usa **Región y formatos**.

**Véase también:** [Reloj](#reloj)

<!-- anchor: user.profile.settings.clock -->
### Reloj

**Público:** Todos

Usted prefiere las horas en formato de 24 o de 12 horas.

<p><img src="images/user-profile-settings-clock.es.bee5c9eb1.jpg" width="280"></p>

**Pasos**

1. Abra [Región y formatos](https://fdittgen-png.github.io/deskilo/#/formats).
2. Bajo **Reloj**, elija **Auto**, **24h** o **12h**.

**Conviene saber**

- **Auto** hace lo que hace su región.
- Cambia cómo se escriben las horas, nunca lo que significan.
- La fila solo aparece cuando su espacio usa **Región y formatos**.

**Véase también:** [Mostrar las horas en mi zona horaria](#mostrar-las-horas-en-mi-zona-horaria)

<!-- anchor: user.profile.settings.device-zone -->
### Mostrar las horas en mi zona horaria

**Público:** Todos

Usted está de viaje y quiere las horas tal como las marca su propio reloj.

<p><img src="images/user-profile-settings-device-zone.es.bee5c9eb1.jpg" width="280"></p>

**Pasos**

1. Abra [Región y formatos](https://fdittgen-png.github.io/deskilo/#/formats).
2. Active **Mostrar las horas en mi zona horaria**.

**Conviene saber**

- Desactivado, las horas están en la zona del espacio, aquella en la que se hacen las reservas. Es el valor por defecto.
- Activado, las horas siguen a su dispositivo y se etiquetan allí donde difieren de las del espacio.
- La fila solo aparece cuando su espacio usa **Región y formatos**.

**Véase también:** [Reloj](#reloj)

<!-- anchor: user.profile.settings.restore-hints -->
### Restaurar los consejos

**Público:** Todos

Usted ocultó los consejos de ayuda y ahora quiere recuperarlos.

<p><img src="images/user-profile-settings-restore-hints.es.bee5c9eb1.jpg" width="280"></p>

**Pasos**

1. Abra [Privacidad y cuenta](https://fdittgen-png.github.io/deskilo/#/me/account) y vaya a **Preferencias**.
2. Toque **Volver a mostrar los consejos de ayuda**.

**Conviene saber**

- Un mensaje lo confirma: **Los consejos de ayuda volverán a mostrarse.**
- No se restablece nada más.
- La fila solo aparece cuando su espacio usa consejos de ayuda.

**Véase también:** [Cómo se organizan los Ajustes](#cómo-se-organizan-los-ajustes)

<!-- anchor: user.profile.settings.front-camera -->
### Cámara frontal para escanear

**Público:** Todos

Usted escanea credenciales con una tableta fijada a la pared cuya cámara trasera mira hacia la pared.

<p><img src="images/user-profile-settings-front-camera.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. Abra [Ajustes](https://fdittgen-png.github.io/deskilo/#/settings) y abra **Avanzado**.
2. Active **Escanear con la cámara frontal** para usar la cámara del lado de la pantalla, o desactívelo para la cámara trasera.

**Conviene saber**

- Está activado por defecto y se aplica solo a este dispositivo.

**Véase también:** [Su credencial](#su-credencial)

<!-- anchor: user.profile.settings.linked-accounts -->
### Cuentas vinculadas

**Público:** Todos

Usted quiere iniciar sesión con otra identidad, como una cuenta de Google, además de con su correo.

<p><img src="images/user-profile-settings-linked-accounts.es.bee5c9eb1.jpg" width="280"></p>

**Pasos**

1. Abra [Privacidad y cuenta](https://fdittgen-png.github.io/deskilo/#/me/account) y toque **Cuentas vinculadas**.
2. Toque **Vincular** junto a un proveedor y termine en el navegador.
3. Para quitar una, toque **Desvincular**.

**Conviene saber**

- Una identidad vinculada muestra **Vinculada**.

**Véase también:** [Perfiles](#perfiles-una-cuenta-varios-espacios)

<!-- anchor: user.privacy.visibility -->
### Privacidad: quién puede ver mis datos

**Público:** Todos

Usted quiere saber quién puede leer qué sobre usted, y quién ha mirado realmente.

<p><img src="images/user-privacy-overview.es.bee5c9eb1.jpg" width="280"></p>
<p><img src="images/user-privacy-visibility.es.bee5c9eb1.jpg" width="280"></p>

**Pasos**

1. Abra [Privacidad y datos](https://fdittgen-png.github.io/deskilo/#/privacy).
2. Toque **Quién puede ver mis datos**. Si pertenece a varios negocios, abra **Privacidad y datos** desde Yo y elija allí primero el negocio: el panel lo nombra y responde por él, sea cual sea el que está abierto.
3. Lea cada línea: de qué trata y, por su nombre, las personas que hoy pueden leerlo además de usted. **Solo usted.** significa que nadie más puede. **Empleo y remuneración**, **Expedientes de clientes** y **Documentos de facturación: acceso concedido** aparecen solo cuando le conciernen.
4. Debajo, lea **Quién accedió a sus datos**. Si el negocio usa asistentes, **Asistentes y aplicaciones conectadas** abre la página con los que usted ha conectado.

**Conviene saber**

- Sus datos nunca se rastrean ni se venden. Los roles deciden quién los lee, y el servidor lo hace cumplir.
- Los nombres son los de hoy: un rol nuevo o una cita posterior puede añadir a alguien.
- La hoja enuncia la regla; no hay nada que activar en ella. Para elegir lo que ven los demás miembros de su perfil, use [Quién me ve](#elegir-quién-me-ve).

**Véase también:** [Quién me ve](#elegir-quién-me-ve) · [Tus datos, tus derechos](#tus-datos-tus-derechos)

<!-- anchor: user.privacy.audiences -->
### Elegir quién me ve

**Público:** Todos

Usted quiere decidir, elemento por elemento, quién ve su nombre, su biografía, sus datos de contacto y su presencia.

<p><img src="images/user-privacy-audiences--card.es.bee5c9eb1.jpg" width="280"></p>

**Pasos**

1. Abra [Privacidad y cuenta](https://fdittgen-png.github.io/deskilo/#/me/account) y vaya a **Quién me ve**.
2. Debajo de cada elemento están sus públicos: **Nombre y foto**, **Profesión y biografía**, **¿Quién puede ver mis datos de contacto?**, **Hoy en el lugar**, **¿Quién puede escribirme?** y **Mis horas ocupadas**.
3. Toque un público, por ejemplo **Nadie** o **Miembros de mis lugares**: se aplica al momento. **Miembros de lugares elegidos** abre la lista de sus lugares; marque algunos y toque **Guardar**.
4. Compruebe **Cómo me ven los demás**: muestra su perfil tal como lo lee cada uno de ellos.

**Conviene saber**

- Nada es público a menos que usted lo elija.
- Ampliar un público le pide confirmar antes.
- **Personas bloqueadas**, debajo de estos elementos, enumera a quienes ha bloqueado; no pueden verle ni localizarle y usted no puede localizarlos a ellos. Toque **Desbloquear** para deshacerlo.
- **Cualquiera con sesión iniciada** solo se ofrece para algunos elementos, como **Nombre y foto** y **Profesión y biografía**. **¿Quién puede ver mis datos de contacto?** y **Hoy en el lugar** nunca van más allá de sus propios lugares. Incluso con **Nadie**, los administradores de sus negocios ven lo que su membresía necesita; **Ver qué negocios me conocen**, bajo la respuesta, lleva a la lista.

**Véase también:** [Perfil público](#publicar-un-perfil-público) · [Quién puede ver mis datos](#privacidad-quién-puede-ver-mis-datos)

<!-- anchor: user.privacy.business-sees -->
### Ver qué negocios me conocen

**Público:** Todos

Quiere saber qué negocios le conocen, en qué calidad y desde cuándo, y qué partes de su perfil les llegan.

**Pasos**

1. Abra [Privacidad y cuenta](https://fdittgen-png.github.io/deskilo/#/me/account) y vaya a **Quién me ve**.
2. Vaya a **Negocios que me conocen**. Cada negocio aparece una vez, con lo que usted es para él: **Miembro**, **Solicitud para unirse**, **Profesional**, **Acceso a facturas** o **Invitado en una clase**.
3. Toque un negocio. **Cómo le conoce** da los días de cada calidad; **Lo que le llega de su perfil**, las partes que puede leer.
4. Termine lo que le corresponde: **Salir de este lugar** en una membresía, **Terminar este acceso** en un acceso a facturas, **Quitar** en una parte para la que eligió el negocio. La pregunta indica los lugares que reservó allí y las facturas pendientes, o dice que no se conocen. Si da clases allí, al dejar el lugar también termina el vínculo con su ficha de docente, que se queda en el negocio. Confirme.

**Conviene saber**

- Lo que terminó sigue en la lista, con el día en que terminó. Si el negocio no anotó el día, la lista lo dice.
- Las partes siguen lo que elija en **Quién me ve**: si cambia algo, la lista cambia también.
- La lista es de esta instalación. Una reserva que hizo como invitado sin iniciar sesión no está en ella, y las otras instalaciones que conectó responden por sí mismas.
- Cuando pide unirse, el negocio ve su nombre y su foto. Su dirección de correo no se muestra con la solicitud.
- Una vez miembro, todos en el espacio ven su nombre y su foto. Su número de WhatsApp, su estado y cuándo estuvo por última vez siguen lo que elija en **Quién me ve**.
- Los administradores que le facturan o llevan el registro de miembros ven lo que necesitan para facturarle: nombre, empresa, dirección, teléfono, correo, número de IVA, identificador legal e idioma preferido. Su cumpleaños, si lo indicó, solo lo ven quienes llevan el registro de miembros.
- Terminar algo no cancela ninguna reserva ni factura. Termina solo en este negocio: su cuenta y las demás calidades siguen.
- Una colaboración la termina el negocio, no usted, y es él quien responde a una solicitud para unirse. El propietario traspasa el negocio antes de irse.
- Tres cosas son distintas: un acceso que termina aquí acaba enseguida; una solicitud a un negocio de otra instalación sigue en camino hasta que responda; y el negocio conserva las facturas y los documentos que está obligado a guardar.
- Los negocios a los que pertenece siempre ven su nombre y su foto. La elección en **Nombre y foto** es para todos los demás.
- **Mis horas ocupadas** es para un negocio en el que usted enseña. Elíjalo y conocerá cuándo está ocupado en otro negocio de este servidor: el inicio y el fin, nada más. Entonces no ofrece ninguna cita ni mueve ninguna clase a esas horas. A un negocio de otro servidor se le responde «no se sabe», nunca «libre». Desactívelo y desde ese momento no se comunica nada.

**Véase también:** [Elegir quién me ve](#elegir-quién-me-ve)

<!-- anchor: user.privacy.public-profile -->
### Publicar un perfil público

**Público:** Todos

Usted quiere una página con su nombre y unas pocas palabras que la gente pueda leer sin una cuenta.

<p><img src="images/user-privacy-public-profile.es.bee5c9eb1.jpg" width="280"></p>

**Pasos**

1. Abra [Privacidad y cuenta](https://fdittgen-png.github.io/deskilo/#/me/account), vaya a **Quién me ve** y busque **Perfil público**.
2. Actívelo y confirme con **Publicar**.
3. Toque **Copiar el enlace** para compartirlo.

**Conviene saber**

- Cualquiera que tenga el enlace lee su nombre, su profesión y su biografía. Los datos de contacto, la presencia y los espacios siguen siendo privados.
- Desactivado, las personas que no han iniciado sesión no ven nada de usted.

**Véase también:** [Elegir quién me ve](#elegir-quién-me-ve)

<!-- anchor: user.privacy.export -->
### Exportar mis datos

**Público:** Todos

Usted quiere una copia de todo lo que DesKilo guarda sobre usted.

<p><img src="images/user-privacy-export.es.bee5c9eb1.jpg" width="280"></p>

**Pasos**

1. Abra [Privacidad y datos](https://fdittgen-png.github.io/deskilo/#/privacy).
2. Toque **Exportar mis datos**.
3. Guarde o comparta el archivo que se genera.

**Conviene saber**

- Es un único archivo JSON, creado en el momento en que lo pide.
- La fila solo aparece cuando su espacio ofrece la exportación de datos.

**Véase también:** [Solicitudes de derechos](#solicitudes-de-derechos)

<!-- anchor: user.privacy.erase -->
### Borrar mis datos

**Público:** Todos

Usted quiere dejar un espacio y que se borren sus datos.

<p><img src="images/user-privacy-erase.es.bee5c9eb1.jpg" width="280"></p>

**Pasos**

1. Abra [Privacidad y datos](https://fdittgen-png.github.io/deskilo/#/privacy).
2. Toque **Abandonar … y borrar mis datos**. La fila nombra el negocio del que se trata. Si pertenece a varios, abra **Privacidad y datos** desde Yo y elija allí primero el negocio; el que tiene abierto sigue abierto.
3. Lea lo que va a hacer, escriba la palabra de confirmación y toque **Borrar**.

**Conviene saber**

- Cancela sus reservas abiertas y borra los mensajes que envió en este negocio. Los mensajes de persona a persona, fuera de cualquier negocio, se conservan hasta que usted los borre. Las reservas pasadas se conservan como registro de ocupación del negocio.
- Su perfil se borra cuando nada más lo necesita. Se conserva mientras usted sea miembro de otro negocio, también si la membresía está en pausa, mientras una solicitud para unirse espere respuesta o mientras tenga acceso a facturas. Antes de borrar, la pregunta indica para qué se conserva.
- Para desaparecer de todas partes, borre sus datos en cada negocio, también donde su membresía esté en pausa. El último borra el perfil.
- Si pertenece a varios negocios y abandona uno que no está abierto, su sesión sigue iniciada y usted sigue en el negocio que tiene abierto. Si abandona el que está abierto, o el único que tiene, se cierra su sesión.
- Lo que este dispositivo guardaba del negocio que abandona desaparece con él, también un cronómetro en marcha y los tiempos aún sin guardar. Guárdelos antes si el negocio debe tenerlos.
- Los registros contables se conservan durante el plazo legal de conservación, por identificador y no por nombre.
- La fila está siempre, esté o no activada la exportación de datos. **Borrar** solo se ofrece cuando la palabra de confirmación está escrita exactamente; una palabra errónea no envía nada. Si su espacio gestiona él mismo las solicitudes de datos, se le indica que presente una solicitud de derechos. La fila está atenuada para un propietario, que debe transmitir antes el espacio, en Copropiedad.

**Véase también:** [Exportar mis datos](#exportar-mis-datos)

<!-- anchor: user.privacy.requests -->
### Solicitudes de derechos

**Público:** Todos

Usted quiere pedir al espacio una copia, una corrección, una limitación o la supresión, y conservar un registro.

<p><img src="images/user-privacy-requests.es.bee5c9eb1.jpg" width="280"></p>

**Pasos**

1. Abra [Privacidad y datos](https://fdittgen-png.github.io/deskilo/#/privacy) y toque **Mis solicitudes de derechos**.
2. Toque **Hacer una solicitud** y elija lo que pide: ver una copia de sus datos, llevárselos a otra parte, corregirlos, limitar su uso, oponerse a un uso o borrarlos.
3. Añada **Detalles (opcional)** y toque **Enviar la solicitud**.

**Conviene saber**

- El espacio responde en el plazo de un mes natural; la hoja muestra la fecha.
- Cada solicitud indica si fue recibida, prorrogada (con la nueva fecha y el motivo), respondida o rechazada.

**Véase también:** [Exportar mis datos](#exportar-mis-datos) · [Borrar mis datos](#borrar-mis-datos)

<!-- anchor: user.privacy.push -->
### Notificaciones push en este dispositivo

**Público:** Todos

Usted quiere dejar de recibir notificaciones en este dispositivo, o volver a activarlas.

<p><img src="images/user-privacy-push.es.bee5c9eb1.jpg" width="280"></p>

**Pasos**

1. Abra [Privacidad y datos](https://fdittgen-png.github.io/deskilo/#/privacy).
2. Desactive o active **Notificaciones push en este dispositivo**.

**Conviene saber**

- Desactivado, la app sigue funcionando y no se envía nada a este dispositivo.
- Activado, la dirección de este dispositivo y cada notificación pasan por el servicio push.

**Véase también:** [Tus datos, tus derechos](#tus-datos-tus-derechos)

<!-- anchor: user.privacy.error-reports -->
### Enviar informes de error

**Público:** Todos

Usted quiere saber qué envía la app cuando algo falla, o impedirlo.

<!-- image: user-privacy-error-reports -->

**Pasos**

1. Abra [Privacidad y datos](https://fdittgen-png.github.io/deskilo/#/privacy).
2. Desactive o active **Enviar informes de error**. Está activado hasta que lo desactive, y la elección se guarda en este dispositivo.

**Conviene saber**

- Un informe solo va a la instalación en la que ha iniciado sesión, nunca a otra empresa. Su operador lo lee; las empresas de las que es miembro no lo ven.
- Indica la versión de la app, la plataforma, el tipo de error, el lugar de la app donde ocurrió y el nombre que el propio programa da a la parte que falló. Nunca lleva lo que usted escribió, el texto del error, una dirección de correo, el nombre de una persona ni una clave.
- Un rechazo que la app espera, por ejemplo un puesto ya ocupado, no es un error y no se envía.
- Cada persona envía como mucho un número fijado de informes por hora, un informe tiene un tamaño máximo y la instalación borra los informes tras un número fijado de días. El operador fija los tres.
- Desactivado, nada sale del dispositivo: el error queda en el registro de este dispositivo. Un asistente conectado a su cuenta nunca envía un informe.
- Donde una empresa activa **Tiempos de los formularios**, el mismo interruptor permite también a la app enviar cuánto tardó cada formulario en mostrarse y qué esperó: el patrón de dirección del formulario, los nombres de lo que cargó y cuánto duró cada parte. Nunca un identificador, un valor escrito, una dirección de correo o un nombre; la instalación los limpia de nuevo antes de guardarlos. Desactivado, ningún tiempo sale del dispositivo.

**Véase también:** [Tus datos, tus derechos](#tus-datos-tus-derechos)

<!-- anchor: user.privacy.consent -->
### Tus datos, tus derechos

**Público:** Todos

Usted quiere volver a leer lo que aceptó sobre sus datos.

<p><img src="images/user-privacy-consent.es.bee5c9eb1.jpg" width="280"></p>

**Pasos**

1. Abra [Privacidad y datos](https://fdittgen-png.github.io/deskilo/#/privacy).
2. Toque **Sus datos, sus derechos**.
3. Lea el texto: qué se trata y dónde, qué no se hace nunca, quién ve qué, los mensajes, las notificaciones push, quién es responsable, durante cuánto tiempo y cuáles son sus derechos.

**Conviene saber**

- Muestra la fecha y la versión que aceptó; un cambio del texto le pide su aceptación de nuevo.
- **Política de privacidad**, justo debajo, abre la política completa en línea.
- El texto dice también qué recibe otro servidor cuando una empresa se conecta con una de allí: vea [Conectarse con una empresa en otro servidor](#conectarse-con-una-empresa-en-otro-servidor).

**Véase también:** [Quién puede ver mis datos](#privacidad-quién-puede-ver-mis-datos)

<!-- anchor: user.backend.server -->
### Su propio servidor

**Público:** Todos

Por defecto la app usa el servicio de DesKilo. Su comunidad puede tener su propio servidor, y usted quiere conectarse a él.

<p><img src="images/user-backend-server.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. Abra [Ajustes](https://fdittgen-png.github.io/deskilo/#/settings), después **Avanzado** y después **Servidor**.
2. Elija **Conectar con una organización existente**.
3. Toque **Escanear un QR de servidor**, o pegue el código en **Código de servidor**.
4. Guarde. La app cierra su sesión y usa el nuevo servidor la próxima vez que se abra.

**Conviene saber**

- Nunca necesita una clave de administrador.
- **Usar el servidor de la app** le devuelve al valor por defecto en cualquier momento.
- Su cuenta vive en un servidor, por eso cambiar de servidor cierra la sesión.

**Véase también:** [Cómo usar el suyo propio](#cómo-usar-el-suyo-propio)

<!-- anchor: user.backend.how -->
### Cómo usar el suyo propio

**Público:** Todos

Usted dirige una comunidad y quiere alojar DesKilo por su cuenta.

<p><img src="images/user-backend-how.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. Abra la pantalla **Servidor** y toque **Usar su propio servidor**.
2. Siga los cuatro pasos que se muestran: crear un proyecto en supabase.com, instalar el esquema, copiar la URL del proyecto y la clave publicable, y después pegarlas y **Probar la conexión**.
3. O toque **Crear una nueva instancia** para la configuración guiada.

**Conviene saber**

- La prueba le dice qué falla: dirección inalcanzable, clave rechazada o tablas ausentes.
- Los miembros se unen al mismo servidor escaneando el QR de esta pantalla.
- La parte del operador, los entornos y el despliegue, está en el capítulo avanzado.

**Véase también:** [Su propio servidor](#su-propio-servidor)

<!-- anchor: user.money.overview -->
## Finanzas

Todo lo que debe, lo que ha pagado y lo que se le ha facturado está en la pestaña **Mis finanzas**: un único lugar para leer el mes, saldarlo, encontrar una factura y pedir un cambio.

En este capítulo:
- [Consulte su extracto](#consulte-su-extracto) y [qué cambia una factura](#cuando-un-mes-ya-está-facturado)
- [Pague lo que debe](#pague-lo-que-debe) y [registre un pago](#registre-un-pago)
- [Sus facturas](#sus-facturas) y [cuánto costó cada reserva](#cuánto-costó-cada-reserva)
- [Avisos financieros](#avisos-financieros), [informes](#informes-vista-rápida-descarga-compartir) y [sus precios negociados](#sus-precios-negociados)
- [Abra un documento](#abra-un-documento-de-la-biblioteca) de la biblioteca
- [Envíe un gasto](#envíe-un-gasto) y [apruebe o rechace uno](#apruebe-o-rechace-un-gasto)
- [Costes recurrentes](#costes-recurrentes): lo que la empresa paga con regularidad a sus proveedores
- [Importar datos de un archivo](#importar-datos-de-un-archivo): clientes, proveedores, artículos y existencias iniciales de otro programa
- [Cómo se muestran los importes](#cómo-se-muestran-los-importes) y [sus finanzas en todos sus espacios](#sus-finanzas-en-todos-sus-espacios)
- Para administradores de facturación: [La facturación de un vistazo](#la-facturación-de-un-vistazo)

<!-- anchor: user.money.statement -->
### Consulte su extracto

**Público:** Miembro

Quiere saber cómo va el mes: lo que ha usado, lo que cuesta y lo que queda por saldar.

<p><img src="images/user-money-statement--top.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. Abra [Mis finanzas](https://fdittgen-png.github.io/deskilo/#/money) y quédese en **Extracto**.
2. Use las flechas junto al nombre del mes para ver otros meses.
3. Lea primero **Saldo**: **Pendiente** en rojo significa que usted debe esa cantidad; **Al día** significa que no queda nada.
4. Lea debajo **Este mes**: los días que ha usado de los días que incluye su plan, y los días que le quedan.
5. Lea las tarjetas siguientes: su suscripción, las medias jornadas extra, los servicios, los paquetes, las posiciones abiertas y **Pagos y créditos**.

**Conviene saber**

- Una mañana o una tarde reservada cuenta como media jornada, por lo que puede ver valores como 0,5 días.
- Cuando una factura cubre el mes, el saldo es lo que sus facturas todavía piden más lo que usted ha usado y no está aún en ninguna factura. Si hay las dos cosas, la página nombra cada una con su importe.
- Sin plan, la página dice **No tiene ningún plan** y no muestra cuota mensual ni medias jornadas, solo el saldo y lo que ha usado.
- La tarjeta indica también la regla de su plan. Con pago por uso muestra siempre la tarifa de los días extra; con las otras dos reglas le indica que pida más a un administrador o compre un paquete cuando haya usado todos sus días.
- Una línea marcada «pendiente de validación» espera a que alguien la confirme y todavía no se cuenta.
- Pulse el icono PDF junto al mes para exportar la factura.

**Véase también:** [Pague lo que debe](#pague-lo-que-debe) · [Cuánto costó cada reserva](#cuánto-costó-cada-reserva)

<!-- anchor: user.money.statement.invoiced -->
### Cuando un mes ya está facturado

**Público:** Miembro

Quiere saber qué cifra debe tener en cuenta cuando el espacio le ha enviado la factura de un mes.

<p><img src="images/user-money-statement-invoiced--card.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. Abra [Mis finanzas](https://fdittgen-png.github.io/deskilo/#/money) y vuelva al mes facturado con la flecha izquierda.
2. Busque la tarjeta llamada **Factura** (o **Nota de crédito** cuando el total es negativo) seguida de su número.
3. Lea el estado en la tarjeta y después **Total de la factura**; una factura pagada en parte muestra además **Pagado hasta ahora** y **Pendiente de pago**.

**Conviene saber**

- Una vez facturado el mes, es la factura la que decide si está saldado. El pago que lo cierra suele llegar en un mes posterior, de modo que el saldo del propio mes ya no es la referencia.
- Una factura rectificativa dice «El espacio le debe este importe»: usted no tiene nada que pagar. Si solo redujo una factura que usted no había pagado del todo, dice que no hay nada que devolver.

**Véase también:** [Sus facturas](#sus-facturas)

<!-- anchor: user.money.payments -->
### Pague lo que debe

**Público:** Miembro

Quiere saldar su saldo y saber cómo espera el espacio recibir el dinero.

<p><img src="images/user-money-payments.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. Abra [Mis finanzas](https://fdittgen-png.github.io/deskilo/#/money) y elija **Pagos**.
2. Compruebe **Saldo** bajo **Pagar**; las facturas vencidas de todos los periodos aparecen destacadas encima.
3. Lea **Instrucciones de pago**: los datos bancarios, la referencia de pago que debe indicar y las demás formas de pago que acepta el espacio. Pulse un IBAN o un valor para copiarlo.
4. Si aparece el botón, pulse **Pagar en línea**.
5. Cuando haya pagado de otra manera, [registre el pago](#registre-un-pago).

**Conviene saber**

- Las instrucciones solo aparecen mientras se debe algo y únicamente si el espacio las ha configurado. Si no hay nada, pregunte a su administrador cómo pagar.
- Un pago en línea que el proveedor aún no ha confirmado se muestra como **Pago en línea pendiente**: el saldo sigue mostrando lo que se debe hasta que se confirme.
- En **Solicitudes** también puede enviar un gasto, pedir **Solicitar medias jornadas extra** o, si su plan funciona con paquetes, **Comprar un paquete**.
- Si el proveedor de pagos comunica más tarde una devolución o una reclamación de su pago en línea, la cuenta del mes del pago lo indica. Tóquela para leer cuánto se devolvió y cuánto queda.

**Véase también:** [Registre un pago](#registre-un-pago) · [Envíe un gasto](#envíe-un-gasto)

<!-- anchor: user.money.payments.record -->
### Registre un pago

**Público:** Miembro

Ha pagado por transferencia, en efectivo o de otra manera y quiere que el espacio lo sepa.

<p><img src="images/user-money-payments-record.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. Abra [Mis finanzas](https://fdittgen-png.github.io/deskilo/#/money), elija **Pagos** y pulse **Registrar un pago**.
2. Introduzca el **Importe**.
3. Pulse cómo ha pagado: **Transferencia**, **Efectivo**, **PayPal**, **TWINT**, **Tarjeta**, **Wero**, **Lydia**, **Wise**, **Cheque** u **Otro**. Púlselo de nuevo para quitarlo.
4. Compruebe **Fecha del pago** y **Se aplica a**, el mes que salda este pago.
5. Añada una **Nota (opcional)** y pulse **Enviar para confirmación**.

**Conviene saber**

- Su pago no es definitivo al enviarlo. Queda como «pendiente de validación» hasta que lo confirmen las personas que el espacio haya elegido, según lo definido en las [Reglas de validación](#reglas-de-validación-dominio-por-dominio). Solo entonces salda su saldo.
- Si pagó más de lo que pedía una factura, la empresa puede guardar el resto como saldo a su favor. Mientras eso espera una aprobación, el saldo a favor figura en su cuenta, pero no paga nada; si el pago se rechaza, se retira. Una vez aprobado, la empresa lo asigna a una de sus facturas.
- Mientras su pago espera, dice **A la espera de:** con los nombres. Si usted es el propietario y nadie más puede decidir, ofrece **Decidirlo usted mismo**, y la decisión queda registrada como tomada a solas.
- La fecha de su pago no puede estar en el futuro. **Se aplica a** puede llegar hasta un mes por adelantado, para pagar con antelación.

**Véase también:** [Pague lo que debe](#pague-lo-que-debe) · [Avisos financieros](#avisos-financieros)

<!-- anchor: user.money.invoices -->
### Sus facturas

**Público:** Miembro

Quiere encontrar una factura, ver si está pagada y obtener su PDF.

<p><img src="images/user-money-invoices.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. Abra [Mis finanzas](https://fdittgen-png.github.io/deskilo/#/money) y elija **Facturas**.
2. Lea la lista, de la más reciente a la más antigua. Cada fila muestra el número, una etiqueta de estado, el mes, la fecha y el importe.
3. Pulse una factura para abrirla.
4. Pulse **Vista rápida** para leerla en pantalla, **Descargar PDF** para guardarla o **Compartir PDF** para enviarla.

<p><img src="images/user-money-invoices-detail.es.b8fa17aa9.jpg" width="280"></p>

**Conviene saber**

- Los estados son **Abierta**, **Pendiente de validación**, **Pagada**, **Parcialmente pagada**, **Parcialmente pagada · saldo anulado** y **Reembolsada**. Una factura abierta indica cuándo vence o cuántos días lleva vencida, y cuántos recordatorios ha recibido. El mismo día del vencimiento indica **Vence hoy**; está vencida a partir del día siguiente.
- Pulse el icono de pago en una factura abierta para ir a **Pagos**.
- Una factura abierta en euros se paga por transferencia sin teclear nada: toque **Copiar los datos de pago** o escanee el código con la app de su banco. El código también figura en la factura y en un recordatorio, y pide lo que queda por pagar.
- Si la lista está vacía, el espacio todavía no le ha facturado; factura un mes cuando lo cierra.
- Las facturas no se pueden editar. Una factura equivocada se marca como **Errónea** y se sustituye por una nueva; la errónea desaparece de su lista. Cuando varias facturas se agrupan en una, la factura agrupada las sustituye en su lista.
- Una línea facturada por horas, por días o por peso (por ejemplo *1.5 h a 90 EUR*, o *0.75 kg a 12.5 EUR por 10 kg*) muestra bajo su concepto la cantidad exacta, su unidad y el precio introducido, tal como los imprime el PDF; su importe es el fijado al emitir la factura. Una línea registrada por una versión más reciente de la aplicación se muestra tal cual e indica que no se puede usar aquí: actualice la aplicación para trabajar con ella.

**Véase también:** [Pague lo que debe](#pague-lo-que-debe) · [Sus finanzas en todos sus espacios](#sus-finanzas-en-todos-sus-espacios)

<!-- anchor: user.money.usage -->
### Cuánto costó cada reserva

**Público:** Miembro · Administrador/a

Quiere ver, reserva por reserva, lo que se ha facturado este mes.

<p><img src="images/user-money-usage.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. Abra [Mis finanzas](https://fdittgen-png.github.io/deskilo/#/money) y elija **Uso**.
2. Elija el mes con las flechas.
3. Lea cada tarjeta: el día, la hora, el lugar y después **Reservado**, **Presente** y **Facturado**.
4. Si se marchó antes de tiempo de una reserva, pulse **Facturar el tiempo que estuve**, añada un motivo si lo desea y pulse **Pedir**.
5. Para un resumen del mes, pulse **Informe de consumo del mes**.

**Conviene saber**

- Una reserva en la que nadie hizo el registro de entrada se factura completa, y la tarjeta lo indica.
- Usted nunca decide su propia solicitud: la acepta o la rechaza otra persona. Una fila corregida sigue mostrando lo que era antes.
- Los administradores pueden pedir **Eliminar este registro**.

**Véase también:** [Informes](#informes-vista-rápida-descarga-compartir) · [La hoja de reserva](#la-hoja-de-reserva)

<!-- anchor: user.money.alerts -->
### Avisos financieros

**Público:** Miembro · Administrador/a

Quiere ver lo que le espera en asuntos de dinero, sin leer todo el flujo de novedades.

<p><img src="images/user-money-alerts.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. Abra [Mis finanzas](https://fdittgen-png.github.io/deskilo/#/money).
2. Pulse **Avisos financieros**, la fila de arriba. El número de la campana indica cuántos están pendientes.
3. Lea la lista: primero las solicitudes que debe confirmar y después los eventos de dinero.

**Conviene saber**

- Es la vista habitual de avisos de [Eventos](https://fdittgen-png.github.io/deskilo/#/events), ya filtrada por dinero.
- Los pagos, gastos y medias jornadas extra que usted envió aparecen aquí mientras esperan confirmación, e indican quién los validó o rechazó.
- La fila aparece cuando la función **Pestaña Eventos** está activada.

**Véase también:** [Apruebe o rechace un gasto](#apruebe-o-rechace-un-gasto)

<!-- anchor: user.money.reports -->
### Informes: vista rápida, descarga, compartir

**Público:** Miembro

Quiere un documento sobre su propio dinero, para leerlo, conservarlo o enviarlo a su gestor.

<p><img src="images/user-money-reports.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. Abra [Mis finanzas](https://fdittgen-png.github.io/deskilo/#/money) y elija **Documentos**.
2. Elija el mes con las flechas, para los informes que dependen de un mes.
3. Pulse un informe: **Mis condiciones**, **Informe de pagos**, **Informe de consumo** o **Extracto del mes (PDF)**.
4. Elija **Vista rápida**, **Descargar PDF** o **Compartir PDF**.

<p><img src="images/user-money-reports-actions.es.b8fa17aa9.jpg" width="280"></p>

**Conviene saber**

- Las mismas tres opciones aparecen en cada informe y en cada factura.
- **Vista rápida** muestra el documento en pantalla sin guardar nada.
- Un informe que no ve es porque no está activado en su espacio.

**Véase también:** [Sus facturas](#sus-facturas) · [Sus precios negociados](#sus-precios-negociados)

<!-- anchor: user.money.negotiation -->
### Sus precios negociados

**Público:** Miembro

Quiere saber si paga la tarifa del espacio o un precio acordado solo para usted.

<p><img src="images/user-money-negotiation--card.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. Abra [Mis finanzas](https://fdittgen-png.github.io/deskilo/#/money) y elija **Documentos**.
2. Lea **Mis precios negociados**. Sus precios están en tres grupos: **Cada mes** es lo que debe todos los meses, **Solo si se usa** es lo que cuesta un medio día más allá de su parte, un servicio, un paquete o un puesto, y cuándo, **Incluido** es lo que tiene sin pagar más. **Mis condiciones** imprime los mismos grupos; su título es **Resumen de precios** hasta que se confirma un acuerdo, y después **Acuerdo**.
3. Pulse **Quién puede ver esto** para saber quién puede leer sus precios.

**Conviene saber**

- «Está con la tarifa del espacio» significa que no se aplica ningún acuerdo; los precios son los del espacio. **Sin fijar** significa que nadie ha fijado aún ese precio.
- Cuando se aplica un acuerdo, la tarjeta indica desde qué día, y sus propios precios sustituyen a la tarifa.
- Un acuerdo propuesto para usted espera como «pendiente de validación» y solo se aplica una vez validado.
- Un acuerdo nuevo que está confirmado y empieza más tarde se anuncia debajo de los precios, con su día. Hasta entonces valen los precios mostrados.
- No puede cambiar un acuerdo aquí; lo propone un administrador. Véase [Negociación de precios](#negociación-de-precios).

**Véase también:** [Consulte su extracto](#consulte-su-extracto)

<!-- anchor: user.money.documents.library -->
### Abra un documento de la biblioteca

**Público:** Miembro

Quiere los estatutos, una guía o los estados que su espacio ha compartido.

**Pasos**

1. Abra [Mis finanzas](https://fdittgen-png.github.io/deskilo/#/money), elija **Documentos** y pulse **Biblioteca de documentos**, o vaya directamente a [Biblioteca de documentos](https://fdittgen-png.github.io/deskilo/#/documents).
2. Encuentre su documento en su categoría: **Estatutos y legal**, **Estados financieros**, **Actas de reuniones**, **Guías y manuales** u **Otros documentos**.
3. Púlselo. Se abre en su navegador desde el lugar donde esté almacenado.

**Conviene saber**

- Solo ve los documentos que su rol puede leer; un candado marca los reservados a **Admins y propietarios** o **Solo propietarios**.
- La biblioteca contiene enlaces. Quién puede abrir el archivo se decide donde está almacenado, no en DesKilo.
- Los administradores con el permiso adecuado añaden y eliminan documentos; véase [Título del documento](#título-del-documento).

**Véase también:** [Informes](#informes-vista-rápida-descarga-compartir)

<!-- anchor: user.money.expense -->
### Envíe un gasto

**Público:** Miembro

Ha pagado algo para el espacio y quiere que el espacio se lo reembolse.

<p><img src="images/user-money-expense.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. Abra [Mis finanzas](https://fdittgen-png.github.io/deskilo/#/money), elija **Pagos** y pulse **Enviar un gasto**.
2. Introduzca el **Importe**.
3. Elija una **Categoría**: **Café y cocina**, **Equipamiento**, **Material** u **Otro**.
4. Escriba una **Descripción**.
5. Si ha comprado algo que usarán los miembros, active **Es un suministro para el espacio** (la opción aparece cuando su espacio tiene activado **Suministros desde gastos**) e indique el artículo, la cantidad y el precio unitario.
6. Pulse **Enviar para confirmación**.

**Conviene saber**

- Verá «Gasto enviado — a la espera de aprobación». El gasto solo cuenta una vez confirmado.
- Un suministro confirmado pasa al catálogo como servicio: los miembros que lo usan lo pagan.
- En un espacio sujeto a IVA con **IVA soportado** activado, elija el **IVA de este gasto** y la **Parte deducible (%)** — 100 % salvo que parte del gasto sea privada o sirva a una actividad exenta. Una vez aprobado el gasto, su IVA deducible se resta en la declaración del IVA del mes de la aprobación. Active **Un bien de inversión** para un equipo que el espacio conserva y amortiza: su IVA se declara en su propia línea (casillas 30/31 del Modelo 303). Un gasto programado pregunta lo mismo una vez, y cada vencimiento lo lleva.
- Lo que usted adelanta con regularidad tiene su propia puerta, **Gastos programados**, junto a este botón. Lo que la empresa paga con regularidad a un proveedor se introduce en [Costes recurrentes](#costes-recurrentes).

**Véase también:** [Apruebe o rechace un gasto](#apruebe-o-rechace-un-gasto)

<!-- anchor: user.money.expenses.vat -->
### El IVA de un gasto

**Público:** Miembro · Administrador/a · Propietario

Un gasto lleva IVA, y quiere que el espacio deduzca la parte correcta.

**Pasos**

1. En el formulario del gasto, o en **Gastos programados**, elija el **IVA de este gasto**: un tipo, o **Sin IVA**.
2. Introduzca la **Parte deducible (%)**: 100, salvo que parte del gasto sea privada o sirva a una actividad exenta.
3. Active **Un bien de inversión** para el equipamiento que el espacio conserva y amortiza.
4. Para un servicio comprado en el extranjero sin el impuesto de su país, active **Comprado a un proveedor en el extranjero**. El importe introducido es entonces la base: el espacio adeuda sobre él el impuesto por adquisición y deduce su parte.

**Conviene saber**

- Los campos aparecen cuando el espacio está sujeto al IVA y **IVA soportado** está activado.
- **Comprado a un proveedor en el extranjero** solo aparece si la declaración de su país tiene una casilla para ese impuesto, por ejemplo la declaración suiza (casilla 383).
- Un gasto programado lo pregunta una vez, y cada repetición conserva la respuesta.
- El IVA deducible cuenta en el mes en que se aprueba el gasto.

**Véase también:** [Envíe un gasto](#envíe-un-gasto) · [La declaración suiza: casillas 205 y 383](#la-declaración-suiza-casillas-205-y-383)

<!-- anchor: user.money.expense.approve -->
### Apruebe o rechace un gasto

**Público:** Administrador/a · Propietario

Hay un gasto en espera y usted decide si el espacio lo paga.

<p><img src="images/user-money-expense-approve.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. Abra [Eventos](https://fdittgen-png.github.io/deskilo/#/events), o pulse **Avisos financieros** en [Mis finanzas](https://fdittgen-png.github.io/deskilo/#/money).
2. Busque, bajo **Por decidir**, la línea que indica el importe y el miembro.
3. Pulse **Aceptar** para confirmarlo, o la cruz para **Rechazar** el gasto.

**Conviene saber**

- Algunos gastos necesitan más de una validación. La línea indica cuántas están hechas, por ejemplo «1/2 validaciones».
- Quién puede validar, y cuántas validaciones se requieren, se define en las [Reglas de validación](#reglas-de-validación-dominio-por-dominio).
- Cada decisión queda en la línea: quién confirmó o rechazó, y cuándo. El miembro ve el resultado.
- **Avisos financieros** en Finanzas solo aparece cuando la función **Pestaña Eventos** está activada.

**Véase también:** [Avisos financieros](#avisos-financieros)

<!-- anchor: user.money.sales -->
### La página Ventas

**Público:** Administrador/a · Propietario

Quiere encontrar en un solo lugar todo lo que el espacio vende y factura.

<!-- image: user-money-sales -->

**Pasos**

1. Abra [Ventas](https://fdittgen-png.github.io/deskilo/#/money/sales), o toque **Ventas** en [Mis finanzas](https://fdittgen-png.github.io/deskilo/#/money).
2. Toque **Servicios** para cambiar lo que los miembros pueden comprar. La línea aparece si puede gestionar los servicios.
3. Toque **Facturas** para emitir y seguir las facturas.
4. Toque **Pases de invitado** para los pases vendidos en recepción, si el espacio los vende.
5. Toque **Registro de facturas** para la lista de todas las facturas emitidas, o **Tarifas y paquetes** para cambiar los precios. **Tarifas y paquetes** aparece si puede gestionar las reglas de facturación.

**Conviene saber**

- Cada línea abre la pantalla que siempre abrió, con los mismos derechos. La página solo las reúne.
- La página aparece cuando la facturación está activada en el espacio y usted es administrador/a.

**Véase también:** [La facturación de un vistazo](#la-facturación-de-un-vistazo) · [La página Compras y Añadir compra / gasto](#la-página-compras-y-añadir-compra--gasto)

<!-- anchor: user.money.guest-passes -->
### Vender y revocar un pase de invitado

**Público:** Administrador/a · Propietario

Un invitado que no es miembro ocupa un puesto un día o unas horas, paga en recepción y recibe una factura.

<p><img src="images/user-money-guest-passes--sale.en.b37e2c0fb.jpg" width="280"></p>

*Pases vendidos*

<details>
<summary>Captura completa (en inglés)</summary>

<p><img src="images/user-money-guest-passes.en.b37e2c0fb.jpg" width="280"></p>

</details>

**Pasos**

1. Abra [Pases de invitado](https://fdittgen-png.github.io/deskilo/#/money/guest-passes), o **Pases de invitado** en la página [Ventas](https://fdittgen-png.github.io/deskilo/#/money/sales).
2. La primera vez, pulse **Añadir un pase**: su **Nombre**, **Por día** o **Por hora**, el **Precio por unidad** y **A la venta**.
3. Pulse **Vender un pase**, elija el **Pase** y el **Puesto**, los días (**Desde**, **Hasta**) y el nombre y el contacto del invitado, y marque **Pagado en recepción** si ya pagó.
4. **Pases vendidos** lista cada pase con lo **Usado**. Para retirar pases, selecciónelos, pulse **Revocar** y confirme.

**Conviene saber**

- El invitado no se convierte en miembro; su nombre y su contacto se imprimen en la factura.
- Revocar anula las reservas que aún no han empezado. Los días ya empezados se quedan, y no se mueve dinero: corrija la factura del invitado en su página si hay que devolverle dinero.
- **Revocados, factura sin corregir** lista los pases revocados cuya factura aún espera su corrección; **Abrir la factura** le lleva a ella.
- Un pase por horas vale para un día; un pase por días dura de 1 a 31 días.

**Véase también:** [La página Ventas](#la-página-ventas) · [Seguir una factura](#seguir-una-factura)

<!-- anchor: user.money.purchases -->
### La página Compras y Añadir compra / gasto

**Público:** Miembro · Administrador/a · Propietario

Compró algo para el espacio, o un proveedor envió una factura, y quiere registrarlo.

<!-- image: user-money-purchases -->

**Pasos**

1. Abra [Compras](https://fdittgen-png.github.io/deskilo/#/money/purchases), o toque **Compras** en [Mis finanzas](https://fdittgen-png.github.io/deskilo/#/money).
2. Toque **Añadir compra / gasto**.
3. Si puede registrar facturas de proveedor, responda a **¿Quién pagó?**:
   - **Pagué yo**: se abre el formulario de gasto. Una vez aprobado, el espacio se lo debe.
   - **Aún sin pagar**: una factura de proveedor que el espacio todavía debe pagar.
   - **El espacio ya pagó**: registre la factura. Una vez aprobada, registre su pago desde **Por pagar**.
   - **Abono de un proveedor**: el proveedor devuelve parte de una factura. Véase [Registrar el abono de un proveedor](#registrar-el-abono-de-un-proveedor).
4. Rellene el formulario que se abre y guárdelo.

**Conviene saber**

- Sin el derecho a registrar facturas de proveedor, la pregunta se omite y se abre el formulario de gasto.
- Los demás botones de la página abren **Proveedores**, **Compras** (la lista de documentos de compra), los [costes recurrentes](#costes-recurrentes), el arrendamiento, el equipamiento y las salas alquiladas, cada uno cuando el espacio lo usa.
- **Compras** lista las facturas de proveedor y los justificantes que los miembros pagaron para el espacio, un documento cada uno. Las pestañas son **Documentos** y **Por pagar**.

**Véase también:** [Envíe un gasto](#envíe-un-gasto) · [Una factura de proveedor, del registro a la aprobación](#una-factura-de-proveedor-del-registro-a-la-aprobación)

<!-- anchor: user.money.purchases.bills -->
### Una factura de proveedor, del registro a la aprobación

**Público:** Administrador/a · Propietario

Un proveedor envió una factura y quiere que el espacio la deba, con la aprobación de una segunda persona.

**Pasos**

1. Después de una entrega, abra el pedido y toque **Registrar la factura del proveedor**: el formulario se abre con las líneas del pedido. Sin pedido, toque **Añadir factura de proveedor** en **Compras**, o use **Añadir compra / gasto**.
2. Rellene el formulario: véase [Rellenar una factura de proveedor](#rellenar-una-factura-de-proveedor).
3. Toque **Guardar borrador**. La página de la factura dice: «Un borrador: envíelo a aprobación cuando esté completo.»
4. Toque **Enviar a aprobación**.
5. Otra persona abre [Facturas de proveedores por aprobar](https://fdittgen-png.github.io/deskilo/#/money/purchases/approvals) y toca **Aprobar**, o **Rechazar** indicando el motivo. ¿Trabaja a solas? Ábrala usted.
6. Una vez aprobada, la factura se debe al proveedor hasta que se pague.

**Conviene saber**

- Una factura necesita su proveedor, su fecha y un importe antes de poder enviarse. Hasta entonces puede corregirla: véase [Cambiar una factura en borrador](#cambiar-una-factura-en-borrador).
- El botón de la página del pedido está ahí en cuanto se aceptó mercancía y mientras ninguna factura nombre el pedido.
- Otra persona decide una factura que usted registró o envió: su página muestra **A la espera de:** y los nombres de quienes pueden.
- Si nadie más puede decidir, decide usted: el botón dice **Aprobar (usted es la única persona que puede)**. Una persona invitada que aún no se ha unido, un miembro en pausa y un miembro sin acceso no cuentan. La decisión queda en la página de la factura, en **Decidido por la única persona que podía**, y en los eventos. En cuanto una segunda persona puede decidir, su próxima factura la espera.
- En un lado de prueba que nunca fue real, el propietario aprueba y paga en solitario su propia factura, aunque otra persona pudiera hacerlo. La página dice quién decidiría en el lado real: véase [Para qué sirve un espacio de prueba](#para-qué-sirve-un-espacio-de-prueba).
- **Permitírselo hasta un importe**, en una factura en espera, abre el ajuste **Una sola persona puede aprobar una factura de menos de**. Por debajo, usted decide sobre sus propias facturas, notas de crédito y reembolsos, si tiene el derecho. Un importe en otra moneda cuenta al tipo de cambio que otra persona registró para él; si no lo hay, decide otra persona. 0 mantiene la regla de que decida otra persona. Rechazar lo propio siempre requiere otra persona, salvo que usted sea la única.
- Una palabra dice en qué estado está la factura, en su página y en la lista: vea [En qué estado está una factura de proveedor](#en-qué-estado-está-una-factura-de-proveedor).
- Una factura que cobra más que la mercancía aceptada queda **En espera** una vez aprobada. Cuando el proveedor la corrija, toque **Registrar el abono** en su página: véase [Registrar el abono de un proveedor](#registrar-el-abono-de-un-proveedor).
- Registrar una factura requiere **Registrar facturas de proveedor**. Decidirla requiere **Aprobar gastos**.

**Véase también:** [Lo que debe el espacio: Por pagar](#lo-que-debe-el-espacio-por-pagar) · [Saldos de proveedores](#saldos-de-proveedores)

<!-- anchor: user.money.purchases.bill-state -->
### En qué estado está una factura de proveedor

**Público:** Administrador/a · Propietario

Quiere ver de un vistazo qué espera una factura de proveedor y dar el siguiente paso.

**Pasos**

1. Abra [Compras](https://fdittgen-png.github.io/deskilo/#/money/purchases) y toque **Compras**. La columna **Estado** dice cómo está cada factura; en un teléfono, el estado está en la tarjeta de la factura.
2. Toque la factura. La primera línea de su página dice el mismo estado, con el siguiente paso debajo.
3. Haga lo que pide el estado, como indica la tabla.

| Estado | Qué significa | Qué hacer |
|---|---|---|
| **Borrador** | La factura todavía no se ha enviado. | Toque **Editar** para corregirla y después **Enviar a aprobación**. |
| **Pendiente de aprobación** | Decide otra persona. La página nombra quién puede. | Quien puede toca **Aprobar** o **Rechazar**. |
| **En espera** | La factura difiere de las mercancías aceptadas, y no se paga nada hasta que usted decida. | Toque el botón que empieza por **Liberar y deber** e indique el motivo: entonces se debe el importe completo. O toque **Registrar el abono**. |
| **Por pagar** | Lee lo que queda y cuándo vence. | Toque **Registrar pago**. |
| **Pagada** | No queda nada. Lee el día del último pago. | Nada. |
| **Saldada con un abono** | No queda nada, y un abono saldó el resto. | Nada. Lo que el proveedor aún le debe puede pagar su próxima factura. |

**Cuando el proveedor le debe dinero.** Un abono puede devolver más de lo que quedaba de su factura. La próxima factura de ese proveedor en estado **Por pagar** lo dice, por ejemplo «Atelier Plume le debe 97,59 €». Toque **Usarlo para esta factura**, compruebe el importe y confirme. La página dice lo que queda después por pagar y lo que el proveedor todavía le debe.

**Conviene saber**

- Nada se salda antes de que usted confirme, y puede usar solo una parte. De varios saldos a favor se ofrece primero el más antiguo, uno cada vez. Un saldo paga facturas en su propia moneda.
- Una factura pagada en parte sigue **Por pagar** y dice lo que queda.
- Un saldo usado por error se recupera como un pago, con **Revertir**.
- Liberar una factura requiere **Aprobar gastos**, registrar un abono **Registrar facturas de proveedor**, y pagar o usar un saldo **Registrar pagos a miembros**.

**Véase también:** [Una factura de proveedor, del registro a la aprobación](#una-factura-de-proveedor-del-registro-a-la-aprobación) · [Lo que debe el espacio: Por pagar](#lo-que-debe-el-espacio-por-pagar)

<!-- anchor: user.money.purchases.bill-form -->
### Rellenar una factura de proveedor

**Público:** Administrador/a · Propietario

Tiene delante el papel del proveedor y quiere registrar lo que cobra y el IVA que la empresa puede deducir.

**Pasos**

1. Elija el **Proveedor**.
2. Introduzca el **Número de factura** y la **Fecha de la factura** que figuran en el papel.
3. Si la factura cobra un pedido, elíjalo en **Pedido de compra**. Sus líneas se rellenan solas.
4. Introduzca el **Total con impuestos** de la línea.
5. Elija el tipo en **IVA de este gasto**, o **Sin IVA**.
6. En **¿Para qué es?**, diga para qué lo compró: por ejemplo **Uso corriente**, **Servicio comprado**, **Mercancías para reventa** o **Equipo duradero**.
7. Si una parte del IVA no se puede deducir, toque **Más sobre esta línea** y baje la **Parte deducible (%)**.
8. Toque **Añadir una línea** para cada cosa más que figure en el papel.
9. Compare **IVA** y **Total**, debajo de las líneas, con el papel.
10. Elija la **Categoría**, compruebe el **Vencimiento** y toque **Guardar borrador**.

**Conviene saber**

- **Lo que propone la aplicación.** El tipo de IVA, la parte deducible y el uso vienen del pedido, del artículo, de la última factura de este proveedor o de la categoría. Lo que usted elige se queda, aunque después cambie otra cosa. Para un proveedor en el extranjero, solo el pedido o una factura anterior propone un tipo; si no, elíjalo usted.
- **Lo que se deduce.** La frase debajo de una línea indica su tipo, su IVA y cuánto de ese IVA es deducible. Una factura con una línea sin tipo de IVA no deduce nada hasta que se indique su IVA: consulte [Facturas que faltan en la declaración de IVA](#facturas-que-faltan-en-la-declaración-de-iva).
- **Más sobre esta línea** contiene también **Impuesto incluido**, para un papel que difiere en un céntimo, la **Descripción**, el **Artículo comprado** con su cantidad y su unidad, y **Dónde se imputa el coste**. Los dos últimos están ahí cuando la empresa los usa.
- **El pedido.** Los importes parten de lo que la mercancía aceptada deja por facturar, descontadas las facturas anteriores; mientras no se haya aceptado nada, del total del pedido. Corríjalos según el papel. Las líneas que usted ya había escrito siguen junto a las del pedido: elimine lo que se cobraría dos veces. En **Comparación con el pedido**, una línea que factura más de lo aceptado ofrece **Tomar la cantidad aceptada**.
- **El vencimiento** se calcula con la fecha de la factura y el plazo de pago del proveedor o, si no lo hay, el plazo habitual de la empresa. Un día que introduzca usted se queda.
- Una empresa sin IVA no ve tipo, ni parte, ni total de IVA.
- **Los días de una factura.** Desde un cargo bancario, el formulario dice cuándo pagó el banco, por ejemplo **Pagada el 3 de enero de 2027, por el banco**. Esa no es todavía la fecha de la factura: introduzca la **Fecha de la factura** o toque **La factura tiene la misma fecha**. Sin su fecha, la factura queda como borrador; mientras tanto puede anotar cuándo llegó en **Recibida el**.
- **Esto se repite regularmente** convierte una factura en un coste recurrente de su proveedor: véase [Costes recurrentes](#costes-recurrentes).

**Véase también:** [La categoría de una factura de proveedor](#la-categoría-de-una-factura-de-proveedor) · [Categorías de gastos](#categorías-de-gastos) · [Registrar una entrega](#registrar-una-entrega)

<!-- anchor: user.money.purchases.bill-draft -->
### Cambiar una factura en borrador

**Público:** Administrador/a · Propietario

Guardó una factura de proveedor y quiere corregirla antes de enviarla a aprobación.

**Pasos**

1. Abra el borrador en **Compras** y toque **Editar**. El formulario muestra todo lo que guardó.
2. Corrija lo que esté mal y toque **Guardar borrador**.
3. Toque **Enviar a aprobación** cuando la factura esté completa.

**Conviene saber**

- **Otra persona cambió el borrador entretanto.** No se guarda nada, y el formulario lo dice. Sus datos siguen ahí: anote lo que necesite, toque **Volver a cargar y descartar mis datos** e introdúzcalo de nuevo.
- **Alguien envió el borrador entretanto.** Ya no es un borrador: el formulario se cierra y dice que sus datos no se han guardado.
- **Una factura sin fecha no se envía.** La aplicación dice que falta la fecha. Toque **Editar**, introduzca la **Fecha de la factura** que figura en el papel, guarde y envíe la factura de nuevo.
- Solo se puede editar un borrador, y requiere **Registrar facturas de proveedor**.

**Véase también:** [Una factura de proveedor, del registro a la aprobación](#una-factura-de-proveedor-del-registro-a-la-aprobación) · [Rellenar una factura de proveedor](#rellenar-una-factura-de-proveedor)

<!-- anchor: user.money.purchases.delivery -->
### Registrar una entrega

**Público:** Propietario · Administrador/a con el permiso

La mercancía de un pedido ha llegado y quiere anotar lo que llegó y tenerlo en existencias.

**Pasos**

1. Abra el pedido enviado y toque **Registrar una entrega**.
2. Si todo llegó como se pidió, compruebe el día en **Llegó el** y toque **Registrar la entrega**. Eso es todo.
3. Si no, toque **Algo es diferente**. Cada línea muestra lo que se pidió; introduzca en **Llegado** lo que llegó y en **Rechazado** lo que rechazó de ello, con el motivo.
4. Para otro lugar, un lote u otro coste de una línea, toque **Otro lugar, lote o coste**.

**Conviene saber**

- **La mercancía que usted mismo compró y trajo** no necesita un pedido previo: en **Nuevo pedido** elija el proveedor, los artículos y las cantidades, y toque **Ya está aquí**. El pedido se guarda y se marca como enviado, sin correo, y se abre este formulario. Si lo cierra, el pedido espera su entrega.
- **Un pedido que usted ya ha hecho**, por teléfono o en la tienda del proveedor: termine el formulario con **Guardar y marcar como enviado**. El pedido se guarda y se marca como enviado en un solo paso, sin correo, y se abre su página. Si no se puede marcar, el borrador se conserva y la página dice por qué: toque allí **Marcar como enviado**.
- Una línea de un pedido nuevo empieza con la unidad, el precio y el IVA con que se compra el artículo; con un proveedor extranjero, el IVA lo elige usted. **Último pago** muestra el precio de la última factura. Si cambia el precio, **Recordar para este proveedor** lo guarda para el próximo pedido en cuanto este se envía. A una empresa no registrada a efectos del IVA no se le pide ningún tipo: el precio de una línea es lo que paga, impuestos incluidos.
- Se acepta lo que llegó menos lo rechazado. La mercancía rechazada nunca entra en existencias.
- **Poner la mercancía en existencias** está activado cuando el negocio lleva en existencias un artículo del pedido. La mercancía va al lugar habitual de cada artículo, al precio del pedido. Desactívelo para registrar solo la entrega.
- **El IVA que no puede deducir** forma parte de lo que cuesta esta mercancía. Doce bolsas a 6,35 son 76,20 sin IVA; cuando se aprueba la factura del proveedor con 4,19 de ese IVA, cuestan 80,39. La factura debe pertenecer al pedido y nombrar el artículo. Un coste que usted mismo ha introducido, y un precio que ya incluye el IVA, se quedan como están.
- **Lugar para toda la entrega** envía cada línea a un mismo lugar. Con un solo lugar, el campo no aparece.
- Un pedido en otra moneda no tiene coste conocido: introduzca el total en su moneda, o déjelo.
- Si se corta la conexión al guardar, el formulario dice que la entrega puede estar guardada. Toque **Comprobar**: el pedido se lee de nuevo.
- La página del pedido muestra cada artículo una vez: lo pedido, lo recibido, lo rechazado y lo que está en existencias, su precio y su total sin IVA, o con impuestos si la empresa no está registrada a efectos del IVA. Toque la cantidad en existencias para ver adónde fue la mercancía.
- **La variante que pide.** Si un artículo existe en varios colores o tallas, la línea pregunta cuál quiere; el pedido, su página impresa y la recepción la indican. Al llegar la mercancía, el formulario empieza con la variante pedida; elija otra si llegó algo distinto, y el pedido queda como estaba. Con una empresa vinculada la variante también se envía: si el proveedor elige otra, se le pregunta antes a usted, y si no tiene código para la suya, la elige antes de confirmar.
- Un borrador aún no tiene número. Indica el día en que se empezó, sus líneas y su total, para distinguir dos borradores.
- Cuando se ha aceptado mercancía y ninguna factura nombra el pedido, **Registrar la factura del proveedor** abre la factura con el proveedor y el pedido elegidos.
- Una factura registrada para el pedido figura en su página con su número, su estado y su importe, igual que un abono. Tóquela para abrirla; **Atrás** vuelve al pedido. Una factura retirada no se nombra.
- ¿El proveedor facturó mercancía rechazada? Una vez aprobada esa factura, el pedido muestra **Registrar el abono**: véase [Registrar el abono de un proveedor](#registrar-el-abono-de-un-proveedor).
- **Qué ocurre con los artículos que rechaza.** Si el pedido no está vinculado, el formulario pregunta **¿Qué ocurre con los artículos rechazados?** Elija **El proveedor los envía de nuevo**: esa cantidad vuelve a estar abierta en el pedido y la recibe más tarde como cualquier otra entrega. O elija **El asunto queda cerrado**. Puede cambiar su respuesta en la página del pedido: **Al final se envían de nuevo** o **Ya no llegan**. Si el pedido está vinculado, el formulario no pregunta nada: su proveedor dice si los artículos se envían de nuevo y su pedido lo muestra.
- Por los artículos que se envían de nuevo no hay una segunda factura ni una factura rectificativa. Por los que ya no llegan, el proveedor le debe una factura rectificativa si se facturaron.

**Véase también:** [Una factura de proveedor, del registro a la aprobación](#una-factura-de-proveedor-del-registro-a-la-aprobación)

<!-- anchor: user.money.purchases.credit-note -->
### Registrar el abono de un proveedor

**Público:** Administrador/a · Propietario

Un proveedor devuelve parte de una factura, por ejemplo por mercancía que usted rechazó, y usted quiere que lo debido vuelva a ser correcto.

**Pasos**

1. Empiece donde esté. En la página de una factura retenida, o del pedido cuya mercancía rechazada se facturó, toque **Registrar el abono**. Para cualquier otra factura aprobada, toque **Añadir compra / gasto** en **Compras**, elija **Abono de un proveedor**, después el **Proveedor** y la factura en **¿Qué factura corrige?**.
2. Introduzca el **Número del abono** y compruebe la **Fecha del abono**: ambos figuran en el papel.
3. Compare **Lo que se devuelve** con el papel. La mercancía facturada pero no aceptada ya está rellenada; cualquier otra línea empieza sin nada. Corrija la **Cantidad devuelta** o, en una línea sin cantidad, el **Importe devuelto, con IVA**.
4. Lea la última línea. Dice lo que quedará por pagar de la factura, o lo que el proveedor le deberá.
5. Toque **Guardar y aplicar**. El abono cuenta enseguida y se abre su página. Para aplicarlo más tarde, toque **Guardar borrador**.

**Conviene saber**

- **¿No puede aplicarlo usted?** Entonces solo está **Guardar borrador**, y el formulario dice quién puede aplicarlo. Esa persona abre el borrador en **Compras** y toca **Aplicar a su factura**. Registrarlo requiere **Registrar facturas de proveedor**, aplicarlo requiere **Aprobar gastos**.
- **Una factura retenida** se libera sola en cuanto lo que todavía cobra coincide con la mercancía aceptada.
- **Una factura pagada** sigue pagada: el proveedor le debe lo que el abono devuelve. Cuando llegue el dinero, elija el abono en ese movimiento: véase [Asignar los movimientos bancarios](#asignar-los-movimientos-bancarios).
- **La factura y sus abonos se nombran entre sí.** La factura los muestra en **Abonos de esta factura**, cada uno como **Aplicado**, **Aún no aplicado** o **Retirado**; el abono nombra la factura que corrige. Toque uno para abrirlo. Mientras un borrador ya devuelva toda la mercancía rechazada, el pedido muestra en su lugar **Abrir el borrador del abono**.

**Véase también:** [Una factura de proveedor, del registro a la aprobación](#una-factura-de-proveedor-del-registro-a-la-aprobación) · [Registrar una entrega](#registrar-una-entrega)

<!-- anchor: user.money.purchases.linked -->
### Una factura de una empresa vinculada

**Público:** Administrador/a · Propietario

Una empresa vinculada que le suministra le envía su factura directamente. Nadie la teclea: usted la mira, la registra, y es un borrador en sus compras.

**Pasos**

1. La factura está en [Lo que le espera](https://fdittgen-png.github.io/deskilo/#/attention), con su número, la empresa y el importe. Varias aparecen allí en una sola línea. En [Compras](https://fdittgen-png.github.io/deskilo/#/money/purchases) esperan en **Facturas de empresas vinculadas**.
2. Toque la factura. La página está rellena con las líneas, el IVA y el vencimiento tal como los indica el vendedor, y el proveedor es su propia ficha de esa empresa.
3. Lea lo que se dice arriba: **Por comprobar** y **Cuenta nueva**, cuando hay algo.
4. Elija **Registrar**. La factura es ahora un borrador de compra, y se abre su página. Desde allí se envía a aprobación y se paga como cualquier otra factura.

**Conviene saber**

- **Por comprobar** nombra lo que hay que mirar: ya hay otra factura con este número (si es casi igual, se nombra lo que difiere), el número fiscal no es el que tiene registrado, o la factura llegó dos veces con cuentas de pago distintas. Aun así puede registrar la factura.
- **Cuenta nueva.** La aplicación dice **Cuenta nueva. Pregunte a … antes de pagar** con el nombre de la empresa cuando todavía no ha decidido sobre ninguna factura de esta empresa con esta cuenta. Pregunte por un medio que ya conozca, no con los datos de la factura. **Escribir** envía un mensaje a la empresa: la factura sigue abierta como la dejó, y **Abrir la conversación** le lleva allí. La ficha del proveedor no se modifica. El aviso está también en la página de la compra hasta que se aprueba o se rechaza.
- **Una nota de abono** se abre con la factura que corrige. Si la aplicación no encuentra ninguna factura suya aprobada, elíjala en **¿Qué factura corrige?**. Guárdela después como en [Registrar el abono de un proveedor](#registrar-el-abono-de-un-proveedor).
- **Se registra una vez.** Si alguien fue más rápido, la aplicación lo dice y abre ese borrador.
- **Sin el derecho a registrar compras** (**Registrar facturas de proveedor**) puede leer la factura, y la registra quien gestiona las compras. Para verla necesita **Ver las finanzas del espacio**.
- Nada se aprueba, se contabiliza ni se paga solo. El vendedor no se entera de lo que usted hace con la factura, salvo que active que se le avise de un rechazo: vea [Rechazar una factura y avisar al proveedor](#rechazar-una-factura-y-avisar-al-proveedor).

**Véase también:** [Enviar una factura directamente a una empresa vinculada](#enviar-una-factura-directamente-a-una-empresa-vinculada) · [Trabajar con una empresa vinculada](#trabajar-con-una-empresa-vinculada) · [Una factura de proveedor, del registro a la aprobación](#una-factura-de-proveedor-del-registro-a-la-aprobación)

<!-- anchor: user.money.purchases.refusal -->
### Rechazar una factura y avisar al proveedor

**Público:** Administrador/a · Propietario

Una factura de una empresa vinculada está mal, y el proveedor debe leer por qué sin que usted lo llame. Un interruptor en el vínculo se encarga de ello. Está desactivado al principio.

**Pasos**

1. Abra el proveedor y elija **Gestionar** en **Empresa vinculada**.
2. Active **Avisar a … cuando rechace una factura**; en él figura el nombre del proveedor.
3. Si una factura está mal, abra **Facturas electrónicas recibidas** desde [Contabilidad e IVA](https://fdittgen-png.github.io/deskilo/#/money/accounting), búsquela en **Facturas de proveedores** y pulse **Rechazar**.
4. Escriba el **Motivo**. Antes del botón lee **El proveedor leerá este motivo.** Después pulse **Rechazar**.

**Conviene saber**

- **Lo que lee el proveedor.** Su motivo y el día, y si una factura se ha abierto. Nunca se dice nada más: ni quién la rechazó, ni si una factura está contabilizada o pagada.
- **Desde cuándo vale.** Desde que lo activa. Lo que rechazó antes no se dice, y el proveedor solo sabe si se ha abierto una factura de las que llegan después. Un rechazo que se dijo permanece en el proveedor, también si usted lo desactiva o el vínculo termina.
- **Mientras está desactivado,** el proveedor lee **Entregada** en cada factura, tanto si usted la ha abierto o rechazado como si no.
- **Rechace antes de registrar.** Una factura que ya es una compra suya no se puede rechazar allí, y un rechazo no se puede retirar. El proveedor corrige una factura rechazada con una factura rectificativa y envía una nueva.
- **Quién puede hacerlo.** Necesita **Aprobar gastos** y **Ver las finanzas del espacio**. El interruptor solo está donde su empresa tiene **Facturas electrónicas recibidas**, es decir, con **Facturas** y **Entrega de facturas al cliente** en [Funciones](https://fdittgen-png.github.io/deskilo/#/features). Si ya está activado, permanece hasta que usted lo desactive. Para una empresa en otro servidor no existe este interruptor.

**Véase también:** [Una factura de una empresa vinculada](#una-factura-de-una-empresa-vinculada) · [Facturas electrónicas recibidas](#facturas-electrónicas-recibidas) · [Trabajar con una empresa vinculada](#trabajar-con-una-empresa-vinculada)

<!-- anchor: user.money.purchases.category -->
### La categoría de una factura de proveedor

**Público:** Administrador/a · Propietario

Quiere clasificar cada factura de proveedor según aquello en lo que se gastó, para encontrar juntas las compras de un mismo tipo.

**Pasos**

1. Al registrar una factura, elija su **Categoría** (opcional) entre las categorías de gastos de la empresa, o **Sin categoría**. En cuanto elige el **Proveedor**, se propone la categoría de la última factura de ese proveedor: «Propuesta a partir de la última factura de este proveedor».
2. Para encontrar las facturas de un tipo, abra **Compras** y elija una **Categoría** encima de la lista de documentos. **Todas las categorías** vuelve a mostrar todos los documentos.
3. Para cambiar la categoría de una factura en borrador, ábrala desde la lista y elija otra **Categoría** en su detalle. Solo cambia la categoría; el resto del borrador queda como está.

**Conviene saber**

- Las categorías son la misma lista que para los gastos, mantenida en **Categorías de gastos**. Sin esa función, una factura no tiene categoría y la lista no tiene filtro.
- La propuesta sigue al proveedor hasta que usted elige una categoría. Una categoría retirada desde esa última factura no se propone.
- Una vez enviada a aprobación, la categoría de una factura ya no cambia: su detalle la muestra. Cambiarla en un borrador requiere **Registrar facturas de proveedor**.
- Un borrador conserva una categoría retirada después de elegirla; una categoría retirada no se ofrece para ninguna otra factura. El filtro ofrece también las categorías retiradas, para seguir encontrando las facturas anteriores clasificadas en ellas.

**Véase también:** [Categorías de gastos](#categorías-de-gastos) · [Una factura de proveedor, del registro a la aprobación](#una-factura-de-proveedor-del-registro-a-la-aprobación)

<!-- anchor: user.money.purchases.to-pay -->
### Lo que debe el espacio: Por pagar

**Público:** Administrador/a · Propietario

Quiere ver lo que el espacio todavía debe y registrar lo que se pagó.

**Pasos**

1. En **Compras**, abra la pestaña **Por pagar**, o abra [Tesorería](https://fdittgen-png.github.io/deskilo/#/money/cash) y toque **Por pagar**.
2. Lea **Debido a proveedores** para las facturas aprobadas y **Debido a miembros** para los reembolsos de justificantes aprobados.
3. Toque **Registrar pago** en una línea. Introduzca el **Importe pagado**, la fecha (**Pagado el**), el **Método** y, si lo desea, una **Referencia (opcional)**.
4. Para un miembro que también debe dinero al espacio, toque en su lugar **Compensar con una factura**. Elija la **Factura**: el crédito liquida esa factura abierta en lugar de pagarse.
5. Para aplicar el abono de un proveedor, toque **Aplicar a su factura** en el abono. Para introducir uno, véase [Registrar el abono de un proveedor](#registrar-el-abono-de-un-proveedor).

**Conviene saber**

- Registre solo el dinero realmente pagado. El pago lo declara usted; el banco no lo confirma.
- Un pago erróneo nunca se borra. Toque **Revertir** e indique el motivo. Un pago ya aplicado a una factura no puede revertirse.
- Una compensación mantiene las ventas y el IVA de la factura; solo se explica su pago.
- Un abono se aplica a una factura aprobada del mismo proveedor, también a una en espera o pagada, y nunca devuelve más de lo que la factura cobró. Lo que supere el importe pendiente se lo debe el proveedor: vea [En qué estado está una factura de proveedor](#en-qué-estado-está-una-factura-de-proveedor). Lo aplica una persona distinta de quien lo registró, y una persona distinta del miembro a quien se le debe paga, compensa o revierte un reembolso, salvo que nadie más pueda o el importe sea inferior al del ajuste **Una sola persona puede aprobar una factura de menos de**. Ese importe está en la moneda del espacio; un reembolso o un abono en otra moneda cuenta al tipo de cambio que otra persona registró para él.
- En los ajustes del espacio, **Una segunda persona registra los pagos desde** significa que un pago de al menos ese importe no puede registrarlo la persona que aprobó la factura que paga. Un importe en otra moneda cuenta al tipo de cambio que otra persona registró para él; si no lo hay, otra persona registra el pago. 0 desactiva la regla. Si quien aprobó es la única persona que puede registrar pagos, lo registra, y eso queda en los eventos.
- Registrar un pago requiere **Registrar pagos a miembros**; una compensación requiere **Emitir facturas y conciliar pagos**.

**Véase también:** [La página Tesorería](#la-página-tesorería)

<!-- anchor: user.money.purchases.recurring -->
### Costes recurrentes

**Público:** Propietario · Administrador/a con el permiso

La empresa paga con regularidad a un proveedor, por internet o un seguro, y usted quiere ver qué se espera cada vez.

**Pasos**

1. Abra [Compras](https://fdittgen-png.github.io/deskilo/#/money/purchases) y toque [Costes recurrentes](https://fdittgen-png.github.io/deskilo/#/money/recurring-costs). La lista muestra cada contrato en curso con su proveedor, su precio y el próximo día previsto. **Terminados** muestra los que ya acabaron.
2. Toque **Nuevo coste recurrente**. No necesita ninguna factura.
3. Elija el **Proveedor**, diga de qué se trata e introduzca el **Importe** y el día del primer pago.
4. Indique cada cuánto se repite en **Cada**. En **Termina** diga cuándo acaba: **Cuando lo termine**, **Tras un número de veces** o **En un día concreto**.
5. Toque **Programar**.

**Conviene saber**

- **Desde donde esté.** **Esto se repite regularmente** abre el mismo formulario con lo que allí se sabe: en la página de un proveedor, en una factura de proveedor y en una salida de dinero del banco. Una factura aprobada que pagó un cargo bancario ofrece **Esto se repite cada mes**.
- **Un primer día en el pasado.** El formulario dice cuántos periodos pasados se esperarán al guardar. Sus facturas las asigna después.
- **Un proveedor con un contrato en curso.** Desde una factura, un cargo o el proveedor, DesKilo pregunta primero si es una de sus facturas. Toque el contrato para asignarla, por ejemplo **Asignar a Internet, 24,99 €**, u **Otro distinto** para introducir un segundo contrato.
- Los alquileres no figuran aquí: véase [El contrato de alquiler del local](#el-contrato-de-alquiler-del-local) y [Salas alquiladas](#salas-alquiladas). Lo que usted adelanta y le reembolsan es otra cosa: véase [Gastos programados](#gastos-programados).
- Hace falta **Registrar facturas de proveedor**, y **Gastos programados** activado en [Funciones](#un-interruptor-de-función).

**Véase también:** [Asignar las facturas de un coste recurrente](#asignar-las-facturas-de-un-coste-recurrente) · [Cambiar el precio de un coste recurrente o terminarlo](#cambiar-el-precio-de-un-coste-recurrente-o-terminarlo)

<!-- anchor: user.money.purchases.recurring-bills -->
### Asignar las facturas de un coste recurrente

**Público:** Propietario · Administrador/a con el permiso

Ha llegado una factura o un cargo bancario y quiere que ocupe el lugar de lo que el contrato esperaba.

**Pasos**

1. Abra [Costes recurrentes](https://fdittgen-png.github.io/deskilo/#/money/recurring-costs) y toque el contrato. En **Vencimientos** cada periodo está **Esperado**, **Parcialmente conciliado** o **Conciliado**.
2. Toque **Conciliar una factura** en un periodo. Elija la **Factura** y la **Línea de la factura**, e introduzca el **Importe cubierto**.
3. Si solo está el cargo bancario, abra su movimiento en [Extractos bancarios](https://fdittgen-png.github.io/deskilo/#/money/bank). En **Previsto por un contrato** elija el periodo que paga y toque **Registrar la factura del proveedor**.
4. El formulario nombra el periodo. Al guardarla, la factura pasa a aprobación y se asigna a ese periodo.

**Conviene saber**

- Una factura asignada sustituye lo que se esperaba; nunca añade un segundo coste.
- **No asignar a este periodo** en el formulario la convierte en una factura como las demás.
- Si la factura se guardó pero no se asignó, DesKilo lo dice. Asígnela en la página del contrato.
- Una factura que difiere del precio y una asignación errónea se tratan como en un alquiler: véase [Los vencimientos de renta y las facturas que los cubren](#los-vencimientos-de-renta-y-las-facturas-que-los-cubren).

**Véase también:** [Rellenar una factura de proveedor](#rellenar-una-factura-de-proveedor) · [Asignar los movimientos bancarios](#asignar-los-movimientos-bancarios)

<!-- anchor: user.money.purchases.recurring-change -->
### Cambiar el precio de un coste recurrente o terminarlo

**Público:** Propietario · Administrador/a con el permiso

El proveedor cobra un precio nuevo, o el contrato ha acabado.

**Pasos**

1. Abra [Costes recurrentes](https://fdittgen-png.github.io/deskilo/#/money/recurring-costs) y toque el contrato.
2. Para otro precio, toque **Nuevo precio**. Introduzca el **Importe** y, en **Válido desde**, el primer día. El formulario dice desde qué periodo cuenta el precio. Toque **Guardar el nuevo precio**.
3. Para acabar el contrato, toque **Terminar**, elija el **Último día** y, si quiere, un motivo. Toque **Terminar** otra vez.

**Conviene saber**

- Los periodos anteriores conservan su precio. La página del contrato muestra todos los precios en **Precios**.
- Un periodo ya asignado a una factura, o con un precio propio, lo conserva: elija un día posterior para el nuevo precio.
- Lo que se espera después del último día desaparece. Los periodos asignados a una factura se quedan.

**Véase también:** [Costes recurrentes](#costes-recurrentes)

<!-- anchor: user.money.purchases.lease -->
### El contrato de alquiler del local

**Público:** Propietario · Administrador/a con el permiso

El espacio alquila su local, y quiere registrar una sola vez la renta y los gastos que debe, con su historial.

<!-- image: user-money-purchases-lease -->

**Pasos**

1. Abra [Compras](https://fdittgen-png.github.io/deskilo/#/money/purchases) y toque **Contrato de alquiler**.
2. Toque **Añadir un contrato**. Un contrato se registra en tres pasos. En **Los locales**, elija el **Arrendador (un proveedor)** y escriba el **Local (dirección)**. Añada **Fijo hasta**, **Preaviso en meses** y la **Fianza** si el contrato los prevé; lo demás está plegado en **Superficie e indexación**.
3. En **Qué incluye**, marque las plantas o salas que alquila: vea [Los lugares que incluye un contrato de alquiler](#los-lugares-que-incluye-un-contrato-de-alquiler).
4. En **Inicio y alquiler**, indique el **Inicio**, el **Primer importe** y la periodicidad (**Pago**). **Los primeros periodos** muestran qué se deberá y por qué días. Toque **Activar el contrato** y el contrato queda en vigor. O toque **Guardar borrador** y termínelo otro día con **Continuar el borrador**.
5. Para los gastos, o cuando la renta cambie, toque **Nuevo importe** en **Renta y gastos**. Elija el **Concepto** (**Renta**, **Anticipo de gastos** u **Otro concepto**), el **Importe**, la periodicidad (**Pago**) y el día de inicio (**Desde**). Sustituye al importe vigente del mismo concepto; el anterior queda en el historial.
6. Para terminar el contrato, toque **Dar preaviso**. Introduzca **Preaviso dado el**, **El contrato termina el** y **¿Por qué termina?**. Se muestra entonces lo que sigue previsto en los lugares: véase [Cómo se usan los lugares de un contrato de alquiler](#cómo-se-usan-los-lugares-de-un-contrato-de-alquiler).
7. Cuando el arrendador facture los gastos del año, toque **Liquidar gastos**. Introduzca el período, el **Importe facturado** y el día de pago (**Vence el**).

**Conviene saber**

- Registre primero al arrendador como proveedor.
- Tras el preaviso, los importes programados se detienen el día en que termina el contrato. Los vencimientos ya presentados se conservan.
- Una liquidación descuenta los anticipos pagados en el período: un saldo se debe el día elegido, un excedente se registra como crédito. Un período se liquida una sola vez.
- Registrar el contrato requiere **Registrar el contrato de alquiler**; el espacio debe tener activado **Contrato de alquiler del local**.
- **Reparto del alquiler**, en un contrato en curso, dice qué regla reparte el alquiler entre sus salas, o que ninguna lo hace, que dos reglas lo reclaman o que la propia factura nombra el lugar. Se lee en la última factura aprobada vinculada al alquiler. Toque la línea para abrir la regla, si puede cambiar reglas. Ve la línea si puede leer el contrato y las cifras de costes. Más en la [guía del propietario](#costes-vencimientos-y-costes-compartidos-en-el-análisis).

**Véase también:** [Los vencimientos de renta y las facturas que los cubren](#los-vencimientos-de-renta-y-las-facturas-que-los-cubren) · [Saldos de proveedores](#saldos-de-proveedores)

<!-- anchor: user.money.purchases.lease.places -->
### Los lugares que incluye un contrato de alquiler

**Público:** Propietario · Administrador/a con el permiso

Quiere saber qué sala pertenece a qué contrato y no alquilar nunca dos veces la misma sala.

**Pasos**

1. Abra [Compras](https://fdittgen-png.github.io/deskilo/#/money/purchases) y toque **Contrato de alquiler**. Registre un contrato nuevo, o toque **Editar** en uno en vigor.
2. En **Lugares incluidos**, marque lo que alquila: una planta, una sala, una mesa o un puesto, o una sede entera si tiene varias. Una planta incluye todas sus salas. Si solo alquila algunas, márquelas a ellas y no la planta.
3. Cuando se rechaza un lugar, el motivo aparece debajo de la selección. Si el lugar pertenece a otro contrato en vigor, quite aquí la marca, o dele antes un último día en el otro contrato.
4. Cuando un lugar deja un contrato en vigor, toque **Editar** en el contrato, quite la marca y elija el último día del lugar. Pertenece al contrato hasta ese día, incluido.

**Conviene saber**

- Puede dejar los lugares para más tarde. El contrato está en vigor de todos modos.
- Un borrador no bloquea a nadie: dos borradores pueden indicar la misma sala. Un contrato en vigor conserva sus lugares hasta su último día, y ningún otro contrato puede tomarlos para los mismos días, ni siquiera como borrador.
- Indicar lugares no reparte la renta entre ellos. La renta sigue siendo un solo coste del contrato.
- Un lugar que añade a un contrato en vigor pertenece a él desde hoy. Si toma el relevo de otro que se va, empieza al día siguiente.

**Véase también:** [El contrato de alquiler del local](#el-contrato-de-alquiler-del-local) · [Cómo se usan los lugares de un contrato de alquiler](#cómo-se-usan-los-lugares-de-un-contrato-de-alquiler) · [Salas alquiladas](#salas-alquiladas)

<!-- anchor: user.money.purchases.lease.use -->
### Cómo se usan los lugares de un contrato de alquiler

**Público:** Propietario · Administrador/a con el permiso

Quiere saber para qué se usa una sala alquilada y qué sigue previsto en ella cuando termina el contrato.

**Pasos**

1. Abra [Compras](https://fdittgen-png.github.io/deskilo/#/money/purchases) y toque **Contrato de alquiler**. En un contrato en vigor que indica sus lugares, toque **Cómo se usa**. Se abre la semana de hoy.
2. Pase a otra semana con las flechas **Semana anterior** y **Semana siguiente**, o toque **Elegir un día**.
3. Lea lo que figura debajo de cada lugar: si se puede reservar, sus salas de clases, y las clases y reservas de la semana con su día y hora. **Sin uso esta semana** indica que no hay nada previsto.
4. Toque **Ver en el calendario** para abrir un lugar en el calendario, en la misma semana. Verá ese lugar, lo que forma parte de él y las reservas que lo ocupan también. Encima de los días aparece **Lugar** con su nombre; toque su cruz para volver a ver todos los lugares.
5. Después de dar el preaviso, o de quitar un lugar de un contrato en vigor, se abre **Lo que termina con él**. Ahí figuran las clases, las clases semanales y las reservas que siguen previstas en los lugares después de su último día.

**Conviene saber**

- No se cancela nada ni se avisa a nadie. Usted decide qué hacer con las clases y las reservas.
- Lo que otro contrato en vigor, u otro lugar de este contrato, sigue cubriendo no aparece en la lista. Un borrador no cubre nada.
- Puede volver a leer la lista en **Cómo se usa**, debajo de los lugares.
- Si el preaviso espera una decisión, verá la lista para el fin solicitado. El contrato sigue en vigor hasta que se acepte el preaviso.
- Aquí no se ve quién ha reservado, solo el lugar y la hora.
- La página de un lugar indica el contrato que lo cubre, y su último día si lo hay. Solo lo ven las personas que pueden leer el contrato.

**Véase también:** [El contrato de alquiler del local](#el-contrato-de-alquiler-del-local) · [Los lugares que incluye un contrato de alquiler](#los-lugares-que-incluye-un-contrato-de-alquiler) · [Filtrar el Calendario](#filtrar-el-calendario)

<!-- anchor: user.money.purchases.commitments -->
### Los vencimientos de renta y las facturas que los cubren

**Público:** Propietario · Administrador/a con el permiso

El contrato o una sala alquilada espera una renta cada mes, y quiere conciliar cada mes con la factura del arrendador, sin contar el coste dos veces.

**Pasos**

1. En **Contrato de alquiler** o **Salas alquiladas**, toque **Vencimientos**.
2. Lea cada mes: **Esperado**, **Parcialmente conciliado** o **Conciliado**.
3. Toque **Conciliar una factura** en un mes. Elija la **Factura** y la **Línea de la factura**, e introduzca el **Importe cubierto**.
4. Si la factura difiere de lo que el mes espera, toque **Aceptar la diferencia** y escriba **Por qué difiere la factura**.
5. Una conciliación errónea se deshace con **Revertir** y su motivo.

**Conviene saber**

- Una factura conciliada con un mes sustituye la expectativa de ese mes; nunca añade un segundo coste.
- Solo se concilian facturas de proveedor del arrendador pendientes o aprobadas, hasta lo que el mes todavía espera.
- Una diferencia aceptada va a los validadores: nada cambia hasta que decidan.

**Véase también:** [El contrato de alquiler del local](#el-contrato-de-alquiler-del-local) · [Salas alquiladas](#salas-alquiladas)

<!-- anchor: user.money.purchases.rented-rooms -->
### Salas alquiladas

**Público:** Propietario · Administrador/a con el permiso

El espacio alquila salas a un arrendador, y quiere que los miembros solo las reserven mientras dura el alquiler, y solo los que usted elija.

<!-- image: user-money-purchases-rented-rooms -->

**Pasos**

1. En el plano, abra **Reservable en su totalidad** en la planta y active **Otra persona nos alquila esta planta**; o actívelo en **Salas alquiladas**, en **Plantas**. Sus salas solo se reservan entonces dentro de un alquiler.
2. Abra [Compras](https://fdittgen-png.github.io/deskilo/#/money/purchases), toque **Salas alquiladas** y luego **Alquilar esta sala** en una sala.
3. Elija el **Arrendador**, el **Primer día** y, si el alquiler termina, el **Último día (opcional)**. Introduzca el **Coste mensual para el espacio** y la **Tarifa por media jornada para un miembro (opcional)**.
4. Elija quién puede reservar: **Abierta a todos los miembros**, o **Abierta también a estos miembros**, **Abierta también a estos roles** o **Abierta también a estos planes**, cada uno con su tarifa si lo desea.
5. Para alquilar la sala a sus clientes, active **Alquilar a clientes**. La opción aparece cuando el espacio alquila lugares a clientes. Revise antes su contrato: es el contrato el que dice si el arrendador lo permite.
6. Ponga el **Estado** en **Activo: reservable** y toque **Guardar**.

**Conviene saber**

- Una sala alquilada solo se reserva durante su período de alquiler, y solo por las personas elegidas. Nadie más la ve.
- **Alquilar a clientes** no muestra la sala a nadie ni permite que nadie la reserve por su cuenta: solo quien alquila los lugares la reserva para un cliente, dentro del período de alquiler. Si la desactiva, los alquileres ya reservados se quedan; los nuevos se rechazan.
- Mientras el estado sea **Borrador: no reservable**, nadie puede reservarla. Una vez **Terminado** el alquiler, la sala no se puede reservar hasta un nuevo alquiler.
- El coste mensual aparece en **Vencimientos**, para conciliarlo con las facturas del arrendador.
- Gestionar las salas alquiladas requiere **Gestionar sedes y editar el plano**; el espacio debe tener activado **Salas alquiladas**.

**Véase también:** [Los vencimientos de renta y las facturas que los cubren](#los-vencimientos-de-renta-y-las-facturas-que-los-cubren)

<!-- anchor: user.money.purchases.equipment -->
### El registro de equipos

**Público:** Propietario · Administrador/a con el permiso

El espacio compró un equipo duradero, y quiere registrarlo y tratarlo como decida su asesor contable.

<!-- image: user-money-purchases-equipment -->

**Pasos**

1. En la compra, clasifique la línea como equipo duradero.
2. Abra [Compras](https://fdittgen-png.github.io/deskilo/#/money/purchases), toque **Equipos** y luego **Registrar un equipo**. Elija la **Línea de compra** y dé el **Nombre del equipo**.
3. Toque **Decidir el tratamiento**. Elija **Capitalizar como equipo** o **Llevar a gasto**, escriba el **Fundamento de la decisión** y añada **En uso desde** solo si lo sabe.
4. Para conservar las cifras de su asesor, toque **Valoraciones del contable** y **Importar un archivo** (o **Introducir un bien**). Compruebe la vista previa y toque **Confirmar**.

**Conviene saber**

- Cada equipo muestra su estado: **Pendiente de tratamiento**, **Capitalizado, en uso**, **Llevado a gasto** o **Dado de baja**.
- El coste se conoce cuando la parte de IVA deducible de la compra está cualificada.
- Las valoraciones son solo justificantes: no se contabiliza nada a partir de ellas, y una cifra vacía sigue desconocida. Un lote posterior sustituye al anterior y dice por qué.
- Registrar requiere **Registrar facturas de proveedor**; decidir el tratamiento y las valoraciones requieren **Gestionar tarifas y reglas de facturación** y **Ver las finanzas del espacio**.

**Véase también:** [Una factura de proveedor, del registro a la aprobación](#una-factura-de-proveedor-del-registro-a-la-aprobación)

<!-- anchor: user.money.cash -->
### La página Tesorería

**Público:** Administrador/a · Propietario

Quiere ver el dinero registrado que entró y salió, y lo que queda por pagar.

<!-- image: user-money-cash -->

**Pasos**

1. Abra [Tesorería](https://fdittgen-png.github.io/deskilo/#/money/cash), o toque **Tesorería** en [Mis finanzas](https://fdittgen-png.github.io/deskilo/#/money).
2. Toque **Entradas y salidas por mes** para los pagos registrados, mes a mes.
3. Toque **Por pagar** para lo que el espacio todavía debe.
4. Toque **Extractos bancarios** para importar un extracto y conciliar sus líneas, si el espacio los usa.

**Conviene saber**

- La página muestra pagos registrados, no un saldo bancario conciliado.
- Aparece para los administradores cuando el estado del espacio o las compras están activados.

**Véase también:** [Lo que debe el espacio: Por pagar](#lo-que-debe-el-espacio-por-pagar)

<!-- anchor: user.money.bank.accounts -->
### Cuentas bancarias

**Público:** Administrador/a · Propietario

Una cuenta bancaria es un único registro de la empresa: la cuenta en la que se importan sus extractos, sea cual sea el nombre que le den los archivos del banco.

**Pasos**

1. Abra **Ajustes**, luego **Datos maestros** y luego **Cuentas bancarias**.
2. Toque **Añadir una cuenta bancaria** e indique su **Nombre**, su **IBAN**, los **Otros identificadores** y los nombres con los que está **También llamada** (uno por línea), su **Moneda** y, si la empresa lleva aquí su contabilidad, su **Cuenta contable**.
3. Al importar un extracto, elija su cuenta: un archivo de una misma cuenta con dos nombres nunca importa un movimiento dos veces.

**Conviene saber**

- **Extractos sin cuenta** lista los nombres con los que se importaron extractos y que ninguna cuenta lleva todavía. Toque **Añadir a una cuenta** para añadir un nombre a su cuenta: sus extractos pasan a ser de esa cuenta.
- Un nombre, un IBAN o un identificador pertenece a una sola cuenta.
- Una cuenta que ya no se usa se archiva: sus extractos la conservan.

<!-- anchor: user.money.bank.lines -->
### Asignar los movimientos bancarios

**Público:** Administrador/a · Propietario

Cada movimiento de un extracto importado espera a que una persona diga qué es. Una sugerencia es solo una propuesta: nada se decide hasta que usted la confirma.

**Pasos**

1. Abra [Extractos bancarios](https://fdittgen-png.github.io/deskilo/#/money/bank) y toque un extracto: sus movimientos aparecen bajo **2 · Asignar los movimientos**. La tarea **Conciliar 17 movimientos bancarios** en **Pendiente**, y **Movimientos bancarios por conciliar** en la contabilidad, llevan directamente a este trabajo: si solo un extracto tiene movimientos pendientes, se abre con ellos arriba y los ya tratados debajo. Si varios los tienen, esos extractos aparecen primero, cada uno con su número de pendientes.
2. Dinero recibido: toque el movimiento y elija la factura que paga. Las probables aparecen primero, cada una con su motivo: *Importe igual, número en el texto, 2 días de diferencia*. Se abre **Revisar el pago**, que muestra para cada factura lo que está pendiente, lo que cubre este pago y lo que queda. Compruébelo y toque el botón que nombra el importe, por ejemplo **Confirmar 150,00 € para 2 facturas**. Si varias facturas suman exactamente el importe recibido, ya están elegidas. Cuando DesKilo está seguro de algunos movimientos, un botón los nombra con su total, por ejemplo **Confirmar las 3 conciliaciones seguras · 1.234,00 €**. Seguro quiere decir: el texto del banco nombra una sola factura abierta, por su número o su referencia, y el importe es exactamente lo que aún debe. La lista se abre antes de escribir nada; quite la marca de lo que no quiera y confirme. Una conciliación que falla se nombra con su motivo, las demás quedan hechas y **Reintentar** envía solo lo que falta.
3. Dinero recibido de un cliente aún sin factura: toque el movimiento, luego **No es una factura** y **Aún sin factura: pago de un cliente**, elija el **Cliente** y toque **Registrar el pago**. El movimiento se lee entonces como el pago de ese cliente, por asignar en Facturas.
4. Un pago de cliente pendiente de asignar: tóquelo y luego **Abrir Facturas** para asignarlo en **Pendiente** a una o varias facturas, **Conciliar con una factura** para saldar aquí una factura, o **Retirar** si no es dinero de ese cliente.
5. Dinero salido: toque el movimiento. Elija el pago ya registrado como hecho o, en **Facturas abiertas que paga**, la factura del proveedor. DesKilo muestra lo que la factura debe, lo que paga este movimiento y lo que queda por pagar. Toque el botón que indica el importe, por ejemplo **Confirmar 300,00 € para la factura F-2041**. Se sugiere una factura cuando el dinero fue al IBAN del proveedor, o el movimiento nombra al proveedor, y paga exactamente lo que queda.
6. Un movimiento que se parece a uno de otro extracto: tóquelo y diga **Es un duplicado** o **Conservarlo**.
7. Dinero recibido de un proveedor de pagos: toque el movimiento, luego **No es una factura** y **Ha llegado una liquidación de un proveedor**. Elija la liquidación y toque **Marcarla como recibida**. Se sugiere una liquidación del mismo importe cuando solo ella se espera dentro de los días de la ventana de conciliación.
8. Dinero que sale sin factura, como una comisión bancaria: toque el movimiento y luego **No es una factura**. En **Comisión bancaria u otro gasto** ya están elegidas la categoría **Comisiones bancarias** y **Sin IVA**. Toque el botón que indica el importe, por ejemplo **Contabilizar 18,90 € como Comisiones bancarias**: el gasto queda en los libros con la fecha del banco. Para otro gasto elija antes su **Categoría**; si quiere, añada una **Nota**.
9. Intereses u otro dinero recibido que no paga ninguna factura: toque el movimiento y luego **No es una factura**. En **Intereses u otro ingreso** toque el botón que indica el importe, por ejemplo **Contabilizar 4,20 € como Intereses u otro ingreso**. Un ingreso con IVA necesita una factura: **Abrir Facturas** le lleva allí.
10. Un movimiento como otro anterior: debajo aparece *Como la última vez*, con el día y lo que fue entonces, y un botón que hace lo mismo, por ejemplo **Contabilizar 18,90 € como Comisiones bancarias**. Basta con tocarlo una vez, y sin ello no se contabiliza nada. Un gasto se contabiliza así sin IVA. Una categoría que ya no se usa solo se nombra: elija otra.
11. Un movimiento que aún no puede explicar: tóquelo, luego **No es una factura** y **Apartar**. En **Qué es** ya figura **Por aclarar**. Escriba en la **Nota** lo que tiene que averiguar y toque **Apartar**. El movimiento sigue pendiente y aparece con su nota al principio de la lista. Cuando sepa qué es, tóquelo y decídalo como cualquier otro.
12. Un impuesto, un traspaso entre cuentas propias o un movimiento privado: toque el movimiento, luego **No es una factura** y **Apartar**. En **Qué es** elija **Impuesto**, **Traspaso entre cuentas propias**, **Privado** u **Otro**, añada una **Nota** (necesaria para **Otro**) y toque **Apartar**. La nota que escribió un paso antes ya está ahí.
13. Un cobro que un cliente ya declaró y usted aceptó: toque el movimiento. En **Pagos declarados por el cliente** aparece primero el pago del mismo importe, con el día en que dice haber pagado y cuántas facturas saldó; si es el único, ya está elegido. Toque **Confirmar**.
14. Un pago saliente que devolvió una factura rectificativa reembolsada: toque el movimiento, elija la rectificativa en **Reembolsos de facturas rectificativas** y toque el botón que indica el importe. Una rectificativa reembolsada en varias partes aparece una vez por cada parte: cada movimiento reembolsa una parte, y DesKilo muestra lo que queda por reembolsar.
15. Una transferencia entre sus propias cuentas: toque el movimiento que salió de una cuenta. **¿Una transferencia entre sus propias cuentas?** propone los movimientos de sus otras cuentas del mismo importe dentro de los días de la ventana de conciliación, las transferencias del banco primero, la primera elegida. Toque **Emparejarlos**, o **Decidir de otro modo** para pasar a las demás opciones.
16. Dinero devuelto: toque el movimiento de entrada. **¿Un pago devuelto?** propone los pagos salidos de la misma cuenta del mismo importe, el día más cercano primero, y aparece primero cuando la etiqueta del banco indica un adeudo devuelto. Rellene **Por qué se devolvió** y toque **Confirmar la devolución**, o **Decidir de otro modo** para pasar a las demás opciones.
17. Dinero recibido que un proveedor le devuelve: toque el movimiento. **¿Le devuelve dinero un proveedor?** muestra lo que sus proveedores aún deben por sus abonos, primero las de quien paga, cada una con su importe: *Reembolso de Fibre Nord, abono GS-7*. Toque la que se devuelve y el movimiento queda conciliado, o **Decidir de otro modo** para pasar a las demás opciones. En una ventana ancha, los mismos abonos aparecen junto al movimiento, encima de las facturas.
18. Dinero pagado por una factura que aún no se puede pagar: toque el movimiento. DesKilo nombra la factura de ese proveedor por el mismo importe y dice por qué espera, por ejemplo *FN-9, 49,90 €, está retenida: difiere de la mercancía aceptada*. Toque **Abrir la factura** para leerla. Libérela, apruébela o complétela en [Compras](https://fdittgen-png.github.io/deskilo/#/money/purchases) y después confirme aquí el pago. **Registrar la factura del proveedor** sirve para una factura que usted aún no ha registrado.
19. Dinero salido por una factura que es correcta y está pagada: regístrela desde el movimiento con **Registrar la factura del proveedor**, o abra el movimiento desde el que se registró, y toque **La factura es correcta y está pagada · 793,43 €**. La factura queda aprobada y el movimiento conciliado con ella. El botón aparece cuando usted puede aprobar esa factura y la factura tiene su fecha, la moneda del movimiento y exactamente el importe que queda de él. Si no, DesKilo dice por qué, por ejemplo *La factura es 10,00 € más alta.* o *A la espera de: Marc, para aprobar la factura*. Si alguien modifica la factura entretanto, no se aprueba nada y usted ve la factura como está ahora.
20. Efectivo de una caja que alguien llevó al banco: toque el movimiento. **¿Efectivo de una caja?** muestra los cierres de las cajas cuyo efectivo aún no ha llegado, cada uno con su caja, su día y su importe. El que encaja lleva **Sugerencia: el importe y el día coinciden**; tóquelo, o toque otro. Si ninguno destaca, toque **No es una factura** y **Ha llegado efectivo de una caja** para verlos todos. Un movimiento puede traer el efectivo de varios cierres, y un cierre puede llegar en varios movimientos. Lo que queda del movimiento solo se puede registrar con **Registrar el resto como ingreso**. Toque de nuevo el movimiento y **Deshacer la conciliación con la caja** para anularlo.
21. Lo que el banco pagó por las ventas con tarjeta de la caja: toque el movimiento, elija los días que paga y toque **Marcar estos días como pagados**. Todo el camino, con la comisión del banco y un resto por llegar, está en [Ventas con tarjeta de la caja](#ventas-con-tarjeta-de-la-caja).

Una comisión bancaria, con la categoría ya elegida:

<p><img src="images/user-money-bank-cost--f.es.b7eabd466.jpg" width="280"></p>

Un movimiento como el del mes pasado, con el botón que lo contabiliza igual:

<p><img src="images/user-money-bank-list--f.es.b7eabd466.jpg" width="280"></p>

Un movimiento aún por aclarar, al principio de la lista:

<p><img src="images/user-money-bank-clarify--f.es.b7eabd466.jpg" width="280"></p>

Un abono de tarjetas con la comisión que el banco retuvo:

<p><img src="images/user-money-bank-fee--f.es.b7eabd466.jpg" width="280"></p>

**Conviene saber**

- Encima de cada extracto una línea dice si está completo: *Inicial 100,00 € + movimientos 40,00 € = final 140,00 € · La suma cuadra*. Debajo aparece **Continúa el último extracto** o cuánto falta, por ejemplo *Faltan 50,00 € entre dos extractos*: importe entonces el extracto intermedio. *5 explicados de 6* cuenta los movimientos que ya no esperan a nadie. La vista previa dice lo mismo antes de importar un archivo.
- El **Informe de conciliación bancaria** empieza con esa línea y enumera después los movimientos en **Conciliados**, **Apartados**, **Por aclarar** y **Abiertos**, cada lista con su total. Un gasto o un ingreso contabilizado está en **Conciliados**. Lo que el informe no puede saber aparece una sola vez, al final.
- Al revisar un pago puede cambiar un importe, quitar una factura o tocar **Añadir otra factura**. **Cambiar factura** vuelve a la lista y **Cambiar cliente** empieza de nuevo con otro cliente.
- Un pago que cubre menos que la factura deja el resto pendiente, sin pedir ninguna nota. Lo pagado por encima de las facturas queda como saldo a favor del cliente. Con una sola factura puede, en cambio, crear una nota de crédito por el exceso o aceptar el pago de todos modos con una justificación.
- Si no se puede guardar, la revisión sigue abierta con todo lo que introdujo: toque **Reintentar**; el pago se registra una sola vez. Después de **Aún no hay respuesta**, toque **Comprobar de nuevo**: DesKilo lee el movimiento y dice si el pago está registrado.
- Un cobro que pagó varias facturas, o dejó un saldo a favor, lo indica: *2 facturas · 150,00 € asignados · 0,00 € a favor*. Toque un movimiento asignado para ver cada factura que pagó, también mediante un abono, con su importe y lo que queda pendiente; toque una factura para abrirla. **Deshacer** es allí un botón aparte y pide un motivo.
- **Un pago de varios clientes.** El abono de un terminal de tarjetas, por ejemplo 245,00 €, suele contener el dinero de varios clientes. Si las facturas de ese día o del día anterior suman el importe exacto de una sola manera, el movimiento las propone con todos los nombres: compruébelas y confirme una vez. Sin propuesta, elija la primera factura y añada las demás con **Añadir otra factura**; busque por nombre, número o importe. Lo que sobra queda libre en el movimiento: la lista indica *2 facturas · 235,00 € asignados · 10,00 € libres* y lo sigue contando como pendiente. Tóquelo para añadir la factura siguiente o deshacer la parte de un cliente. Un movimiento registrado como pago de un cliente debe retirarse antes de usarlo para otro.
- **La comisión que el banco retuvo de un abono de tarjetas.** Los clientes pagaron 250,00 € con tarjeta y el banco abona 245,00 €. Elija las facturas de 250,00 € y marque **El banco retuvo una comisión de 5,00 €**: el importe es la diferencia, no se escribe. El botón indica entonces ambas cosas, por ejemplo **Pagar 3 facturas · contabilizar 5,00 € como Comisiones bancarias**. Las facturas quedan pagadas por completo y la comisión es un gasto. Sin la marca queda abierta una parte de las facturas. Si solo se registró la comisión, la página lo dice: vuelva a intentarlo con las facturas o toque **Anular la comisión**.
- Una de varias facturas se deshace sola: toque el movimiento, luego el símbolo de deshacer junto a la factura, y diga por qué. Esa factura vuelve a deber el importe, las demás siguen pagadas y el dinero queda libre para otra factura del mismo cliente: **Asignar los … restantes**, con el importe, se lo asigna. Una conciliación que creó un abono no se deshace así.
- Cada decisión se deshace desde el movimiento, con un motivo que queda registrado: **Deshacer** reabre la factura o el pago saliente. Deshacer una factura pagada desde un movimiento la deja pagada, salvo que active también **Anular también el pago de la factura: la factura vuelve a estar abierta**.
- Lo que contabilizó como gasto, comisión o ingreso también se deshace desde el movimiento: tóquelo, luego el símbolo de deshacer junto al apunte, y diga por qué. Un contraasiento del mismo día lo saca de los libros, el motivo queda registrado y el movimiento vuelve a estar pendiente. Una comisión que necesitan los pagos del movimiento solo se deshace después de ellos. En un período cerrado de los libros no se contabiliza ni se deshace nada.
- **Retirar** anula el pago de un cliente con una corrección en su cuenta y reabre el movimiento. Un pago ya asignado a una factura se deshace primero allí.
- **El IVA de un gasto, y cuándo es mejor una factura.** Si el documento del banco lleva IVA y su negocio trabaja con IVA, elija el tipo en **IVA** antes de contabilizar: la parte deducible cuenta como IVA soportado. Si un proveedor le envía una factura por ese dinero, use **Registrar la factura del proveedor** en lugar de contabilizar un gasto, para que la propia factura esté en los libros.
- **Una segunda persona para un gasto.** A partir del importe del ajuste **Una sola persona puede aprobar una factura de menos de** otra persona debe aprobar un gasto o una comisión, salvo que usted sea la única que puede hacerlo; con 0 son todos los gastos. DesKilo no contabiliza nada y lo dice. Toque **Registrar la factura del proveedor**: una factura puede esperar su aprobación. Sin la comisión, las facturas de un abono de tarjetas se pueden pagar en parte.
- Una factura se paga desde un movimiento en la fecha valor del banco, por transferencia, y solo por un importe que la factura aún debe.
- El número de movimientos por asignar no cuenta el pago de un cliente: cuenta en Facturas, **Pendiente**, hasta que se asigna.
- Una liquidación marcada como recibida no registra nada en los libros: los pagos que contiene y la propia liquidación se registran desde el informe del proveedor. Una liquidación llega por un solo movimiento.
- Un movimiento apartado tampoco registra nada: ni gasto, ni traspaso entre cuentas. Solo sale de los movimientos por asignar. **Por aclarar** es la excepción: el movimiento sigue pendiente. Una comisión bancaria se contabiliza como gasto y no se aparta. La que apartó antes como **Comisión bancaria** conserva ese nombre; para llevarla a los libros, ábrala de nuevo con **Reabrir** y contabilice el gasto.
- **Reabrir** vuelve a abrir la llegada de una liquidación o un movimiento apartado, con un motivo que queda registrado.
- Dos movimientos emparejados como transferencia entre sus propias cuentas no registran nada en la contabilidad: ambos se apartan como tal y se nombran entre sí. Emparejarlos requiere **Emitir facturas y conciliar pagos** y **Registrar pagos a miembros**. Reabrir uno reabre ambos.
- Una devolución anula cada pago hecho por el movimiento de salida, con su motivo, y una factura que pagó vuelve a estar pendiente; ambos movimientos se apartan como pago devuelto y se nombran entre sí. Reabrir uno reabre ambos; los pagos siguen anulados.
- Un movimiento unido a un pago declarado no registra nada nuevo: el pago ya saldó sus facturas. Dos pagos declarados del mismo importe se muestran ambos y ninguno se elige por usted. **Separar** vuelve a abrir el movimiento, con un motivo que queda registrado; el pago conserva sus facturas.
- Una factura o un reembolso cuyo número figura en el texto del banco ya está elegido al abrir el movimiento: compruebe el importe antes de confirmar. Si solo coincide el importe, aparece como **Propuesto** y elige usted.
- El movimiento de un reembolso tampoco registra nada nuevo: el reembolso ya está registrado en la rectificativa, y él, o una de sus partes, debe estar confirmado por ese importe. Deshacerlo vuelve a abrir el movimiento con un motivo; el reembolso queda.
- Pagar una factura o deshacer ese pago requiere **Registrar pagos a miembros**; conciliar dinero recibido o registrar el pago de un cliente requiere **Emitir facturas y conciliar pagos**. Contabilizar o deshacer un gasto requiere también **Registrar pagos a miembros**; un ingreso y la comisión retenida de un abono requieren **Emitir facturas y conciliar pagos**. Solo un movimiento en la moneda de su negocio se puede contabilizar como gasto o ingreso.
- El reembolso de un proveedor toma el menor de los dos importes: lo que queda del movimiento o lo que queda del abono. Un movimiento mayor sigue abierto con el resto, para otro abono del mismo proveedor. No se registra ningún gasto ni IVA: ya lo hizo el abono. Para deshacerlo, toque el movimiento, luego **Deshacer el reembolso** si una parte sigue abierta, y diga por qué: el proveedor vuelve a deber el importe. Dentro de un periodo contable cerrado no es posible ninguna de las dos cosas. Ambas requieren **Registrar pagos a miembros**.

<!-- anchor: user.money.bank.cards -->
### Ventas con tarjeta de la caja

**Público:** Administrador/a · Propietario

El banco de su terminal paga las ventas con tarjeta unos días después, a menudo varios días juntos y menos su comisión. Las ventas ya cuentan como ingreso el día en que se hicieron. Aquí solo indica qué días paga un abono del banco, para que nada cuente dos veces.

**Pasos**

1. Cierre primero la caja de cada día: un día solo se ofrece cuando está cerrado.
2. Abra [Extractos bancarios](https://fdittgen-png.github.io/deskilo/#/money/bank) y toque el movimiento del banco. Si su importe es exactamente el de algunos días, **Ventas con tarjeta de la caja** se abre sola con esos días elegidos. Si no, toque **No es una factura** y después **Ventas con tarjeta de la caja**. En una ventana ancha, los días que coinciden están junto al movimiento.
3. Marque los días que paga este movimiento. Debajo figuran lo que ha elegido y lo que pagó el banco.
4. Si el banco pagó menos, indique a qué se debe la diferencia. **El banco se quedó 4,37 € como comisión** la registra como **Comisiones bancarias**. **El resto de 4,37 € aún está por llegar** la deja abierta en el último día, para un movimiento posterior.
5. Toque **Marcar estos días como pagados**.

<p><img src="images/user-money-bank-cards--f.es.b7e3474ee.jpg" width="280"></p>

**Conviene saber**

- Un ejemplo: el sábado se pagaron con tarjeta 420,00 € y el domingo 310,00 €, y el lunes el banco paga 725,63 €. Elija los dos días y la comisión de 4,37 €. Los dos días quedan resueltos, la comisión es un gasto y sus ventas siguen como estaban.
- El dinero devuelto a una tarjeta se resta el día en que lo devolvió. Un día en que se devolvió más de lo que se vendió aparece en la lista por debajo de cero: márquelo con los otros días del mismo pago.
- Si el banco pagó más que los días elegidos, elija otro día. DesKilo nunca registra la diferencia por su cuenta.
- **Para retirarlo**, toque de nuevo el movimiento, indique un motivo y toque **Retirar**. El movimiento y sus días vuelven a estar abiertos y se quita la comisión. No es posible dentro de un periodo cerrado de la contabilidad.
- **¿Registró antes un pago así como «Intereses u otro ingreso»?** Entonces la venta cuenta dos veces. Deshaga primero ese registro: toque el movimiento y después el símbolo de deshacer junto al registro. Luego elija aquí los días.
- Cuando el banco no ha pagado un día al cabo de diez días, **¿Cuadra el periodo?** lo indica. En los ajustes del espacio se puede cambiar ese número de días y hasta cuándo atrás se ofrecen.
- Hace falta el permiso **Emitir facturas y conciliar pagos**. Si dos personas asignan el mismo movimiento a la vez, solo se paga una vez.

<!-- anchor: user.money.use.catalogue -->
### Catálogo de abonos y bonos

**Público:** Administrador/a · Propietario

Todo lo que un cliente compra para usar la empresa aparece en una sola página: los abonos, los bonos de un número de usos y los usos únicos, los del coworking y los del estudio. Cada entrada indica qué es un uso (media jornada, una sesión, un día o una hora), cuántos usos contiene o qué parte del mes permite un abono, cuánto tiempo son válidos los usos y el precio.

**Pasos**

1. Active **Catálogo de abonos y bonos** en **Ajustes** y luego **Funciones**.
2. Abra **Ajustes**, luego **Datos maestros** y luego **Catálogo de abonos y bonos**. **Abonos**, **Bonos** y **Usos únicos** listan lo que se ofrece; **Ya no se ofrecen** lista el resto.
3. Toque un bono o abono del estudio para cambiarlo aquí; **Añadir un producto** crea uno, el botón de archivo deja de ofrecerlo y **Volver a ofrecer** lo recupera. Las cuotas y los tramos de tarifa, los bonos, los paquetes de días y los pases de invitado siguen abriendo la página donde se editan.
4. En la ficha de un miembro, **Lo que tiene** muestra su abono en vigor y los usos que le quedan en cada unidad.
5. Con la caja activada, el botón de caja de un bono o de un paquete de días indica el artículo de caja que lo vende. Vender ese artículo en la caja da al cliente el bono o las medias jornadas extra del mes; un ticket corregido las retira.

**Conviene saber**

- Con el catálogo activado, un bono contado en horas paga una cita según su duración: una cita de dos horas usa dos, y anularla las devuelve.
- Un abono por cuota se tarifa según el tramo en que cae su cuota: cambiar un tramo cambia aquí su precio.
- Un paquete de días es válido hasta el final del mes en que se compró; un bono durante sus meses, o sin caducidad.
- Con el catálogo activado, una reserva de puesto más allá de la parte del mes usa los bonos del miembro contados en medias jornadas, primero los que caducan antes; anular o mover la reserva devuelve las medias jornadas.
- La página sirve para leer y encontrar: una entrada se sigue cambiando en la página que la gestiona.
- En cada lista, los bonos y abonos del estudio están juntos bajo la [actividad](#una-categoría-que-es-una-actividad) para la que sirven, después de las entradas del coworking. Lo mismo ocurre cuando se vende un bono, o se compra con uno una plaza en una clase.

<!-- anchor: user.money.expense.categories -->
### Categorías de gastos

**Público:** Administrador/a · Propietario

Las categorías bajo las que se registra un gasto, un justificante o una factura de proveedor son la lista propia del negocio, con sus propias palabras. Un negocio empieza con siete: Café y cocina, Material, Equipamiento, Alquiler, Suscripciones, Comisiones bancarias y Otro.

**Pasos**

1. Abra **Ajustes**, luego **Datos maestros**, luego **Categorías de gastos**.
2. Toque **Nueva categoría**, indique su **Nombre** y guarde. Toque una categoría para renombrarla, o use **Subir** y **Bajar** para ordenarlas como las ofrece el formulario de gasto.
3. Si el negocio cobra IVA, también puede introducir el **Tipo de IVA habitual (%)** y la **Parte deducible habitual (%)** de las facturas archivadas aquí. Ambos son opcionales.
4. Toque **Retirar** en una categoría que ya no se usa: deja de ofrecerse para un gasto nuevo. **Categorías retiradas** las lista, con **Recuperar**.

**Conviene saber**

- Un gasto conserva la categoría bajo la que se registró: renombrar o retirar una categoría nunca cambia lo ya registrado.
- Una categoría integrada se lee con las palabras de la aplicación hasta que le dé un nombre propio; guardar un nombre vacío devuelve las palabras de la aplicación.
- Dos categorías activas no pueden tener el mismo nombre. Una categoría nunca se borra, solo se retira.
- El formulario de gasto, el del justificante y el de una factura de proveedor ofrecen solo las categorías de esta lista.
- **El tipo de IVA habitual** se rellena en una factura de proveedor de esta categoría cuando ni el pedido, ni el artículo, ni la última factura de este proveedor indican un tipo. Si está vacío, se toma el tipo general del negocio. Para un proveedor en el extranjero no se propone.
- **La parte deducible habitual** se rellena cuando la última factura de este proveedor no indica ninguna. Si está vacía, todo el IVA es deducible.
- En la factura puede elegir otra cosa, y su elección se queda. Un nuevo tipo o una nueva parte habitual no cambia ninguna factura ya guardada.

**Véase también:** [Rellenar una factura de proveedor](#rellenar-una-factura-de-proveedor)

<!-- anchor: user.money.service.categories -->
### Categorías de servicios

**Público:** Administrador/a · Propietario

Las categorías bajo las que se presentan los servicios, en la página de servicios y en la página pública, son la lista propia del negocio, con sus propias palabras. Un negocio empieza con los textos que sus servicios ya llevaban.

**Pasos**

1. Abra **Ajustes**, luego **Datos maestros**, luego **Categorías de servicios**.
2. Toque **Nueva categoría**, indique su **Nombre** y guarde. Toque una categoría para renombrarla, o use **Subir** y **Bajar** para ordenarlas.
3. Toque **Retirar** en una categoría que ya no se usa: deja de ofrecerse a otro servicio. **Categorías retiradas** las lista, con **Recuperar**.
4. En la ficha de un servicio, elija su **Categoría** de esta lista, o **Sin categoría**.

**Conviene saber**

- Un servicio conserva su categoría: renombrar una cambia su nombre en todos los servicios que la tienen, y retirar una la deja en ellos.
- En la ficha de un servicio ya registrado, **Unidad de venta** es la unidad en la que una línea lo vende. Vacía, sigue al grupo del servicio; la opción vacía la devuelve al grupo.
- Dos categorías activas no pueden tener el mismo nombre. Una categoría nunca se borra, solo se retira.
- La ficha de un servicio ofrece solo las categorías de esta lista.

<!-- anchor: user.money.service.categories.activity -->
#### Una categoría que es una actividad

Con **Clases y citas** activado, una categoría puede ser una actividad: algo que usted enseña o trata, como yoga, francés o masaje. Toque la categoría, o **Nueva categoría**. Debajo del nombre, su ficha tiene cuatro partes. Cada una puede quedar vacía, y lo vacío queda como en el negocio.

- **Tipo de actividad** es uno de los tipos ofrecidos, por ejemplo **Escuela de idiomas** o **Consulta de fisioterapia**, y trae las palabras de ese tipo. Con **Ninguno: una categoría como las demás**, la categoría es solo un nombre.
- **Palabras propias** dice cómo llama esta actividad a sus clases, a quien las da y a quien viene, en el idioma en que está la aplicación mientras escribe. Un campo vacío conserva la palabra que se lee en él.
- **Salas y profesores** dice dónde tiene lugar la actividad y quién la da. Sin nada elegido, son **Todas las salas** y **Todas las personas que dan sus servicios**.
- **Reglas de reserva** dice cuándo se abre y se cierra la reserva, el plazo para anular, lo que cuesta una anulación tardía o una ausencia, el mínimo de participantes, las plazas que puede reservar una persona y la lista de espera. La regla del negocio se lee debajo de cada campo; rellene solo lo que aquí es distinto.

Cada servicio de la categoría habla entonces con las palabras de su actividad: en la tarjeta de una clase, en la página de reserva, en la lista de asistencia y en los avisos. En un negocio que da yoga y clases particulares, las clases particulares tienen un profesor particular y estudiantes, y el yoga un profesor y participantes. Una clase o una cita solo tiene lugar en las salas de su actividad y con sus personas: otra elección no se guarda, y el motivo se lee junto a la sala o la persona. Los bonos están juntos bajo la actividad para la que sirven.

**Véase también:** [Bonos y membresías](#bonos-y-membresías) · [Salas de sesiones](#salas-de-sesiones) · [¿Qué actividades ofrece?](Guia-de-puesta-en-marcha#qué-actividades-ofrece)

<!-- anchor: user.money.accounting.export.profiles -->
### Perfiles de exportación contable

**Público:** Administrador/a · Propietario

Los números que necesita el archivo de un asesor se guardan una vez por emisor en lugar de escribirse en cada exportación. Para DATEV son los números de asesor y de cliente, la longitud de las cuentas y las primeras cuentas de deudores y acreedores. Una exportación parte de su perfil, y el registro de exportaciones nombra el perfil usado.

**Pasos**

1. Abra **Ajustes**, luego **Datos maestros**, luego **Perfiles de exportación contable**.
2. Toque **Nuevo perfil**, elija el **Emisor** (una sede, o todo el negocio), rellene los números y guarde. Toque un perfil para cambiar sus números.
3. Toque **Retirar** en un perfil que ya no se usa: ninguna exportación parte de él. **Perfiles retirados** los lista, con **Recuperar**.
4. En la exportación DATEV, elija el **Perfil** y los números se rellenan. Active **Guardar estos números** para conservar lo escrito para la próxima exportación.

**Conviene saber**

- Cada emisor tiene un perfil DATEV activo.
- Una exportación que partió de un perfil lo muestra en el registro de exportaciones, pase lo que pase después con el perfil.
- El número de asesor tiene de 1 a 7 dígitos y el de cliente de 1 a 5; la longitud de las cuentas va de 4 a 8.

<!-- anchor: user.money.vat.filing.profiles -->
### Perfiles de declaración del IVA

**Público:** Administrador/a · Propietario

Quién presenta las declaraciones del IVA se guarda por país, con el día desde el que se aplica cada conjunto de datos: la oficina tributaria, el número fiscal alemán (Steuernummer), el periodo de declaración, el declarante italiano y los indicadores españoles. Cada declaración conserva los datos con los que se preparó: el fichero de una declaración presentada no cambia cuando la empresa o sus datos cambian después.

**Pasos**

1. Abra **Ajustes**, luego **Datos maestros**, luego **Perfiles de declaración del IVA**.
2. Pulse **Añadir datos de declaración**, elija el **País** y el día desde el que se aplican los datos, rellene lo que el país pide y guarde.
3. Para cambiar los datos, pulse una fila: una fila nueva parte de sus datos con un día propio. La fila anterior se mantiene para las declaraciones preparadas con ella.
4. Pulse **Retirar** en una fila que ya no se aplica. **Perfiles retirados** las lista, con **Recuperar**.

**Conviene saber**

- Una declaración registra, al prepararse, la empresa tal como está y la fila vigente el último día del periodo. Preparada de nuevo, los vuelve a tomar; presentada, los conserva.
- La primera vez que un fichero del IVA pide los datos del país (el declarante italiano, los indicadores españoles, la Steuernummer), las respuestas se guardan aquí desde el primer día del periodo: el fichero siguiente no pide nada.
- Una declaración presentada antes de esta función no tiene datos registrados: su fichero los vuelve a pedir y lo indica.

<!-- anchor: user.money.payment.term.profiles -->
### Perfiles de pago

**Público:** Administrador/a · Propietario

Un perfil de pago dice cuándo vence una factura o una factura de proveedor: los días tras su fecha, luego hasta el final de ese mes o no. También lleva un descuento por pronto pago (un porcentaje y sus días), la penalización por demora como tipo anual y la indemnización de cobro. Un perfil es el predeterminado de la empresa; un miembro o un proveedor puede tener el suyo.

**Pasos**

1. Abra **Ajustes**, luego **Datos maestros**, luego **Perfiles de pago**.
2. Pulse **Nuevo perfil**, indique **Nombre** y **Días hasta el vencimiento**, active **Luego hasta el final de ese mes** si procede, y rellene **Descuento por pronto pago (%)** con **Descuento en (días)**, **Penalización por demora (% anual)** e **Indemnización de cobro** si la empresa los indica. Active **Predeterminado de la empresa** para el perfil que sigue un miembro o un proveedor sin perfil propio.
3. En un perfil, pulse la estrella para hacerlo predeterminado, o **Retirar** para dejar de ofrecerlo; un perfil retirado vuelve con **Recuperar**.
4. Para un miembro, abra su página: la tarjeta **Condiciones de pago** nombra el perfil según el que vencen sus facturas. Un administrador que puede cambiar las condiciones de pago elige otro **Perfil de pago** y pulsa **Solicitar este perfil**; el cambio pasa a validación como un cambio del texto de las condiciones.
5. Para un proveedor, abra sus **Contactos** y elija su **Perfil de pago** en las condiciones acordadas con él.
6. En un presupuesto o una factura independiente, **Condiciones de pago** muestra **Condiciones del cliente**; elija otro perfil cuando solo este documento venza de otro modo. La factura propone entonces su vencimiento según ese perfil.

**Conviene saber**

- Una factura vence según el perfil de su miembro, si no según el perfil predeterminado, si no según los días de los ajustes de recordatorio. La fecha se fija al emitirla: cambiar un perfil después no mueve ninguna factura emitida.
- Lo impreso también sigue el perfil: una factura, un borrador o proforma, el extracto, el acuerdo y la carta de pago de un miembro imprimen las cláusulas de pago del perfil vigente (el del miembro, si no el predeterminado), y el informe de la empresa las del predeterminado. La ley de la penalización por demora y de la indemnización por cobro se cita para el país de la empresa. Una cláusula que la empresa escribió en sus menciones de factura sigue prevaleciendo.
- Una factura de proveedor propone su vencimiento según el perfil de su proveedor, si no según los días del proveedor.
- El perfil predeterminado nunca se retira: convierta antes otro en predeterminado. Un perfil nunca se elimina.
- Los textos que la empresa ya imprimía como condiciones de pago se guardan en un perfil integrado, **Las condiciones de la empresa**, que es el predeterminado donde los ajustes de recordatorio indican sus días.
- Un presupuesto conserva el perfil con el que se envió; una modificación parte de él, y la factura del presupuesto aceptado se emite con él. La factura emitida imprime las condiciones de ese perfil, no las del cliente, y el propio presupuesto también.

<!-- anchor: user.money.supplier.contacts -->
### Contactos y condiciones de proveedores

**Público:** Administrador/a · Propietario

Un proveedor tiene contactos, cada uno con un rol, y uno de ellos es su contacto de compras preferido. También lleva lo acordado una vez: la moneda de sus pedidos, los días de vencimiento de sus facturas y los días de entrega de sus pedidos.

[Simulación en inglés](https://deskilo-studio-network.lively-yak-9409.chatgpt.site/?guide=es-order) · Willow Yoga encarga doce esterillas. Compara la compra del estudio con la venta del proveedor, que no necesita los datos del alumnado.

**Pasos**

1. Abra **Compras**, luego **Proveedores**, y pulse **Contactos** en un proveedor. Para un proveedor que aún no tiene, pulse **Añadir proveedor**. Si el proveedor quizá ya está aquí, el formulario lo dice: [Quién ya está aquí](#quién-ya-está-aquí).
2. Pulse **Nuevo contacto**, indique **Nombre**, **Rol**, **Correo electrónico** y **Teléfono**, y active **Contacto de compras preferido** para la persona a quien se dirige un pedido nuevo. Otro contacto que fuera preferido deja de serlo.
3. En **Condiciones acordadas con este proveedor** introduzca **Moneda de sus pedidos**, **Días de vencimiento de una factura desde su fecha** y **Días que un pedido espera su mercancía desde su envío**, y guarde.
4. Abra **Ajustes**, luego **Datos maestros**, luego **Roles de contacto** para añadir, renombrar, ordenar o retirar los roles.

**Conviene saber**

- El contacto de compras preferido tiene correo electrónico. Un pedido nuevo al proveedor empieza con esa dirección como destinatario y con el plazo como día esperado; lo que escriba encima se mantiene.
- Un contacto retirado deja de ser preferido y se puede recuperar. Un contacto nunca se elimina.
- Si otra persona cambió un valor del proveedor, de sus condiciones o de un contacto mientras su formulario estaba abierto, no se sobrescribe nada: el formulario sigue abierto con lo que escribió y muestra el valor guardado ahora, quién lo cambió y cuándo. Toque **Tomar** o **Conservar lo mío** y guarde. Los cambios de valores distintos se conservan todos.
- El texto de contacto antiguo de un proveedor puede ser su primer contacto con **Hacer un contacto del texto de contacto antiguo**.
- Los roles son Pedidos, Facturas y pagos, Entrega, Contabilidad y Otro hasta que lleve una lista propia.
- Una factura nueva del proveedor propone su vencimiento: la fecha de la factura (o hoy) más los días de vencimiento. El pedido y su correo nombran al contacto de compras preferido.
- La asociación de un artículo del proveedor con un artículo (**Existencias → Artículos → Editar artículos del proveedor**) lleva además lo que una compra necesita, todo opcional: una **Descripción de compra**, el **Precio sin IVA** de una unidad de compra, la **Cantidad mínima de pedido** (un múltiplo del **Múltiplo de pedido**) y el **Plazo en días**. Al elegir ese artículo en un pedido al proveedor, una línea vacía parte de ellos: la descripción, la unidad, la cantidad subida al mínimo y al múltiplo, el precio y, según el plazo, el día esperado (el más largo de las líneas, si no el del proveedor). Lo que usted escribió se queda, y el pedido conserva con lo que empezó: un cambio posterior del artículo nunca lo reescribe. Un precio en otra moneda que la del pedido se muestra bajo el campo y no se aplica.

<!-- anchor: user.money.suppliers.balance -->
### Saldos de proveedores

**Público:** Administrador/a · Propietario

**Proveedores** está en el menú en cuanto se activa **Compras** o **Suministros desde gastos**. Abra **Compras** y después **Proveedores**. El saldo pendiente de cada proveedor es distinto del gasto anual en documentos de compra; las monedas se muestran por separado. Un importe en espera forma parte del saldo pendiente, pero no se puede pagar actualmente.

Elija **Ver pagos pendientes del proveedor** para consultar sus facturas y los importes restantes. Use **Cargar más** cuando aparezca. Si el saldo o la lista no están disponibles, vuelva a intentarlo en lugar de suponer que son cero. Compras debe estar activado y necesita permiso para ver las finanzas o gestionar compras.

Un proveedor que también es uno de sus miembros o clientes facturados (un profesor que le vende esterillas, una empresa a la que factura y que repara sus lámparas) puede vincularse a ellos como la misma persona: en la ficha del proveedor, elija **Vincular a un miembro o cliente** y después el miembro o el cliente; quien lleva el nombre del proveedor aparece primero. La ficha indica entonces **También miembro** o **También cliente facturado**, y la ficha del miembro o del cliente **También proveedor**. El vínculo no mueve dinero: lo que debe al proveedor y lo que la persona le debe siguen siendo dos importes separados. Vincular y desvincular requieren los permisos de compras y clientes facturados; si alguien cambió el vínculo mientras tanto, se le avisa y se muestra como está ahora. Antes de archivar a un proveedor vinculado, la tarea nombra los demás roles que conserva la persona; consulte [Roles aquí](#roles-aquí).

Un proveedor o un profesor con su propia empresa en DesKilo también puede vincularse a esa empresa, con su consentimiento. Su ficha la muestra entonces en **Empresa vinculada**: vea [Trabajar con una empresa vinculada](#trabajar-con-una-empresa-vinculada).

Una vez confirmado el vínculo de un profesor con su empresa, también puede permitir que esa empresa lea las clases que el profesor impartió para usted, para facturarle: en el vínculo del profesor, active **Compartir las clases impartidas y sus horas con …**. Lee, mes a mes, cada clase completada e impartida para ella, con su día, horario y servicio, y las horas en total; nada más de su empresa: ni sala, ni participantes, ni precio. Desactívelo para retirarlo. En la empresa del profesor, las clases aparecen en su ficha de cliente facturado, en **Clases impartidas para este cliente**, en cuanto ese cliente esté vinculado a su empresa.

Las clases impartidas para una empresa son las que el profesor dio con un vínculo de trabajo que tiene a esa empresa como proveedor, dentro de los días de ese vínculo de trabajo. Hacen falta dos cosas: en la ficha del profesor, en **Vínculos**, un vínculo de trabajo con ese proveedor, y en la ficha del proveedor, su propio vínculo con la empresa. Mientras falte una, el vínculo del profesor dice cuál, con el camino para llegar, y la empresa lee que aún no hay vínculo de trabajo. Se comparte desde hoy y se muestra **Compartidas desde el …**; en **Primer día compartido** escriba un día anterior y elija **Guardar**. Lo que ya se compartía antes de poder elegir un día cuenta desde el día en que se confirmó el vínculo. Un vínculo terminado y hecho de nuevo no comparte nada hasta que lo active otra vez.

<!-- anchor: user.money.customers.billing -->
### Clientes facturados

**Público:** Administrador/a · Propietario

Abra **Ventas y cobros** y luego **Clientes facturados**. Aquí guarda las personas y empresas a las que factura, con o sin cuenta. No son miembros: no tienen cuenta, no ven nada de su negocio y no cuentan entre sus miembros.

Elija **Añadir un cliente** e indique una empresa o un nombre, la dirección postal, el país (cualquier país, elegido de una lista en su idioma; si el país tiene una lista de regiones, la región también se elige de ella), el número de IVA y un correo para la factura. Un cliente nuevo empieza con el país de su propia empresa, y solo el nombre es obligatorio: lo demás que necesita una factura se pide al hacerla. Con **Comprobación del número de IVA (VIES)** activada, **Buscar por número de IVA** consulta el registro de la UE y rellena el nombre y la dirección que este tiene; usted los revisa y puede cambiarlos antes de guardar. Un número escrito a mano solo se comprueba en su forma. **Facturado como** (empresa o particular) determina las menciones legales y el tratamiento fiscal; solo quien puede emitir facturas puede cambiarlo. Elija un cliente para abrir su ficha y después **Editar** para cambiarlo. Si alguien más lo cambió desde que lo abrió, no se guarda nada y se le pide abrirlo de nuevo. Si no se puede leer la lista, reintente en lugar de darla por vacía. Cambiar un cliente nunca reescribe una factura ya emitida: cada una conserva el nombre y la dirección con los que se emitió. Si el cliente quizá ya está aquí, el formulario lo dice: [Quién ya está aquí](#quién-ya-está-aquí).

Un cliente añadido por error nunca se borra: ábralo y elija **Archivar**. Tras una pregunta, queda marcado como **Archivado** y ya no se ofrece para un nuevo presupuesto, servicio o factura; los documentos ya hechos lo siguen nombrando, y **Recuperar** lo ofrece de nuevo. Un miembro que eligió una identidad de facturación aparece en la misma lista, marcado como **Miembro**; su identidad de facturación se cambia con el miembro, no se archiva aquí. Quien solo puede leer los clientes abre cada uno y lee todos sus campos. Antes, la tarea nombra los demás roles que conserva la persona; consulte [Roles aquí](#roles-aquí). Si un cliente está dos veces, puede unir las dos fichas; consulte [Dos fichas de una misma persona](#dos-fichas-de-una-misma-persona).

**Un cliente pasa a ser miembro.** Abra el cliente y elija **Convertir en miembro** (necesita el derecho de gestionar clientes y el de gestionar miembros): aparece entre los miembros, y su número, sus facturas, sus bonos y sus reservas se quedan. Si alguien tiene acceso a sus facturas, la página pregunta si ese acceso se mantiene o termina; el paso no se puede deshacer allí.

Quien se fue como miembro y sigue siendo cliente aparece en la misma lista, con la línea «Era miembro hasta» y el mes. Se ofrece en todas partes donde usted elige un cliente y se le factura en la ficha que tenía; no puede reservar nada. Cómo se llega ahí: [Termine una membresía](#termine-una-membresía).

**Grupos de clientes.** Clasifique a sus clientes en grupos propios: abra **Ajustes**, luego **Datos maestros**, luego **Grupos de clientes**, toque **Nuevo grupo** e indique un **Código** (20 caracteres como máximo, nunca dos iguales) y un **Nombre**. En cuanto hay un grupo, el formulario de un cliente ofrece **Grupo de clientes**, y la lista tiene un filtro por grupo que muestra solo sus clientes. Un grupo que ya no hace falta se archiva: permanece en los clientes que lo tienen y no se asigna a ningún otro, hasta que **Recuperar** lo ofrece de nuevo. Crear y cambiar grupos requiere el derecho de gestionar clientes facturados.

**Otras direcciones.** La ficha de un cliente muestra, en **Otras direcciones**, los lugares que guarda además de la dirección de facturación, como un almacén o una segunda tienda. Elija **Nueva dirección** e indique el **Nombre de la dirección**, el **Destinatario**, la dirección postal, el país y, si hace falta, un teléfono y una nota. Active **Predeterminada para entregas** en aquella a la que suelen ir las mercancías: un cliente tiene como máximo una predeterminada, y una nueva la sustituye. **Archivar** conserva la dirección en la ficha, marcada como **Archivado**; una predeterminada archivada deja al cliente sin ninguna, y **Recuperar** devuelve la dirección sin hacerla de nuevo la predeterminada. Estas direcciones nunca cambian una factura: esta nombra la dirección de facturación del cliente. Añadirlas y cambiarlas requiere el derecho de gestionar clientes facturados.

Un cliente también puede ser uno de sus proveedores. Si usted puede gestionar compras y clientes facturados, su ficha pregunta **¿Este cliente es también uno de sus proveedores?**: elija **Vincular a un proveedor** y después el proveedor; un proveedor con el nombre del cliente aparece primero. La ficha indica entonces **También proveedor** y lo que usted debe a ese proveedor, una línea por moneda; nunca se descuenta de lo que el cliente le debe. Elija la línea para abrir el proveedor y vuelva atrás para regresar al cliente. Solo quien puede abrir los proveedores ve algo de esto.

Un cliente que también usa DesKilo puede vincularse a su empresa: vea [Trabajar con una empresa vinculada](#trabajar-con-una-empresa-vinculada).

<!-- anchor: user.money.customers.access -->
### Acceso por cuenta de un cliente facturado

**Público:** Administrador/a · Propietario

Abra **Ventas y cobros** y después **Clientes facturados**, abra un cliente y elija **Gestionar** en **Acceso por cuenta**. Aquí permite que un cliente lea sus propias facturas desde su propia cuenta, sin hacerlo miembro. Necesita el derecho de gestionar los clientes facturados.

Elija **Crear un código de invitación**. El código se muestra una sola vez, con su último día: entréguelo al cliente enseguida, porque no puede leerse de nuevo. El cliente lo introduce en **Usar un código de facturación**, en **Mis finanzas**, comprueba quién lo invita y acepta. Hasta entonces la invitación solo espera. Un código sirve para una cuenta; un cliente puede ser leído por varias cuentas, cada una invitada por separado, y una cuenta puede leer varios clientes: quien compra a título personal y para una empresa conserva dos deudores distintos.

La lista muestra cada invitación como invitada, en lectura, caducada o terminada. **Terminar el acceso** detiene la lectura a partir de entonces; no se borra nada, las facturas y su historial siguen como están. El cliente nunca es miembro: del acceso no se deriva ninguna reserva, directorio, comunidad, rol ni plan. Si la lista no puede leerse, reintente en lugar de darla por vacía; si una respuesta no llega, elija de nuevo **Crear un código de invitación**: la misma solicitud da la misma invitación, nunca una segunda.

**Véase también:** [Clientes facturados](#clientes-facturados)

<!-- anchor: user.money.customers.link -->
### Trabajar con una empresa vinculada

**Público:** Administrador/a · Propietario

Cuando un cliente, un proveedor o un profesor suyo es una empresa que también usa DesKilo, puede vincular ambas. Un vínculo dice quién es quién y no da a ninguna parte derechos en la empresa de la otra: lo que un cliente lee de sus facturas sigue viniendo del **Acceso por cuenta**.

**Pasos**

1. Pida a la otra empresa un código de vínculo. Su administrador abre **Espacio**, después **Códigos de vínculo para proveedores**, elige **Crear un código** y lo copia con **Copiar el código**. El código solo se muestra entonces; sirve una vez, durante dos semanas.
2. En un cliente o proveedor que ya tiene, elija **Gestionar** en **Empresa vinculada**, introduzca el código y elija **Solicitar a la empresa**. Para un profesor, haga lo mismo en su ficha.
3. Si aún no lo tiene, empiece un cliente o proveedor nuevo, introduzca el código en **¿Está en DesKilo? Introduzca su código** y elija **Solicitar el vínculo**. La ficha se crea solo con el nombre; los demás datos llegan con la confirmación.
4. La otra empresa recibe el aviso en su bandeja de entrada. Su administrador abre **Espacio**, después **Empresas vinculadas**, y elige **Confirmar** o **Rechazar**. Al confirmar se le pregunta si le añade a usted a sus proveedores o clientes: una ficha nueva, una que ya tiene o **No añadirla**. Una sola respuesta vincula entonces ambos sentidos.
5. Usted recibe la respuesta. La ficha dice después con qué empresa está vinculada y desde cuándo.

**Conviene saber**

- **Sus datos.** Si la ficha dice algo distinto de lo que la empresa declara sobre sí misma, muestra **Sus propios datos son diferentes**, con ambos datos uno al lado del otro. **Usar los de la empresa** los guarda en su ficha; nada cambia por sí solo. Una factura ya emitida conserva lo que decía. Los datos bancarios nunca llegan por un vínculo: tómelos de la factura. Una ficha nueva creada al confirmar un vínculo tiene sus datos enseguida si lo pidió el administrador de la otra empresa; si no, tiene solo el nombre hasta que ese administrador esté de acuerdo.
- **Escribir.** **Escribir** en la ficha envía un mensaje a la persona que aceptó el vínculo. También está en el menú de una factura, un pedido o una factura de proveedor; el mensaje empieza entonces con el número del documento.
- **Negocios con este cliente.** La ficha de un cliente muestra **Debe** (lo pendiente, antes de los pagos aún sin asignar), **Pedidos abiertos** (borradores y confirmados) y **Nuevo**, que empieza un presupuesto, un pedido o una factura para ese cliente.
- **Pedidos de una empresa vinculada.** En el vínculo de un cliente o de un proveedor, un interruptor incorpora automáticamente lo que esa empresa envía sobre pedidos. Está desactivado al principio: vea [Incorporar automáticamente lo que envía una empresa vinculada](#incorporar-automáticamente-lo-que-envía-una-empresa-vinculada).
- **Facturas rechazadas.** En el vínculo de un proveedor, un segundo interruptor avisa a esa empresa cuando usted rechaza una de sus facturas, y le dice por qué. Está desactivado al principio: vea [Rechazar una factura y avisar al proveedor](#rechazar-una-factura-y-avisar-al-proveedor).
- **Lo que alquila.** Si una empresa le tiene como cliente vinculado, **Empresas vinculadas** muestra en **Lo que alquila a empresas vinculadas** cada lugar reservado en alquiler o con un cargo de alquiler, el horario y lo cobrado, desde el día en que se confirmó el vínculo. Para leerlo necesita el permiso de gestionar compras.
- Solicitar requiere el permiso de gestionar clientes facturados para un cliente, compras para un proveedor y servicios para un profesor.
- Un código mal escrito, usado, caducado o revocado se rechaza con las mismas palabras. Repetir la solicitud tras una respuesta perdida pregunta una sola vez; después de un rechazo, use un código nuevo.
- Cualquiera de las partes termina el vínculo con **Terminar el vínculo**. Entonces dejan de estar disponibles sus datos, los mensajes desde la ficha y la lista de lo alquilado. Sus fichas y documentos se conservan.
- Si su empresa también puede conectarse con otros servidores, el botón se llama **Conectar empresa** en lugar de **Gestionar** y pregunta primero dónde está la otra empresa: elija **En este servidor**. Para el otro camino, vea [Conectarse con una empresa en otro servidor](#conectarse-con-una-empresa-en-otro-servidor).

**Véase también:** [Clientes facturados](#clientes-facturados) · [Acceso por cuenta de un cliente facturado](#acceso-por-cuenta-de-un-cliente-facturado) · [Una factura de una empresa vinculada](#una-factura-de-una-empresa-vinculada) · [Pedidos con empresas vinculadas](#pedidos-con-empresas-vinculadas)

<!-- anchor: user.money.customers.other-server -->
### Conectarse con una empresa en otro servidor

**Público:** Administrador/a · Propietario

Un proveedor o un cliente suyo también usa DesKilo, pero en otro servidor. Usted conecta las dos empresas: cada una confirma quién es la otra y en qué servidor trabaja.

> **Atención** Está en pruebas. Los pedidos y sus respuestas pasan entre los dos servidores, vea [Qué pasa entre dos servidores](#qué-pasa-entre-dos-servidores). Las entregas, las facturas y los pagos todavía no: hágalos como hoy.

**Pasos**

1. Primero, los operadores de los dos servidores indican cada uno el servidor del otro, vea [Diagnóstico](#diagnóstico). Antes de eso, la aplicación no ofrece ninguna conexión.
2. Active **Pedidos con empresas vinculadas** y después **Empresas en otros servidores** en [Funciones](https://fdittgen-png.github.io/deskilo/#/features).
3. Abra el proveedor o el cliente y elija **Conectar empresa** en **Empresa vinculada**.
4. En **En otro servidor**, elija **Crear una invitación** o **Abrir una invitación**. Una empresa la crea, la otra la abre y acepta; después acepta también la primera.

**Conviene saber**

- **Quién puede hacerlo.** Crear y abrir una invitación requiere el derecho **Registrar facturas de proveedor** para un proveedor y **Gestionar clientes facturados** para un cliente. Solo un administrador de la empresa puede aceptar.
- **Qué ve la otra empresa.** El nombre, el país y el número fiscal de su empresa, la dirección de su servidor y si es una empresa real o de prueba. Mientras no le envíe un pedido, nada más de su empresa.
- Una empresa real solo se conecta con una empresa real, y una de prueba solo con una de prueba.
- Para una empresa en su propio servidor, elija **En este servidor** y [trabaje con una empresa vinculada](#trabajar-con-una-empresa-vinculada).

**Véase también:** [Invitar a una empresa en otro servidor](#invitar-a-una-empresa-en-otro-servidor) · [Abrir una invitación](#abrir-una-invitación-de-otro-servidor) · [Ver y aceptar](#ver-y-aceptar) · [Pausar, renovar o terminar una conexión](#pausar-renovar-o-terminar-una-conexión) · [Pedir a un proveedor en otro servidor](#pedir-a-un-proveedor-en-otro-servidor) · [Responder a un pedido de otro servidor](#responder-a-un-pedido-de-otro-servidor)

<!-- anchor: user.money.customers.other-server.invite -->
### Invitar a una empresa en otro servidor

**Público:** Administrador/a · Propietario

Usted crea una invitación y la envía a la otra empresa por un medio en el que confía.

**Pasos**

1. Abra el proveedor o el cliente, elija **Conectar empresa**, después **Crear una invitación**, y confirme con **Crear una invitación**.
2. La página muestra la invitación como texto y como código. Use **Copiar** o **Compartir**, o deje que la otra empresa escanee el código en su pantalla.
3. Envíela solo a la persona indicada, por un medio en el que confía, por ejemplo al número o a la dirección que ya ha usado antes con ella.
4. Cuando la otra empresa ha aceptado, el proveedor o el cliente muestra **Espera su conformidad**, y la aplicación se lo recuerda: **Aceptar la conexión con una empresa en otro servidor**. Siga con [Ver y aceptar](#ver-y-aceptar).

**Conviene saber**

- La invitación se muestra solo esta vez. Sirve una vez, durante siete días si el operador no ha fijado otro plazo. Si ya no la tiene, elija **Crear otra**: la anterior deja entonces de servir.
- Quien tenga la invitación puede leer el nombre, el país y el número fiscal de su empresa y la dirección de su servidor, y puede responder en lugar de la empresa indicada. Por eso usted compara los datos antes de aceptar.
- Si llegó a la persona equivocada, elija **Retirar la invitación**. Desde entonces ya no abre nada.

**Véase también:** [Conectarse con una empresa en otro servidor](#conectarse-con-una-empresa-en-otro-servidor)

<!-- anchor: user.money.customers.other-server.open -->
### Abrir una invitación de otro servidor

**Público:** Administrador/a · Propietario

Otra empresa le ha enviado una invitación. Usted mira quién es y acepta.

**Pasos**

1. Abra el proveedor o el cliente que es, elija **Conectar empresa**, después **Abrir una invitación**. Si aún no tiene una ficha, abra **Espacio**, después **Empresas vinculadas**, y elija allí **Abrir una invitación**.
2. Pegue el texto en **Invitación**, o use **Escanear código** si su dispositivo tiene una cámara para ello.
3. Elija **Ver empresa**. Verá los datos bajo **Recibido de** y el nombre del otro servidor.
4. Si la página pregunta qué proveedor o cliente es, elija uno o cree uno nuevo; el nuevo ya lleva estos datos.
5. Compare los datos como se describe en [Ver y aceptar](#ver-y-aceptar). Después un administrador elige **Aceptar**, y la ficha muestra **Espera a la otra empresa**.

**Conviene saber**

- **Ver empresa** indica al servidor del que viene la invitación solo la dirección y el número técnico de su servidor, y si la suya es una empresa de prueba. El nombre, el país y el número fiscal de su empresa solo salen cuando un admin elige **Aceptar**.
- Si la otra empresa quiere ser su proveedor, abra la invitación en un proveedor; si quiere ser su cliente, en un cliente. La página lo dice cuando no es el correcto.
- Una invitación usada, retirada, caducada o incompleta no se puede abrir. Pida una nueva.

**Véase también:** [Conectarse con una empresa en otro servidor](#conectarse-con-una-empresa-en-otro-servidor)

<!-- anchor: user.money.customers.other-server.agree -->
### Ver y aceptar

**Público:** Administrador/a · Propietario

Antes de aceptar, usted se asegura de que la empresa que está detrás de la invitación es la que conoce.

**Pasos**

1. Abra el proveedor o el cliente y elija **Ver y aceptar**. Si ha abierto una invitación, los mismos datos están en esa página.
2. Lea lo que figura bajo **Recibido de**: el nombre, el país, el **Número fiscal**, el servidor y si es una **Empresa real**.
3. Pregunte a la empresa si todo es correcto, por un contacto que ya conoce, por ejemplo por teléfono. No use un número ni una dirección que llegaron con la invitación.
4. Si todo es correcto, un administrador elige **Aceptar**. La ficha muestra **Conectada** en cuanto el otro servidor ha respondido.

**Conviene saber**

- **Recibido de** nombra el servidor que envió los datos. Nadie ha comprobado si el nombre y el número fiscal son ciertos: para eso está su llamada.
- Si la otra empresa dice entretanto otra cosa de sí misma, no se acuerda nada. La página muestra los datos nuevos y nombra lo que es **Distinto ahora**. Compare otra vez.
- Si algo no está bien, no acepte. Elija **Terminar la conexión** en la ficha y avise a la empresa que conoce.

**Véase también:** [Invitar a una empresa en otro servidor](#invitar-a-una-empresa-en-otro-servidor) · [Pausar, renovar o terminar una conexión](#pausar-renovar-o-terminar-una-conexión)

<!-- anchor: user.money.customers.other-server.state -->
### Pausar, renovar o terminar una conexión

**Público:** Administrador/a · Propietario

El proveedor o el cliente muestra en qué punto está la conexión con el otro servidor, y usted decide cómo sigue.

| Lo que dice | Qué significa |
|---|---|
| **Espera su conformidad** | La otra empresa ha aceptado. Un administrador de su empresa lo mira y acepta. |
| **Espera a la otra empresa** | Usted ha aceptado; falta la respuesta de la otra parte. |
| **Conectada** | Las dos han aceptado. |
| **En pausa por usted**, **En pausa por la otra empresa** | La conexión sigue, pero no se intercambia nada hasta que la parte que la pausó la reanude. |
| **Terminada** | La conexión se acabó. Una nueva necesita otra invitación. |

**Pasos**

1. Para parar un tiempo, elija **Pausar**. **Reanudar** la pone de nuevo en marcha.
2. Para tener claves nuevas, elija **Renovar las claves** y envíe la nueva invitación como la primera. La otra empresa la abre y las dos aceptan otra vez. Hasta entonces siguen valiendo las claves anteriores.
3. Para acabar del todo, elija **Terminar la conexión** y confirme. La otra empresa recibe el aviso. Su proveedor o cliente y todos los documentos se quedan. Qué ocurre con los pedidos en camino: [Qué pasa entre dos servidores](#qué-pasa-entre-dos-servidores).

**Conviene saber**

- **Cuándo hacen falta claves nuevas.** Un teléfono o un buzón con la invitación estuvo en malas manos, o la otra empresa se mudó a otro servidor. Si sospecha de alguien, elija primero **Pausar**, después **Renovar las claves**, y **Reanudar** cuando las dos hayan aceptado.
- **Otro servidor.** La página dice entonces **Esta empresa tiene ahora otro servidor.** y muestra la dirección anterior y la nueva. Pregunte a la empresa por la dirección nueva, por un contacto que conoce, antes de aceptar.
- **Un mensaje no ha llegado.** Si el otro servidor calla mucho tiempo, el mensaje se envía de nuevo solo: pregunte a la empresa si su servidor funciona. Si el otro servidor no aceptó el mensaje, pida a la empresa que lo mire con su operador; unas claves nuevas suelen ayudar.
- **Pausar** y **Terminar la conexión** también funcionan después de desactivar **Empresas en otros servidores**.
- Si la otra empresa se ha mudado, la ficha indica dónde está ahora y que necesita su nueva invitación. La dirección es un texto para comparar: pregunte por un contacto que usted conozca antes de abrir la invitación. Los pedidos esperan hasta que ambos hayan aceptado de nuevo.

**Véase también:** [Conectarse con una empresa en otro servidor](#conectarse-con-una-empresa-en-otro-servidor) · [Qué pasa entre dos servidores](#qué-pasa-entre-dos-servidores)

<!-- anchor: user.money.customers.other-server.order -->
### Pedir a un proveedor en otro servidor

**Público:** Administrador/a · Propietario

Usted envía un pedido directamente al servidor de su proveedor. Allí llega como pedido, y nadie lo teclea por segunda vez.

El proveedor está [conectado](#conectarse-con-una-empresa-en-otro-servidor), y las dos empresas han activado **Empresas en otros servidores** en [Funciones](https://fdittgen-png.github.io/deskilo/#/features). Usted usa además **Pedir a los proveedores**, y el proveedor **Pedidos de clientes**. Necesita el derecho **Registrar facturas de proveedor**.

**Pasos**

1. Escriba el pedido como siempre y abra el borrador en [Pedidos de compra](https://fdittgen-png.github.io/deskilo/#/money/purchase-orders).
2. Elija **Enviar al servidor del proveedor**. El pedido queda **Enviado**, y su contenido ya no cambia.
3. Lea en el pedido cómo sigue: primero **Pendiente de entrega**, después **Recibido**.
4. Espere a que diga **Confirmado**. Recibido no significa aceptado: el pedido vale cuando el proveedor lo confirma.

**Conviene saber**

- **Qué recibe el otro servidor.** El número del pedido y el día para el que lo quiere, cada línea con su texto, código de artículo, cantidad, unidad, precio neto y tipo de IVA, y el nombre y la dirección de su empresa. Nada de sus existencias ni de sus notas.
- **Un solo camino a la vez.** Un pedido que fue al servidor del proveedor no va también por correo. Si puede que un correo del pedido esté en camino, diga primero si llegó. Si se rechazó o se retiró, usted elige de nuevo el camino.
- **Cuando no puede enviar.** Las dos partes deben haber aceptado la conexión, y no debe estar en pausa; la página lo dice. Un pedido tiene de 1 a 100 líneas, en la moneda en la que el proveedor acepta pedidos.

**Véase también:** [En qué punto está un pedido a otro servidor](#en-qué-punto-está-un-pedido-a-otro-servidor) · [Cuando un pedido dice Revisar](#cuando-un-pedido-dice-revisar) · [Qué pasa entre dos servidores](#qué-pasa-entre-dos-servidores)

<!-- anchor: user.money.customers.other-server.order-state -->
### En qué punto está un pedido a otro servidor

**Público:** Administrador/a · Propietario

Su pedido dice en qué punto está en el servidor del proveedor y desde cuándo. En la lista de pedidos de compra lo lee en **Servidor**.

| Pone | Qué significa |
|---|---|
| **Pendiente de entrega** | El pedido está en camino al servidor del proveedor. |
| **Recibido** | El servidor del proveedor lo tiene. Nadie lo ha aceptado todavía. |
| **Confirmado** | El proveedor acepta el pedido tal como usted lo envió. El pedido vale. |
| **Rechazado** | El proveedor no lo acepta; el motivo está al lado. El pedido vuelve a ser un borrador. |
| **Se está retirando** | Usted lo retira, y el servidor del proveedor aún no ha respondido. |
| **Retirado** | El proveedor ya no tiene el pedido. Vuelve a ser un borrador. |
| **Revisar** | Alguien tiene que mirarlo, vea [Cuando un pedido dice Revisar](#cuando-un-pedido-dice-revisar). |

**Pasos**

1. Para retirar un pedido que nadie ha confirmado, elija **Retirar el pedido** y confirme. El proveedor puede confirmarlo antes de que eso le llegue: entonces el pedido vale y dice **Confirmado**.
2. Si el proveedor lo rechazó, lea el motivo, cambie el borrador y elija otra vez **Enviar al servidor del proveedor**. También puede enviarlo de otra forma.
3. Si el proveedor lo confirmó, mire en **Lo que se eligió**: por cada línea que el servidor del proveedor no pudo reconocer, dice qué artículo eligió el proveedor, o que se vende como está escrita.

**Conviene saber**

- **Lo que se eligió** no aparece cuando todas las líneas estaban claras.
- Un pedido confirmado ya no se puede retirar. Si lo anula, avise usted mismo al proveedor.
- **En la demo,** con la mirada de **Propietario**, los pedidos de compra al tostador de café muestran la mayoría de estos estados.

**Véase también:** [Pedir a un proveedor en otro servidor](#pedir-a-un-proveedor-en-otro-servidor) · [Responder a un pedido de otro servidor](#responder-a-un-pedido-de-otro-servidor) · [Cuando un pedido dice Revisar](#cuando-un-pedido-dice-revisar)

<!-- anchor: user.money.customers.other-server.order-answer -->
### Responder a un pedido de otro servidor

**Público:** Administrador/a · Propietario

Un cliente en otro servidor le ha hecho un pedido. Ya está como borrador entre sus pedidos de clientes; usted lo confirma o lo rechaza.

Necesita el derecho **Emitir facturas y conciliar pagos**, y tener activados **Pedidos de clientes** y **Empresas en otros servidores** en [Funciones](https://fdittgen-png.github.io/deskilo/#/features).

**Pasos**

1. Abra el pedido desde [Lo que le espera](https://fdittgen-png.github.io/deskilo/#/attention), donde pone **Responder al pedido de …**, o desde [Pedidos de clientes](https://fdittgen-png.github.io/deskilo/#/money/orders), donde pone **Espera su respuesta**. Dice quién lo envió y cuándo.
2. Una línea que su servidor no pudo reconocer dice por qué: ningún artículo tiene el código, encajan varios, falta la variante o la unidad no se conoce aquí. Elija **Elegir** junto a ella.
3. Busque el artículo que se pide e indique su variante si tiene, o elija **Vender como está escrito**.
4. Cuando no quede ninguna línea abierta, elija **Confirmar el pedido**. El comprador lee que vale y qué ha elegido usted.
5. Si no acepta el pedido, elija **Rechazar** y escriba **Por qué rechaza**. El comprador lee el motivo, y el borrador de aquí desaparece.

**Conviene saber**

- **Adónde va la mercancía.** El pedido dice **Entregar en** con la dirección del comprador. El borrador no la toma por sí solo: introdúzcala allí si hace la entrega.
- **Usted confirma lo que se pidió.** El texto, la cantidad y el precio quedan como los envió el comprador, sin descuento y sin los cargos que DesKilo añade otras veces por sí solo. Si debe valer otra cosa, rechace y diga qué puede ofrecer.
- **Vender como está escrito** no une la línea a ningún artículo suyo; por eso sus existencias no la cuentan.
- **Retirado.** Si el comprador retira el pedido antes de que usted responda, el borrador desaparece solo. Una vez confirmado, ninguna de las dos partes puede cambiar el pedido mientras dure la conexión.
- **Cuántos pueden esperar.** La conexión de un cliente guarda hasta 200 pedidos pendientes, o el número que usted fije en **Dinero**, dentro de [Valores de los ajustes](https://fdittgen-png.github.io/deskilo/#/settings/values), como **Pedidos pendientes por conexión**. Cuando esperan tantos, el siguiente no se acepta: no se crea ningún borrador, y el cliente lee que puede enviarlo de nuevo más tarde. En cuanto usted confirma o rechaza uno, o el cliente retira uno, vuelve a haber sitio. Un pedido que hay que revisar cuenta hasta que su borrador se confirma o se quita.
- **En la demo,** con la mirada de **Propietario**, un pedido de Atelier Lumi espera entre los pedidos de clientes, con una línea por elegir.

**Véase también:** [En qué punto está un pedido a otro servidor](#en-qué-punto-está-un-pedido-a-otro-servidor) · [Cuando un pedido dice Revisar](#cuando-un-pedido-dice-revisar) · [Qué pasa entre dos servidores](#qué-pasa-entre-dos-servidores)

<!-- anchor: user.money.customers.other-server.order-check -->
### Cuando un pedido dice Revisar

**Público:** Administrador/a · Propietario

Ha ocurrido algo que ningún servidor puede decidir por usted. El pedido dice por qué, y [Lo que le espera](https://fdittgen-png.github.io/deskilo/#/attention) lo muestra como **Revisar el pedido con …**.

| Qué ha ocurrido | Qué hace usted |
|---|---|
| Los dos servidores tienen pedidos distintos con el mismo nombre. | Compare las líneas con la otra empresa y acuerden cuál vale. |
| Llegó una respuesta que no encaja con el pedido. No se cambió nada. | Pregunte a la otra empresa qué consta allí. |
| La conexión terminó mientras el pedido estaba en camino. | Pregunte a la otra empresa si tiene el pedido antes de enviar algo de nuevo. |
| El pedido estaba confirmado y después se anuló aquí. | Avise a la otra empresa: no se entera por sí sola. |
| La otra empresa no acepta ahora pedidos de otros servidores. | Pídale que lo active o envíe el pedido de otra forma. |
| El proveedor acepta pedidos en otra moneda. | Cambie la moneda o envíe el pedido de otra forma. |
| El otro servidor acepta menos líneas. | Divida el pedido en varios. |
| El servidor del proveedor no pudo hacer un borrador. | Pregunte al proveedor qué falta allí y envíelo de nuevo. |
| El proveedor no acepta más pedidos hasta que se respondan algunos de los pendientes. | Envíe el pedido de nuevo más tarde, o pregunte al proveedor. |
| Una parte es una empresa real y la otra una de prueba. | Conéctese con la parte correcta de la otra empresa. |
| El otro servidor no pudo leer el mensaje. | Pida a ambos operadores que comparen sus versiones y, mientras tanto, aclare el pedido directamente. |

**Pasos**

1. Abra el pedido y lea la frase debajo de **Revisar**.
2. Resuélvalo como dice la tabla.
3. Elija **Ya lo he revisado**. El pedido sale entonces de **Lo que le espera**; nada más cambia en él.

**Conviene saber**

- **El servidor del proveedor no lo aceptó.** El pedido vuelve entonces a ser un borrador: cámbielo y envíelo de nuevo, o envíelo de otra forma.
- **La conexión ha terminado.** Un pedido que nunca salió vuelve a ser un borrador; uno que ya había salido queda **Enviado**. En el proveedor, el borrador se queda: se puede confirmar o descartar como siempre, pero el comprador no se entera por sí solo.

**Véase también:** [En qué punto está un pedido a otro servidor](#en-qué-punto-está-un-pedido-a-otro-servidor) · [Responder a un pedido de otro servidor](#responder-a-un-pedido-de-otro-servidor) · [Conectarse con una empresa en otro servidor](#conectarse-con-una-empresa-en-otro-servidor)

<!-- anchor: user.money.customers.other-server.exchange -->
### Qué pasa entre dos servidores

**Público:** Administrador/a · Propietario

Dos empresas conectadas en servidores distintos intercambian pedidos, pero todavía no todo lo que viene después. Lo demás lo hace usted como hasta ahora.

| Qué | Entre dos servidores |
|---|---|
| Un pedido de compra | Va al proveedor; el comprador puede retirarlo hasta que se confirma. |
| La respuesta del proveedor | Va al comprador: confirmado, o rechazado con el motivo. |
| El cambio o la anulación de un pedido confirmado | No pasa. Acuérdenlo directamente; quien anula avisa a la otra parte. |
| Presupuestos, entregas, facturas, abonos y pagos | Todavía no pasan. Envíelos y regístrelos como hoy. |

**Conviene saber**

- **En pausa.** No pasa nada en ningún sentido. Un pedido o una respuesta que estaba en camino espera y sale después de **Reanudar**. Mientras tanto, un pedido nuevo puede ir por correo.
- **Terminada.** Los pedidos que nadie había contestado dicen **Revisar** en las dos partes. Los pedidos confirmados se quedan como están.
- **El otro servidor calla.** El mensaje se envía de nuevo solo. No hace falta que envíe el pedido por segunda vez.
- **Desactivado.** Sin **Empresas en otros servidores** ya no se envía ni se acepta ningún pedido. Un pedido en camino aún se puede responder o retirar en su página.

**Véase también:** [Pedir a un proveedor en otro servidor](#pedir-a-un-proveedor-en-otro-servidor) · [Responder a un pedido de otro servidor](#responder-a-un-pedido-de-otro-servidor) · [Conectarse con una empresa en otro servidor](#conectarse-con-una-empresa-en-otro-servidor)

<!-- anchor: user.money.invoices.linked -->
### Enviar una factura directamente a una empresa vinculada

**Público:** Administrador/a · Propietario

Su cliente es una empresa vinculada y quiere que su factura llegue allí sin pasar por un PDF. Necesita el derecho a emitir facturas, y el vínculo debe estar confirmado.

**Pasos**

1. Prepare la factura o el abono como siempre, hasta el último paso antes de emitir.
2. Mire la línea marcada **Va directamente a** con el nombre de la empresa. Déjela marcada para entregar la factura; desmárquela para enviarla usted. Si el cliente está vinculado con varias empresas, la aplicación pregunta en su lugar **¿A qué empresa va?** y nombra cada una: elija una, o **A ninguna de ellas**.
3. Emita la factura. Se entrega justo después, y la aplicación dice **Entregada a** con el nombre de la empresa.
4. Abra la factura más tarde para ver cómo está: **Entregada a** con el nombre y el día, o **No entregada** con **Enviar de nuevo**.

**Conviene saber**

- **No entregada.** La factura está emitida y queda como está; solo falló el camino hacia la otra empresa, o se quitó la marca. **Enviar de nuevo** la entrega; por muchas veces que la envíe, la otra empresa la tiene una sola vez.
- **Allí no se reciben facturas.** Si la otra empresa no lleva sus compras en DesKilo, la aplicación dice que no recibe facturas aquí. Envíe el PDF como antes.
- **Una factura anterior.** Una factura emitida antes de confirmarse el vínculo no se envía sola. Ábrala, elija **Más** y luego **Enviar a** con el nombre de la empresa.
- **Varias empresas vinculadas.** La aplicación no elige ninguna por usted. Sin respuesta, la factura se emite, no va a ninguna parte, y la aplicación dice **No entregada: elija en la factura a qué empresa va**. Abra la factura y elija **Enviar a** con el nombre de la empresa; hay un botón para cada una. También puede hacerlo después de **A ninguna de ellas**. Cuando una empresa tiene la factura, no va a ninguna otra.
- **El abono sigue a su factura.** Va a la empresa que tiene la factura, y la aplicación no vuelve a preguntar.
- **Cuando el vínculo ha terminado.** La empresa conserva la factura que tiene. Un abono de esa factura dice **No va a …: el vínculo ha terminado**, con el nombre de la empresa, y no va a ninguna otra. Envíelo en PDF.
- **Varias facturas a la vez.** Cada cliente tiene su propia línea, y las facturas se entregan una tras otra. Las que no se entregaron se nombran.
- Debajo de **Entregada a**, unas palabras dicen qué ha sido de la factura: vea [Qué ha sido de una factura enviada](#qué-ha-sido-de-una-factura-enviada). Si está aprobada o pagada, se lo dice la otra empresa misma.
- La línea falta mientras el vínculo espera su respuesta. Una factura anulada no se puede enviar.

**Véase también:** [Trabajar con una empresa vinculada](#trabajar-con-una-empresa-vinculada) · [Una factura de cliente sin mes](#una-factura-de-cliente-sin-mes) · [Una factura de una empresa vinculada](#una-factura-de-una-empresa-vinculada)

<!-- anchor: user.money.invoices.became -->
### Qué ha sido de una factura enviada

**Público:** Administrador/a · Propietario

Usted ha enviado una factura a una empresa vinculada y quiere saber si ha llegado y si la empresa la acepta.

**Pasos**

1. Abra la factura. Debajo de **Entregada a**, con el nombre y el día, figura una de estas tres indicaciones:
   - **Entregada**: la empresa tiene la factura. No se dice más.
   - **Nadie la ha abierto todavía**: la factura está allí y nadie la ha abierto hasta ahora.
   - **Rechazada**, con el día: la empresa no acepta la factura. El motivo que da figura debajo.
2. Si la factura fue rechazada y la empresa tiene razón, corríjala: elija **Más** → **Correcciones** → **Emitir una factura rectificativa** y abone la factura entera (vea [Facturas rectificativas](#facturas-rectificativas)). La rectificativa va a la misma empresa.
3. Escriba una factura nueva con los datos correctos. Se entrega como cualquier otra.

**Conviene saber**

- **Ninguna de las tres indicaciones dice que la factura esté pagada.** Los pagos los ve solo en su propia empresa.
- **Entregada** no dice más que eso. También lo lee cuando la empresa no le cuenta más, aunque haya abierto o rechazado la factura. Eso lo decide la otra empresa en su vínculo con usted.
- **Un rechazo no cambia nada por sí solo.** La factura sigue emitida y abierta hasta que usted la corrija.
- **Cuando el vínculo ha terminado,** sigue leyendo un rechazo que se dijo antes. Una factura rectificativa dice entonces **No va a …: el vínculo ha terminado**, con el nombre de la empresa. Envíela por otro medio: ábrala, guarde el PDF y hágalo llegar usted.

**Véase también:** [Enviar una factura directamente a una empresa vinculada](#enviar-una-factura-directamente-a-una-empresa-vinculada) · [Facturas rectificativas](#facturas-rectificativas) · [Rechazar una factura y avisar al proveedor](#rechazar-una-factura-y-avisar-al-proveedor)

<!-- anchor: user.money.invoices.standalone -->
### Una factura de cliente sin mes

**Público:** Administrador/a · Propietario

Hoy ha prestado un servicio a un cliente concreto (una consulta, una clase, un entregable acordado) y quiere facturarlo ya, sin reserva, suscripción ni mes detrás. Necesita el derecho de emitir facturas y la función **Facturas independientes**.

[Simulación en inglés](https://deskilo-studio-network.lively-yak-9409.chatgpt.site/?guide=es-invoice) · Sam factura una clase a Willow Yoga. Compara la factura de venta de Sam con la factura de proveedor registrada por el estudio.

**Pasos**

1. Abra **Facturas**, toque **Nueva** y elija **Factura de bienes o servicios**. La otra opción, **Factura del mes de un miembro**, es para un mes de reservas y servicios; si su empresa solo puede usar una de las dos, se abre directamente.
2. Elija el **cliente**. La lista muestra primero sus clientes de facturación y después los miembros; a partir de ocho nombres puede buscar por nombre o ciudad. **Nuevo cliente**, la última fila, añade uno y vuelve con él ya elegido. El nombre, la dirección y el número de IVA aparecen después bajo el campo y de nuevo en la factura comprobada; **Cambiar** abre la ficha de la que proceden. Indique después la fecha del servicio y el vencimiento.
3. Añada las líneas: una descripción, una cantidad, una unidad y un precio. Elegir un artículo del catálogo es opcional; un servicio puntual se escribe con palabras. Un artículo trae su precio, **El precio incluye el impuesto** y su tipo. Bajo el precio figura su origen: **Precio negociado** con este cliente o **Precio de lista**. Las líneas forman la misma tabla que en [un presupuesto](#presupuestos): la tecla Intro en el precio unitario de la última línea empieza la siguiente.
4. Elija **Revisar la factura**. La vista previa muestra los importes y el impuesto exactamente como se emitirán, o lo que aún falta.
5. Elija **Emitir la factura** para confirmar. La factura se numera, se guarda tal como se emitió y se abre.

**Conviene saber**

- Otro cliente u otra fecha de prestación trae el precio que vale para ellos. Un precio que usted escribió se mantiene, igual que el precio de un borrador guardado. Si un precio no se pudo leer, se dice bajo el precio.
- El tipo de IVA muestra siempre su cifra y su origen: el artículo, el servicio o el tipo habitual de la empresa. Una empresa que no cobra IVA no ve ningún tipo, solo el motivo vigente.
- **Trabajos en un edificio o terreno en el extranjero.** Tributan donde está el edificio. Una línea de un proyecto con ese tipo de servicio, o de un servicio cuyo **Lugar de prestación** es **Vinculado a los locales**, pide el **País del edificio** en **Más sobre esta línea**. Empieza con su propio país; en su país nada cambia. Para otro país, active **El cliente debe el IVA en este país** cuando sepa que es así.
- **Mientras no esté confirmado, la factura no se emite.** La línea dice qué hacer, e **Ir al campo** lleva hasta allí. Solo se puede facturar así a una empresa: si el cliente lo es, ponga **Facturado como** en **Empresa** en sus datos. Con un cliente particular, quizá tenga usted que registrarse a efectos de IVA en ese país. La aplicación no le registra en ningún sitio y no da ningún tipo de IVA de otro país: en caso de duda, pregunte a un gestor.
- **Cuándo se pregunta de nuevo.** Otro cliente, otro país u otro tipo de servicio anula la confirmación. También se pregunta por un edificio en el extranjero cuando usted ha puesto el **Tratamiento del IVA** del cliente en **IVA nacional**.
- **Por qué una línea no lleva IVA** se lee junto a ella en la factura revisada. Una empresa de Colonia que pinta una oficina en Estrasburgo para una empresa francesa lee: «Sin IVA: el edificio está en este país: Francia, el IVA se debe allí».
- **Un presupuesto todavía no pregunta el país**, y un pedido de cliente tampoco. Cuando haga la factura a partir de uno, compruebe en la línea el país del edificio antes de emitirla.
- Una empresa francesa que cobra IVA ve **¿Bien o servicio?** en una línea escrita con palabras. Su factura indica entonces si factura bienes, servicios o ambos; mientras una línea quede sin respuesta, no indica nada. Un artículo o un servicio del catálogo y un alquiler lo dicen por sí mismos.
- La lista **Unidad** contiene las unidades de su empresa y, con ellas, hora, día, semana, mes, año y tarifa fija. Una línea nueva empieza por pieza.
- El precio acordado con un cliente vale también en una factura, aunque la empresa no use ni presupuestos ni pedidos. Si el precio no se puede leer, un precio que usted escribió se queda, y la línea dice **No se pudo leer el precio configurado. Inténtelo de nuevo.**; ningún otro precio ocupa su lugar.
- El mismo campo de cliente aparece en un presupuesto y en un pedido. Un **Cliente sin nombre** todavía no tiene nombre: elíjalo y se abrirá su ficha para que pueda escribirlo.
- La factura no tiene mes de facturación: una segunda factura distinta del mismo cliente el mismo mes es una factura propia, y la factura mensual, si la hay, queda intacta.
- Los importes y el impuesto los calcula siempre el servidor, nunca se toman de la pantalla; el precio está en la moneda del negocio.
- Su borrador se conserva al cambiar el tamaño de la ventana o si se rechaza una comprobación. Si la respuesta a **Emitir la factura** no llega, la misma confirmación nunca emite una segunda factura: búsquela de nuevo.
- Cambiar después el catálogo o el cliente nunca modifica una factura emitida.
- Cuando el cliente pague, abra la factura y pulse **Pago recibido**: véase [Seguir una factura](#seguir-una-factura).
- Una línea vendida de las existencias empieza en la unidad de venta del artículo: el selector **Unidad** ofrece las unidades a las que el artículo se convierte (sus unidades de venta, de compra y de inventario y las que se convierten a ellas), las mismas que aceptará la factura. Una línea sin artículo, o un artículo sin gestión de stock, ofrece las unidades del negocio. El mismo selector y la misma regla sirven para ventas, presupuestos, compras, recepciones y servicios Para una unidad a la que el artículo aún no se convierte, un miembro que puede editar el artículo tiene **Añadir una conversión…** al final de la lista: elija la unidad, indique cuántas unidades del artículo contiene (1 caja = 12 piezas) y la línea la toma. Las unidades se crean en la página Datos maestros..
- Cuando falta la dirección, la respuesta sobre el IVA o un número de su empresa, **Introducirlo ahora** abre **Lo que sus facturas deben indicar**. Solo pide eso; pulse **Guardar** y volverá a la factura.

**Véase también:** [Clientes facturados](#clientes-facturados) · [Pagar facturas sin mes](#pagar-facturas-sin-mes)

<!-- anchor: user.money.invoices.goods -->
### Bienes en una factura

**Público:** Administrador/a · Propietario

Una línea marcada **Vendido de las existencias** en una factura sin mes (o en un presupuesto aceptado que usted factura) vende un artículo que guarda en existencias. Las existencias siguen a la factura.

**Conviene saber**

- Emitir saca los bienes. Cuando elige **Emitir la factura**, los bienes salen del lugar indicado en **Ajustes de existencias** → **Reglas de existencias** → **Lugar del que salen los bienes vendidos en factura**, en el mismo paso en que la factura recibe su número. Un artículo llevado por lotes sale del lote que la línea indica, si no, primero del de caducidad más próxima; un artículo llevado pieza a pieza sale con las piezas que la línea indica.
- Una falta se avisa antes de emitir. **Revisar la factura** nombra la línea cuyos bienes no están disponibles. Su emisión se rechaza, y no se numera nada, salvo que el negocio permita **Las existencias pueden bajar de cero**. Aun así, un artículo llevado por lotes o pieza a pieza nunca baja de cero.
- Al anular la factura se pregunta dónde están sus bienes. Lo que ha vuelto regresa al lugar del que salió, con su lote y sus piezas, registrado como una devolución del cliente de esa factura; lo que el cliente se queda figura en su página. No se pregunta por los bienes ya devueltos por las existencias. Consulte [La mercancía de una factura anulada](#la-mercancía-de-una-factura-anulada).
- Una factura mensual no lleva artículos de existencias, y sus existencias no se tocan.
- La mercancía que va a otro país, o a un cliente sin país, se comprueba antes de emitir. En [Pedidos de clientes](#pedidos-de-clientes) se explica qué se pregunta y quién puede responder.

**Véase también:** [Una factura de cliente sin mes](#una-factura-de-cliente-sin-mes) · [Elegir una línea entre sus servicios](#elegir-una-línea-entre-sus-servicios)

<!-- anchor: user.money.invoices.goods-cancelled -->
### La mercancía de una factura anulada

**Público:** Administrador/a · Propietario

Anula una factura cuya mercancía ya ha salido. Usted dice dónde está, y nada de lo que el cliente se queda cae en el olvido.

**Pasos**

1. Abra la factura y elija **Más** → **Correcciones** → **Anular esta factura, emitida por error**.
2. Responda a **¿Dónde está la mercancía?** en cada línea: **Ha vuelto** o **Aún con el cliente**. Si la mercancía salió con la factura, **Ha vuelto** ya está elegido. Si salió con una entrega, no hay nada elegido de antemano.
3. Pulse **Marcar como errónea**. Solo es posible cuando cada línea tiene su respuesta. Lo que ha vuelto regresa al lugar del que salió, con su lote y sus piezas.
4. Abra el cliente en [Facturación](https://fdittgen-png.github.io/deskilo/#/invoices). Lo que se queda figura en **Entregado, sin facturar**, con el día en que salió y el número de la factura anulada.
5. Si el cliente se queda la mercancía, pulse **Facturar de nuevo**: se abre un borrador con esa mercancía y lo emite como de costumbre.
6. Si la mercancía vuelve más tarde, pulse **Recibido de vuelta**. Elija el lugar en **Las mercancías vuelven a** y el **Día de la devolución**, describa el **Estado de la mercancía (opcional)** y pulse **Registrar**.

**Conviene saber**

- Facturar la mercancía de nuevo no la saca de las existencias una segunda vez. Deje el artículo, la unidad y la cantidad de estas líneas como están; de lo contrario, la factura no se puede emitir. Hasta que se emite, la mercancía sigue en la lista.
- Si una anulación debe aprobarse, quien la aprueba lee de cuántas líneas ha vuelto la mercancía y de cuántas sigue con el cliente.
- ¿Respondió **Ha vuelto** por error? Corrija esa devolución en **Existencias → Movimientos**: la mercancía está entonces de nuevo con el cliente y figura en la lista. **Ver la lista** le lleva hasta ella.
- **Facturar de nuevo** requiere el derecho a emitir facturas. **Recibido de vuelta** requiere el derecho a mover existencias y la función *Devoluciones y correcciones*.

**Una factura rectificativa.** Anula una rectificativa cuya mercancía está en su almacén. La misma pregunta aparece en cada línea, con el lugar donde está la mercancía:

- **Se queda aquí**: no se mueve nada. Lo que salió con una entrega puede enviarse de nuevo o incluirse en una nueva rectificativa; lo demás solo puede incluirse en una nueva rectificativa, y el diálogo lo indica.
- **Volvió a salir**: la mercancía pasa de ese lugar al cliente. Si ya no está allí, no se anula nada, y el mensaje nombra la mercancía y el lugar.

Si el pedido de esta mercancía está cerrado, el diálogo lo nombra: **Se queda aquí** lo abre de nuevo. Su historial muestra el cierre y la apertura.

**Véase también:** [Bienes en una factura](#bienes-en-una-factura) · [Devoluciones, correcciones y recuentos](#devoluciones-correcciones-y-recuentos) · [La página de un cliente y su estado de cuenta](#la-página-de-un-cliente-y-su-estado-de-cuenta)

<!-- anchor: user.money.invoices.credit-note -->
### Facturas rectificativas

**Público:** Administrador/a · Propietario

Una factura rectificativa corrige una factura sin mes emitida con razón: el cliente devuelve dos de tres artículos, o un servicio resultó menor. Es un documento numerado propio que cita la factura y las líneas y cantidades que abona, a los precios y el IVA facturados. Necesita el derecho a emitir facturas y la función **Facturas rectificativas**.

**Pasos**

1. Abra la factura y elija **Más** → **Correcciones** → **Emitir una factura rectificativa**.
2. Indique, línea por línea, cuánto abonar. Cada línea dice cuánto queda por abonar; **Abonar todo lo que queda** las rellena todas.
3. Elija el **Motivo**: **Dañado**, **Artículo equivocado**, **Precio acordado después** u **Otro motivo** para escribirlo con sus propias palabras.
4. Si la factura tiene productos, elija en **¿Adónde van los productos?**: **De vuelta a su ubicación**, **Otra ubicación** o **El cliente se los queda**.
5. Pulse **Comprobar los importes** y lea **Neto**, **IVA** y **Total**. Debajo figura **Queda por pagar después** o **Por devolver**. **Cambiar los datos** lleva atrás, y lo que indicó se conserva.
6. Elija **Emitir la rectificativa**. Toma su número de la serie de rectificativas y aparece en la lista de facturas.

**Conviene saber**

- Una rectificativa o marcar como errónea. **Marcar como errónea** dice que la factura nunca debió emitirse, y le sigue una factura de sustitución. Una rectificativa mantiene la factura tal como estaba y corrige una parte o el total. En cuanto una factura tiene una rectificativa, la corrigen sus rectificativas: ya no puede marcarse también como errónea, y **Anular esta factura, emitida por error** deja de ofrecerse.
- Nunca más de lo facturado. Una línea puede abonarse en varias rectificativas, pero nunca más allá de su cantidad facturada; la rectificativa que toma lo último de una línea toma exactamente lo que queda de su importe.
- Reduce la factura una sola vez. Lo que descuenta la rectificativa ya no se pide: ni en la factura, ni en un recordatorio, ni al conciliar un pago. Una factura saldada por ambos dice, por ejemplo, **Saldada: 3559,20 € pagados, 177,60 € acreditados**, y su rectificativa **Descontada de la factura**.
- Solo se devuelve lo que el cliente pagó de más. **Pagar reembolsos** en **Pendiente** cita una rectificativa solo mientras quede algo por devolver, y el cliente muestra entonces **Usted debe** con el importe.
- Dónde encontrarla. El filtro **Facturas rectificativas** sobre la lista de facturas las muestra todas, cada una con su nombre y un importe negativo, o de 0,00 cuando la mercancía devuelta y su depósito se compensan; reducen la cifra **Facturado** de su mes. En **Lo que pasó**, la factura nombra sus rectificativas y la rectificativa su factura: toque una para abrirla. Debajo están el motivo, si se registró, y lo que se devolvió y cuándo.
- Los productos van adonde usted elija. Para productos dañados se propone **El cliente se los queda**; si no, **De vuelta a su ubicación**. Los que vuelven se registran como devolución del cliente de la rectificativa, nunca más de lo que sigue en manos del cliente: cuentan los bienes ya devueltos por el stock.
- Qué se imprime. El cliente lee la factura corregida, las líneas abonadas con su IVA y el motivo.
- Rectificativas desactivadas. **Más** muestra entonces **Emitir una rectificativa (desactivado)**. Púlselo y elija **Activar y continuar**. Para ello necesita el derecho **Editar la configuración del espacio**; sin él, lee quién puede hacerlo.
- Dar por perdido toma el importe que queda pendiente después de las rectificativas.
- La factura electrónica cita la factura. La factura electrónica de una rectificativa (UBL, o el CII dentro del Factur-X) indica el número y la fecha de la factura que abona. Si esa factura no se puede leer, la factura electrónica no se genera y se le avisa.
- Si la respuesta a **Emitir la rectificativa** no llega, búsquela primero. Hasta conocerla, los datos quedan como se enviaron, y enviarlas de nuevo nunca abona dos veces.

**Véase también:** [Devolver el importe de una rectificativa](#devolver-el-importe-de-una-rectificativa) · [Una factura de cliente sin mes](#una-factura-de-cliente-sin-mes) · [Bienes en una factura](#bienes-en-una-factura)

<!-- anchor: user.money.invoices.pay-back -->
### Devolver el importe de una rectificativa

**Público:** Administrador/a · Propietario

La empresa debe dinero a un cliente por una rectificativa. Usted registra cuánto se devuelve, qué día y de qué forma, de una vez o en partes.

**Pasos**

1. Abra la rectificativa y pulse **Devolver**. También la encuentra en **Pendiente**, en **Pagar reembolsos**.
2. Compruebe el **Importe**. Se propone todo lo que se debe; indique menos para devolver una parte.
3. Elija el **Día**: desde el día de la rectificativa hasta hoy.
4. Elija la **Forma de devolución**: **Efectivo**, **Transferencia**, **Tarjeta** u **Otro**. Para no pagar dinero, [guarde el importe como crédito](#guardar-el-importe-como-crédito).
5. Lea la línea de abajo: dice cuánto queda por devolver después. Pulse **Devolver**.

**Conviene saber**

- El resto sigue abierto. La rectificativa permanece en **Pagar reembolsos** hasta que se haya devuelto todo. Su página muestra cada parte con su importe, su día y su forma.
- DesKilo registra la devolución, pero no envía el dinero. Haga la transferencia en su banco.
- Puede que una segunda persona deba aprobar, según la regla para **Reembolso** en las [Reglas de validación](#reglas-de-validación-dominio-por-dominio). La devolución cuenta cuando se aprueba; hasta entonces no se puede indicar otra para esta rectificativa. Mientras espera, la rectificativa sigue en la lista de lo que deben los clientes, con la devolución pendiente; sale de ella cuando se ha devuelto todo.
- El límite **Solo por encima de este importe** cuenta juntas todas las partes de una rectificativa. Por eso también una parte pequeña necesita la aprobación en cuanto las partes alcanzan el límite.

**Véase también:** [Facturas rectificativas](#facturas-rectificativas) · [Guardar el importe como crédito](#guardar-el-importe-como-crédito)

<!-- anchor: user.money.invoices.keep-credit -->
### Guardar el importe como crédito

**Público:** Administrador/a · Propietario

El cliente volverá a comprar y acepta usar el importe de una rectificativa para la próxima factura.

**Pasos**

1. Abra la rectificativa y pulse **Devolver**.
2. Indique el **Importe**: todo o una parte.
3. En **Forma de devolución**, elija **Guardar como crédito para la próxima factura** y pulse **Guardar como crédito**.
4. Cuando la próxima factura esté emitida, ábrala, elija **Más** → **Conciliar un pago** y después el crédito.

**Conviene saber**

- No sale dinero. El importe no cuenta como pagado ni, cuando paga la próxima factura, como cobrado.
- Usted elige la factura. El crédito no se descuenta por sí solo de ninguna factura.
- Para la segunda persona rigen las mismas reglas que para una devolución.

**Véase también:** [Devolver el importe de una rectificativa](#devolver-el-importe-de-una-rectificativa) · [Conciliar un pago recibido](#conciliar-un-pago-recibido)

<!-- anchor: user.money.quotes -->
### Presupuestos

**Público:** Administrador/a · Propietario

Abra **Ventas y cobros** y luego **Presupuestos**. Aquí hace una oferta a un cliente facturado antes de facturarle.

Elija **Nuevo presupuesto**, el cliente, las fechas y añada las líneas. **Guardar borrador** lo conserva; **Enviar** congela esa revisión, toma la siguiente referencia de la serie de presupuestos y calcula los importes según su propia configuración fiscal. Un borrador no muestra importes: existen solo cuando se envía. Un presupuesto enviado nunca cambia: **Modificar** crea otra revisión y **Cancelar el presupuesto** lo retira. Una oferta pasada de fecha se lee como caducada. Un presupuesto no factura, no contabiliza ni cobra nada; facturar uno aceptado viene después.

**Las líneas forman una tabla.** En un ordenador o una tableta cada línea es una fila: **Descripción**, **Cantidad**, **Unidad**, **Precio unitario**, **Tipo de IVA** y **Total**; **Deseado para el** es una columna solo mientras las líneas tienen días propios. En un teléfono cada línea es una tarjeta. Una línea que aún no ha empezado ofrece enseguida su artículo y su servicio. Lo demás que puede tener una línea (su artículo, su servicio y su variante, adónde va la mercancía, **El precio incluye el impuesto**, para cuántas unidades es el precio, de dónde viene el precio) se abre debajo con el botón **Más sobre esta línea**; una marca en el botón dice que ahí hay algo indicado, y una línea a la que le falta algo de esto se abre sola. Debajo de un precio unitario que incluye el impuesto pone **IVA incluido**. El tabulador recorre la fila en el orden de lectura, y la tecla Intro en el precio unitario de la última línea, o en su número, empieza la siguiente. Un pedido y una factura sin mes se escriben igual.

<p><img src="images/user-money-quotes.es.ba30ca6c4.jpg" width="560"></p>

**Un borrador puede esperar sin terminar.** **Guardar borrador** conserva también un presupuesto a cuyas líneas aún les falta un texto, un artículo, una variante, una cantidad, un precio o una unidad. Nada se rellena por usted: un precio que deja sin indicar queda vacío, no es 0, y un artículo cuyas variantes tienen precios propios no tiene precio hasta que elija la variante. En lugar del total, el presupuesto dice entonces **Total cuando cada línea tenga un precio**. La página nombra la primera línea en la que falta algo y dice qué hacer allí; **Ir al campo** le lleva hasta él. **Enviar** no envía nada mientras falte una parte, ni en el editor ni en la página del presupuesto, donde **Ir al campo** abre el editor en ese campo.

Si el cliente quiere los artículos para un día concreto, indique **Deseado para el**. Ese día vale entonces para cada línea: todas lo muestran, bloqueado, hasta que usted lo borre y dé a las líneas sus propios días. No puede ser anterior a la fecha del presupuesto. Un pedido hecho a partir del presupuesto toma ese día, salvo que ya haya pasado.

**De dónde viene el precio de una línea.** Una línea que vende un artículo o un servicio de su catálogo toma su precio configurado, para el cliente y la fecha del documento, e indica debajo de la línea de dónde viene. Un precio acordado con ese cliente para el artículo va primero (**Precio negociado**). Si no lo hay, es el más bajo entre la promoción del día (**Precio de promoción**), o el **Precio de lista** sin promoción, y el precio de lista menos el porcentaje acordado con el cliente (**Descuento negociado**). El precio de lista, y el porcentaje si lo hay, figuran al lado. Toque el origen del precio para ver el precio aplicado, el precio de lista que sustituye y el primer día del acuerdo con el cliente. Escriba otro precio y la línea muestra **Precio introducido a mano**: se mantiene, también al cambiar la cantidad, hasta que elija **Usar el precio configurado**. Con **Negociaciones de precios** o **Promociones** desactivadas, esa parte no cuenta. Si un precio configurado cambió desde que guardó el borrador, el envío del presupuesto se rechaza con ambos precios: abra el borrador y guárdelo para tomar los nuevos, compruébelos y envíelo.

Cuando el cliente haya respondido, elija **Registrar la respuesta** en un presupuesto enviado: usted registra su respuesta como emisor (aceptado o rechazado, la fecha, cómo le llegó); es su registro, no la firma del cliente, y una oferta pasada de fecha ya no puede aceptarse. En un presupuesto aceptado elija **Facturar este presupuesto**, fije las fechas y **Comprobar la factura**: la factura se previsualiza a partir de la revisión aceptada y se compara con lo aceptado. Si difiere (cambió la fecha, los datos del cliente o los hechos fiscales), confirma que la ha revisado; lo que aún no puede emitirse se nombra. Después **Emitir la factura**: un presupuesto da una sola factura, aparte de la de su anticipo, pase lo que pase después con ella. Para cobrar una parte antes de facturar, vea [Un anticipo sobre un presupuesto](#un-anticipo-sobre-un-presupuesto).

El tiempo que un presupuesto nuevo permanece válido cuando no indica fecha de fin, y la validez máxima que acepta, son sus propios ajustes: **Un presupuesto nuevo es válido durante** (30 días al principio) y **Un presupuesto puede ser válido como máximo** (365 días al principio), en los ajustes del espacio. Una validez mayor se rechaza al guardar el presupuesto.

**Números de línea.** Cada línea de un presupuesto o de un pedido de cliente tiene un número de cuatro cifras como máximo, y las líneas van en el orden de sus números. Un documento nuevo numera sus líneas 0010, 0020, 0030; una línea añadida al final toma el último número más 10. Las flechas junto al número de una línea la suben o la bajan: toma un número entre sus nuevas vecinas (la mitad del primero arriba del todo) y las demás líneas conservan el suyo. Solo cuando no queda ningún número libre ahí, las líneas siguientes avanzan uno, hasta el siguiente hueco, y una nota nombra las líneas cambiadas. Puede escribir un número usted mismo, tal como lo quiera (007 sigue siendo 007): solo cifras, de 1 a 9999, y ninguno que ya tenga otra línea (007 y 0007 son el mismo número). **Renumerar las líneas** devuelve cada línea a 0010, 0020, …. Un pedido hecho a partir de un presupuesto conserva sus números, y el presupuesto y la confirmación del pedido impresos los muestran. El hueco de 10 es su ajuste **Las líneas de presupuestos y pedidos se numeran en pasos de**, en los ajustes del espacio.

Cuando su cliente pide con sus propios números, estos le llevan al artículo: véase [Códigos de los clientes](#códigos-de-los-clientes).

En un presupuesto enviado, **Compartir el PDF** abre la oferta como documento: un presupuesto, con su propia referencia y su plazo de validez, el cliente, las líneas y lo que suman tal como se fijaron al enviarlo (el neto, el IVA por tipo y el total). Nunca es una factura y no lleva número de factura. Puede verlo, guardarlo o compartirlo.

<!-- anchor: user.money.quotes.deposit -->
### Un anticipo sobre un presupuesto

**Público:** Administrador/a · Propietario

Su cliente aceptó un presupuesto y paga una parte antes de que usted empiece. Esa parte tiene su propia factura, con su IVA, y la factura final la descuenta.

**Pasos**

1. Abra el presupuesto aceptado, o el pedido confirmado, con o sin presupuesto detrás, y elija **Pedir un anticipo** en **Más**. En el pedido también lo ofrece el formulario **Registrar un pago**, debajo de su indicación.
2. Elija **Un porcentaje** (se propone el 30 %) o **Un importe**, que incluye el IVA. Fije la **Fecha de vencimiento** y toque **Comprobar la factura**: lee la base, el IVA y el total, repartidos entre los tipos del presupuesto. Todavía no se emite nada.
3. Toque **Emitir la factura** y después **Abrir la factura** para enviarla como cualquier otra.
4. Cuando el anticipo esté pagado, toque **Facturar el resto**, que aparece donde estaba **Facturar este presupuesto**. La comprobación muestra las líneas acordadas, debajo el anticipo que se descuenta y lo que queda.

**Qué recibe el cliente.** Una factura con su propio número que nombra el presupuesto y, si pidió un porcentaje, ese porcentaje. En Francia el anticipo de un cliente particular se llama *arrhes*. La factura final nombra el número de la factura de anticipo. Su título es **Factura final**.

**Qué dice el presupuesto.** El presupuesto muestra **Anticipo** con su importe y su factura, que se abre desde ahí. El pedido lo enumera en **Anticipos**, con su IVA. Debajo se lee cómo está pagado: aún sin pagar y el día en que vence, pagado en parte y lo que queda por pagar, **Hay un pago a la espera de aprobación.** o el día en que se pagó.

**Si no está pagado.** El resto solo se puede facturar cuando el anticipo está pagado por completo. Hasta entonces **Comprobar la factura** dice lo que falta y ofrece dos caminos: **Registrar un pago**, o **Anular la factura de anticipo** con una factura rectificativa. Después factura el conjunto o pide otro anticipo. Si un pago espera aprobación, primero hay que aprobarlo.

**Cuando se condona su resto.** El cliente pagó una parte del anticipo y se aprobó **Dar por perdido el resto** en su factura. El pedido nombra entonces los dos importes, por ejemplo «40,00 pagados, 60,00 condonados», ya no se reclama nada y el resto del pedido se puede facturar. La factura final descuenta el anticipo entero, no solo lo pagado: la parte condonada es una pérdida de su empresa y el cliente ya no la debe.

**Devolverlo.** Mientras el resto no esté facturado, emita una factura rectificativa de la factura de anticipo y devuelva el dinero. Después se abona primero la factura final: todo lo que se devolvió en una sola rectificativa, junto con la línea que descuenta el anticipo. Entonces se puede abonar la factura de anticipo.

**Cuando el tipo de IVA cambia después del anticipo.** En Francia y en el Reino Unido, la parte pagada por anticipado conserva el tipo con el que se pagó. Debajo de lo vendido, la factura final muestra esa parte dos veces: retirada al tipo de hoy y después al tipo con el que se pagó. Luego descuenta el anticipo. Un ejemplo, con un anticipo de 110,00 al 10 % y un tipo que ahora es del 12 %:

| Línea | IVA incluido |
|---|---|
| Vendido: 1.000,00 sin IVA, al 12 % | 1.120,00 |
| Parte pagada por anticipado, al tipo de hoy | −112,00 |
| Parte pagada por anticipado, con el 10 % de IVA | 110,00 |
| Menos la factura de anticipo | −110,00 |
| **A pagar** | **1.008,00** |

La declaración del IVA recoge cada parte a su propio tipo. Una factura rectificativa toma juntas las líneas de este anticipo, en la misma cantidad.

- **Francia:** cuenta el día en que entró el dinero. Si el cliente paga el anticipo después del cambio, no se puede emitir la factura final. Por eso, si un anticipo sigue sin pagar cuando cambia el tipo, anule su factura con una rectificativa y pida el anticipo de nuevo. Si su empresa eligió deber el IVA al facturar, cuenta el día de la factura de anticipo.
- **Reino Unido:** cuenta el día de la factura de anticipo, aunque el dinero entre más tarde. La aplicación no ofrece la opción de aplicar el tipo nuevo a la parte ya pagada.

**Después de un cambio así en Alemania.** El tipo nuevo se aplica a toda la venta: lo vendido figura con el tipo nuevo, y el anticipo se descuenta con su propio importe y su propio IVA. Con las mismas cifras: 1.000,00 sin IVA al 12 % son 1.120,00, menos el anticipo de 110,00 al 10 % quedan 1.010,00 por pagar, de ellos 110,00 de IVA (120,00 menos los 10,00 del anticipo). La declaración del período de la factura final recoge los 120,00 y resta los 10,00.

**En Austria**, la aplicación no emite la factura final después de un cambio así; la comprobación se lo dice.

**Conviene saber**

- Un presupuesto tiene un solo anticipo a la vez, superior a cero e inferior a su total. Cuando se ha abonado por completo, puede pedir otro. Un pedido puede tener varios, uno tras otro: el siguiente cuando el anterior está pagado, y juntos nunca por encima de su total.
- Si el pedido quedó por debajo de su anticipo, el resto no se puede facturar: anule la factura de anticipo y facture el conjunto.
- No se puede emitir la factura final cuando la parte pagada no puede conservar su tipo: en Francia cuando se pagó después del cambio, y cuando un tipo nuevo se introdujo tarde, después de un anticipo que ya debía llevarlo. En Austria vale después de cualquier cambio. La comprobación lo dice; un asesor fiscal puede decirle cómo se factura esta venta.
- El anticipo sobre un presupuesto es posible donde el país de su empresa lo factura: hoy Francia, el Reino Unido, Alemania y Austria. En España la aplicación solo emite una factura de anticipo por el dinero ya recibido en un pedido; pedida sobre un presupuesto se rechaza, como en cualquier otro país, y usted factura el presupuesto completo.
- Necesita el derecho a emitir facturas y, para un anticipo sobre un presupuesto, tener activados los **Presupuestos de clientes**. Si están desactivados, el pedido sigue mostrando un anticipo ya pedido, y el resto se factura desde ahí.

**Véase también:** [Seguir una factura](#seguir-una-factura) · [Facturas rectificativas](#facturas-rectificativas) · [Devolver el importe de una rectificativa](#devolver-el-importe-de-una-rectificativa)

<!-- anchor: user.money.orders -->
### Pedidos de clientes

**Público:** Administrador/a · Propietario

Abra **Ventas y cobros** y luego **Pedidos de clientes**. Aquí anota lo que pidió un cliente facturado (por teléfono, por correo o en el mostrador) antes de entregarlo y facturarlo. La función está desactivada hasta que la active en **Funciones**; necesita los clientes facturados.

Elija **Nuevo pedido**, el cliente, **Pedido el** y, si el cliente pidió un día, **Deseado para el**, la **Referencia del cliente** si dio una, y las líneas. **Guardar borrador** lo conserva; **Confirmar el pedido** congela esa revisión, toma el número siguiente de la serie de pedidos (ORD- y el año, para empezar) y calcula los importes según su propia configuración fiscal. Un borrador no muestra importes: solo existen una vez confirmado. Los precios de sus líneas funcionan como en [un presupuesto](#presupuestos), según el cliente del pedido y **Pedido el**, y se comprueban igual al confirmar; una línea que viene de un presupuesto aceptado conserva el precio ofrecido.

**Primero el tipo y el proyecto.** El **Tipo de pedido** está junto al cliente y el **Proyecto** debajo. Cuando hay exactamente un proyecto en curso para el cliente elegido, un pedido nuevo lo propone: pasa a ser un **Pedido de proyecto**, y el campo dice que es el único proyecto en curso de este cliente. Elija **Para ningún proyecto** para rechazarlo; queda rechazado, también si cambia de cliente. Mientras no haya elegido, otro cliente trae su propia propuesta, o ninguna. Con varios proyectos en curso no se propone nada. Un borrador que vuelve a abrir conserva lo que guardó. Si no se pueden leer los proyectos, el campo lo dice y no se propone nada: **Reintentar** los lee otra vez. La moneda, la **Forma de pago**, el descuento, la entrega y el **Contacto** están debajo de las líneas, en **Más sobre este pedido**.

Un pedido puede esperar sin terminar igual que un presupuesto: **Guardar borrador** lo conserva, la página nombra lo que falta, **Ir al campo** lleva hasta ello, y **Confirmar el pedido** no confirma nada hasta que cada línea esté completa.

Un pedido confirmado nunca cambia. En **Correcciones**, **Modificar** abre otra revisión para editar y confirmar, **Descartar el borrador** abandona una revisión que ya no quiere (un pedido nunca confirmado desaparece con ella) y **Cancelar el pedido** retira un pedido confirmado, con el motivo que indique. Un pedido confirmado nunca se borra. Cada línea conserva el precio con el que se confirmó, también al cambiar la cantidad, el día o el texto. Solo una línea nueva, o una cuyo artículo, variante o unidad cambie, toma el precio configurado del día. Para dar a una línea conservada el precio del día, elija **Usar el precio configurado** debajo de su precio.

**Dónde está.** Un pedido aún sin confirmar muestra **Abierto**, uno retirado **Cancelado**. Un pedido confirmado dice en la primera línea de su página y en la lista qué se entregó y qué queda por pagar, por ejemplo **12 de 20 entregados · sin facturar** o **Entregado · INV-0098, 288,00 € por pagar**, y **Terminado** cuando todo está entregado y pagado. Un pedido solo de servicios no dice nada de la entrega, y los bienes en unidades distintas se cuentan por líneas. Un pedido cuyo cambio aún no está confirmado muestra **Revisión 2 en borrador** en la lista y **Confirmado · cambio abierto** en su página: su revisión confirmada sigue vigente hasta que el cambio se confirme o se descarte. Los filtros sobre la lista eligen por estado y dicen cuántos pedidos tiene cada uno. En el pedido, **Historial** indica quién lo creó, abrió cada cambio, confirmó cada revisión, lo entregó, lo facturó o lo canceló, y cuándo, lo más reciente primero; **Mostrar anteriores** añade los hechos de antes. Una entrega y la factura nombradas allí son enlaces: la entrega lleva a su fila en la misma página, la factura a su propia página.

**Del presupuesto aceptado a la factura pagada.** La página de un presupuesto y la de un pedido ofrecen el paso siguiente en su botón relleno y, al lado, otro paso que usted puede dar. Un presupuesto enviado ofrece **Registrar la respuesta**. Un presupuesto aceptado con bienes ofrece **Crear el pedido** mientras los pedidos de venta estén activados, con **Facturar este presupuesto** al lado; uno solo de servicios ofrece primero **Facturar este presupuesto**. Un pedido confirmado con bienes pendientes ofrece, por ejemplo, **Entregar · quedan 12 de 20**, con **Facturar este pedido** al lado; cuando no queda nada, o si es solo de servicios, ofrece **Facturar este pedido**. Un pedido facturado y entregado ofrece **Abrir la factura**. Quien no puede emitir facturas no encuentra botón para estos pasos: la página nombra el siguiente y dice quién puede darlo.

**Cuando falta mercancía.** Cuando un pedido pide más de lo que tiene, su página muestra la tarjeta **Aún necesario** bajo las líneas, también en un borrador: lo ve antes de confirmar. Para cada línea a la que le falta algo dice cuánto queda por entregar y cuánto de eso está en existencias o en camino, por ejemplo **Faltan todavía 8 de 12: 4 en existencias**. Lo prometido a otros pedidos se descuenta primero. Quien puede comprar ve además, para cada proveedor registrado en el artículo, cuánto hay que comprar, por cuánto y el día en que llegaría frente al día deseado; en los demás dice cuánto cuestan de más o de menos que el primero y cuántos días antes o después llegan. Elija uno por línea y pulse **Crear borrador de pedido**: se crea un borrador por cada proveedor elegido, no se pide ni se envía nada, y desde entonces la tarjeta dice lo que ya está en un borrador. Quien no puede comprar lee solo las cantidades, sin proveedor ni precio. No se reserva nada, y el pedido se puede confirmar igualmente. La tarjeta es para quien puede ver las existencias o comprar, mientras **Existencias: artículos, ubicaciones, entregas, movimientos** está activado; para crear el borrador hacen falta además **Pedir a los proveedores** y **Puntos de reposición**.

**Lo que dejaría un presupuesto o un pedido.** Quien puede ver los costes encuentra una línea cerrada **Margen estimado** en la página de un presupuesto y de un pedido que vende mercancía. Cerrada no muestra ninguna cifra, y vuelve a estar cerrada cada vez que abre la página, porque un cliente puede estar a su lado. Abierta dice por ejemplo **252,00 €, 46,7 % de la venta neta**, y debajo la venta neta, lo que sale de sus existencias y a qué coste, lo que ya se entregó y lo que queda por comprar al proveedor preferido. El transporte, la mano de obra y los impuestos no están incluidos. Cuando falta un coste dice **Incompleto** y nombra la mercancía; entonces no da ni suma ni porcentaje. Registre el coste en la recepción o un precio en el artículo del proveedor, y la línea queda completa. Nunca se imprime ni se envía, y quien no puede ver los costes no la encuentra.

**Entregar y luego facturar.** El formulario de entrega empieza con el día y el lugar de donde salen los bienes, por ejemplo **Hoy · desde MAIN**: una entrega se hace hoy, desde el lugar desde el que vende su negocio (un ajuste del espacio). Cuando todo ha salido, los bienes figuran bajo **Entregado** en lugar de **Por entregar**. Puede facturar primero: **Comprobar la factura** dice entonces bajo el total acordado lo que aún no ha salido, por ejemplo **126 de 126 aún por entregar**. No se lo impide.

**Otro día, otro lugar, lotes y piezas.** Toque **Cambiar el día o el lugar** para registrar en **Entregado el** una entrega de un día anterior, nunca antes de confirmarse el pedido, o para elegir otro lugar en **Desde**. Si todo está en un solo lugar, el botón dice **Cambiar el día**. Si los bienes están en un solo lugar distinto, el formulario lo propone; si están en varios y no en el habitual, se lo pregunta. Para los bienes que se llevan por lote o pieza por pieza, use **Escanee o escriba un lote o una pieza**: cada código va a su línea. Un lote puede quedar sin indicar, entonces sale primero el que caduca antes; cada pieza debe indicarse. Si se rechaza un código, el formulario dice por qué y conserva lo que usted escaneó. Para indicarlos hace falta el derecho a ver las existencias. **Entregar todo y facturar** se detiene en esas piezas, abre este formulario y sigue después con la factura. Cuando todo está entregado, la factura propone el día de la última entrega como **Fecha de la prestación**; puede cambiarlo.

**Recoger artículos devueltos.** ¿Su cliente rechazó una parte? Toque **Recoger artículos devueltos** junto a la entrega, escriba cuánto ha vuelto y responda a **¿Qué ocurre con estos artículos?** No hay nada elegido de antemano.

- **Se envían de nuevo:** la cantidad vuelve a estar abierta en el pedido, y también en el de su cliente si los dos están vinculados. La entrega como siempre. La factura queda como está: ni factura rectificativa ni segunda factura.
- **El asunto queda cerrado:** los artículos no vuelven a estar abiertos. Si se facturaron, abónelos con una factura rectificativa.

*Ejemplo:* entrega 8 bolsas, su cliente acepta 5 y rechaza 3. Recoja las 3 y elija **Se envían de nuevo**: los dos pedidos muestran 3 abiertas. Entregue las 3 bolsas buenas. Al final hay 8 entregadas, 8 aceptadas y 8 facturadas.

- Lo que un cliente vinculado aceptó no se envía de nuevo. Si lo recoge, cierre el asunto y abónelo.
- Si el pedido nombra las piezas de una línea, solo se puede enviar de nuevo la línea entera.
- Si todo lo que entregó ha vuelto para enviarse de nuevo, todavía puede anular el pedido. Si el pedido vinculado de su cliente ya está completo o cerrado, no es posible.
- Una vez cerrado o anulado el pedido, la devolución ya no se puede corregir.

**Todo de una vez.** Cuando todos los artículos de un presupuesto aceptado o de un pedido confirmado están en el lugar desde el que usted vende, el botón relleno es **Entregar todo y facturar**, con los pasos sueltos al lado o en **Más**. Su hoja dice lo que se hará, por ejemplo **Pedido, entrega de 3 líneas hoy desde MAIN, factura 3.736,80 € IVA incl.**; pulse allí el botón, o elija **Algo es distinto** para volver a los pasos sueltos. El pedido, la entrega y la factura conservan cada uno su número y su lugar en el historial, y enviar la factura sigue siendo un paso aparte. Si un paso no sale adelante, los anteriores se mantienen: la hoja dice qué falta y por qué, y su botón hace el resto, nunca nada dos veces. Si la factura diera otro importe que el indicado, no se factura nada y se abre su revisión. El botón no se ofrece cuando hay poca existencia, cuando hay artículos solicitados para un día posterior o van a varias direcciones, cuando el pedido tiene un anticipo, en un pedido de devolución, cuando una línea de artículos no nombra ninguno o está en otra unidad que la de su almacén, ni cuando usted no puede ver las existencias.

**Modificar lo enviado o confirmado.** En **Más**, **Modificar** abre el editor en la revisión siguiente, una copia de la última. Hasta que esa revisión salga, la página dice que es un borrador y qué revisión tiene el cliente o está vigente, y conserva el total de esta, por ejemplo **Revisión 1: 240,00 € IVA incluido** (sin las últimas palabras cuando no lleva IVA). El botón relleno es **Seguir editando**; al lado están **Enviar la revisión 2** en un presupuesto y **Confirmar la revisión 2** en un pedido. La lista muestra **Revisión 2 en borrador**.

**De qué tipo es.** Un pedido es un **Pedido de venta**, un **Pedido de devolución**, un **Pedido de proyecto** o un **Pedido de mostrador**; elíjalo en **Tipo de pedido** en el editor. Un pedido hecho a partir de un presupuesto, y todo pedido tomado antes de que existieran los tipos, es un pedido de venta. El tipo puede cambiar hasta que el pedido se confirma por primera vez; después queda fijado, también al modificar el pedido. Un **pedido de devolución** indica, en **Pedido devuelto**, un pedido confirmado o facturado del mismo cliente, y solo recoge líneas de ese pedido, no más de lo entregado y aún no recogido por otro pedido de devolución; un pedido de devolución anulado libera lo que tenía. Por ahora un pedido de devolución es un documento: lo confirma, lo imprime y lo anula, pero no se entrega mercancía con él y no se factura. Un **pedido de proyecto** indica uno de sus proyectos y solo se ofrece mientras el libro de proyectos está disponible (facturas sueltas activadas). Un **pedido de mostrador** se toma en el mostrador para más tarde. Todos los tipos comparten los números de pedido. La lista se filtra por tipo con el selector de encima, y el pedido y su título impreso nombran el tipo («Pedido de devolución» y su número).

**Gastos de entrega.** El transporte y el embalaje llegan al pedido como líneas propias, solos o a mano: véase [Gastos de entrega](#gastos-de-entrega).

**Su moneda.** Un pedido está en la moneda de su empresa: todos sus precios están en esa moneda, que se muestra en **Moneda** en el editor y en el pedido. Una vez confirmado el pedido, su moneda queda fijada, también al modificarlo. Una línea no tiene moneda propia. La lista muestra el importe de cada pedido en su propia moneda y solo suma importes de una misma moneda: pedidos confirmados en dos monedas dan dos totales, nunca uno.

**Cómo se paga.** Un cliente puede tener una forma de pago habitual: elíjala en **Forma de pago habitual** en el editor del cliente (se muestra mientras los pedidos de clientes están activados). Un pedido nuevo de ese cliente la muestra en **Forma de pago** y la toma, salvo que elija otra forma o **Ninguna**. El pedido conserva su forma cuando la del cliente cambia después, y una vez confirmado el pedido su forma queda fijada con él; una modificación la conserva. El pedido y su confirmación impresa indican **Forma de pago:** junto a las condiciones de pago. Una vez facturado el pedido, el pedido y la lista dicen si su factura está **Sin pagar**, **Pagada en parte** con lo que queda pendiente, o **Pagada**: se lee en la factura y sus pagos, así que un pago anulado la vuelve a abrir. Una factura que anuló muestra **Factura anulada** y no debe nada; el pedido sigue facturado. Un abono reduce lo pendiente, y una factura abonada por completo muestra **Abonada**. Antes de la factura no se muestra nada. La factura del pedido toma la forma de pago: imprime la misma indicación **Forma de pago:** junto a sus condiciones de pago, y su formato electrónico también la indica, con su cuenta solo para una transferencia. Una factura sin pedido, o emitida antes, no indica ninguna forma. La forma de pago es una información: no añade gastos ni inicia ningún pago.

**En una factura agrupada.** Si agrupa la factura de un pedido con otras en una sola (véase [Agrupar facturas](#agrupar-facturas-en-una)), el pedido dice en qué factura agrupada está, y un botón la abre. El pago se pide y se registra allí: **Registrar un pago** para ese pedido se rechaza y nombra la factura agrupada. El pedido la sigue: **Sin pagar**, luego **Pagada en parte** sin importe, porque un pago parcial no se reparte entre las facturas, y **Pagada** en cuanto la factura agrupada esté pagada. Lo mismo vale para una factura de anticipo del pedido. Si se anula la factura agrupada, el pedido vuelve a estar como antes.

**Pagado por adelantado.** Cuando llega dinero antes de la factura, abra el pedido confirmado y elija **Registrar un pago**: el cliente es el del pedido, la forma de pago la acordada en él y el importe lo que queda de su total; cambie lo que sea distinto. Los pagos de un pedido nunca superan su total. Como todo pago que registra para otra persona, espera su confirmación, y hasta entonces el pedido dice que el importe la espera. Un cliente sin cuenta no puede confirmarlo, lo hacen sus validadores: alguien que no sea usted, o usted como propietario si la regla de validación de los pagos dice **La propiedad puede validar lo propio**. Después el pedido dice cuánto se recibió por adelantado, y el dinero es un saldo a favor en la cuenta del cliente. Donde el país de su empresa factura los anticipos, el pago recibe su propia factura: vea más abajo **Una factura de anticipo por el dinero recibido**. En los demás, el formulario dice antes de registrarlo que el IVA de este dinero puede devengarse en cuanto se recibe y que la aplicación no emite ningún documento para ello en su país; el pago figura entonces en una lista junto a la declaración de IVA, consulte [Facturas que faltan en la declaración de IVA](#facturas-que-faltan-en-la-declaración-de-iva). Una empresa sin IVA no lee esa frase. Una vez facturado, el pedido propone **Asignar … a esta factura**, que abre el pago con las facturas abiertas del cliente; nada se asigna solo. Si cancela el pedido, el saldo sigue en la cuenta del cliente. Una vez facturado el pedido, un pago se registra en su factura, como en cualquier otra: ábrala y pulse **Pago recibido**; la misma forma de pago y lo que queda pendiente ya están rellenados, véase [Seguir una factura](#seguir-una-factura).

**Una factura de anticipo por el dinero recibido.** Hoy en Francia, el Reino Unido, Alemania, Austria y España, con **Facturas independientes** activado, un pago que registra en un pedido confirmado recibe una factura de anticipo por su importe exacto en cuanto se confirma, haya o no un presupuesto detrás del pedido. En España solo hay factura de anticipo por el dinero recibido en un pedido, una por cada pago, y ninguna que pida el dinero antes de que llegue; haga que su asesor fiscal revise la primera que emita. Si la abona, la declaración del IVA y los libros registro de facturas expedidas la descuentan en el mes en que usted devolvió el dinero. Antes de registrarlo, el formulario dice el importe y el IVA de esa factura. Si el dinero llegó antes del día de esa factura, el documento dice qué día. El pedido enumera sus facturas de anticipo en **Anticipos**, cada una con su importe, su IVA y cómo está pagada, y la factura final las descuenta todas. Si falta algo para la factura, por ejemplo una dirección, el pago se registra igualmente y queda como saldo a favor: el pedido dice qué falta, ofrece **Completar el cliente** o **Completar los datos de la empresa**, y después **Emitir la factura de anticipo**. Para pedir dinero que aún no ha llegado, elija **Pedir un anticipo**: vea [Un anticipo sobre un presupuesto](#un-anticipo-sobre-un-presupuesto). Mientras ese anticipo no está pagado, **Registrar un pago** registra el dinero en su factura. Un pago con fecha en un periodo contable cerrado no se registra; elija un día de uno abierto. Si un pago se retira, la factura de anticipo hecha a partir de él se abona; si la factura final ya la descontó, o se abonó una parte, lo que queda de ella vuelve a estar sin pagar. Si cancela el pedido, sus facturas de anticipo siguen vigentes: cuando devuelva el dinero, anúlelas con una factura rectificativa. En Alemania y Austria, la declaración del IVA recoge una factura de anticipo el día en que entró su dinero: nada mientras no está pagada, y una parte el día de esa parte. La factura final descuenta el anticipo en su propio período.

**Cuando el tipo de IVA cambia entretanto.** Lo que figura entonces en la factura final depende del país de su empresa, y en Austria la aplicación no la emite: véase [Un anticipo sobre un presupuesto](#un-anticipo-sobre-un-presupuesto). **Comprobar la factura** lo dice antes de que se emita nada.

**Un descuento en el pedido.** En **Descuento del pedido**, en el editor, indique un porcentaje de 0 a 100 para todo el pedido. Cada línea que vende algo de su catálogo cuesta entonces su precio de lista menos ese porcentaje, y muestra **Descuento del pedido** con el precio de lista y el porcentaje al lado. Sustituye lo acordado con el cliente y una promoción, también cuando son más bajos: junto a la línea sigue leyendo cuál **sería el precio negociado**. Los precios introducidos a mano se mantienen, igual que las líneas que no venden nada del catálogo, por ejemplo unos gastos de envío, y los artículos sin precio de lista. El descuento se resta siempre del precio de lista, así que cuenta una sola vez por muchas veces que guarde. Vacíe el campo y guarde, y las líneas vuelven a sus precios configurados. Una modificación conserva el descuento y los precios confirmados; si cambia ahí el descuento, sus líneas se calculan de nuevo. El mayor descuento permitido es el ajuste **Descuento máximo de un pedido**. Un presupuesto no tiene este descuento.

**Con quién hablar.** La ficha de un cliente lista, en **Contactos**, las personas que conoce en ese cliente (se muestra mientras los pedidos de clientes están activados). Quien gestiona los clientes añade una con **Nuevo contacto**: un nombre, un cargo, un correo, un teléfono y una nota, y puede hacer de una el **Contacto preferido**. **Retirar** mantiene un contacto en los pedidos que lo nombran pero ya no lo sugiere para nada nuevo, y **Recuperar** lo deshace; **Borrar** quita los datos de la persona del cliente, y un pedido que la nombraba conserva su propia copia. En el editor de pedidos, **Contacto** sugiere los contactos del cliente, el preferido primero, y luego, cuando el cliente está vinculado a otra empresa, las personas de la tarjeta publicada de esa empresa. Elija **Otra persona** para escribir a alguien, y **Guardar como contacto** para conservarlo como contacto del cliente. El pedido conserva una copia de la persona; una vez confirmado, esa copia queda fija, de modo que un contacto cambiado o borrado más tarde la deja como estaba. La página del pedido indica **Contacto:**, y compartir su confirmación propone primero el correo del contacto y, si no, el del cliente.

**Un cliente de una sola vez.** Con **Clientes ocasionales** activado (en los pedidos de cliente), un pedido nuevo ofrece el interruptor **Cliente ocasional** encima del cliente: sustituye la lista de clientes por la ficha de identidad del cliente, en el propio pedido, con los mismos campos y comprobaciones que el editor de un cliente. Basta un nombre o una empresa; un correo o un país que no encaja se indica bajo su campo, y nada se guarda mientras no encaje. El primer guardado del pedido crea el cliente, que la lista de clientes y los selectores dejan fuera después, mientras que el pedido, su impresión y su factura lo nombran. Crear uno requiere el derecho de gestionar los clientes. Un **Pedido de mostrador** se abre con esta ficha. Hasta la primera confirmación del pedido puede corregir aún el cliente en el editor del pedido; después sus datos quedan fijados con el pedido. Descartar el borrador elimina de nuevo el cliente, salvo que otra cosa ya lo nombre. En la página del pedido, **Cliente ocasional** lo indica, y quien gestiona los clientes puede elegir **Conservar como cliente** para listarlo como cualquier otro.

Un pedido no es una factura: no se debe, contabiliza ni paga nada por él, y no toma número de factura. Quien emite facturas toma y confirma pedidos; quien lee las finanzas los ve.

**A partir de un presupuesto.** Cuando el cliente aceptó un presupuesto, ábralo y elija **Crear el pedido**: el pedido se escribe como borrador para el mismo cliente, con las líneas aceptadas, la orden de compra del cliente como referencia y las notas del presupuesto. Revíselo y confírmelo como cualquier pedido. El pedido muestra **Del presupuesto** y el número del presupuesto, a un toque del presupuesto; el presupuesto ofrece entonces **Abrir el pedido** en lugar de **Facturar este presupuesto**, porque se factura desde su pedido, nunca al lado. Un presupuesto tiene como mucho un pedido: volver a pedirlo, o que lo pida una segunda persona, abre el mismo pedido. Si el pedido se anula, el presupuesto puede volver a facturarse directamente. Sin los pedidos de clientes, un presupuesto aceptado se factura como antes.

**Facturado.** Un pedido confirmado ofrece **Facturar este pedido**. Indique las fechas del servicio y de vencimiento y elija **Comprobar la factura**: la factura se calcula con sus propios ajustes fiscales y se compara con el total que el pedido fijó; si difiere (la fecha, los datos del cliente o los datos fiscales cambiaron), usted confirma que la ha revisado. **Emitir la factura** la emite una sola vez: volver a pedirlo, o que lo pida una segunda persona, da la misma factura, y una respuesta que no llegó se busca en el pedido antes de ofrecer cualquier otra cosa. La factura lleva la referencia del cliente y las **Condiciones de pago** que nombra el pedido; después el pedido queda facturado y abre su factura; ya no puede modificarse ni anularse. Un pedido con una modificación abierta se factura una vez confirmada o descartada la modificación. Cuando el pedido viene de un presupuesto, el presupuesto se factura con él, por la misma factura.

**Entregado.** Cuando las mercancías salen con entregas propias, un pedido confirmado muestra sus líneas de mercancía con lo que queda de cada una; **Entregar** saca del stock toda o parte de una línea, nunca más de lo que queda, y un pedido ya facturado puede seguir entregándose. Lo entregado cuenta en toda la cadena: lo que el presupuesto entregó antes del pedido, lo que el pedido entregó y lo que su factura entregó se cuentan una vez, así que nada sale dos veces y la factura no saca nada. Un presupuesto con pedido entrega a través de su pedido. Un pedido del que se entregó algo no se anula: factúrelo, y una factura rectificativa devuelve lo que se devuelve. En la lista, **Por entregar** muestra los pedidos con mercancías pendientes de entrega.

**Cómo se entrega la mercancía y adónde va.** Con las entregas de mercancía activadas, un presupuesto y un pedido dicen cómo se entrega la mercancía: tal como está, en el mostrador, recogida por el cliente o enviada a una dirección. Un documento nuevo toma lo que dice **Entrega de la mercancía en presupuestos y pedidos nuevos** en los ajustes; un pedido de mostrador se entrega en el mostrador. Para un envío elige una dirección del cliente: la suya o una guardada en su ficha. El documento conserva esa dirección tal como era al elegirla, aunque la ficha cambie después. Un pedido de mercancía por enviar solo se confirma con una dirección; la confirmación imprime ambas cosas, y un pedido hecho de un presupuesto toma las dos. La dirección de la factura sigue siendo la del cliente, vaya adonde vaya la mercancía.

**La condición de entrega.** Para una mercancía que se recoge o se entrega, un presupuesto y un pedido pueden decir hasta dónde la lleva usted: elija un código en **Condición de entrega** e indique el lugar en **Lugar de la condición de entrega**, por ejemplo DAP y Lyon. Debajo del campo, la aplicación dice en una línea quién lleva la mercancía y hasta dónde. Un pedido hecho a partir de un presupuesto toma la condición, y la factura hecha a partir de uno u otro la conserva. El presupuesto, la confirmación de pedido y la factura la imprimen en una línea, tal como usted la introdujo: «Condición de entrega: DAP Lyon». Una factura rectificativa y la factura electrónica no la nombran. La condición no decide ningún IVA. Cuando usted confirma el IVA de su país, solo propone **Quién envía la mercancía**: con EXW el cliente, con FCA, FAS o FOB un transportista contratado por el cliente. Con cualquier otra condición la envía su empresa, y usted elige si lo hace ella misma o con un transportista. Siempre puede elegir otro remitente. Deje **Ninguna** si no ha acordado ninguna condición: entonces no se imprime nada.

**Mercancía que va al extranjero: el aviso antes de guardar.** Mientras usted elige el cliente, la mercancía y la dirección, el formulario de un presupuesto o de un pedido dice si esa mercancía se puede facturar; también lo dicen la página del documento guardado y una factura sin mes. **Falta un dato para poder facturar esta mercancía** indica qué falta; **Esta mercancía todavía no se puede facturar** dice por qué. Un borrador se puede guardar siempre, pero el presupuesto no se envía, el pedido no se confirma y la factura no se emite hasta que esté resuelto. Si el formulario dice que no ha podido comprobar la mercancía, elija **Reintentar**: hasta entonces no conoce la respuesta.

**El cliente o la dirección no tiene país.** El país del cliente decide el IVA de la mercancía, por eso DesKilo no lo supone. Elija **Añadir el país** en el aviso: el país se guarda en la ficha del cliente o en la dirección de entrega. Para ello hace falta el derecho de gestionar clientes. Una persona que gestiona sus propios datos añade el país en su perfil.

**Mercancía para un cliente del país que va a otro país o sale de él.** Alguien tiene que decir que el IVA de su país es el correcto. Guarde el documento, elija **Confirmar el IVA nacional** en su página e indique quién envía la mercancía y por qué el IVA nacional es el correcto. Puede confirmarlo quien pueda emitir facturas; en caso de duda, consulte antes a su asesor fiscal. El nombre, el día y el motivo figuran después en el presupuesto, el pedido y la factura, para quienes emiten facturas o ven las finanzas. La copia impresa del cliente y la factura electrónica no los muestran. Si más adelante la mercancía sigue otro camino, se le pregunta de nuevo.

**Mercancía para un cliente en el extranjero.** Una empresa en Francia o en Alemania la factura sin IVA cuando se cumplen todas las condiciones; el aviso del formulario nombra cada una de las que faltan. [Mercancía para otro país, sin IVA](#mercancía-para-otro-país-sin-iva) explica las condiciones y lo que se sigue rechazando. Un cliente del país cuyo **Tratamiento del IVA** no es el de un cliente nacional se sigue rechazando: si se puso por error, corríjalo en la ficha del cliente.

**Una línea que va a otro lugar, el transportista y su número de seguimiento.** En un documento con envío, cada línea de mercancía puede nombrar otra dirección del cliente en **Dirección de entrega de esta línea**; una línea que no nombra ninguna va con el documento. Una entrega va a una sola dirección, así que la ventana de entrega agrupa las líneas por dirección y registra una entrega para cada una. Una entrega conserva la dirección a la que fue, aunque la ficha del cliente cambie después. Cuando la mercancía ha salido, **Transportista y número de seguimiento** en la entrega recoge el nombre del transportista y el número, que puede cambiar o vaciar más tarde; el historial del pedido lo muestra. El albarán imprime la dirección, el transportista y el número.

**Entregado por partes o entero.** La entrega parcial está permitida mientras no diga otra cosa. Impídala para toda la empresa en los ajustes, en **Entregar los pedidos por partes**, o elija **Entrega parcial** en un grupo de clientes, un cliente, un pedido o una de sus líneas: **Permitida**, **No permitida: entrega completa** o heredado. Vale lo más cercano: la línea antes que el pedido, el pedido antes que el cliente, el cliente antes que su grupo, el grupo antes que la empresa; una elección heredada dice de dónde viene, por ejemplo «Heredado: no permitida (grupo de clientes)». Cuando una línea no la permite, **Entregar** pone todo lo que queda de ella, bloquea la cantidad y dice por qué. Si solo es esa línea, puede dejarla para una entrega posterior; si es el propio pedido, todo lo pendiente sale junto, salvo las líneas que permiten partes. Lo que dicen el pedido y sus líneas queda fijado con la confirmación; lo que dicen el cliente, su grupo y la empresa se lee el día de la entrega. Los clientes y los grupos los ajusta quien gestiona los clientes de facturación.

**Lo que queda.** La lista dice **Entregado en parte** o **Entregado** junto a cada pedido, y el filtro **Entregado en parte** muestra solo los pedidos que salieron en parte. **Pendiente de entrega**, encima de la lista, la convierte en una fila por línea de la que queda algo, primero el día deseado más próximo; toque una fila para abrir su pedido. En la Demo, Atelier Lumi, un cliente de un grupo, pidió seis tazas y recibió cuatro: quedan dos.

**Cuando el resto ya no llega.** Un pedido confirmado y entregado en parte se puede cerrar: ábralo y elija **Cerrar el resto** en **Más**, con el motivo. El pedido dice entonces **Cerrado · 6 de 8 entregados**, sale de **Pendiente de entrega**, y su factura toma lo que se entregó. Antes de que confirme, la aplicación muestra el total del pedido, el actual y el de después del cierre. Los gastos de entrega conservan el importe acordado y se reparten de nuevo entre los bienes entregados. Un pedido que ya tiene factura conserva su resto. Si el cliente pagó por adelantado más de lo que cuestan los bienes entregados, la aplicación nombra la diferencia: devuélvala primero.

**La confirmación de pedido.** Un pedido confirmado tiene su documento: en **Confirmación de pedido**, elija **Ver** para mostrarlo, guardarlo o compartirlo, como con un presupuesto. Lleva el número del pedido, el día en que se tomó y el día deseado, la referencia propia de su cliente, el presupuesto del que viene, las líneas con su importe tal como se confirmaron, el IVA por tipo y las condiciones de pago que nombra el pedido. No es una factura y no lleva número de factura. Cuando la norma de carta está activada, la dirección de su cliente queda en la ventana del sobre. Cuando un precio es inferior al de lista, el precio de lista figura al lado, con el porcentaje descontado si lo hay. Si hay un descuento en el pedido, se imprime debajo de las fechas del pedido. La confirmación lleva también el código que su cliente da a un artículo: véase [Códigos de los clientes](#códigos-de-los-clientes).

<!-- anchor: user.money.goods-abroad -->
### Mercancía para otro país, sin IVA

**Público:** Administrador/a · Propietario

Usted vende mercancía a un cliente de otro país y quiere una factura sin IVA, con todo lo que pide la administración tributaria. Esto vale para empresas en Francia y en Alemania. El IVA es el impuesto sobre lo que usted vende; «sin IVA» quiere decir que usted no lo cobra, porque la mercancía paga el impuesto allí donde llega.

**Cuándo una venta va sin IVA**

- **A otro país de la Unión Europea.** La mercancía sale de su país hacia ese otro. El cliente es una empresa y tiene un número de IVA válido de un país de la Unión distinto del suyo, el de usted. El número de IVA es el que la administración da a una empresa para este impuesto; empieza por las letras de su país.
- **Fuera de la Unión Europea.** Usted envía la mercancía por sus medios o con un transportista que usted ha contratado.

DesKilo solo quita el IVA cuando están todos estos datos. No da nada por supuesto e indica lo que falta.

**Pasos**

1. Haga un presupuesto o un pedido para el cliente, con la mercancía y la dirección de entrega. Las direcciones necesitan un país y un código postal completo.
2. En **Quién envía la mercancía**, elija **La enviamos nosotros**, **Un transportista contratado por nosotros**, **Un transportista contratado por el cliente** o **La lleva el cliente**.
3. Haga lo que pide el aviso. **Comprobar el número de IVA** pregunta al servicio de comprobación de la Unión Europea.
4. Cuando el aviso diga **Esta mercancía se puede facturar** y que va sin IVA, envíe el presupuesto o confirme el pedido.
5. Haga la factura a partir del presupuesto o del pedido. El número de IVA se comprueba otra vez para el día de la factura. Si el servicio no responde, la factura espera: inténtelo más tarde.

**Ejemplo.** Su empresa está en Francia. Usted vende 100 tazas a 9,50 € a una empresa de Hamburgo, y un transportista que usted ha contratado las lleva allí. Con un 20 % de IVA la factura sería de 1.140,00 €. Sin IVA es de 950,00 €. La Demo muestra esta venta en Atelier du Marché.

**Conviene saber**

- **Lo que dice la factura.** No cobra IVA y dice por qué. En una venta dentro de la Unión lleva también su número de IVA y el del cliente. La venta entra en su declaración del IVA y en la lista de ventas a otros países de la Unión.
- **Varios números de IVA.** Un cliente registrado en varios países los tiene todos en su ficha, en **Números de IVA de otros países**. Un presupuesto o un pedido toma el número del país al que va la mercancía. **Número de IVA del cliente**, en el formulario, permite elegir otro.
- **Lo que se sigue rechazando.** La mercancía para un particular en otro país de la Unión; la que sale de la Unión y recoge el cliente o su transportista; un anticipo por mercancía que va al extranjero; los lugares con reglas de IVA propias, como algunas islas; la mercancía que va a un tercer país, que no es el del cliente; y una factura por esa mercancía hecha sin presupuesto ni pedido. Las empresas de otros países que no sean Francia y Alemania todavía no pueden facturar aquí mercancía a un cliente en el extranjero.
- **El informe francés de ventas.** Para un mes con una factura de mercancía vendida al extranjero, DesKilo todavía no puede escribir el archivo **E-reporting Francia (B2C, internacional, pagos)**; nombra esa factura. La factura es correcta y no hay que corregirla: declare ese mes con su contable.
- **Lo que puede hacer entonces.** Conserve el presupuesto o el pedido como borrador y haga la factura de la mercancía fuera de DesKilo, con su contable. Los servicios para el mismo cliente pueden ir en un documento propio. En lugar de un anticipo, facture la mercancía entera una vez entregada.
- **Usted sigue siendo responsable.** DesKilo comprueba los datos que conoce; no sustituye a un asesor. En caso de duda, decide su asesor fiscal. Pídale que vea también la exportación contable de estas ventas antes de confiar en ella.

**Véase también:** [Pedidos de clientes](#pedidos-de-clientes) · [Los documentos que prueban el transporte](#los-documentos-que-prueban-el-transporte)

<!-- anchor: user.money.goods-proofs -->
### Los documentos que prueban el transporte

**Público:** Administrador/a · Propietario

Usted ha facturado mercancía sin IVA y debe poder demostrar que salió de verdad. Sin esa prueba, la administración tributaria puede reclamarle el IVA más tarde. DesKilo le dice qué documentos faltan y anota lo que dice cada uno.

**Pasos**

1. Abra la factura. **Prueba del transporte** muestra cada país al que fue la mercancía, lo que falta y el día en que debe tenerlo.
2. Toque **Añadir un documento**. Elija el tipo e indique quién lo emitió, su número y su fecha.
3. Guarde el documento mismo con los papeles de su empresa: DesKilo solo conserva lo que dice.
4. **Facturas sin todos los documentos de transporte** enumera cada factura a la que aún le falta uno. **Lo que le espera** las cuenta y lleva hasta allí.

**Qué documentos**

- **Dentro de la Unión Europea:** dos documentos que coinciden y vienen de dos emisores independientes de usted, del cliente y entre sí, por ejemplo el documento de transporte y el pago del transporte. Si el cliente envía la mercancía o ha contratado al transportista, hace falta también su declaración escrita. Téngalos como muy tarde el día 10 del mes siguiente a la entrega.
- **Un vendedor en Alemania** puede usar en su lugar la confirmación de llegada del cliente: basta por sí sola.
- **Fuera de la Unión Europea:** el certificado electrónico de salida, que da la aduana cuando la mercancía sale de la Unión, u otro documento que su administración acepte.

**Ejemplo.** De las 100 tazas enviadas a Hamburgo está registrado el documento del transportista. Falta el segundo documento, así que la factura está en la lista. Cuando se registra el pago del transporte, desaparece de ella.

**Conviene saber**

- Un documento que falta no cambia la factura por sí solo. Lo que significa para su IVA lo decide usted con su asesor fiscal.
- Un documento registrado no se puede cambiar. Con **Retirar** lo retira indicando un motivo y añade el correcto; el retirado se puede seguir leyendo.
- Registra documentos quien puede emitir facturas; los lee quien ve las finanzas. Una factura anulada o abonada por completo no necesita ninguno.

**Véase también:** [Mercancía para otro país, sin IVA](#mercancía-para-otro-país-sin-iva) · [Lo que le espera](#lo-que-te-espera)

<!-- anchor: user.money.delivery-charges -->
### Gastos de entrega

**Público:** Administrador/a · Propietario

Usted quiere el transporte, el embalaje o la manipulación en sus presupuestos y pedidos, con el IVA correcto y sin pensar en ello cada vez. La función está desactivada hasta que active **Gastos de entrega** en **Funciones**; necesita los pedidos de clientes.

**Pasos**

1. Abra **Ajustes**, luego **Datos maestros**, luego [Gastos de entrega](https://fdittgen-png.github.io/deskilo/#/money/delivery-charges), y toque **Añadir un gasto de entrega**. Indique el **Código**, el **Nombre en el documento** y el **IVA**.
2. Active **Se añade solo** si cada presupuesto y cada pedido con entrega debe recibirlo, e introduzca el **Importe sin IVA**. En **Gratis desde este valor de mercancía sin IVA** indica cuándo deja de cobrarse.
3. En un presupuesto o un pedido, los gastos están bajo las líneas, en **Gastos de entrega**. El que se añade solo se calcula al guardar. **Añadir un gasto** añade uno a mano, con el importe que usted escriba.
4. Para prescindir de uno, quítelo allí: no vuelve a ese documento hasta que lo añada de nuevo. Para prescindir siempre de ellos, elija **No se cobran** en **Gastos de entrega** de un cliente o de un grupo de clientes. Un solo pedido o una sola línea se excluyen de la misma manera.

**Conviene saber**

- **IVA como la mercancía** significa que el gasto lleva el tipo de la mercancía a la que acompaña. Si esta tiene varios tipos, el gasto se reparte según su valor y ocupa una línea por tipo. Un gasto con **Un tipo propio** nunca se reparte.
- Para el IVA, un gasto de entrega forma parte de la mercancía a la que acompaña: se devenga el mismo día, y los informes lo cuentan con ella. Un gasto con un tipo propio tiene la opción **Tipo de gasto**. Elija **Un servicio propio** solo cuando la mercancía viaje por cuenta y riesgo del cliente y usted repercuta el transporte exactamente a su coste.
- Un gasto es una línea como las demás: se imprime, se confirma y se factura con el resto. Nunca se entrega, y ni una lista de precios ni un descuento lo cambia.
- Donde los gastos están detenidos, el documento dice por qué, y el que se añade a mano se rechaza al guardar. Para todo el negocio decide el ajuste **Cobrar la entrega**.
- Cuando cambia o desactiva un gasto que se añade solo, un borrador lo recoge la próxima vez que se guarda. El añadido a mano conserva su importe. Un pedido confirmado conserva los gastos con los que se confirmó hasta que lo modifique.

**Véase también:** [Presupuestos](#presupuestos) · [Pedidos de clientes](#pedidos-de-clientes)

<!-- anchor: user.money.customer-codes -->
### Códigos de los clientes

**Público:** Administrador/a · Propietario

Su cliente pide con los números que usa él mismo. Usted quiere encontrar su artículo por ese número, y que su cliente lo lea en lo que recibe.

**Pasos**

1. Active **Códigos de los clientes** en **Funciones**. La función necesita los clientes facturados y las existencias.
2. Abra un cliente en [Clientes facturados](https://fdittgen-png.github.io/deskilo/#/money/customers) y toque **Añadir un código** en **Códigos propios**. O abra un artículo en [Artículos](https://fdittgen-png.github.io/deskilo/#/stock/items): los mismos códigos figuran allí en **Códigos de los clientes**.
3. Elija el **Artículo** y el **Tipo de código**, introduzca el **Código** y, si está en una caja y no en la pieza, la **Unidad que lleva el código**. Active **Código preferido** en el que su cliente debe leer.
4. En un presupuesto o un pedido, elija el cliente y use **Escanee o escriba un código** encima de las líneas. El artículo pasa a una línea, y debajo del campo se lee de quién era el código. La lista de artículos también lo encuentra por el código del cliente.

**Conviene saber**

- Sus propios códigos y etiquetas van primero. Cuando un código corresponde a más de un artículo, usted elige cuál. Un artículo que ya está en una línea se le muestra, y no se cambia nada.
- El pedido, su confirmación y el albarán nombran el código preferido debajo de la línea, por ejemplo **Su artículo: LUMI-MUG**. Un código para la unidad de la línea va antes que uno sin unidad. Una línea sin código preferido no dice nada, y una factura nunca nombra ninguno.
- Un pedido confirmado conserva los códigos con los que se confirmó, también si los cambia después. Mientras la función está desactivada ningún documento nombra un código; los códigos se conservan.
- Quien puede ver los clientes facturados ve los códigos. Para añadirlos y cambiarlos hace falta también **Entrar y sacar mercancías del almacén**. Un código que ya no quiere no se borra: desactive **En uso**, y ya no encuentra nada.

**Véase también:** [Presupuestos](#presupuestos) · [Pedidos de clientes](#pedidos-de-clientes) · [Entregar mercancías aparte de la factura](#entregar-mercancías-aparte-de-la-factura)

<!-- anchor: user.money.orders.linked -->
### Pedidos con empresas vinculadas

**Público:** Administrador/a · Propietario

Su cliente o su proveedor también usa DesKilo, y su presupuesto o su pedido debe llegar allí sin escribirse por segunda vez.

Las dos empresas están vinculadas en ambos sentidos: una es el cliente, la otra el proveedor (vea [Trabajar con una empresa vinculada](#trabajar-con-una-empresa-vinculada)). Las dos han activado **Pedidos con empresas vinculadas** en [Funciones](https://fdittgen-png.github.io/deskilo/#/features). Para un presupuesto o un pedido de venta necesita el derecho **Emitir facturas y conciliar pagos**; para un pedido de compra, el derecho **Registrar facturas de proveedor**.

<!-- image: user-money-orders-linked -->

**Pasos**

1. Envíe el presupuesto, confirme el pedido de venta o envíe el pedido de compra como siempre. Su página tiene entonces una tarjeta con el nombre de la empresa vinculada.
2. Elija **Enviar a … en DesKilo**. Si el cliente o el proveedor está vinculado con varias empresas, hay un botón para cada una. La otra empresa lee las condiciones: el número, las líneas con sus cantidades y precios netos, y las fechas. No lee nada más del documento.
3. La tarjeta dice cómo está el documento: desde cuándo espera y en qué versión, que se ha aceptado, que se ha devuelto y por qué, o que el vínculo ha terminado.
4. Cuando el documento tenga una nueva versión, elija **Enviar la nueva versión**. Hasta entonces la otra empresa tiene la anterior.

**Conviene saber**

- **Cuando se acepta.** La otra empresa tiene entonces su propio pedido. De un presupuesto aceptado usted hace su pedido de venta con **Crear el pedido**, como siempre. Desde entonces la tarjeta dice si los dos documentos coinciden: vea [Cuando cambia un pedido compartido](#cuando-cambia-un-pedido-compartido).
- **Cuando se devuelve.** Cambie primero el presupuesto y envíe su nueva versión. Un pedido también puede volver a salir tal como está, con **Enviar de nuevo**.
- **Un artículo, varias tallas.** Cuando el proveedor tiene un código para cada talla y ninguno para el artículo, su pedido no indica ningún código. La línea le pide entonces que diga la talla en el texto; si usted es el proveedor, una línea cuyo artículo tiene varias tallas espera en su borrador hasta que haya elegido una.
- **Importes netos.** Todos los importes son netos; su propio IVA figura en su propio documento. Una línea cuyo total no sale de un precio en céntimos enteros no se puede enviar: la aplicación nombra la línea y no se envía nada.
- **Una empresa real y una empresa de prueba** no intercambian nada, en ningún sentido: ni presupuestos ni pedidos. La aplicación dice **Una empresa real y una empresa de prueba no intercambian pedidos.**
- **Cuando termina el vínculo,** los documentos de las dos empresas quedan como están. Lo que aún esperaba ya no se puede aceptar.

**Véase también:** [Enviado por empresas vinculadas](#enviado-por-empresas-vinculadas) · [Trabajar con una empresa vinculada](#trabajar-con-una-empresa-vinculada) · [Presupuestos](#presupuestos) · [Pedir a un proveedor en otro servidor](#pedir-a-un-proveedor-en-otro-servidor)

<!-- anchor: user.money.orders.received -->
### Enviado por empresas vinculadas

**Público:** Administrador/a · Propietario

Un proveedor vinculado le ha enviado un presupuesto o un pedido, o un cliente vinculado le ha hecho un pedido. Usted lo lee, contesta, y su propio pedido se crea a partir de él. Lo que una de ellas pide cambiar en un pedido que tienen las dos espera en el mismo sitio: vea [Cuando cambia un pedido compartido](#cuando-cambia-un-pedido-compartido).

<!-- image: user-money-orders-received -->

**Pasos**

1. Abra [Pedidos de compra](https://fdittgen-png.github.io/deskilo/#/money/purchase-orders) para lo que ha enviado un proveedor, o [Pedidos de clientes](https://fdittgen-png.github.io/deskilo/#/money/orders) para lo que ha enviado un cliente. Está encima de la lista, en **Enviado por empresas vinculadas**, con su total neto. Si pertenece a varias empresas, **Le espera** en Yo lo cuenta entre lo que hay por decidir en esta.
2. Púlselo para leer las líneas, el total neto y las fechas. Si se ha enviado más de una vez, **Versiones** dice qué cambió cada versión.
3. Elija **Aceptar**. Se crea su propio documento: de un presupuesto, su pedido de compra, que ya figura como **Enviado**; de un pedido de venta, el borrador de un pedido de compra; de un pedido de compra, el borrador de un pedido de venta.
4. O elija **Pedir un cambio** en un presupuesto, **Devolver** en un pedido, y escriba el motivo en **Qué debe cambiar**. La otra empresa lo lee y puede enviar una nueva versión.

**Conviene saber**

- **Quién puede contestar.** Quien puede escribir el pedido: con el derecho **Registrar facturas de proveedor**, a lo que envían los proveedores; con **Emitir facturas y conciliar pagos**, a lo que envían los clientes. Los demás no lo ven.
- **Añadir a mis artículos.** Una línea de un proveedor que todavía no es uno de sus artículos lo es con **Añadir a mis artículos**. El artículo no está a la venta: dele un precio de venta y active **Se puede vender** cuando quiera venderlo. Si el proveedor indica un código de artículo, el próximo pedido encuentra el artículo por sí solo. El botón está mientras **Existencias: artículos, ubicaciones, entregas, movimientos** esté activado, para quien también puede gestionar los servicios y las existencias, y no en la línea de un servicio.
- **Una nueva versión mientras lee.** La página la muestra y lo dice. Nada queda contestado hasta que conteste a esa versión.
- **En la demo,** con la mirada de **Propietario**, un presupuesto de Kessler Conseil enviado dos veces espera en los pedidos de compra del Atelier du Marché.

**Véase también:** [Pedidos con empresas vinculadas](#pedidos-con-empresas-vinculadas) · [Registrar una entrega](#registrar-una-entrega) · [Una factura de una empresa vinculada](#una-factura-de-una-empresa-vinculada)

<!-- anchor: user.money.orders.changes -->
### Cuando cambia un pedido compartido

**Público:** Administrador/a · Propietario

Una empresa vinculada y usted tienen cada una su propio documento del mismo pedido. Cuando una parte cambia o anula el suyo, se pregunta a la otra, y esta contesta.

**Pasos**

1. Abra [Pedidos de compra](https://fdittgen-png.github.io/deskilo/#/money/purchase-orders) o [Pedidos de clientes](https://fdittgen-png.github.io/deskilo/#/money/orders). Lo que espera su respuesta está encima de la lista, en **Enviado por empresas vinculadas**. Si pertenece a varias empresas, **Le espera** en Yo lo cuenta entre lo que hay por decidir en esta.
2. Púlselo. Se abre su pedido, y la tarjeta con el nombre de la empresa dice qué debe cambiar y por qué. En un pedido de compra la tarjeta está encima de las líneas.
3. Elija **Aceptar**. Un pedido de compra se cambia enseguida. Para un pedido de venta se crea un borrador cambiado; cuenta cuando alguien elige **Confirmar el pedido**.
4. O elija **Devolver** y escriba por qué en **Su motivo**. La otra empresa lo lee, y su pedido queda como está.

**Conviene saber**

- **Lo que dice la tarjeta.** Los dos documentos dicen lo mismo, una parte espera la respuesta de la otra, o los dos difieren y por qué.
- **Cuando cambia el suyo.** Confirme el pedido de venta cambiado como siempre: se pregunta al comprador. Para un pedido de compra enviado, vea [Pedir a un proveedor que cambie un pedido](#pedir-a-un-proveedor-que-cambie-un-pedido).
- **Anular y cerrar el resto.** Elija como siempre **Anular el pedido** en un pedido de compra, **Cancelar el pedido** en uno de venta, o **Cerrar el resto**. Se pide a la otra empresa que haga lo mismo, y lee el motivo que usted escribió. Si le piden anular, elija **Anular también mi pedido**. Solo es posible mientras nada haya llegado, se haya entregado o figure en una factura; si no, el pedido se queda.
- **En la demo,** con la mirada de **Propietario**, Kessler Conseil pide cambiar un pedido de compra del Atelier du Marché, el que termina en 0007: 16 cojines de meditación («Meditation cushion») en lugar de 20, y una semana más tarde.

**Véase también:** [Cuando los dos documentos difieren](#cuando-los-dos-documentos-difieren) · [Incorporar automáticamente lo que envía una empresa vinculada](#incorporar-automáticamente-lo-que-envía-una-empresa-vinculada) · [Enviado por empresas vinculadas](#enviado-por-empresas-vinculadas)

<!-- anchor: user.money.orders.shipment -->
### Cuando un proveedor vinculado envía

**Público:** Administrador/a · Propietario

Un proveedor vinculado indica qué día envía su pedido y qué ha enviado ya. Usted lee ambas cosas en su pedido de compra. Solo cuenta como recibido lo que usted mismo registra.

**Pasos**

1. Abra el pedido en [Pedidos de compra](https://fdittgen-png.github.io/deskilo/#/money/purchase-orders). Encima de las líneas figuran el día para el que quiere la mercancía y el día en que el proveedor indica que envía. Una línea que se envía otro día tiene su propia frase.
2. En **En camino** lee cada entrega: el día del envío, cuánto de qué línea, el transportista y el número de seguimiento. El símbolo junto al número lo copia.
3. Cuando la mercancía esté aquí, elija **Registrar una entrega**. El formulario empieza con las cantidades que están en camino. Compruébelas con lo que ha llegado y corrija lo que no coincida.

**Conviene saber**

- **Nada ocurre por sí solo.** Lo que indica el proveedor no cambia ni su pedido ni sus existencias.
- **Cuando todo ha llegado.** Las entregas siguen en el pedido, ahora en **Lo que se envió**.
- **Mercancía devuelta.** La entrega con la que llegó dice cuánto se devolvió.
- **Artículos que rechazó.** Lo que rechazó y el proveedor recogió cuenta una sola vez. Si lo envía de nuevo, vuelve a estar abierto en su pedido y, en cuanto sale, lo lee como en camino.
- **Cuando el proveedor es usted.** Abra el pedido en [Pedidos de clientes](https://fdittgen-png.github.io/deskilo/#/money/orders), elija **Fijar las fechas de envío** e introduzca cada entrega con **Entregar**. **Transportista y número de seguimiento**, en la entrega, recoge el número cuando lo tenga. El cliente vinculado lee las tres cosas, y los formularios lo dicen con su nombre.
- **En la demo,** con la mirada de **Propietario**, el pedido de compra cuyo número termina en 0009 tiene en camino tres de cinco rodillos de espuma («Foam roller»).

**Véase también:** [Registrar una entrega](#registrar-una-entrega) · [Entregar mercancías aparte de la factura](#entregar-mercancías-aparte-de-la-factura) · [Cuando cambia un pedido compartido](#cuando-cambia-un-pedido-compartido)

<!-- anchor: user.money.orders.wish -->
### Pedir a un proveedor que cambie un pedido

**Público:** Administrador/a · Propietario

Ha enviado un pedido a un proveedor vinculado y necesita más, menos u otra fecha. Su pedido queda como está hasta que el proveedor confirme el cambio.

**Pasos**

1. Abra el pedido en [Pedidos de compra](https://fdittgen-png.github.io/deskilo/#/money/purchase-orders) y elija **Pedir un cambio** en la tarjeta con el nombre del proveedor.
2. Cambie una **Cantidad** o la fecha en **Deseado para el**, saque una línea con **Quitar la línea** o añada una con **Añadir una línea**. No indica ningún precio: los precios vienen del proveedor.
3. Elija **Enviar a …**. La tarjeta dice entonces que su cambio espera la respuesta.

**Conviene saber**

- **Cuando se acepta.** El proveedor tiene un borrador cambiado de su pedido de venta. Cuando lo confirma tal como usted lo pidió, su pedido queda cambiado. Si confirma otra cosa, eso espera su respuesta.
- **Cuando se rechaza.** La tarjeta muestra el motivo del proveedor, y su pedido queda como está.
- **Lo que ya no es posible.** Una cantidad menor que lo que ha llegado o figura en una factura. Una línea de la que ha llegado algo se queda en el pedido.
- **Otro cambio.** Mientras uno espera, el formulario parte de él, y lo que envíe entonces ocupa su lugar.

**Véase también:** [Cuando cambia un pedido compartido](#cuando-cambia-un-pedido-compartido) · [Registrar una entrega](#registrar-una-entrega)

<!-- anchor: user.money.orders.differ -->
### Cuando los dos documentos difieren

**Público:** Administrador/a · Propietario

Se rechazó un cambio, o uno de los dos pedidos no pudo recibirlo. La tarjeta muestra entonces los dos documentos y dice qué lo impide, por ejemplo mercancía que ha llegado o una factura.

**Pasos**

1. Abra el pedido y compare **Mi documento** con el de la otra empresa.
2. Si el de ellos es correcto, elija **Tomar el suyo**. Un pedido de compra se cambia enseguida; para un pedido de venta se crea un borrador cambiado, que alguien confirma.
3. Si el de usted es correcto, elija **Enviar el mío**. Se pregunta a la otra empresa, y esta contesta.
4. Si uno de los dos está anulado, elija **Anular también mi pedido**, o **Pedir a … que también anule** cuando el anulado es el de usted.

**Conviene saber**

- **Si no hace nada,** los dos documentos quedan como están, y la tarjeta sigue diciendo que difieren.
- **Falta un botón.** Solo está mientras el paso es posible. Acuerde lo demás con la otra empresa.
- **En la demo,** con la mirada de **Propietario**, es el pedido de compra del Atelier du Marché que termina en 0008: 30 bandas de ejercicio («Exercise band»), pedidas a 6,50 y confirmadas por Kessler Conseil a 7,20. Cada parte lee el motivo que dio la otra.

**Véase también:** [Cuando cambia un pedido compartido](#cuando-cambia-un-pedido-compartido) · [Pedidos con empresas vinculadas](#pedidos-con-empresas-vinculadas)

<!-- anchor: user.money.orders.automatic -->
### Incorporar automáticamente lo que envía una empresa vinculada

**Público:** Administrador/a · Propietario

De todos modos acepta los pedidos y los cambios pequeños de una empresa vinculada. Un interruptor en el vínculo lo hace sin que nadie pulse un botón, hasta el límite que usted fija.

**Pasos**

1. Abra el cliente o el proveedor y elija **Gestionar** en **Empresa vinculada**.
2. Active **Incorporar automáticamente lo que … envía sobre pedidos**. Debajo figura desde cuándo está activado y por quién.
3. Elija **Fijar el límite** e indique hasta qué porcentaje, hasta qué importe, o ambos. Sin límite se le pregunta por cada cambio.
4. Desactívelo en el mismo sitio cuando quiera.

**Conviene saber**

- **Quién puede activarlo.** Está desactivado al principio. Para un cliente necesita el derecho **Emitir facturas y conciliar pagos**; para un proveedor, el derecho **Registrar facturas de proveedor**.
- **Qué se incorpora.** Un pedido que llega pasa a ser su borrador. El cambio de un proveedor dentro del límite entra en su pedido de compra; el de un cliente crea un borrador cambiado de su pedido de venta. Una anulación se sigue. La tarjeta dice entonces **Incorporado automáticamente**, y en un cambio, dentro de qué límite estaba.
- **Cómo se mide el límite.** Siempre con respecto al pedido tal como se envió por primera vez, hacia arriba y hacia abajo; así, muchos cambios pequeños no se suman sin que se vean. El porcentaje vale para el total y para la cantidad y el precio de cada línea. El importe vale para el total y, línea por línea, para lo que un precio nuevo y una cantidad nueva cuestan de más o de menos. Un precio más alto con una cantidad menor se ve, por tanto, aunque el total no cambie.
- **Lo que le espera a usted.** Un presupuesto, siempre; y nada se confirma automáticamente. Un cambio que supera el límite espera, y la tarjeta dice por qué. Otra moneda, otro artículo, otra variante o unidad, y una línea que se añade o se quita esperan siempre. Lo que no se puede incorporar también espera, por ejemplo un cambio de mercancía que figura en una factura, y espera todo en cuanto la persona que lo activó ya no está o ha perdido el derecho.
- **Activado antes de que existiera el límite.** El límite empieza entonces en 0 %, y se le pregunta por los cambios. Un aviso en el vínculo lo dice hasta que elija **Entendido** o fije un límite.
- **Cuándo termina.** Termina con el vínculo.

**Véase también:** [Trabajar con una empresa vinculada](#trabajar-con-una-empresa-vinculada) · [Cuando cambia un pedido compartido](#cuando-cambia-un-pedido-compartido)

<!-- anchor: user.money.lines.service -->
### Elegir una línea entre sus servicios

**Público:** Administrador/a · Propietario

En un presupuesto y en una factura sin mes, cada línea puede elegirse de su catálogo de servicios en lugar de escribirse desde cero. En la línea, abra **Servicio del catálogo** y elija uno. La línea se rellena con el nombre del servicio (cuando la descripción está vacía o aún lleva el nombre del servicio elegido antes), su precio como precio con IVA incluido, su tipo de IVA y lo que suministra, y recuerda de qué servicio procede. Elija **Ningún servicio (línea libre)** para escribir una línea con sus propias palabras: ambos tipos pueden mezclarse en un mismo documento.

**Conviene saber**

- El servicio trae la unidad para la que vale su precio: aquella en la que se vende o, si no, un día para un servicio de 8 horas y una hora para uno de 60 minutos. Un servicio de cualquier otra duración cuenta como una pieza, al precio del conjunto. Una unidad que elija después se queda. Si su empresa no ofrece la unidad, la línea cuenta piezas y lo dice.
- **Nuevo servicio**, al final de la lista, crea un servicio desde la línea, para quien puede gestionar los servicios. Vuelve a la línea con el servicio nuevo elegido, y lo que había escrito se queda.
- Todo lo que rellenó el servicio sigue siendo modificable en la línea. Lo que queda en la línea es lo que acordó con el cliente.
- Cambiar o retirar después el servicio del catálogo nunca modifica un presupuesto, un borrador ni una factura ya escritos. Un servicio retirado sigue mostrándose en la línea que lo tiene y ya no se ofrece para una línea nueva.
- Los artículos en existencias no son servicios: elíjalos con **Vendido de las existencias** en la línea.
- Un servicio que no es uno de sus servicios activos se rechaza al guardar el presupuesto o el borrador, y se nombra la línea.

<!-- anchor: user.money.goods-delivery -->
### Entregar mercancías aparte de la factura

**Público:** Administrador/a · Propietario

Factura mercancías ahora y las entrega más tarde, de una vez o por partes, o las entrega sobre un presupuesto aceptado antes de facturarlo.

Con **Entregas de mercancías** activadas (bajo el inventario), emitir una factura no saca nada del almacén: cada línea de mercancía conserva su cantidad **Por entregar**. La factura emitida y el presupuesto aceptado listan sus líneas de mercancía con lo que queda de cada una, y quien emite facturas pulsa **Entregar**, escribe lo que sale ahora en cada línea y confirma. Una línea no toma más de lo que queda; una cantidad de cero simplemente no se entrega. Las mercancías salen del almacén con la entrega, como antes las sacaba la factura, y las entregas se listan bajo las líneas. Las mercancías entregadas sobre un presupuesto cuentan cuando el presupuesto se convierte en su factura, que ya no saca nada. Abonar una línea solo devuelve lo entregado. Al anular la factura, usted dice para cada línea entregada si su mercancía ha vuelto: consulte [La mercancía de una factura anulada](#la-mercancía-de-una-factura-anulada).

Algunos clientes quieren un código propio en cada unidad que reciben. Eso se activa en el código del cliente para el artículo: en la página del artículo, en **Códigos de los clientes**, o en la ficha del cliente, en **Códigos propios**, abra el código, active **Código preferido** y después **Un código en cada unidad**. Al entregar, bajo una línea así aparecen entonces **Código de cada unidad** y cuántos hay ya, por ejemplo 2 de 3: escanee o escriba un código y pulse Intro, después el siguiente, o pegue una lista entera. Los códigos son la numeración del cliente y no se buscan entre los suyos; cada uno figura una sola vez en una entrega, y hacen falta tantos como unidades salen. Después, la línea de la lista de **Entregas** dice, por ejemplo, 3 códigos; ábralos para copiarlos juntos o elija **Imprimir etiquetas**: una etiqueta por unidad con el nombre del artículo y el código como código de barras, en los tamaños de etiqueta que ya usa, sin precio. Un código que no cabe en ningún código de barras se imprime como texto, y la ventana lo dice antes. En la demo, Atelier Lumi quiere un código en cada taza.

Cada entrega imprime su **Albarán**: el cliente en la ventanilla, el día en que salieron las mercancías, la factura o el presupuesto sobre el que se vendieron, cada línea con lo que tomó esta entrega y lo que queda de ella, y ningún precio. Bajo la línea figuran un lote con su día de caducidad y una pieza con su código; la lista de **Entregas** muestra lo mismo. En la demo, la empresa de referencia facturó veinte tazas y entregó doce: quedan ocho por entregar. El albarán de un pedido de cliente lleva también el código que su cliente da a un artículo: véase [Códigos de los clientes](#códigos-de-los-clientes).

<!-- anchor: user.money.engagements -->
### Servicios en curso

**Público:** Administrador/a · Propietario

Abra **Ventas y cobros** y luego **Servicios en curso**. Aquí sigue cada servicio que le han pedido, desde el pedido hasta el trabajo terminado.

Abra el seguimiento de una línea de un presupuesto aceptado con **Seguir este servicio** en el presupuesto, o elija **Nuevo servicio** para acordar uno directamente, antes de cualquier presupuesto o factura: el cliente, lo que se pide y cuánto. Un servicio está **Pedido**, luego **Iniciado**, luego **Terminado**; antes de que termine puede **Cancelar el servicio** indicando el motivo. Cada paso queda en su historial.

El presupuesto, la factura y los pagos quedan exactamente como están: el servicio muestra las facturas en las que se factura, lo pagado y cualquier corrección, pero seguir el trabajo no factura, no cobra y no cambia nada. Existe un solo servicio por línea pedida, llegue como llegue: desde el presupuesto o desde la factura que lo facturó.

Un servicio comprometido directamente se factura desde su página. **Facturarlo** abre una nueva factura con el cliente y la línea del servicio ya escritos: indique el precio, revísela y **Emitir la factura**; la línea emitida queda vinculada al servicio, que se abre de nuevo con la factura en **Facturado en**. Si lo facturó de otro modo, **Vincular una factura** lista las líneas de las facturas emitidas a ese cliente: elija la que lo facturó. Una línea ya vinculada a otro servicio, o la de otro cliente, se rechaza y no se vincula nada.

Si un paso se rechaza porque el servicio ha cambiado entretanto, se vuelve a leer y lo intenta de nuevo; si no llegó respuesta, se reenvía la misma solicitud y el servidor la atiende una sola vez.

<!-- anchor: user.money.from-file -->
### Importar datos de un archivo

**Público:** Propietario · Administrador/a con el permiso

Viene de otro programa y quiere tener aquí sus clientes, sus proveedores y sus mercancías sin escribirlos uno a uno.

<p><img src="images/user-money-from-file.es.b4b5360e5.jpg" width="280"></p>

**Pasos**

1. Abra **Datos maestros** y toque [Importar datos de un archivo](https://fdittgen-png.github.io/deskilo/#/settings/master-data/files).
2. En la tarjeta de lo que importa, toque **Obtener la plantilla**.
3. Escriba una línea por ficha y guarde la tabla como libro de Excel (.xlsx) o como CSV.
4. En la misma tarjeta, toque **Elegir un archivo** y tome su tabla.
5. Toque el botón que dice cuántas líneas se han leído, por ejemplo **Comprobar 8 líneas**.
6. Lea el resultado: lo que se puede importar, lo que ya existe y las líneas que se rechazan. Todavía no se ha escrito nada.
7. Toque el botón que dice cuántas fichas se importan, por ejemplo **Importar 6 clientes** o **Pasar 5 artículos a existencias**.

<p><img src="images/user-money-from-file-checked.es.b4b5360e5.jpg" width="280"></p>

<p><img src="images/user-money-from-file-checked--wide.es.b4b5360e5.jpg" width="560"></p>

**El orden.** La página muestra cuatro clases de datos en el orden en que se importan: **Clientes**, **Proveedores**, **Artículos**, **Existencias iniciales**. Los artículos van antes que las existencias, porque una línea de existencias nombra su artículo por su número en el sistema anterior.

**La plantilla.** Su primera fila nombra las columnas; déjela como está. Las dos filas siguientes empiezan por # y no se leen: los títulos en su idioma y un ejemplo. Escriba sus propias líneas debajo.

**Las líneas rechazadas.** Cada una dice por qué, por ejemplo porque falta un nombre o porque un número aparece dos veces. Las demás líneas se pueden importar sin ella. **Guardar las líneas rechazadas** le da una tabla solo con esas líneas, cada una con su fila en el archivo y el motivo. Corríjalas en esa tabla e impórtela como cualquier otra.

**Quién ya está aquí.** Una línea sobre alguien que su negocio conoce lo dice con las palabras de los formularios, con quién es y como qué: **Probablemente la misma persona o empresa**, **Podría ser la misma persona o empresa**, o solo el nombre en una línea pequeña. Tóquela para abrir el registro que ya existe y elija **Con una nota** para ver solo estas líneas. La nota no une ni rechaza nada: la línea se importa si usted no la quita del archivo. Consulte [Quién ya está aquí](#quién-ya-está-aquí).

**Artículos sin precio.** Una línea con el precio vacío se importa como artículo no destinado a la venta. El resultado dice cuántos hay y nombra los primeros. Escriba 0 para lo que es gratuito. Para vender más tarde un artículo así, ábralo, elija **Editar el artículo** y active **Vendo este artículo**: el formulario pide el precio.

**Números antiguos y nuevos.** Cuando se han importado clientes, proveedores o artículos, **Guardar los números antiguos y nuevos** le da una tabla con el número en el sistema anterior junto al número actual. En un artículo es el código de barras.

**Anular la importación de un archivo.** Abra el archivo en **Archivos importados hasta ahora** y elija **Más** → **Anular la importación de este archivo**. La aplicación pregunta **¿Anular la importación de este archivo?** y dice qué ocurre. Elija **Anular la importación** o **Dejarlo como está**. Los clientes y los proveedores quedan archivados, los artículos quedan desactivados y las cantidades vuelven a salir de las existencias con un movimiento propio. No se elimina nada, y el mismo archivo se puede importar de nuevo. Mientras una de las fichas esté en uso, por ejemplo un cliente que tiene una factura, la importación no se anula, y la página enumera lo que lo impide.

**Conviene saber**

- Ve las tarjetas de lo que también puede crear a mano: los clientes con **Gestionar clientes facturados**, los proveedores con **Registrar facturas de proveedor**, los artículos con **Entrar y sacar mercancías del almacén**, las existencias iniciales con este derecho y **Aprobar ajustes de existencias**.
- Los miembros, las reservas, las facturas y las listas de precios no se importan de un archivo, y las columnas son las de la plantilla.
- Un archivo suele tener como máximo 10.000 líneas; divida uno más largo. El contenido de las líneas suele quedarse 30 días en el servidor; después solo quedan el número en el sistema anterior, el resultado y la ficha. Quien tiene **Editar la configuración del espacio** cambia ambos en [Espacio](https://fdittgen-png.github.io/deskilo/#/workspace-settings?section=business): **Líneas de un archivo de otro sistema** y **Días que se guardan los valores de ese archivo**.
- Si se corta la conexión, no se pierde nada: **Continuar** sigue donde se detuvo, y nada se importa dos veces.

> **Consejo** En la Demo, **Tomar un ejemplo** en cada tarjeta trae una tabla ya rellenada.

**Véase también:** [Datos maestros](#datos-maestros) · [Existencias](#existencias)

<!-- anchor: user.money.stock -->
### Existencias

**Público:** Administrador/a · Propietario

Abra **Existencias** en el menú, justo debajo de **Compras y proveedores**. Todo lo relativo a artículos y existencias se alcanza allí, y solo allí se configura. Sus páginas de cada día están directamente bajo su nombre; **Informes** reúne el valor de las existencias y el informe de caducidad, y **Configuración** las ubicaciones, las unidades de manipulación, los grupos de artículos y los ajustes de existencias.

- **Existencias** muestra lo que hay por artículo, variante, lote y ubicación, con la cantidad exacta. La página tiene dos pestañas, **En existencias** y **Movimientos**. **Movimientos** es el registro de cada movimiento; abra uno para ver qué se movió, tal como se guardó y tal como se introdujo.
- **Traslados** muestra la mercancía que está en camino entre dos sedes; desde allí mueve mercancía, recibe lo que llegó y retira mercancía.
- **Artículos** es el registro de artículos: los ajustes de existencias de cada uno, sus variantes y sus artículos de proveedor.
- **Ubicaciones** reúne los sitios, zonas, estantes y cajones con sus direcciones.
- **Ajustes de existencias** guarda cada parámetro de existencias en una página: las funciones de existencias con sus interruptores y las reglas de existencias. Un ajuste de existencias que encuentre en otro lugar enlaza aquí. Cada regla la cambia quien tiene su propio derecho (la mayoría **Editar la configuración del espacio**, las reglas de recuento y caducidad **Entrar y sacar mercancías del almacén**); una regla que no puede cambiar muestra su valor y dice qué derecho la cambia.

**Cuando todavía no hay nada en existencias.** Sin una ubicación o sin un artículo, la página **Existencias** ofrece **Añadir su primera ubicación** y **Añadir su primer artículo**. Con ambos, dice *Todavía no hay nada en existencias.* y ofrece dos formas de empezar: **Introducir lo que hay en sus estanterías**, para la mercancía que ya tiene, y **Nuevo pedido de compra**, para pedirla a un proveedor. Cada botón aparece solo si su rol lo permite, y el pedido solo donde *Pedir a los proveedores* está activado. La pestaña **Movimientos**, vacía, dice *Aquí aparecerá cada entrega, traslado, venta y corrección de su mercancía.*

**Lo que hay en sus estanterías el primer día.** **Introducir lo que hay en sus estanterías** muestra cada artículo que nunca se ha movido, una línea por artículo. Introduzca la ubicación, cuánto hay y lo que costó una unidad sin IVA. Deje el coste vacío si nadie lo conoce: la mercancía está en existencias igualmente, y el valor de las existencias la nombra en *Coste desconocido*. Un artículo que se lleva por lotes, por fecha de caducidad o con una etiqueta en cada pieza lo pide en su línea, y cada variante tiene una línea propia. **Confirmar** registra lo que ha introducido; una línea que no se puede registrar se queda y dice por qué. Un artículo que añada más tarde ofrece **Existencias iniciales** en **Artículos** mientras nunca se haya movido.

<p><img src="images/user-stock-opening.es.b4cc9279a.jpg" width="280"></p>

Introducir las existencias iniciales requiere dos derechos, **Entrar y sacar mercancías del almacén** y **Aprobar ajustes de existencias**. Con solo el primero, el botón abre un nuevo recuento de stock, donde *Recuentos de stock* está activado: elija el artículo y la ubicación, escriba cuánto hay allí y regístrelo. Una vez aplicado el recuento, la mercancía está en existencias. Un recuento no pregunta lo que costó, y un artículo que se lleva por lotes o con variantes entra en cambio con una entrega.

**Mover mercancía.** En **Traslados**, **Mover mercancía** lleva un artículo de un lugar a otro. Dos lugares de una misma sede mueven la mercancía de inmediato; lugares de sedes distintas la cargan «en camino», y allí queda, visible en **Traslados**, hasta que la otra sede la reciba. **Recibir** en una carga toma todo o parte en un lugar de la sede de destino; lo que deje fuera sigue en camino. Una cantidad es exacta tal como la escribe, y una solicitud de más de lo disponible se rechaza entera: nada se mueve.

**Retirar mercancía.** Cuando la función *Retirar mercancía* está activada y su rol puede mover existencias, **Retirar mercancía** registra lo que el negocio consumió o perdió, y sale de las existencias de forma definitiva. Una pérdida dice por qué: elija su causa —caducada, dañada, estropeada, falta u otra— y añada una nota si lo desea; una pérdida sin causa no se registra. La causa y la nota se muestran con el movimiento.

Una venta que no puede confirmarse porque el almacén principal tiene menos de lo que pide indica lo que tiene el almacén y ofrece **Abrir las existencias** de ese artículo.

Una entrada aparece solo cuando su función está activada y su rol permite su página: quien solo puede mirar ve las páginas, no los ajustes. Compras conserva lo que se compra; Ventas, lo que se vende.

<!-- anchor: user.money.stock.places -->
### Ubicaciones y direcciones

**Público:** Administrador/a · Propietario

Quiere decir dónde se guarda cada cosa, para que la recepción, el recuento y la preparación sepan adónde ir.

Abra **Existencias → Configuración → Ubicaciones**. Una ubicación tiene un nivel: **Sede** (una sucursal o un depósito central), **Zona** (sala de ventas, trastienda, patio), **Pasillo**, **Módulo** y **Estante** o **Cajón**. Una ubicación va solo bajo el nivel inmediatamente superior: una zona bajo una sede, un pasillo bajo una zona, un módulo bajo un pasillo, un estante bajo un módulo. Un mostrador, una cocina, un vehículo, una máquina o una casilla se coloca donde sea. Un almacén creado antes de los niveles cuenta como sede.

Cada ubicación tiene una **dirección**, escrita con los códigos de sus superiores: `MAIN-SALES-A03-B02-S4` es la tienda principal, la sala de ventas, el pasillo 3, el módulo 2, el estante 4. El código de una ubicación solo debe diferir de sus vecinos bajo la misma superior, así que cada módulo puede tener su estante `S4`. Si cambia el nombre de una ubicación, las direcciones de debajo lo siguen. Escriba parte de una dirección, un nombre o un código de barras en la búsqueda para encontrar una ubicación. Una ubicación se lee por su dirección dondequiera que aparezca: en las existencias, los movimientos, el recorrido de un traslado y las ubicaciones que ofrece un movimiento. **Imprimir etiquetas** crea un PDF de las ubicaciones mostradas, una etiqueta cada una: la dirección en grande, el nombre debajo y un código de barras (el de la ubicación, si no su dirección) que un escaneo vuelve a encontrar.

**Dónde está** indica en qué parte del edificio está una ubicación: una planta, una sala o una mesa de su plano, por ejemplo el armario del estudio. Una ubicación que no está dentro de otra también puede estar en una sede entera. Una ubicación dentro de otra está donde esté esa, hasta que elija un lugar para ella. Si un lugar del plano tiene el mismo nombre, el formulario lo propone y basta un toque. La lista muestra dónde está cada ubicación. Esto no mueve mercancía ni da ningún derecho a nadie. A una empresa sin plano no se le pregunta.

**Conviene saber**
- Una sede indica si **recibe de proveedores**; desactivado, la mercancía llega solo por traslado desde otra sede.
- Una ubicación bajo una sede es **picking** (zona de venta) o **reserva** (excedente); es una indicación, nunca una cantidad.
- El carácter entre los niveles es el ajuste de la empresa **Separador en la dirección de una ubicación** (guion, punto, barra o dos puntos); solo cambia cómo se escribe la dirección. Se fija en **Ajustes de existencias**.

<!-- anchor: user.money.stock.reorder -->
### Reposición: lo que está bajo y lo que hay que pedir

**Público:** Administrador/a · Propietario

Quiere ver lo que está a punto de agotarse y pedirlo sin recorrer los estantes.

Cuando un artículo llega a su punto de reposición, quien puede gestionar las existencias o las compras recibe **un aviso** en la bandeja (en Dinero): el artículo, la sede, lo disponible y el punto. Se da una sola vez mientras el stock sigue bajo, y avisa cuando vuelve a superar el punto. Al tocarlo se abre esta página.

Abra **Existencias → Reposición** (la función *Puntos de reposición* debe estar activada). La página tiene dos listas.

- **Stock bajo** lista cada artículo o variante en su punto de reposición o por debajo, o que lo estará una vez contados sus pedidos, por sede. Debajo figuran tres cifras: lo **disponible**, lo **pedido** (enviado a un proveedor y aún sin entregar) y lo **comprometido** (por entregar en los pedidos de sus clientes). Lo que está en borradores de pedido se indica aparte. Cuando un artículo tiene punto de reposición en varias sedes, lo pedido y lo comprometido valen para todos los lugares juntos y la propuesta no los cuenta. Una línea de pedido en una unidad sin conversión a la del artículo no se cuenta, y la página lo dice. Se lee del libro de existencias, exacto, en la unidad del artículo; un artículo sin punto de reposición nunca aparece. Una ubicación en tránsito no cuenta como existencias disponibles.
- **Qué pedir** agrupa lo que está bajo por el proveedor cuyo artículo está marcado como **preferido**, en la unidad de compra de ese artículo, redondeado a unidades enteras. Un artículo sin artículo de proveedor preferido aparece en **Ningún proveedor elegido**: marque uno en los artículos de proveedor del artículo. Un artículo bajo que un pedido enviado ya cubre indica **En camino** en lugar del botón.

**Crear borrador de pedido** crea un borrador de pedido de compra a partir de un grupo. Toma el precio, la descripción, el mínimo y el múltiplo de pedido del artículo del proveedor, y espera la mercancía tras el plazo más largo. Una línea cuyo artículo no tiene precio en la moneda del pedido queda a 0: la página dice cuántas líneas necesitan un precio, y **Abrir el borrador de pedido** le lleva allí. Es solo un borrador: nada se pide ni se envía hasta que lo confirme en los pedidos de compra. Requiere el derecho de gestionar compras; pedir dos veces el mismo borrador lo crea una sola vez. Si el pedido es para el proyecto de un cliente, elíjalo en **Proyecto** en el borrador: el pedido y su factura aparecen entonces en [la página del proyecto](#llevar-un-proyecto-de-cliente).

**Cuando el resto de una entrega ya no llega.** Abra el pedido de compra del que llegó una parte y elija **Cerrar el resto**, con el motivo. El pedido dice entonces **Cerrado · 6 de 8 recibidos**, y las existencias ya no esperan los bienes que faltan. No se puede recibir nada más en él: lo que aún llegue se pide de nuevo.

Los **puntos de reposición** (bajo las dos listas) hacen que un artículo esté bajo. Cada uno muestra el artículo, la sede, el nivel y qué pedir entonces: una cantidad, *hasta* un nivel, o nada (solo avisa). Quien puede gestionar las existencias añade uno con **Añadir un punto de reposición** o abre uno para cambiarlo. El nivel y la cantidad son números exactos (la coma decimal vale); un nivel hasta el que pedir debe estar por encima del punto, un punto indica una cantidad o un nivel, no ambos, y un artículo tiene un punto por sede (y variante). El artículo, la variante y la sede de un punto no se cambian después: cree otro. Un punto desactivado se conserva y no avisa de nada.
<!-- anchor: user.money.stock.registry -->
### El registro de artículos

**Público:** Administrador/a · Propietario

Quiere una sola lista que diga, de cada artículo y variante, qué es, cuánto cuesta y se vende, dónde va y cuánto hay.

Abra **Existencias → Artículos**. Cada artículo muestra su nombre, su precio, lo que hay disponible y su ubicación habitual, y una insignia cuando al artículo le falta algo: *Existencias bajas* o *Sin precio*. En un teléfono cada artículo es una tarjeta; en una tableta en horizontal o un ordenador los artículos forman una tabla con las columnas **Nombre**, **Precio con IVA**, **IVA**, **En existencias**, **Ubicación habitual**, **Grupo** y **Estado**, ordenada con un clic en **Nombre**, **Precio con IVA** o **En existencias**. Un negocio que no cobra IVA ve **Precio** y ninguna columna **IVA**. Un solo clic en un artículo lo abre, para verlo y cambiarlo todo ([La página de un artículo](#la-página-de-un-artículo)); también puede actuar desde la lista ([Actuar sobre un artículo desde la lista](#actuar-sobre-un-artículo-desde-la-lista)).

- **Filtre** por una ubicación para ver lo que tiene allí y en las ubicaciones de debajo, o elija el chip *Sin ubicación habitual* para ver lo que no tiene ninguna. El chip aparece solo mientras tiene más de una ubicación, igual que el *Sin ubicación habitual* en gris de un artículo: no es una advertencia.
- **No se vende y gratuito.** Un artículo que usted no vende muestra **No se vende** en lugar de un precio. El chip *Gratuito* deja los artículos activos que vende a un precio de 0; *Todos los artículos* devuelve los demás.
- **Busque** por nombre, código de barras o dirección. Escribir o escanear un código de barras en la búsqueda y confirmar abre ese artículo.
- Las listas largas se cargan por páginas: elija *Mostrar más*.
- Mientras no hay ningún artículo, la página dice *Todavía no hay artículos. Añada lo que vende o mantiene en existencias.* y ofrece **Añadir un artículo**.
- El último coste conocido aparece en la página del artículo solo si su rol puede ver las finanzas o gestionar las compras; si no, dice *coste no mostrado*. Un coste que ninguna entrega ha dado aún sigue como *coste desconocido*, nunca cero.

<!-- anchor: user.money.stock.actions -->
### Actuar sobre un artículo desde la lista

**Público:** Administrador/a · Propietario

Quiere cambiar una cosa de un artículo —su precio, su ubicación, su grupo— sin abrir su página.

- **En un teléfono**, cada tarjeta termina con una fila de chips, cada uno un icono y una palabra: **Editar** (nombre, precio e IVA), **Ubicación**, **Grupo**, **Etiquetas**, **Variantes** y **Proveedores**. Deslice la fila de lado cuando no cabe. **Editar**, **Grupo** y **Variantes** abren [el formulario del artículo](#nuevo-artículo-y-editar-el-artículo) en ese lugar; toque la tarjeta para abrir la página.
- **En una tableta en horizontal o un ordenador**, marque la casilla al principio de una línea. La barra sobre la tabla nombra entonces el artículo y ofrece **Editar el artículo**, **Ubicación**, **Grupo**, **Etiquetas**, **Variantes**, **Artículos del proveedor** y **Abrir**. La casilla solo elige el artículo para la barra; un clic en cualquier otro punto de la línea abre el artículo junto a la lista. Las flechas recorren las líneas, Espacio marca una e Intro la abre; **Borrar la selección** quita la marca. Las mismas acciones están en el menú de cada línea: haga clic en sus tres puntos, o con el botón derecho en la línea.
- Sin nada marcado, la barra dice *Marque un artículo para actuar sobre él* y ofrece **Añadir un artículo**. La búsqueda, la ubicación y *Sin ubicación habitual* están a su izquierda.

**Conviene saber**

- Solo se ofrece lo que su rol permite: en un teléfono y en el menú de una línea las demás acciones no aparecen, así que quien solo puede ver las existencias no tiene ninguna; en la barra de un ordenador aparecen atenuadas. **Editar el artículo** requiere el derecho de gestionar servicios o el de gestionar las existencias; lo demás, el de gestionar las existencias.
- Tras guardar, la lista vuelve a leer el artículo: la línea sigue marcada y muestra sus nuevos valores.
- **Grupo** y **Etiquetas** aparecen donde el negocio usa grupos de artículos y etiquetas.

**Véase también:** [El registro de artículos](#el-registro-de-artículos) · [La página de un artículo](#la-página-de-un-artículo)

<!-- anchor: user.money.stock.item -->
### La página de un artículo

**Público:** Administrador/a · Propietario

Quiere todo lo de un artículo en un solo sitio, y cambiar cada parte donde la lee.

En un teléfono, toque la tarjeta de un artículo en **Existencias → Artículos**: se abre como una página propia. En una tableta en horizontal o un ordenador, haga clic en su línea o pulse Intro sobre ella: se abre junto a la lista, que conserva su búsqueda, sus filtros y la marca. La dirección nombra el artículo abierto: un enlace o una recarga abre el mismo, y volver atrás lo cierra. Cada parte de la página tiene su propia acción, nombrada por lo que cambia:

- **Resumen**: el precio, el IVA, la unidad, el código de barras y el último coste conocido. **Editar el artículo** abre [el formulario del mismo nombre](#nuevo-artículo-y-editar-el-artículo).
- **Una tarjeta para cada uso**: **Vendo este artículo**, **Compro este artículo**, **Lo tengo en existencias**, **Tiene lotes o fecha de caducidad** y **En cajas o paquetes**. Cada una muestra lo que está guardado: el precio y la unidad de venta, la unidad de compra, la ubicación habitual y el punto de reposición, cada paquete con su precio y su código. Un uso que el artículo no tiene dice **No**. Bajo un valor que propone el grupo figura **Del grupo Bebidas** o **Valor propio**. **Cambiar** abre [el formulario del artículo](#nuevo-artículo-y-editar-el-artículo) en ese punto.
- **Existencias**: lo que hay disponible y la ubicación habitual, del artículo o de cada variante, y **Dónde está**: las primeras ubicaciones que lo tienen (**Ver todas las ubicaciones** las muestra todas). **Cambiar la ubicación habitual** dice dónde va el artículo: su pasillo, estante o cajón. Es una indicación para colocar, contar y preparar: el stock puede estar en otro sitio, y cambiarla no mueve nada. Para un artículo se abre el formulario; para una sola talla, una ficha pequeña.
- **Grupo y etiquetas**, donde el negocio los usa: el grupo del artículo. **Cambiar de grupo** abre el formulario en ese punto; **Etiqueta y valores del grupo** muestra qué más da el grupo y desde cuándo, como la etiqueta y su formato; **Editar etiquetas** vincula o retira sus etiquetas.
- **En tallas o colores**: las tallas y los colores a la venta, con sus propios precios. **Cambiar** abre el formulario en ese lugar y añade más. Lea [Muchas tallas y colores a la vez](#muchas-tallas-y-colores-a-la-vez).
- **Se compone de**, donde el negocio lo usa: los componentes de un plato o de un lote, y cuántos se pueden hacer todavía. **Cambiar** abre el formulario en ese punto, y **Editar los componentes** bajo una talla cambia los de esa talla. Lea [De qué se compone un artículo](#de-qué-se-compone-un-artículo).
- **Artículos del proveedor**: los artículos de proveedores que designan este artículo. **Editar artículos del proveedor** asocia otro. Un artículo sin unidad propia sigue la unidad en la que el grupo de su artículo lo compra; la primera opción de la lista, **Del grupo del artículo**, vuelve al grupo. **Qué pedir** y el pedido borrador que se hace con la lista compran en esa unidad, en unidades enteras. El precio está en la moneda de los pedidos a ese proveedor, si no en la de su empresa; **Otra moneda** la cambia. La lista dice lo que cobra cada proveedor, por ejemplo **Atelier Plume · AP-204 · 215,00 € por pieza · 5 días**. **Dejar de usar este artículo** vale de inmediato, y **Deshacer** lo revierte: un artículo así figura en **Ya no se usan**, no propone precio ni pedido, y **Volver a usar este artículo** lo recupera.

**Conviene saber**

- **Editar el artículo** necesita el derecho de gestionar los servicios o el de gestionar las existencias; cualquier otra acción, el de gestionar las existencias. Quien solo puede ver las existencias lee el resumen, las existencias y las variantes, sin ninguna acción.
- **Unidad de venta** y **Unidad de compra**, en el formulario del artículo, son las unidades en las que empieza una línea. Mientras el artículo no tenga una propia, cuenta siempre la de su grupo, y debajo pone **Del grupo Bebidas**. Si elige otra, pone **Valor propio**; **Usar el valor del grupo** la devuelve. La unidad de stock queda fija cuando el stock ya se ha movido en ella.
- Las insignias de arriba dicen lo que aún le falta al artículo.
- Tras guardar, la página muestra el nuevo valor enseguida, y la lista también.

**Véase también:** [El registro de artículos](#el-registro-de-artículos) · [Grupos de artículos](#grupos-de-artículos)

<!-- anchor: user.money.stock.composition -->
### De qué se compone un artículo

**Público:** Administrador/a · Propietario

Vende algo que usted mismo prepara, un plato o un lote de regalo, y quiere saber cuántos puede hacer todavía con lo que hay en existencias.

Abra el artículo en **Stock → Artículos** (requiere la función *De qué se compone un artículo*). La tarjeta **Se compone de** enumera sus componentes.

1. Elija **Cambiar** en esa tarjeta. El formulario del artículo se abre en ese lugar. Elija el primer **Componente**. Indique la **Cantidad** que entra en una unidad del artículo, su **Unidad** y la **Merma (%)**.
2. **Añadir un componente** añade el siguiente, **Quitar este componente** retira uno.
3. Guarde. La tarjeta muestra los componentes y, por ejemplo, **Alcanza para 14**.

- **Cantidad y unidad.** Puede usar cualquier unidad desde la que se convierta el componente, por ejemplo gramos de una harina que se guarda en kilos.
- **La merma** es lo que se pierde por el camino. Se suma a la cantidad: 0,25 kg con un 2 % de merma necesitan 0,255 kg.
- **Alcanza para** se calcula con lo que hay en sus propias ubicaciones, merma incluida. Decide el componente que se acaba primero. Solo lee este número quien puede ver el stock. Cuando una unidad ya no se puede convertir, la tarjeta lo dice en lugar de mostrar un número.
- **Variantes.** Una variante sin componentes propios se hace **Como en todo el artículo**. **Editar los componentes** bajo la variante le da los suyos.
- **Artículos hechos de artículos.** Un componente puede estar compuesto a su vez: los artículos se pueden anidar hasta cinco niveles, y cada componente está una sola vez en una lista.
- **Sin existencias propias.** Un artículo compuesto no se guarda en existencias. Mientras las haya, el formulario rechaza los componentes y dice cuántas son: agótelas o retírelas primero. Cuando se quita el último componente, vuelve a ser un artículo corriente.

**Conviene saber**

- Al vender un artículo así, sus componentes salen de las existencias: en la caja, en una factura, con una entrega o al confirmar un cargo. Valen los componentes del día de la venta. Lo que caduca antes sale antes.
- Si falta un componente, no se vende ni se retira nada. El mensaje dice qué componente falta.
- Una devolución repone lo que salió con la venta, aunque usted haya cambiado los componentes después.
- El artículo en sí nunca se recibe, se cuenta ni se traslada. Hágalo con sus componentes.
- Los componentes guardados nunca se sobrescriben: cada vez que guarda se crea una lista nueva, que rige desde su día.
- Cambiar los componentes requiere el derecho de gestionar los servicios o el de gestionar el stock. Quien solo puede ver el stock lee la tarjeta, sin el botón.
- Si otra persona ha guardado los componentes mientras tanto, lo que usted ha escrito sigue en el formulario. **Volver a leer los componentes** muestra los suyos.

**Véase también:** [La página de un artículo](#la-página-de-un-artículo) · [El registro de artículos](#el-registro-de-artículos)

<!-- anchor: user.money.stock.item-form -->
### Nuevo artículo y Editar el artículo

**Público:** Administrador/a · Propietario

Quiere decir qué es un artículo, cuánto cuesta y si lo vende, lo compra o ambas cosas.

<p><img src="images/user-stock-item-form.es.b976ef10c.jpg" width="560"></p>

**Nuevo artículo** y **Editar el artículo** son un mismo formulario. Pide el nombre, si usted vende y compra el artículo, el **Precio con IVA** con el **Tipo de IVA** al lado, la unidad en que se **cuenta** el artículo, su código de barras y su ubicación habitual. Debajo del precio figura lo que queda antes del IVA, calculado mientras escribe; una empresa que no cobra IVA ve un precio y ningún tipo. Un artículo nuevo empieza con el tipo del último artículo creado y, si solo hay una ubicación, con esa.

**Para qué es el artículo.** Dos interruptores lo dicen; en un artículo nuevo, ambos están activados.

- **Vendo este artículo** lo ofrece en una factura, un presupuesto y un pedido de cliente, y en la caja. Desactívelo para lo que usted mismo consume: el formulario no pide entonces ningún precio y la lista dice **No se vende**. Un precio anterior se conserva y vuelve a aparecer cuando lo activa.
- **Compro este artículo** lo ofrece en un pedido de compra y en una factura de proveedor.
- Una línea que ya tiene el artículo lo conserva y dice **Ya no se vende** o **Ya no se compra**. Nada de lo que ha escrito cambia.

**¿Qué hace usted con él?** Debajo de estos campos, cada uso del artículo tiene un interruptor. El uso que usted activa abre sus campos en el mismo formulario.

- **Lo tengo en existencias**: su lugar fijo, y cuándo se vuelve a pedir.
- **Tiene lotes o fecha de caducidad**: por lote o por fecha, y la duración.
- **En cajas o paquetes**: cada paquete con su cantidad, su precio y su código.
- **En tallas o colores**: una línea para cada talla o color, todas a la vez. Lea [Muchas tallas y colores a la vez](#muchas-tallas-y-colores-a-la-vez).
- **Hecho de otros artículos**: qué lleva y cuánto.

**El ejemplo.** Debajo de los usos está **Ejemplo**: lo que comprar y vender este artículo hace con las existencias y con el dinero, calculado con lo que hay en el formulario en ese momento. Con una unidad de compra llegan dos; sin ella llegan diez en la unidad en que se cuenta. Después se vende una pieza y uno de cada paquete, tres paquetes como máximo. Cada línea dice lo que queda en existencias y lo que paga el cliente. Un artículo en tallas muestra el ejemplo de una sola talla. En un artículo hecho de otros, el bloque enumera lo que sale de las existencias cuando se vende uno. El ejemplo no guarda nada ni mueve nada: eso solo lo hace **Guardar**. Se calcula de nuevo medio segundo después de su último cambio.

- **Ganado antes del IVA** es lo que paga el cliente sin IVA, menos lo que paga usted. Solo aparece cuando se conoce el precio de compra, y solo para las personas que pueden ver las finanzas. Una empresa que no cobra IVA lee **Ganado**.
- **Un paquete cuesta más que sus piezas una por una**: revise el precio del paquete.
- **Pierde dinero con él**: el precio antes del IVA está por debajo del precio de compra. También esto aparece solo para las personas que pueden ver las finanzas.
- **No es un número entero**: el paquete contiene una parte de la unidad en que cuenta, por ejemplo un tercio de rollo, y las existencias pueden mostrar muchos decimales.
- **Hoy está en oferta**: el ejemplo usa el precio de la oferta.

Ninguno de estos avisos le detiene: puede guardar el artículo de todos modos. Si el ejemplo no se puede calcular, toque **Reintentar**. Si un campo no se puede leer, el bloque lo nombra.

La caja solo vende piezas sueltas. Un paquete se vende en una factura y, si su empresa tiene caja, la línea del paquete lo dice.

**El grupo.** Elija el **Grupo** del artículo y lo que dice el grupo pasa a los campos: cómo se distingue la mercancía, la duración, la unidad, el tipo de IVA, la unidad de venta y, en un artículo nuevo, su ubicación habitual. Si el grupo no dice nada, cuenta el grupo superior. Debajo de ese campo pone **Del grupo Bebidas**. Si cambia el valor, pone **Valor propio**; **Usar el valor del grupo** lo devuelve. Lo que escribió antes de elegir el grupo se conserva. Lo que el grupo aporta sin un campo en este formulario aparece debajo de él.

**Guardar** lo guarda todo. Un artículo nuevo con más usos sale a la venta al final. Si se rechaza una parte, el formulario la nombra y dice qué está ya guardado; **Guardar** sigue desde ahí. Si usted cierra el formulario antes, el artículo queda en la lista, sin estar a la venta. Un uso desactivado dice qué se quita al guardar.

**El precio.** Un artículo que usted vende necesita uno. Si lo deja vacío, el formulario pregunta: *¿Cuánto cuesta? Introduzca 0 si es gratuito.* Con 0, el artículo es gratuito: la lista, la página del artículo, la caja y su página pública dicen **Gratuito**. Una factura, un presupuesto y un recibo muestran el importe.

**Un precio que calcula el formulario.** Cuando el grupo del artículo tiene un margen, el formulario pregunta **¿Cuánto paga por una unidad?** y rellena el precio: lo que usted paga, más el margen, redondeado hacia arriba como dice el grupo. 4,00 € con un margen del 50 % dan 6,00 €. La línea debajo del precio dice de dónde sale. Si su empresa cobra IVA, escriba lo que paga sin IVA: el formulario añade el IVA, 7,20 € con el 20 %, porque su precio lo incluye. Si no lo cobra, escriba lo que paga con IVA, porque no recupera nada de él. Lo que escribe aquí solo sirve para calcular el precio y no se guarda. En un artículo que ya tiene, el formulario toma el precio de su proveedor cuando conoce exactamente uno; si no, se lo pregunta. Un precio que usted escribió se queda, cambie lo que cambie después; **Usar la propuesta: 6,00 €** pone el otro en su lugar. Todo esto solo lo ve con el derecho a gestionar los servicios y el derecho a ver las finanzas.

**Cuándo se vuelve a pedir.** Debajo de **Lo tengo en existencias** está el **Punto de reposición**: cuando quedan esos o menos, el artículo está en la página **Reposición**. **Cantidad (vacío: solo avisar)** dice cuántos se piden entonces. Las dos cosas valen para una sede. Si su empresa tiene una sola, los campos están ahí enseguida; si tiene varias, elija primero la **Sede**, ninguna está elegida por usted. Un artículo nuevo toma los dos números de su grupo, y usted puede escribir los suyos. Un artículo que ya tiene muestra lo guardado para cada sede. Si esta parte no se puede guardar, el artículo se guarda igualmente: el formulario lo dice, y **Guardar** envía solo lo que falta. Usted ve estos campos si su empresa usa puntos de reposición y tiene el derecho a gestionar las existencias.

**Lo que ya no cambia.** Una vez que el stock se ha movido, ya no puede cambiar la unidad en que se cuenta el artículo ni su seguimiento. El formulario dice desde cuándo.

**Un código que ya se usa.** Si otro artículo ya tiene el código, el formulario nombra ese artículo. **Abrirlo** lo muestra encima de su formulario, que conserva lo que ha escrito.

**Desde un pedido de compra.** La lista **Artículo del catálogo** de una línea termina con **Nuevo artículo**, que abre este formulario, y **Nuevo servicio**, para lo que no guarda en existencias. Su rol decide cuáles ve. Lo que crea queda enseguida en la línea. Si falta un artículo en la lista, su interruptor **Compro este artículo** está desactivado: el pedido dice debajo de sus líneas cuántos artículos no se compran, y **Artículos** le lleva a ellos.

- **Más** muestra la **Descripción** y la **Unidad de venta**, que sigue a la unidad hasta que usted elija otra. En un artículo existente, **Categoría, promoción y página pública** abre el resto encima del formulario: lo que ha escrito se queda y se guarda con el formulario.
- **Si solo se guardó una parte**, el formulario sigue abierto e indica qué está guardado, qué no y por qué. Guarde de nuevo: solo se envía el resto.
- **Si otra persona cambió mientras tanto la unidad, el código de barras o un interruptor**, el formulario indica lo que está guardado ahora. Un campo que usted no ha tocado toma el valor nuevo. Compruebe los campos y guarde de nuevo.
- **Si otra persona cambió mientras tanto el nombre, el precio, el tipo de IVA o la descripción**, no se sobrescribe nada. El formulario sigue abierto e indica debajo del campo lo que está guardado ahora y lo que usted vio. **Tomar 4,80 €** pone el valor guardado en el campo, y usted guarda como siempre. **Conservar lo mío** guarda lo que ha escrito; el formulario se guarda solo en cuanto no queda abierta ninguna pregunta de este tipo. Hasta entonces no se guarda nada más del formulario; solo un artículo que retira de la venta queda retirado enseguida.
- **Si no se pueden leer los tipos de IVA o las ubicaciones**, el formulario lo dice y ofrece **Reintentar**.
- **Quién puede cambiar qué.** El nombre, el precio, el tipo y la descripción requieren el derecho a gestionar los servicios; lo demás, el derecho a gestionar las existencias. Lo que usted no puede cambiar aparece en gris, con el derecho que hace falta.

**Véase también:** [La página de un artículo](#la-página-de-un-artículo) · [El registro de artículos](#el-registro-de-artículos)

<!-- anchor: user.money.stock.sizes -->
### Muchas tallas y colores a la vez

**Público:** Administrador/a · Propietario

Usted vende una camisa en 4 colores, 5 tallas y 2 tejidos. Son 40 variantes, y las crea junto con el artículo en un solo formulario.

<p><img src="images/user-stock-sizes.es.b976ef10c.jpg" width="560"></p>

**Pasos**

1. Abra **Existencias → Artículos** y elija **Añadir un artículo** y, si aparece una lista, **Crear un artículo nuevo**. Escriba el nombre y el precio que cuesta la mayoría de las camisas.
2. Active **En tallas o colores**.
3. Si todavía faltan el color, la talla o el tejido, elija **Gestionar las dimensiones** y después **Añadir una dimensión**. Escriba su nombre, por ejemplo Color, y cada color con **Añadir un valor**. Guarde y haga lo mismo con la talla y el tejido. Solo lo hace una vez: todos los demás artículos los ofrecen.
4. Toque los 4 colores, las 5 tallas y los 2 tejidos. Debajo aparece una línea para cada combinación y, encima de las líneas, *Marcadas: 40 de 40*. Si una combinación no existe, quítele la marca.
5. Si algunas cuestan más, escriba su propio precio. Un campo vacío muestra en gris el precio del artículo, y ese es el que cuenta. **Rellenar el precio hacia abajo** escribe el primer precio propio en las líneas vacías de debajo.
6. Escriba un código de barras en la primera línea, por ejemplo CAMISA-001, y elija **Numerar los códigos de barras**. Las líneas de debajo reciben CAMISA-002, CAMISA-003, etcétera.
7. Guarde. El artículo está en la lista, y cada una de sus 40 variantes tiene sus propias existencias.

**Conviene saber**

- **Desde una hoja de cálculo.** Si ya tiene los precios o los códigos de barras en una hoja de cálculo, copie allí la columna y elija **Pegar precios** o **Pegar códigos de barras**. Dos columnas juntas se leen como precio y código de barras. El formulario dice cuántas líneas se han rellenado.
- **No se elimina nada.** Si quita la marca a una variante guardada, se desactiva al guardar. Sus existencias y sus documentos se conservan, y la marca la recupera. Más tarde añade una talla nueva en la página del artículo con **Cambiar**; las demás líneas quedan como están.
- **Si algo se rechaza**, por ejemplo un código de barras que ya tiene otro artículo, el formulario sigue abierto y lo dice en la línea. Lo que usted ha escrito se conserva. Cambie la línea y guarde de nuevo.
- Un artículo tiene 500 combinaciones como máximo. Si son más, cree dos artículos, por ejemplo uno por tejido.

**Véase también:** [Nuevo artículo y Editar el artículo](#nuevo-artículo-y-editar-el-artículo) · [La página de un artículo](#la-página-de-un-artículo)

<!-- anchor: user.money.stock.groups -->
### Grupos de artículos

**Público:** Administrador/a · Propietario

Quiere decir una vez lo que una familia de artículos tiene en común — cuánto dura, cómo se sigue, cada cuánto se cuenta — y que cada artículo lo siga.

Abra **Stock → Configuración → Grupos de artículos** (requiere la función *Grupos de artículos* bajo la gestión del stock). Un grupo tiene un nombre, está arriba o dentro de otro grupo (un solo nivel de subgrupos) y lleva los ajustes que elija: **seguimiento**, **vida útil**, **modo de etiqueta**, **unidad de inventario**, **contar cada n días**, **edad mínima** y **se vende al peso**. Un ajuste que deja *Sin definir* no se decide en este nivel.

- **Un artículo sigue a su grupo mientras no tenga un valor propio.** Rige el valor del propio artículo si lo tiene, si no el de su subgrupo, si no el de su grupo. Abra un artículo en **Stock → Artículos** y elija **Cambiar de grupo** para moverlo a otro grupo; bajo cada campo del formulario figura *Del grupo Bebidas* o *Valor propio*, y **Usar el valor del grupo** devuelve un valor propio. **Etiqueta y valores del grupo**, en la misma página, muestra aquello para lo que el formulario no tiene campo, y desde cuándo el grupo da un valor (*Del grupo Bebidas desde el 3 dic.*).
- **Cada cambio se previsualiza.** Al guardar un grupo se muestra primero lo que el cambio alcanza: *se aplica a 1, 1 conservan su propio valor, 0 no se pueden alcanzar*. No se aplica nada hasta guardar por segunda vez; cualquier edición intermedia pide una nueva vista previa. Un artículo que el cambio no puede alcanzar (por ejemplo una unidad en un artículo que ya tiene movimientos) se lista, y el cambio del grupo se guarda para los demás.
- **Propuestas y precios.** Un grupo puede proponer a un artículo nuevo una **unidad de compra por defecto** con su factor (un número o una fracción como 1/3), un **punto y una cantidad de pedido** y una **zona de almacén**: se copian en un artículo nuevo como punto de partida y no alcanzan a ningún artículo existente. El **tipo de IVA**, la **clase de operación**, el **redondeo del precio** y el **margen objetivo sobre el coste** solo los muestra y fija quien puede gestionar servicios y ver las finanzas; para los demás ni se muestran ni los cambia un guardado.
- **Impuesto y unidad de recepción.** Un grupo nombra también el **IVA en la venta**, el **IVA en la compra** (cada uno elegido entre los tipos de la empresa) y la **Unidad de recepción de mercancías** con su factor. Como las unidades del grupo, se siguen en directo: un artículo sin valor propio lee el actual de su grupo y lo dice, un cambio del grupo lo alcanza al instante, y un artículo puede tomar uno propio y devolverlo al del grupo. Una nueva línea de pedido o de factura del artículo empieza con ese tipo, y una recepción de mercancías ofrece la unidad de recepción además de las unidades de la línea. Solo las muestra y cambia quien puede gestionar los servicios y ver las finanzas.
- **Historial.** La hoja del grupo lista cada cambio con cuántos artículos alcanzó; la línea de origen de un artículo dice desde cuándo.
- Un subgrupo no puede tener subgrupos; las etiquetas por pieza necesitan seguimiento por pieza; un grupo que aún usan artículos no se elimina (muévalos primero). Lo ya registrado — facturas, recepciones, movimientos — nunca cambia.
- Cambiar los grupos requiere el derecho de gestionar el stock; leerlos, el de verlo.
<!-- anchor: user.money.stock.labels -->
### Etiquetas de estante y de precio

**Público:** Administrador/a · Propietario

Quiere que los estantes muestren el nombre, el precio y el código de barras de cada artículo, impresos a partir de lo que DesKilo ya sabe.

Necesita la función *Etiquetas de estante y de precio* bajo la gestión de stock. Un grupo de artículos, o un artículo que conserva el suyo, indica un **formato de etiqueta** elegido de una lista:

- **Etiquetas de estante, A4, 2 × 7** y **Etiquetas de estante, A4, 3 × 8**: una hoja de etiquetas, hecha en PDF y enviada a la impresión o al compartir del sistema.
- **Etiqueta de precio, rollo de 58 mm** y **Etiqueta de precio, rollo de 80 mm**: etiquetas impresas una tras otra en la impresora de caja de este dispositivo.

Elija el formato en la ficha del grupo (**Formato de etiqueta**), o para un artículo en **Etiqueta y valores del grupo** en su página (**Formato de etiqueta de este artículo**). Un artículo sigue el formato de su grupo salvo que conserve el suyo.

Para imprimir, abra **Stock → Artículos** y elija **Imprimir etiquetas**. Marque los artículos (o **Todos los mostrados**), indique las copias de cada uno (una por defecto) y compruebe el **Formato de esta impresión**: parte del formato que tienen la mayoría de los artículos marcados. **Vista previa** muestra las etiquetas tal como se imprimirán — las páginas A4 en la cuadrícula del formato, o las etiquetas al ancho del rollo — e **Imprimir** las imprime.

- **Qué dice una etiqueta.** El nombre del artículo; su precio tal como lo vende la caja, en la moneda de la empresa; cuando se vende en otra unidad que su unidad de stock (una botella de 0,75 l), el precio por unidad de stock (por l, kg o pieza); y su código de barras: su GTIN como EAN-13, si no su propio código como Code 128.
- **Solo se ofrece lo que este dispositivo puede imprimir.** Sin impresora de caja definida en este dispositivo no se ofrecen etiquetas de precio; en una impresora de 58 mm, solo la de 58 mm.
- **Artículos de otro formato.** Los artículos cuyo formato propio difiere se imprimen en el elegido para esta impresión, y el diálogo dice cuántos son.
- **Formato que elegir de nuevo.** Un formato de etiqueta escrito como texto libre antes de que los formatos fueran una lista conserva su formato cuando su texto nombra uno; cualquier otro se borra, y el grupo o el artículo muestra *Formato que elegir de nuevo* con el texto que tenía, hasta que se elija un formato.
- Imprimir etiquetas requiere el derecho a ver el stock. Con la función desactivada no se ofrece ningún formato y no se imprime nada; un formato ya definido se conserva.

<!-- anchor: user.money.stock.scanning -->
### Trabajar con un escáner

**Público:** Administrador/a · Propietario

Quiere recibir, mover y dar de baja mercancías escaneando, sin tocar un campo.

Un escáner de códigos de barras en modo teclado (escribe el código y pulsa Intro) funciona en las hojas de traslado y de salida, al ubicar una entrega, y en **Stock → Artículos** y **Stock → Configuración → Ubicaciones**. No hace falta tocar un campo antes. Un campo de texto con el foco conserva su propia escritura: lo que usted escribe nunca se toma por un escaneo.

- **Escanee la ubicación y luego los artículos.** Un código de ubicación fija la ubicación actual; se mantiene hasta que escanee otra y se muestra arriba (*Colocando en …*). En un traslado, la primera ubicación es el origen y la segunda el destino. Un código de artículo, de variante o de embalaje designa el artículo y lo cuenta: un código de caja añade la cantidad exacta de la caja (por ejemplo 12 piezas) y una etiqueta de lote fija el lote.
- **Un escaneo repetido** añade uno más o, si su negocio lo eligió en los ajustes del stock (*Escaneo repetido*), le lleva al campo de cantidad.
- **Un código que no designa nada** dice *Código … desconocido: ¿añadirlo a un artículo?*; quien puede gestionar el stock abre los artículos y se lo asigna a uno. Una ubicación que no puede recibir mercancías, o un artículo que no se lleva en stock, se rechaza con palabras y no se rellena nada.
- **Un escaneo no envía nada.** Solo rellena el formulario; el botón que pulsa ejecuta el mismo comando, con los mismos derechos, que sin escáner.
- **La cámara.** En un teléfono o una tableta, **Escanear con la cámara** (en la barra de escaneo de una hoja de mercancías) abre la cámara como escáner: códigos de barras de productos (EAN-13, EAN-8, UPC-A/E, Code 128) y etiquetas 2D de ubicaciones y productos GS1 (DataMatrix, QR). Cada código sigue el mismo camino que con un escáner que escribe, y la cámara sigue abierta para escaneos repetidos, diciendo cuántos códigos leyó y la última línea. Un código de barras con el dígito de control erróneo *no se leyó bien*: vuelva a escanear, no se envía nada. Una etiqueta GS1 fija el artículo y, si el artículo controla lotes o caducidad, el lote y la fecha de caducidad. Cómo se confirma una lectura (nada, una vibración, un clic) es un ajuste del dispositivo en **Stock → Configuración → Ajustes del stock → Escáner**. Si la cámara no puede iniciarse, permita el acceso a la cámara para DesKilo en los ajustes del dispositivo; en un navegador o un ordenador, escriba el código o use un escáner de hardware.
- **Ajustes.** El uso del escáner depende de la función *Escáner* del negocio, bajo la gestión del stock. El intervalo máximo entre dos teclas de un escaneo (una persona escribe más despacio que un escáner) y lo que termina un código (Intro, Tab o ambos) son del dispositivo, en **Stock → Configuración → Ajustes del stock → Escáner**.

<!-- anchor: user.money.stock.nfc -->
### Etiquetas con el NFC del teléfono

**Público:** Administrador/a · Propietario

Quiere asociar un chip NFC a un artículo o a una ubicación y leer chips mientras trabaja, con el teléfono que ya tiene.

Con la función *Etiquetas* activada y un teléfono que lee NFC, **Editar etiquetas** en la página de un artículo y el botón de etiquetas de cada línea de **Stock → Configuración → Ubicaciones** leen una etiqueta, y la barra de escaneo de una hoja de mercancías muestra **Leer una etiqueta**. El botón no aparece en un dispositivo sin NFC (un ordenador, la mayoría de las tabletas, un teléfono con el NFC desactivado): use allí un escáner o un lector portátil.

- **Asociar una etiqueta.** Abra las etiquetas de un artículo o de una ubicación, toque **Leer una etiqueta** y acerque el chip a la parte trasera del teléfono. Una lectura asocia una etiqueta. Leer el mismo chip otra vez dice que ya estaba asociado aquí y no asocia nada nuevo; un chip asociado a otra cosa se rechaza y dice a cuál. Un propietario puede llevar varias etiquetas. El servidor acepta el código en mayúsculas o minúsculas, con espacios, dos puntos o guiones.
- **Retirar una etiqueta** perdida, dañada o sustituida: elija el motivo. Una etiqueta retirada hace poco no puede asociarse de nuevo enseguida (la espera es un ajuste del stock), y una etiqueta en una pieza que sigue en stock no puede retirarse.
- **Leer en una hoja de mercancías.** Un chip se lee como un código escaneado: una etiqueta de ubicación fija la ubicación actual, una de artículo cuenta el artículo. Un chip leído dos veces en una hoja se ignora (*ya leído*); un chip que no designa nada dice *Etiqueta desconocida*.
- **Las etiquetas UHF** no las puede leer un teléfono. Un artículo que solo las tiene dice *use el lector RFID*.
- Asociar requiere el derecho de gestionar el stock; leer, el de verlo.

<!-- anchor: user.money.till -->
### Caja

**Público:** Administrador/a · Propietario

Atiende a clientes en el mostrador y quiere cada venta en segundos, numerada y cobrada en efectivo.

Abra **Caja** en el menú de ventas (necesita la función de tickets de caja y el derecho a emitir facturas). Los artículos son teclas: un toque registra uno, un segundo toque añade otro. Toque una línea para escribir exactamente la **Cantidad vendida**, por ejemplo 0,350 para un artículo pesado (una coma se lee como punto; la cantidad debe ser mayor que cero, con seis decimales como máximo). El servidor valora la cesta, con el impuesto incluido, y la caja muestra **Total a pagar**; nada se calcula en el teléfono.

Pulse **Cobrar en efectivo** y escriba el **Efectivo entregado** (o **Importe exacto**). Menos que el total se rechaza antes de enviar nada. El servidor numera la venta y la caja indica el cambio; **Siguiente cliente** empieza una cesta vacía. Enviar dos veces la misma venta nunca la vende dos veces.

Donde su país aún no permite la caja, esta nombra la operación que falta y no ofrece nada: nada se numera ni se cobra. Una línea de mercancía necesita la gestión de stock; el rechazo del servidor se dice con palabras.

Un artículo trazado indica de dónde se tomó. Cuando vende un artículo seguido por lote sin elegir un lote, la venta lo toma de los lotes en existencia, primero el que caduca antes y nunca uno caducado; bajo la línea vendida, la caja muestra el código de cada lote tal como se recibió, con la cantidad tomada, por ejemplo **Lote SUP-A × 2 · Lote SUP-B × 1**, y cada pieza por su etiqueta. Si la empresa usa un lector, escanee la etiqueta de una pieza para añadirla: la venta toma exactamente las piezas escaneadas, y la misma pieza dos veces se rechaza. Estos identificadores de trazabilidad quedan fijados con el ticket: cambiar más tarde un lote o una etiqueta nunca altera un ticket ya emitido. En las existencias, la trazabilidad de un lote o de una pieza indica el ticket que lo vendió. La caja toma la mercancía de su lugar de venta y de todos los lugares que dependen de él: el almacén principal `MAIN`, salvo que elija otro, por caja al editar la caja o para todo el negocio en el ajuste *Lugar desde el que vende la caja*. De un lugar contiguo, como una trastienda, no se vende.

Para elegir el lote usted mismo, pulse **Elegir el lote** en la línea: los lotes en existencia aparecen con su fecha y lo que queda, el primero en caducar primero. Un lote caducado se muestra y no se puede elegir. **El primero en caducar (elegido por el stock)** devuelve la elección al stock. Un artículo que no se sigue por lote dice que no tiene lote que elegir.

**Existencias en las teclas.** Un artículo cuyo ajuste de caja **Mostrar las existencias en la caja** está activado, en su grupo de artículos o en el propio artículo, muestra en su tecla cuántos hay en existencias, en su unidad de existencias (**12 en existencias**). El número cuenta los lugares del negocio que tienen existencias, ni pérdidas ni mercancía en camino, y se vuelve a leer tras cada venta. Es solo información: la caja sigue vendiendo un artículo a 0. Es una función que se solicita: active primero **Existencias en las teclas de caja** en la pantalla **Funciones**.

<!-- anchor: user.money.till.basket -->
#### Cesta

La **Cesta** lista lo que compra el cliente, en el orden en que se marca; vacía, dice *Toque un artículo para empezar una venta.* Toque una línea para cambiar su **Cantidad vendida**, o quítela con *Quitar … de la cesta*, mientras no esté pagada. El servidor vuelve a poner precio a cada línea tras un cambio, y la caja muestra el **Total a pagar** con los impuestos incluidos.

**Indicar el cliente** bajo las líneas elige el miembro al que se hace la venta, buscado por su nombre; el ticket es entonces suyo, e imprime su nombre bajo la fecha, como cada copia del mismo. **Cliente** lo cambia mientras la venta no esté pagada, y **Sin cliente** lo quita. Donde la empresa indica un cliente en cada venta (el ajuste del mostrador **Ventas sin cliente nombrado**), la caja lo dice mientras no se indique ninguno, y rechaza el pago sin cliente. El siguiente cliente empieza sin él. Mientras la caja vende sin conexión, una venta no guarda ningún cliente.

**Añadir una nota** bajo las líneas escribe la nota del cliente de la venta: hasta 500 caracteres, impresa en el ticket bajo el pago. Cámbiela con **Nota en el ticket** mientras la venta no esté pagada; guardada vacía, desaparece. El siguiente cliente empieza sin nota. Mientras la caja vende sin conexión, una venta no guarda ninguna nota.

<!-- anchor: user.money.till.keys -->
#### Teclas rápidas

Cada artículo vendido en el mostrador es una tecla, del color que le da su grupo de artículos. Cuando los artículos tienen una categoría de caja, unas fichas encima de las teclas muestran una categoría a la vez; **Todos** muestra todas las teclas. Un lector escribe en **Escanear un código**: un código escaneado marca su artículo como una pulsación, y escanearlo otra vez añade uno más. Un código que no nombra nada, o un artículo que no es una tecla, se rechaza con palabras. En un teléfono o una tableta, el botón de la cámara junto al campo (**Escanear con la cámara**) lee los códigos de la misma forma y queda abierto para el siguiente; lo que la caja hace con cada código se dice bajo la cámara. Si la cámara no arranca, permita el acceso a la cámara para DesKilo en los ajustes del dispositivo. Una caja con las teclas dispuestas muestra las teclas que coloca su disposición; las fichas aparecen en una caja sin disposición. En un teléfono, un control cuyo espacio es demasiado pequeño, como **Teclado numérico** o **Calculadora**, es una sola tecla: tóquela y se abre a tamaño completo.

**Cuando todavía no hay nada que vender.** Una caja sin artículos a la venta muestra **Todavía no hay nada que vender**, y una categoría sin artículos lo dice en su lugar. **Elegir artículos** abre la lista de los artículos que se llevan en existencias y tienen precio: una marca pone un artículo a la venta en la caja, quitarla lo retira de la venta, y no cambia nada que usted no haya marcado o desmarcado. Después de **Guardar**, las teclas están enseguida en la caja y la venta empezada se conserva. **Artículo nuevo** crea un artículo y vuelve a la caja. Un artículo con tallas o colores no se vende en la caja, sino con factura. La disposición de la caja no cambia: un artículo sin tecla en ella está en **Todos los artículos**. Para elegir artículos hace falta el derecho a gestionar las existencias; sin él, la caja dice a quién preguntar.

<!-- anchor: user.money.till.weighed -->
#### Artículos pesados

Un artículo vendido al peso pide su **Peso en** kg (en la unidad del artículo) al pulsar su tecla: escriba el peso exacto de la balanza, por ejemplo 0,350. Sin peso, o con un peso de 0, se rechaza con *Pese primero este artículo.* Pesar otra vez el mismo artículo añade exactamente ese peso a su línea.

Para venderlo **Por precio**, pulse esa opción y escriba el **Importe pedido**, por ejemplo 5,00 de queso: la caja muestra el peso exacto que da al precio del artículo y registra ese peso, y la línea guarda *5,00 pedido*. Cuando ningún peso da el importe exacto, la caja indica el importe que da el peso. Un importe de 0 se rechaza bajo su campo.

<!-- anchor: user.money.till.pay -->
#### Cobrar en efectivo

**Cobrar en efectivo** pide el **Efectivo entregado**; los billetes propuestos se calculan a partir de la moneda, e **Importe exacto** toma el total. Un importe menor que el total se rechaza antes de enviar nada. La caja indica entonces el cambio a devolver, y **Siguiente cliente** abre una cesta vacía. Cuando el pago con tarjeta está configurado, **Cobrar con tarjeta** paga la misma cesta con tarjeta. En un teléfono, el total, su impuesto y las dos teclas quedan a la vista abajo, desplace lo que desplace; solo una disposición que cabe entera en la pantalla los mantiene en su lugar.

<!-- anchor: user.money.till.invoice -->
### Pagar una factura

**Público:** Administrador/a · Propietario

Un cliente paga en la caja una factura ya emitida. No es una venta nueva: la factura se salda por lo pagado.

**Pasos**

1. En **Caja**, toque **Pagar una factura**.
2. Elija la **Factura**: la caja lista las pendientes, del cliente de la venta si se ha indicado.
3. Escriba el **Importe** pagado, como máximo lo pendiente, y elija **Pagado con**.
4. Toque **Cobrar**: la caja indica el recibo y lo que sigue pendiente.

**Conviene saber**

- Un pago es un recibo propio y no suma ventas: el cierre del día lo cuenta en el cajón, no en las ventas.
- Cada pago parcial tiene su propio recibo; la factura queda pagada cuando alcanzan lo debido.
- Un pago en efectivo se confirma en el acto; uno de otro modo espera su validación, como cualquier pago.
- En Francia el pago se registra en el diario como pago, fuera de los totales de ventas. En Alemania, con la obligación de caja registradora, la TSE lo firma primero como cobro de un crédito, con el importe por forma de pago y sin desglose de IVA (el IVA estaba en la factura); su recibo lleva los valores de la TSE y el código QR, o la avería. Un pago anulado se firma y se registra en el diario del mismo modo, en un recibo propio que nombra el pago y muestra el importe en negativo.
- Para deshacer un pago, abra su recibo en **Tickets de caja** y toque **Anular este pago**: sus medios de pago se devuelven desde el cajón de la caja abierta y el importe vuelve a deberse en la factura. El pago más reciente de una factura se anula primero; no se borra nada de las cuentas.

<!-- anchor: user.money.till-printer -->
### Imprimir el tique y abrir el cajón

**Público:** Administrador/a · Propietario

Vende en un mostrador con una impresora de tiques en su red (80 o 58 mm, ESC/POS), quizá con un cajón conectado a ella.

Active **Impresora de tiques** (requiere las sesiones de caja). El dispositivo de cada caja configura su propia impresora: tras una venta pulse **Configurar la impresora de tickets**, o abra **Impresora de tickets**, e introduzca la dirección de la impresora en su red (Dirección de la impresora) y su puerto (9100 salvo que la impresora indique otro), el ancho del papel, la página de códigos, si tiene un cajón conectado y si una venta se imprime sola, tras preguntar o solo cuando se pide. **Impresión de prueba** imprime una página de prueba.

Tras una venta en efectivo se abre el cajón. **Imprimir el ticket** imprime el tique; **Imprimir una copia** lo imprime de nuevo marcado **COPIA 1**, **COPIA 2**, etc.: una copia se cuenta y nunca toma un nuevo número de tique. La tecla **Abrir el cajón** de un diseño de caja abre el cajón fuera de una venta. Cuando la impresora no responde, la caja dice **Tique no impreso — la venta está completa. Imprima de nuevo, o muestre el tique para compartirlo.**: la venta está completa en todo caso, y el tique puede mostrarse y compartirse. En un navegador no se imprime nada: imprimir necesita la aplicación.

En un navegador la caja no tiene impresora propia: **Imprimir el ticket** abre el diálogo de impresión del navegador con el ticket en una página del ancho del rollo de la caja (80 o 58 mm, según **Impresora de tiques**), e **Imprimir una copia** lo imprime de nuevo marcado como copia, contada del mismo modo. Un ticket abierto más tarde, y el informe del día, ofrecen lo mismo. El cajón no se abre desde un navegador.

Probado hasta ahora: los bytes frente a archivos de referencia y un receptor local. Aún no se ha probado ningún modelo de impresora.

<!-- anchor: user.money.till-drawer -->
### Abrir la caja, contar y cerrar

**Público:** Administrador/a · Propietario

Usted lleva un cajón de caja y quiere saber que el dinero que contiene es correcto al final del día.

Abra **Cajas y cajones** en el menú de ventas (requiere la función de sesiones de caja y el derecho de emitir facturas o de ver las finanzas). Cada caja del negocio aparece con su estado. Quien gestiona las sedes añade una caja con **Añadir una caja** y puede renombrarla o desactivarla. En la ficha de una caja, **Billetes y monedas de este cajón** fija con cuáles se cuenta; un cajón sin monedas de 1 y 2 céntimos, por ejemplo, nunca las lista. Un recuento que nombra un billete o una moneda que la caja no lleva se rechaza.

Una caja nueva se configura en la misma ficha que una existente: su **Sede**, **Tique tras una venta**, lo que abre su cajón y **Billetes y monedas de este cajón**. La caja entera se guarda de una vez: si se rechaza una parte, la ficha dice cuál y nada de la caja cambia. Un cajón conserva al menos un billete o una moneda.

**Tique tras una venta**, en la ficha de una caja, fija qué hace la caja con el tique una vez hecha la venta: **Imprimirlo** lo imprime por sí solo en la impresora de tiques de la caja, **Abrirlo para compartir** lo abre para compartirlo, **Nada por sí solo** lo deja al cajero. **Según la impresora de tiques de este dispositivo** sigue el ajuste **Impresora de tickets** del dispositivo. Sea cual sea la elección, el cajero puede seguir imprimiendo o mostrando el tique.

**El cajón se abre con**, en la ficha de una caja, indica qué abre el cajón de la caja, una sola elección por caja para que una impresora y un terminal nunca abran el mismo cajón: **La impresora de tiques** lo abre tras una venta en efectivo, **El terminal de caja** lo deja al terminal de la caja y ninguna impresora lo abre, **Nada: se abre a mano** no lo abre nada. **Según la impresora de este dispositivo** lo deja al ajuste **Impresora de tickets** del dispositivo, como antes. La impresora y el terminal solo se ofrecen si la empresa los usa. La tecla **Abrir el cajón** lo indica cuando el cajón de la caja no es el de su impresora.

**Consola del terminal**, en la misma página, muestra lo que un terminal de caja está registrando ahora: la venta abierta más reciente del negocio, línea por línea, con el precio, el impuesto y el total que le da Deskilo. Solo muestra la venta; allí no se vende ni se cobra nada. Si no hay ninguna venta abierta en un terminal, lo dice.

<!-- anchor: user.money.till-drawer.open -->
#### Abrir la caja

Pulse **Abrir la caja**, escriba el **Fondo del cajón** (o, si su negocio cuenta por denominación, cuántos hay de cada billete y moneda que la caja lista; una moneda cuyos billetes la aplicación no conoce se cuenta escribiendo el valor de cada uno) y confirme. Una caja tiene una sola sesión abierta a la vez, y con las sesiones de caja la caja solo vende sobre una sesión abierta: sin ninguna abierta, ofrece **Abrir la caja** en lugar de vender.

**Entrada o salida de efectivo** registra el dinero puesto en el cajón o sacado de él, con un **Motivo** elegido de la lista de su negocio: solo se ofrecen, por su nombre, los motivos de ese sentido. Una salida por encima del límite del negocio la registra quien puede registrar pagos salientes.

**Una factura pagada desde la caja.** En una salida de efectivo, indique la factura en **Pagado por la compra** y su pago queda registrado a la vez. Si no fue posible, la caja dice por qué y quién puede hacer algo: la factura aún no está aprobada, por ejemplo, o la persona de la caja no puede registrar pagos salientes. La factura espera entonces en **Facturas pagadas desde la caja**; una línea de la página **Compras** lleva allí a quien pueda registrar pagos salientes. **Registrar como pagada** la registra con el día en que el dinero salió de la caja. Si alguien ya registró ese pago a mano, elija **Es el pago registrado el …**, para que no se pague dos veces.

<!-- anchor: user.money.till-drawer.count -->
#### Contar y cerrar

**Contar y cerrar** pide el **Efectivo contado en el cajón** y lo que se **Lleva al banco**. Cuando el negocio cuenta a ciegas, el efectivo esperado no se muestra antes del recuento; quien puede ver las finanzas lo ve, y la diferencia mientras escribe.

<!-- anchor: user.money.till-drawer.difference -->
#### Diferencia de recuento

Un recuento que difiere del efectivo esperado solo se cierra con su motivo, que la caja pide: uno de los motivos del negocio para una **Diferencia de recuento**. Tras el cierre, la caja dice lo esperado, lo contado y la diferencia. Los pagos con tarjeta sin respuesta se listan aparte y nunca cuentan como efectivo. Un recuento cerrado nunca cambia: el dinero encontrado después se registra con **Entrada o salida de efectivo** en la siguiente sesión de la caja.

**Una segunda persona para una diferencia.** En **Segunda persona para una diferencia de caja**, en los ajustes, el negocio elige **Nunca**, **Siempre** o **Por encima del límite**, con el importe en **Límite de diferencia de caja sin segunda persona**; de más cuenta igual que de menos. Un cierre que la necesita se rechaza, y no se guarda nada de él, hasta que otra persona que puede ver las finanzas introduce su PIN; el recuento y su motivo quedan como los introdujo. El cierre y el informe del día indican después quién aprobó, o que se decidió a solas porque nadie más podía. El efectivo sacado a mano con **Entrada o salida de efectivo** tiene su propio límite, **Mayor salida sin autorización**: por encima, solo lo registra quien puede registrar pagos salientes.

**Ventas aún no enviadas**. El efectivo que este dispositivo vendió sin conexión en la sesión y aún no envió no está en el efectivo esperado. El cierre dice cuántas ventas y cuánto efectivo esperan en este dispositivo, y que una diferencia que explican es ese dinero; **Enviarlas ahora** las envía y vuelve a leer el efectivo esperado. Mientras esperan, solo un responsable cierra, con **Cerrar de todos modos: las ventas quedan en este dispositivo para un responsable**. El cierre habla solo de este dispositivo: otro dispositivo de la sesión guarda sus propias ventas y las envía él mismo.

**Motivos de efectivo**. Los motivos se gestionan en **Datos maestros** › **Motivos de efectivo**, donde los edita quien puede configurar las cajas. Cada negocio tiene **Cambio**, **Gasto**, **Error de recuento** y **Otro**, nombrados por la aplicación en cada idioma. **Añadir un motivo** crea uno propio con su **Nombre** (tal como lo escribe) y para qué **Se usa para**: **Entrada**, **Salida** o una **Diferencia de recuento**. Un motivo **Archivado** ya no se ofrece; los movimientos registrados con él lo conservan. Los motivos que un negocio escribía como una lista pasaron a ser sus motivos una vez, sus propias palabras tal como las escribió. Con la función **Motivos de efectivo** desactivada, la caja sigue ofreciendo los motivos tal como están, y ninguno se edita. Un motivo también puede servir para un **Precio cambiado** o una **Diferencia de recuento de stock**: **Gesto comercial** y **Dañado** vienen para un precio cambiado, y **Error de recuento** y **Otro** sirven también al recuento de stock. Con **Motivos de recuento de stock** activado, un recuento que difiere nombra uno en **Motivo** junto a sus palabras.

**Adónde va el dinero en la contabilidad.** Quien fija las cuentas ve, en la ficha de un motivo de entrada o salida de efectivo, el campo **Cuenta en la contabilidad**. Indica **Dinero en tránsito** hasta que usted elige una cuenta; si varias sedes llevan contabilidad, cada una tiene su campo. No se ofrecen cuentas de ingresos, porque este dinero no es una venta. Un cambio vale desde el día que usted fija, posterior al último periodo cerrado.

<!-- anchor: user.money.till-drawer.day-close -->
#### Cierre del día

**Cierre del día.** Quien puede ver las finanzas abre **Cierre del día** desde el cajón de caja y pulsa **Cerrar el día** cuando cada caja está cerrada (una caja aún abierta se nombra y rechaza el cierre). Las sesiones cerradas del día forman un informe numerado: cada sesión con lo esperado, lo contado, la diferencia y su motivo, los cobros por medio de pago y por tipo de impuesto, el efectivo entrado y salido, los reembolsos y el rango de números de tickets. **Días cerrados** lista los informes ya hechos; un día cerrado no se cambia nunca. Es el registro propio del negocio; el contenido legal que un país exige al cierre del día llega con su propio módulo.

**Guardar en A4 para la contabilidad** guarda el informe en PDF en una hoja A4, en cualquier dispositivo y sea cual sea el papel de la caja. En la Demo, el sábado del mostrador ya está cerrado: abierto con 150,00, veinte ventas (diecinueve en efectivo, una con tarjeta cuya respuesta se perdió y se leyó del diario del terminal; dos con café pesado en la balanza, una con un descuento que aprobó un responsable), 12,40 de leche de avena pagados desde el cajón por su factura, y 952,14 contados frente a 952,64 esperados; los 0,50 que faltan se cerraron con **Coin dropped**.

<!-- anchor: user.money.till-drawer.tse -->
#### TSE (Alemania)

En Alemania, una venta en caja es definitiva en cuanto una TSE (dispositivo técnico de seguridad) la firma. Con **TSE en la caja (Alemania)** activada, un negocio alemán conecta su TSE en la nube de fiskaly SIGN DE: el cajón de caja ofrece **Unidad de firma** a quien gestiona los sitios, y solo el propietario la conecta. El propietario introduce el **ID de la TSS** que fiskaly muestra para la TSS, elige **Prueba** o **Producción**, e introduce una vez la **Clave de API**, el **Secreto de API** y el **PIN de administración de la TSS**: quedan en el servidor y no se vuelven a mostrar. Al abrirla de nuevo, cada uno indica que está definido; dejado vacío, conserva el definido. Otra persona que gestiona los sitios ve si la TSE está conectada, cuántas cajas firman y cuántos fallos de la TSE están abiertos, y se le indica que solo el propietario la conecta.

Cada venta de una caja alemana tiene entonces una transacción TSE desde su primera línea: el primer artículo puesto en la cesta la inicia, cada cambio de la cesta actualiza la misma transacción, y el pago la termina y firma la venta. Una vez pedido el pago, la cesta espera la respuesta de la TSE: para cambiarla, el pago de la venta se anula primero, y una venta firmada se finaliza tal como se firmó. Una venta abandonada antes de su pago (cesta vaciada, o dejada para el siguiente cliente) tiene su transacción anulada en la TSE, y una venta aún abierta al cerrar la sesión de caja se anula entonces; lo que no pudo llegar a la TSE se anula allí en cuanto vuelve a responder. Si la caja aún no ha alcanzado la TSE, la consulta una vez más antes de rechazar la venta, nunca en bucle. El ticket imprime la transacción TSE, su inicio y su fin, el contador de firmas, la firma, el número de serie de la TSE y el de la caja, y el código QR de la TSE. Cuando la TSE no responde, la venta sigue siendo definitiva, el fallo queda registrado y el ticket imprime **Fallo de la TSE: este ticket no está firmado por la TSE**. Una corrección de una venta alemana (una devolución o la anulación de sus líneas) se firma del mismo modo, como su propia transacción con los importes que abona, negativos, y su ticket los imprime; si la TSE no responde, es definitiva con su fallo. El dinero devuelto por una corrección y el efectivo que entra en el cajón o sale de él se firman también, cada uno como su propia transacción; si la TSE no responde, se registran con el fallo. En la Demo, la caja de la casa de Leipzig es alemana: una taza firmada por la TSE y devuelta, la devolución firmada también, y una segunda vendida mientras la TSE no respondía.

**Puesta en servicio.** Una caja solo vende una vez puesta en servicio donde está. La disponibilidad de la caja (el botón de lista de control de la caja) indica, bajo **Puesta en servicio**, lo que pide el país: en Francia con la obligación de caja el **Certificado o atestación de la versión de la app** y el **Identificador de instalación de la caja**; en Alemania la **Certificación de la TSE** de la TSS conectada, el **Registro de la caja como cliente en el proveedor de la TSE** de cada caja y una TSE conectada en real (una TSS de prueba no pone nada en servicio). El propietario registra cada una con **Registrar una prueba**: su referencia, la versión de la app que cubre cuando cubre una, y opcionalmente hasta cuándo es válida. Una prueba registrada para otra versión, otro centro u otra TSS, o vencida, deja de contar. Sin ella el propietario puede **Conceder una exención** con su **Fundamento** y el día en que **Vence el**, ambos obligatorios; la disponibilidad dice entonces **Exenta hasta el** ese día, y después la caja vuelve a no estar puesta en servicio. La puesta en servicio se comprueba de nuevo al abrir una caja y antes de numerar cada venta. Un cajero ve el estado y sus fechas; las pruebas, el fundamento de la exención y el motivo de una avería se muestran al propietario y a quien gestiona los centros. En Alemania una caja cuya TSE no responde sigue vendiendo, y cada ticket imprime el fallo de la TSE y cuándo empezó la avería; cuando la avería supera lo que permite **La caja sigue sin su TSE durante** (un ajuste del mostrador, 48 horas por defecto: un valor del producto, no un umbral legal, que debe confirmar un asesor fiscal), las nuevas ventas se rechazan hasta que la TSE responda o el propietario pulse **Reabrir las ventas** con un **Motivo**, lo que reabre las ventas por un periodo más. Por defecto la puesta en servicio solo avisa: una caja sin puesta en servicio sigue abriendo y vendiendo bajo un aviso de lo que falta, cada sesión y ticket lo registra, y el plazo de avería también solo avisa. El propietario cambia **Puesta en servicio de las cajas** a **Exigir** con **Cambiar el modo de puesta en servicio**, aceptado solo cuando las pruebas o una exención están registradas; entonces se aplican los rechazos de arriba.

La disponibilidad indica también cuántos artículos se pueden vender. Solo da la caja por lista cuando se cumplen las reglas del país y se puede vender al menos un artículo; un artículo gratuito también cuenta. Si no hay ninguno, muestra **Todavía no se puede vender ningún artículo** y ofrece **Elegir artículos**.

<!-- anchor: user.money.till-drawer.dsfinvk -->
#### Exportación fiscal y hoja de comunicación (Alemania)

Con **TSE en la caja (Alemania)** activado, quien puede exportar los datos (el propietario y la contabilidad) encuentra **Exportación fiscal** en la página de cajas. Elija el periodo **Desde** y **Hasta**, adjunte la exportación de su proveedor de TSE con **Adjuntar la exportación del proveedor de la TSE** si la ha descargado y pulse **Exportar**: la aplicación escribe los datos de caja en el formato de la administración tributaria (DSFinV-K) en un archivo para guardar, con los datos maestros, cada recibo con sus líneas, pagos y valores de la TSE, las entradas y salidas de efectivo, los reembolsos y los cierres diarios. Cada registro se escribe en la versión DSFinV-K del día en que se registró: 2.4 hasta el 31 de diciembre de 2028 y 3.0 después; un periodo que cruza ese día da una carpeta por versión. La exportación del proveedor se adjunta sin cambios. Cada exportación queda registrada con quién la hizo, el periodo y su huella; el mismo periodo exportado de nuevo da los mismos bytes, y la aplicación lo indica. Un periodo con una sesión de caja aún abierta se rechaza: **Cierre primero todas las cajas**.

**Hoja de comunicación** muestra lo que la empresa comunica a Hacienda por cada caja y cada TSE (§ 146a(4) AO): la caja, el número de serie y el tipo de la TSE, y cuándo empezaron y dejaron de usarse, según lo que guarda la aplicación. La comunicación la hace usted por ELSTER; la aplicación no envía nada, copie el resumen con **Copiar**. La documentación del procedimiento de la caja, en alemán, está en los documentos del repositorio (docs/domain/de-verfahrensdokumentation-kasse.md).

<!-- anchor: user.money.till-journal -->
### Llevar el diario de caja (Francia)

**Público:** Administrador/a · Propietario

Una empresa francesa obligada a usar una caja segura mantiene cada registro de caja inalterable, encadenado y cerrado por periodo (art. 286 I 3° bis CGI).

Active **Diario de caja (Francia)** en las funciones; solo se ofrece en Francia, con las sesiones de caja. Desde entonces, cada venta, corrección, reimpresión (marcada como duplicado con su número), apertura o cierre de caja, entrada de efectivo, cambio de una caja o de un ajuste de caja y cierre del día se escribe una vez en el diario. Cada asiento está encadenado al anterior y firmado con la clave de la empresa, y nadie puede cambiarlo ni borrarlo, ni siquiera el propietario. Los totales perpetuos de cada caja solo crecen. Mientras una empresa francesa declara una obligación de caja registradora, su caja solo vende, cuenta y cierra con el diario activado; sin él, la caja indica dónde activarlo.

Quien puede ver las finanzas abre **Diario de caja** desde el cajón de caja. El primer botón cierra el mes pasado y el segundo el año pasado: un periodo se cierra una vez, después de terminar, y solo cuando todos sus asientos están firmados (las firmas llegan en uno o dos minutos). Cada periodo cerrado se lista; **Guardar el archivo** lo conserva como un fichero que la empresa guarda. **Verificar un archivo** vuelve a leer un archivo conservado y dice si cada asiento sigue encadenado al anterior y si cada firma es válida con la clave pública de la empresa: se detecta un asiento borrado, cambiado o movido.

Un mes se cierra cuando cada una de sus sesiones de caja está cerrada y en un cierre diario, y un ejercicio cuando cada uno de sus meses está cerrado. El ejercicio abarca doce meses desde el **Mes en que empieza el ejercicio** (un ajuste de la caja, enero por defecto) y lleva el nombre del año en que empieza; un ejercicio que se solape con uno ya cerrado se rechaza. Un cierre fija lo que contiene su periodo, caja por caja: un asiento escrito tras el fin del periodo y antes de su cierre (un cierre diario posterior, un ajuste cambiado) entra en el archivo solo como prueba, para que la cadena llegue al cierre, y nunca cuenta en los totales del periodo. El archivo incluye todas las claves públicas que la empresa ha usado y una nota en francés para comprobarlo sin la aplicación. **Verificar un archivo** dice entonces, aparte, si es una prueba fiscal: el cierre está firmado, cada asiento está firmado con una clave que la empresa publica, y los asientos y los totales son exactamente los que declara el cierre. Un pago de una factura en la caja se registra como pago: encadenado y firmado como cualquier asiento, nunca contado como venta.

Esto es lo que cubre el diario: las condiciones técnicas de una caja inalterable. No es una certificación: no existe certificado (NF 525 o equivalente) para este software, y el estado de preparación de la caja lo dice. En la demo, la empresa de referencia cierra el mes pasado de su mostrador y verifica el archivo.

<!-- anchor: user.money.till-categories -->
### Agrupar las teclas de la caja en categorías

**Público:** Administrador/a · Propietario

Vende muchos artículos en el mostrador y quiere que la caja los presente bajo unos pocos chips — café, frescos, regalos — en el orden que usted elija.

La caja agrupa sus teclas bajo chips, uno por categoría de caja, en el orden de la lista de su negocio; **Todos** muestra todas las teclas. Un grupo elige su categoría en su ficha (**Categoría en caja**), y un artículo sin categoría propia muestra la de su grupo. Solo se puede elegir una categoría de la lista, nunca una palabra escrita: dos grafías de la misma palabra son siempre un solo chip.

Active **Categorías de caja** (requiere las sesiones de caja) y abra **Datos maestros** › **Categorías de caja**, donde las edita quien puede configurar las cajas. **Añadir una categoría** crea una con su **Nombre**; otra categoría activa del mismo nombre se rechaza. Las flechas suben o bajan una categoría: es el orden de los chips en la caja. Una categoría **Archivada** ya no se ofrece; los grupos y artículos que la llevan la conservan, y su chip se queda mientras una tecla la lleve. Las categorías que un negocio escribía en sus grupos y artículos se convirtieron una vez en su lista: las grafías que solo diferían en mayúsculas o espacios formaron una categoría, con el nombre escrito más a menudo. Con la función desactivada, la caja y la ficha del grupo usan la lista tal como está, y ninguna se edita.

<!-- anchor: user.money.till-layout -->
### Organizar su caja

**Público:** Administrador/a · Propietario

Vende en un mostrador y quiere que la caja se adapte a su forma de vender: teclas grandes para el pan pesado, páginas por categoría para un bar, primero un campo de escaneo para una ferretería.

Active **Diseños de caja** (requiere las sesiones de caja). En **Cajas y cajones**, alguien que puede organizar las cajas (por defecto propietarios y administradores) pulsa el botón de diseño de una caja. Una caja sin diseño parte de una plantilla: **Comercio**, **Panadería y productos pesados**, **Cafetería y bar**, **Recepción de estudio** o **Ferretería y catálogo**.

El diseño tiene una cuadrícula para cada ancho en que se usa la caja: **Ancho de teléfono**, **Ancho de tableta** y **Ancho de escritorio**. **Añadir un elemento** coloca una tecla de artículo, una tecla de función (como **Cobrar en efectivo** o **Siguiente cliente**), un teclado numérico, una calculadora, la cesta, el total y el cambio u otra herramienta en el primer sitio libre donde cabe. Toque un elemento para seleccionarlo; los botones bajo la cuadrícula lo mueven y lo hacen más ancho, más estrecho, más alto o más bajo paso a paso. No se ofrece un paso que saldría de la cuadrícula, se superpondría a otro elemento o dejaría una herramienta demasiado pequeña.

El botón de orientación junto a los tamaños cambia entre la cuadrícula en **Horizontal** y en **Vertical**: el teléfono y la tableta se disponen en ambos sentidos, el escritorio solo en horizontal. Un tamaño aún no dispuesto en el otro sentido parte de su cuadrícula habitual, girada, y se guarda en cuanto la cambia; hasta entonces, una caja sostenida así muestra la cuadrícula habitual, como antes. Una caja sostenida en vertical u horizontal muestra la cuadrícula correspondiente cuando la página tiene una.

**Guardar** conserva un borrador; **Publicar en la caja** lo convierte en el diseño que usa la caja. Un diseño publicado durante una venta no cambia esa venta: en cuanto la cesta está vacía, la caja ofrece **Cargar el nuevo diseño** y muestra el nuevo diseño cuando lo pulsa. Si otra persona cambió el diseño desde que lo abrió, se rechaza el guardado con **Alguien ha cambiado este diseño; vuelva a cargarlo.** Un diseño que el servidor no puede aceptar se rechaza con su primer problema. Una caja sin diseño publicado conserva las teclas que genera a partir de sus artículos. Un diseño sin teclas de artículo ni de categoría no vende nada: la caja y su terminal conservan las teclas que crean a partir de sus artículos, y el editor lo dice antes de que lo publique.

Un terminal de caja muestra como máximo 6 páginas de un diseño y 24 teclas por página. En el editor de una caja con terminal, un diseño más grande lo indica: el terminal conserva el diseño que tenía hasta que el publicado quepa.

En la caja, las teclas funcionan como las colocó. El **teclado numérico** escribe una cantidad con el separador decimal de su idioma (1,5); la siguiente tecla de artículo vende esa cantidad, y un artículo pesado la toma como su peso en lugar de preguntarlo. **Cantidad ×** pone la cantidad escrita en la última línea. La **calculadora** cuenta con exactitud, y **A la línea elegida** hace de su resultado la cantidad de esa línea: la que tocó en la cesta, si no la última. A quien puede cambiar un precio, **Usar como precio** le ofrece el resultado como precio de la línea y le pide el motivo. El teclado escribe en el campo que tiene el foco (un código de barras en el campo de lectura), y un peso, un precio o el efectivo entregado reciben el mismo teclado en su ventana. Una **tecla de categoría** abre la página que nombra.

**Copiar a otra caja** guarda el diseño como borrador de otra caja, para publicarlo allí. **Volver a las teclas generadas** elimina, tras confirmar, el diseño y el borrador de esta caja: la caja vuelve a usar las teclas que crea a partir de sus artículos. En la demo, el **Bakery counter** muestra la plantilla Panadería con su teclado y su calculadora.

**Cambiar un precio** cambia el precio de la última línea: escriba el nuevo precio (o antes en el teclado) y un **Motivo**, que el tique conserva junto al precio del artículo. Requiere el derecho **Cambiar un precio en la caja** (propietarios y administradores por defecto); sin él, la caja lo dice y la línea se queda al precio del artículo. **Descuento en una línea** quita un porcentaje del precio del artículo de la última línea, como máximo **Descuento máximo en la caja** (0 por defecto, es decir, ningún descuento en la caja); un descuento mayor se rechaza nombrando el límite. Una línea toma un descuento o un precio cambiado, no ambos. Una venta que la caja envía tras vender sin conexión conserva su precio, dentro de la tolerancia de precio sin conexión. Los motivos de su negocio para un precio cambiado se ofrecen encima del motivo: toque uno y su nombre se vuelve las palabras, que aún puede cambiar; el ticket guarda ambos.

Un descuento por encima de **Descuento máximo en la caja** necesita a alguien con el derecho **Aprobar un descuento por encima del límite en la caja** (titulares y administradores por defecto). Un cajero que lo tiene da el descuento; cualquier otro toca **Pedir a un responsable** bajo el rechazo, elige a alguien que lo tenga, y esa persona escribe su PIN. El descuento vale entonces para esta venta, este artículo y como mucho este porcentaje, y la línea nombra quién lo aprobó. Un PIN erróneo se rechaza y la línea mantiene su precio; tras demasiados PIN erróneos, las aprobaciones de esa persona esperan, como una credencial; una venta que cambió mientras tanto se pide de nuevo.

**Reimprimir el último ticket** muestra de nuevo el tique de la última venta, marcado **COPIA 1**, **COPIA 2**, etc. Una copia nunca toma un nuevo número de tique, y cada copia impresa se cuenta.

**Devolución de envase** devuelve el envase del último artículo registrado (las botellas de un pack de agua, por ejemplo): escriba antes la cantidad en el teclado, o se toma uno. El envase se descuenta de la venta y aparece como **Envase devuelto** en el tique; vuelve al stock cuando se hace la venta. Requiere el derecho **Cambiar un precio en la caja**, no se hace sin conexión, un envase seguido por lote o etiqueta no se devuelve en la caja, y una venta cuyo total no sería superior a cero no se hace (pague entonces los envases desde el cajón).

<!-- anchor: user.money.till-layout.canvas -->
#### La cuadrícula

Cada elemento está en la cuadrícula del ancho elegido encima. Mantenga pulsado un elemento y arrástrelo a otro lugar (con un ratón, pulse y arrastre): un contorno muestra dónde quedará, en rojo donde no puede ir, y vuelve a su sitio si lo suelta allí. El tirador en la esquina del elemento seleccionado lo agranda o lo reduce. Los botones bajo la cuadrícula hacen lo mismo paso a paso, y con un teclado las flechas mueven el elemento seleccionado y Mayús con una flecha cambia su tamaño. Un elemento nunca sale de la cuadrícula, nunca queda sobre otro y nunca es más pequeño de lo que su herramienta necesita.

<!-- anchor: user.money.till-layout.catalogue -->
#### Los elementos que puede añadir

**Añadir un elemento** muestra todo lo que una caja puede mostrar: teclas de artículo, teclas de categoría, teclas de función, teclado numérico, calculadora, campo de escaneo, cesta, total y cambio, billetes sugeridos, y cliente y nota. Una tecla de artículo pregunta qué artículo vende; una tecla de función pregunta qué función ejecuta.

En la caja, estos elementos siguen la venta. **Total y cambio** muestra el total que pagar y, una vez pagada la venta en efectivo, el cambio. La cesta muestra cuántas líneas tiene la venta y su importe; las líneas se cambian en la cesta junto a las teclas. **Billetes sugeridos** ofrece los billetes que un cliente puede entregar: toque uno y la venta se paga en efectivo con él, y la caja indica el cambio. El campo de escaneo ocupa su elemento; una disposición sin él mantiene el campo de escaneo encima de las teclas.

**Bonos del estudio** muestra una tecla por cada bono, clase de prueba o sesión suelta que el negocio vende en caja, cuando la función **Bonos de sesiones** está activada. Un producto solo aparece cuando indica el artículo con el que se vende (**Vendido en caja como**, en Datos maestros › Bonos y membresías). Un toque lo añade como un artículo; elija primero el cliente, porque el bono pasa a ser suyo al pagarse la venta.

<!-- anchor: user.money.till-layout.preview -->
#### Vista previa

La vista previa muestra la página en el ancho elegido tal como la caja la dispone, con las proporciones de la caja, y no responde a ningún toque. En una pantalla ancha está junto a la cuadrícula; en un teléfono, **Mostrar la vista previa** la abre bajo la cuadrícula.

<!-- anchor: user.money.till-offline -->
### Cuando la caja está sin conexión

**Público:** Administrador/a · Propietario

Vende en el mostrador y se pierde la conexión: quiere seguir vendiendo y saber que nada se pierde ni se cuenta dos veces.

Active **Vender sin conexión, solo en efectivo** (requiere la función de sesiones de caja). Cuando una llamada al servidor no recibe respuesta, la caja indica **Sin conexión: solo efectivo. Las ventas se guardan en este dispositivo y se envían cuando vuelve la conexión.** y sigue vendiendo solo en efectivo, a los precios que tenía la última vez que estuvo conectada; un artículo sin precio en el dispositivo no se vende. Cada venta se guarda en el dispositivo con el número siguiente de su sesión de caja; el recibo dice **Registrada sin conexión** con ese número y **Sin firmar. Se envía al servidor cuando vuelve la conexión.**: no tiene número de recibo hasta que el servidor lo recibe.

La caja vuelve a buscar la conexión sola, y **Buscar la conexión ahora** lo hace al instante. Cuando vuelve la conexión, las ventas se envían en orden, cada una con el número con que se hizo, de modo que una venta ya recibida nunca se cuenta dos veces. Entonces la caja dice cuántas se registraron y, de cada venta que el servidor rechazó, por qué (por ejemplo, el precio cambió más de lo permitido o el artículo ya no se vende); el efectivo de una venta rechazada permanece en el recuento del cajón. Si la sesión se cerró entretanto, la caja dice: «La sesión se cerró: estas ventas permanecen en el dispositivo para un responsable.» Las ventas permanecen en el dispositivo hasta que un responsable las haya tratado.

Tres ajustes del negocio acotan lo que se acepta: **La caja puede vender sin conexión durante**, **Ventas sin conexión por sesión de caja, como máximo** y **El precio de una venta sin conexión puede variar en**. Si los datos sin conexión del dispositivo no se pueden leer, no se vende nada sin conexión y la caja dice por qué. Los datos escritos por una versión más reciente de la aplicación esperan a que se actualice: no se descarta nada. Si el almacenamiento del dispositivo no respondió, **Volver a leer** lo intenta de nuevo. Los datos legibles que no cuadran los repara un responsable con **Reparar los datos sin conexión**: cada venta que se puede distinguir se conserva una vez y se envía, y dos ventas distintas con un mismo número se retienen. Los datos que no se pueden leer en absoluto los descarta un responsable con **Descartar los datos sin conexión**, tras una advertencia: sus ventas no se envían. Antes de una reparación o un descarte, los datos se guardan aparte en el dispositivo tal como estaban, con quién decidió; si no hay espacio para esa copia, no se descarta nada. Solo quien puede configurar las cajas repara o descarta; a un cajero se le indica que decide un responsable.

**Dónde se guardan las ventas y qué se ha probado.** Guardar una venta, volver a abrir la aplicación, dos ventanas abiertas y la reparación se han probado en el almacenamiento que la aplicación usa de verdad:

| Dispositivo | Guardado en | Probado |
| --- | --- | --- |
| Chrome | el almacenamiento del navegador, cifrado | automáticamente, con cada cambio de la aplicación |
| Edge en un Mac | el almacenamiento del navegador, cifrado | a mano |
| Safari y Firefox | el almacenamiento del navegador, cifrado | todavía no |
| La aplicación en Android, iPhone y iPad | el almacén de claves del dispositivo | todavía no |
| La aplicación en un ordenador Mac, Windows o Linux | el almacén de claves del dispositivo | todavía no |

Donde la tabla dice «todavía no», valen las mismas reglas, pero pruébelo una vez con una venta pequeña antes de confiar en ello.

<!-- anchor: user.money.till.receipts -->
### Tickets y respuestas de tarjeta en la caja

**Público:** Administrador/a · Propietario

Cobra con tarjeta en el mostrador, o una venta debe corregirse después, y quiere ver lo que ha hecho la caja y lo que sigue pendiente.

**Cobrar con tarjeta** pide el total al terminal; la respuesta del terminal decide la venta: **Aceptada** la completa, **Rechazada** deja la cesta para pagarla de otro modo y **Sin respuesta** deja la venta en **A la espera de una respuesta de tarjeta** dentro de **Tickets de caja** (se abre con **Tickets** desde la caja), donde la tarjeta no se vuelve a pedir. Quien puede ver las finanzas registra lo que mostró el terminal y la venta se completa una sola vez.

**Tickets de caja** lista lo que hizo la caja. **Corregir esta venta** emite una corrección como un ticket nuevo que cita el original, por la cantidad de cada línea indicada (como máximo lo que le queda a la línea) con un **Motivo**. **Devolver dinero** devuelve el importe de una corrección (como máximo lo que abona) y los artículos devueltos se registran contra ella; nada se devuelve dos veces.

**Una segunda persona para un reembolso.** Su negocio puede pedir que otra persona apruebe el dinero devuelto: en **Segunda persona para un reembolso**, en los ajustes, está **Nunca** (mientras nadie elija otra cosa), **Siempre** o **Por encima del límite**, con el importe en **Límite de reembolso sin segunda persona**. Cuenta todo lo devuelto por la misma venta, con todas sus correcciones, y para el pago de una factura devuelto, todo lo devuelto en la caja por esa factura. La caja abre entonces la aprobación: elija quién aprueba, y esa persona introduce su PIN en este dispositivo. El reembolso continúa enseguida. **Cancelar** deja el reembolso abierto con todo lo que introdujo. Solo se ofrecen personas que pueden registrar pagos salientes, y nunca usted; tras varios PIN erróneos, sus aprobaciones quedan bloqueadas un tiempo. Si nadie más puede aprobar, usted continúa a solas, y el registro de actividad y la pista de auditoría lo indican. Una caja sin conexión no devuelve dinero: el reembolso espera a que vuelva a estar en línea.

<!-- anchor: user.money.till-tags -->
### Piezas etiquetadas en caja

**Público:** Administrador/a · Propietario

Vende mercancías que llevan una etiqueta, una por pieza o una por lote, y quiere que la caja las registre por su etiqueta y las recoja de la misma forma.

- **Una pieza por su etiqueta.** En caja, la etiqueta de una pieza registra esa pieza: una línea de su artículo que la nombra. Una segunda pieza del mismo artículo se une a la línea. La misma etiqueta leída dos veces se rechaza, porque una pieza se vende una vez. Pagada la venta, la pieza sale del stock como vendida. Una pieza que no está en stock, o que otra caja vendió antes, se rechaza y la caja lo dice.
- **Un lote por su etiqueta.** Con *Etiquetas en caja* activado (Ajustes → Funciones, bajo las sesiones de caja), la etiqueta de un lote registra un artículo de ese lote; cada nueva lectura añade uno a la misma línea.
- **El NFC del teléfono.** Con *Etiquetas en caja* activado, y donde la empresa usa etiquetas, el lector NFC del teléfono está junto al campo de escaneo. Una etiqueta leída va donde va un código escaneado.
- **Recoger una pieza.** Tras una corrección, **Recoger** lista las etiquetas de las piezas que vendió la línea. Marque las piezas que volvieron: vuelven tantas como marque, y cada pieza vuelve una vez. Una pieza nunca vendida, o que ya volvió, se rechaza con su etiqueta. Una pieza que volvió y se vendió de nuevo pertenece a la nueva venta.
- Vender y recoger una pieza por su etiqueta funciona con *Etiquetas en caja* activado o no: un artículo seguido pieza a pieza no se vende de otro modo.

<!-- anchor: user.money.stock.rfid -->
### Etiquetas RFID: una por lote o una por pieza

**Público:** Administrador/a · Propietario

Usted decide si una etiqueta de un artículo designa un lote o una pieza, y qué cuenta una lectura masiva.

Con la función *Etiquetas* activada, un artículo tiene un **modo de etiqueta**, fijado en su grupo y conservado por el artículo mientras no tenga valor propio. Abra los valores de grupo de un artículo (**Etiqueta y valores del grupo** en su página de **Stock → Artículos**) y lea **Etiqueta de este artículo**: dice de dónde viene el valor (*De Bebidas desde el 3 dic.* o *Valor propio*), permite dar al artículo un valor propio, y **Usar el valor del grupo** se lo devuelve.

- **Sin etiquetas.** El artículo no lleva etiqueta.
- **Una etiqueta por lote.** Una etiqueta designa un lote o un bulto: una caja, un cubo, un cartón. Leerla cuenta un lote, nunca una pieza.
- **Una etiqueta por pieza.** Una etiqueta designa una pieza, lo que exige que el artículo se siga pieza a pieza. Bajo **Etiquetas** del artículo, **Piezas etiquetadas una a una (n)** lista cada pieza con su etiqueta.

- Una lectura masiva solo cuenta piezas en los artículos de una etiqueta por pieza. En un artículo de una etiqueta por lote cuenta lotes y muestra la cantidad registrada del lote junto al recuento, nunca como cifra contada.
- El modo de un artículo que ya tiene etiquetas no cambia hasta retirarlas o hasta que su stock sea cero; un cambio del grupo salta entonces el artículo y lo lista como conservado. Una etiqueta de un lugar designa siempre un solo lugar.
- Un código de etiqueta es una etiqueta UHF (EPC; el servidor lee un SGTIN-96 como GTIN y número de serie) o un chip NFC, guardado en hexadecimal mayúsculo y único en la empresa entre artículos, piezas y lugares. Vincular y retirar exigen el derecho a gestionar el stock; leer, el de verlo.

<!-- anchor: user.money.stock.units -->
### Unidades de manipulación

**Público:** Administrador/a · Propietario

Quiere que la mercancía viaje en el palé o la caja en que llegó, o en cajas propias, y aun así saber dónde está cada lote y cada pieza.

Con la función *Unidades de manipulación* activada, abra **Stock → Configuración → Unidades de manipulación**. Una unidad tiene un código propio (y la etiqueta del proveedor cuando llegó en un palé etiquetado), un tipo (palé, caja de cartón, cajón, caja), un lugar y un contenido: artículos con su lote, cantidad y piezas. La lista muestra las unidades abiertas, en un lugar o en todos.

- **Crear una unidad.** Pulse *Crear una unidad*: su código, su tipo, su lugar y lo que contiene. Una unidad solo reclama stock **suelto** en ese lugar (lo que el lugar tiene menos lo que otras unidades ya tienen allí); pedir más se rechaza y dice cuánto hay suelto.
- **Mover.** *Mover* lleva todo el contenido a otro lugar en una sola petición: cada lote y cada pieza conserva su rastro. Si alguien movió o deshizo la unidad desde que la leyó, el movimiento se rechaza y la lee de nuevo.
- **Deshacer.** *Deshacer* deja el contenido donde está, suelto, y la unidad ya no está abierta.
- **Reenvasar en cajas.** *Reenvasar en cajas* saca una cantidad de una unidad y la pone en cajas propias (un número de cajas, una cantidad en cada una). Lo que entra es exactamente lo que salió: el total del stock nunca cambia, y un lote seguido a través del reenvasado se encuentra en ambos lados. Un reenvasado ocurre en un lugar; mueva después las cajas nuevas.

- El stock empaquetado en una unidad no se puede sacar suelto: el servidor lo rechaza y nombra la unidad. Mueva o deshaga primero la unidad.
- El seguimiento de un artículo se elige por artículo (o se hereda de su grupo): sin seguimiento, por lote (con fecha de consumo donde se fije) o por pieza (una etiqueta por pieza).

<!-- anchor: user.money.stock.expiry -->
### El informe de caducidad

**Público:** Administrador/a · Propietario

Quiere saber, en una fecha elegida, qué hay caducado en el stock y qué está a punto de caducar, e imprimirlo.

Con la función *Informe de caducidad* activada, abra **Stock → Informes → Informe de caducidad**. Lista cada lote en stock, y cada pieza de un artículo seguido pieza a pieza, que esté **caducado** en la fecha de referencia (su fecha de consumo preferente es anterior) o que **caduque** a partir de ella, una línea cada uno con el artículo, el lote, el lugar, la cantidad en su unidad y la distancia de su fecha a la de referencia (*hace 6 d*, *hoy*, *en 9 d*). La lista va por fecha y luego por lugar; un lote sin existencias no aparece, y una pieza muestra su etiqueta.

- **Fecha de referencia.** Hoy en el calendario de la empresa, hasta que elija otro día.
- **Qué listar.** *Caducado*, *Por caducar* o *Caducado y por caducar*.
- **Horizonte.** Cuántos días después de la fecha cuentan como por caducar. Vacío, vale el ajuste de la empresa (30 días salvo cambio).
- **Lugar y grupo de artículos.** Solo lo que contiene un lugar, o los artículos de un grupo (con sus subgrupos).

- **Imprimir el informe** abre el motor de informes: vista rápida, guardar o compartir. El informe es el documento `stock_expiry`: su diseño se edita como el de cualquier informe en el diseñador de informes, que también lista sus palabras y sus campos de datos.
- Una lista de más de 2000 líneas se corta y lo dice: acote la fecha, el lugar o el grupo. Basta con poder ver el stock para consultarlo e imprimirlo.

<!-- anchor: user.money.stock.bulkread -->
### Lectura de muchas etiquetas

**Público:** Miembro

Con las funciones *Etiquetas* y *Lectura de etiquetas* activadas, una tarea de recuento ofrece **Leer muchas etiquetas**. Apunte un lector UHF (escribe como un teclado) hacia el estante: cada etiqueta se guarda una vez, por muchas veces que se lea, hasta el máximo de etiquetas de una lectura (**500**, salvo otro valor fijado por su administrador). La hoja muestra, mientras lee, cuántas piezas de cada artículo se encontraron; las etiquetas desconocidas, las piezas que no están en stock y las etiquetas sin pieza se listan aparte.

- Pulse **Detener la lectura** para congelar el total y luego **Rellenar el recuento**. Nada cambia antes, y un reintento responde una sola vez.
- Una línea de un artículo seguido por pieza se cuenta con las piezas de su artículo leídas en su lugar; las demás líneas siguen abiertas. La primera lectura de una línea es definitiva: la etiqueta de una línea ya contada se descarta.
- Quien solo puede contar ve lo leído, nunca lo esperado. Quien gestiona el stock ve además qué piezas esperadas no se leyeron.
- El recuento espera después su aprobación como cualquier recuento; ningún saldo se mueve.
<!-- anchor: user.money.stock.whereis -->
### Dónde está

**Público:** Miembro

Abra una línea de **Stock** para ver **Dónde está** ese artículo (o ese lote): todos los lugares que lo tienen, con la cantidad, la variante y el lote. La mercancía cargada para otro sitio dice de qué lugar a qué lugar. Lo que salió a un cliente o a una pérdida, o volvió, se muestra aparte con el movimiento que lo movió: cada lugar exterior dice cuánto ha salido hacia él o ha entrado desde él. Las piezas de un artículo seguido por pieza se listan con su lugar, su estado y sus etiquetas.

- **Ahora** es lo que el stock tiene en este momento; **En un día…** muestra lo que tenía al acabar ese día, reconstruido desde los movimientos. Mirar no cambia nada.
- La cantidad de arriba es lo que hay en el local: los lugares del negocio suman esa cantidad. La mercancía cargada para otro sitio se cuenta aparte, en camino, y una sola vez.
- En un día pasado la mercancía en camino se muestra como una sola cantidad, sin los traslados con los que viaja; las piezas sí, desde el día en que se siguen (una pieza hecha antes no tiene historial anterior).
- Toque un lugar que tiene un lote para ver **Todos los movimientos** de ese lote, desde la entrega con la que llegó hasta su salida; el botón de cronología de una pieza muestra **Todos los movimientos de esta pieza**. Un documento que no puede ver se nombra por su tipo, nunca se omite.
- **Buscar un código de trazabilidad** (el botón de código arriba en **Existencias**) acepta un código de lote tal como se recibió, el código de la etiqueta de un lote o la etiqueta de una pieza, escrito o escaneado. Lista los lotes y las piezas que lo llevan y las ventas que los tomaron. Toque un lote o una pieza para ver todos sus movimientos; toque una venta para ver lo que tomó esa línea del ticket: cada lote con su cantidad, cada pieza por su etiqueta. Un ticket que no puede ver se nombra por su tipo y no se abre. Si no se encuentra nada, se indica; una búsqueda rechazada o fallida lo indica y puede repetirse.

<!-- anchor: user.money.stock.value -->
### Valor de las existencias y origen de la mercancía

**Público:** Administrador/a · Propietario

Quiere ver cuánto valen las existencias, de dónde vino una entrega y si se pagó.

Abra **Existencias → Informes → Valor de las existencias** (requiere el derecho de gestionar las compras o de leer las finanzas). La página muestra el **coste conocido** de lo que hay, a una fecha, con el momento del cálculo y el número de movimientos. Es un *valor operativo*: los movimientos registrados al coste registrado de cada lote. No es un saldo contabilizado de existencias ni indica coste de ventas.

Las mercancías de coste **desconocido** (un lote recibido sin coste, o sin lote) se listan por cantidad y **no** están en el total; la página dice *Incompleto* mientras existan, y un coste conocido de cero es una línea valorada, no desconocida. Un movimiento registrado después con una fecha anterior cambia un cálculo posterior, nunca los hechos registrados antes.

Abra un movimiento (**Existencias → Movimientos**) y lea **De dónde viene**: la recepción, el pedido, las facturas de proveedor vinculadas a ese pedido, lo que debe cada una y los pagos y reversiones que la liquidan. Solo se muestra lo registrado; nada se empareja por un nombre, una fecha o un importe. Una parte que no puede ver dice *no se le muestra* (no es lo mismo que sin pagar); una parte sin nada registrado dice *sin vincular*; una lista recortada lo dice. Vincular una factura nunca cambia lo que cuesta la mercancía. Abrirlo no cambia nada.

<!-- anchor: user.money.stock.reversals -->
### Devoluciones, correcciones y recuentos

**Público:** Administrador/a · Propietario

Quiere recuperar mercancías, deshacer un movimiento o corregir una cifra errónea en la estantería, sin reescribir la historia.

Abra un movimiento en **Existencias → Movimientos**. Donde la función *Devoluciones y correcciones* esté activa y su rol pueda mover existencias, la página dice cuánto de ese movimiento se puede aún revertir y ofrece: **Devolución del cliente** (para una venta), **Devolución al proveedor** (para una entrega) o **Corregir este movimiento** (para los demás). El formulario muestra lo que se movió y lo que queda antes de confirmar. Una devolución al proveedor sale del lugar donde están ahora las mercancías; las que vuelven de un cliente regresan al lugar que elija, en el día que indique, y puede anotar su estado. Una corrección es un movimiento inverso, y una corrección puede corregirse a su vez. Si corrige la devolución de la mercancía de una factura anulada, el cliente la tiene de nuevo: consulte [La mercancía de una factura anulada](#la-mercancía-de-una-factura-anulada).

Si los artículos salieron con una entrega de un pedido que todavía admite entregas, una devolución del cliente también pregunta **¿Qué ocurre con estos artículos?** Con **Se envían de nuevo**, la cantidad vuelve a estar abierta en el pedido; con **El asunto queda cerrado**, no. El movimiento muestra cada devolución y dice qué artículos se envían de nuevo. El mismo formulario se abre desde el pedido: consulte [Pedidos de clientes](#pedidos-de-clientes).

**Recuentos.** Donde la función *Recuentos de stock* esté activa, **Existencias → Recuentos de stock** lista lo contado frente a lo que el registro tenía. **Contar** registra un artículo en un lugar y no mueve nada: el recuento espera a alguien que pueda aprobar ajustes, y lo dice. La aprobación aplica exactamente la diferencia, y solo si el stock no se ha movido desde el recuento; si no, dice que hay que volver a contar. Quien contó no aprueba su propio recuento mientras otra persona pueda; el propietario de un negocio de una sola persona hace ambas cosas.

**Conviene saber**

- Una devolución o corrección nunca supera lo que permite el movimiento que revierte, cuantas veces se envíe.
- No hace ningún pago, reembolso ni abono: si hay dinero de por medio, corríjalo en la factura o en el pago al proveedor.
- Enviar el mismo formulario otra vez tras una respuesta perdida lo registra una sola vez.

<!-- anchor: user.money.stock.cycle -->
### Recuentos cíclicos

**Público:** Administrador/a · Propietario

Quiere revisar partes de las existencias según un calendario, con la tienda abierta, sin un inventario completo.

Abra **Existencias → Recuentos cíclicos** (las funciones *Recuentos de existencias* y *Recuentos cíclicos* deben estar activas). La página tiene hasta tres pestañas.

- **Por contar** lista las tareas. Quien tiene el derecho de contar (o gestiona las existencias) abre una tarea y la cuenta **a ciegas**: cada línea dice qué contar y dónde, nunca lo que espera lo registrado, para que la cifra no influya en el recuento. Escanee o escriba un código de barras para encontrar la línea, luego **Contar** e introduzca lo que encontró, u **Omitir** con un motivo. Quien solo puede contar sabe que la línea está contada, nada más; quien gestiona las existencias conoce la diferencia. La tarea está completa cuando cada línea está contada u omitida.
- **Planes** (para quien gestiona las existencias) dicen qué contar y cuándo: *Ubicaciones* (con todo lo que contienen), *Artículos* o *Alto valor* (mercancías de valor mínimo un umbral, el suyo o el de la empresa), una vez o cada n días desde un día de vencimiento. Cuando un plan vence, crea una tarea con sus líneas; el mismo día nunca crea dos.
- **Historial** dice, para cada artículo en cada ubicación, cuándo se contó por última vez y cuántos recuentos fueron exactos.

Una línea contada es un recuento de los *Recuentos de existencias*: espera a alguien que pueda aprobar ajustes, y solo un recuento aprobado cambia un saldo, aplicando exactamente su diferencia y solo si las existencias no se han movido desde entonces. Una tarea aún abierta pasados los días de retraso de la empresa genera un aviso en la bandeja, que abre esta página; termina cuando la tarea se completa.

<!-- anchor: user.money.amounts -->
### Cómo se muestran los importes

**Público:** Todos

Quiere leer una cifra sin dudar de lo que incluye.

**Conviene saber**

- Los importes usan la moneda de su espacio y su formato de números, por ejemplo 1234,50 €. Una factura conserva la moneda en la que se emitió.
- En el extracto, los cargos llevan un signo menos y los pagos y créditos un signo más. Un saldo en rojo es dinero que usted debe.
- Cuando un precio incluye IVA, lo indica, por ejemplo «IVA 20 % incl.». El PDF de la factura detalla el IVA que contiene.
- Si su espacio no cobra IVA, no se muestra ningún IVA.
- Los días se muestran en jornadas completas y medias jornadas.

**Véase también:** [Consulte su extracto](#consulte-su-extracto) · [Sus facturas](#sus-facturas)

<!-- anchor: user.money.finances -->
### Sus finanzas en todos sus espacios

**Público:** Miembro

Pertenece a varios espacios y quiere ver todas sus facturas, pagos y recordatorios en un solo lugar.

<p><img src="images/user-money-finances.es.bee5c9eb1.jpg" width="280"></p>

**Pasos**

1. Abra [Mis finanzas](https://fdittgen-png.github.io/deskilo/#/me/data?view=finances) en Yo: están en **Mis datos**, detrás de su foto. Desde las finanzas de un espacio, la tarjeta **Sus finanzas en todos sus espacios** también lleva allí.
2. Elija **Pendiente**, **Pagadas**, **Pagos** o **Recordatorios**.
3. Si pertenece a varios negocios, pulse uno en la misma línea para ver solo sus documentos. El periodo y el tipo de documento están encima, al final de la línea.
4. Pulse una factura para abrirla en el negocio que la emitió. **Pagar** la paga en línea; **He pagado**, en su menú de los tres puntos, indica que la pagó de otra manera. En un teléfono, **Pagar** también está en ese menú.

**Conviene saber**

- **Pendiente** pone primero lo vencido y después lo que está por pagar. Dice «Nada que pagar — está al día» cuando no debe nada.
- **Su saldo a favor** aparece allí al final: las facturas rectificativas que una empresa aún debe devolverle, cada una con lo que queda de ella, y su suma encima de la lista. Una que solo redujo una factura que usted no había pagado está en **Pagadas** y dice **Descontada de la factura**.
- **Recordatorios** enumera los recordatorios que ha recibido, con su nivel.
- Desde la misma pantalla se accede al historial completo, al uso y a otros servidores.
- Una factura aún por pagar muestra **Referencia que indicar**: la referencia impresa en la factura, fijada al emitirla. Cópiela con el botón de copiar e indíquela en su transferencia, para que la empresa encuentre su pago en su extracto. Una factura más antigua, o de un servidor que no la indica, no muestra ninguna.
- Cuando elige **He pagado**, la confirmación pide el **Día de la transferencia**: hoy, en la zona horaria de la empresa, salvo que lo cambie. Un día que aún no ha llegado se rechaza.

**Véase también:** [Sus facturas](#sus-facturas)

<!-- anchor: user.money.finances.billed -->
### Facturas que una empresa emitió a su nombre como cliente

**Público:** Miembro

Una empresa que le factura puede darle un código para que lea lo que le factura desde su propia cuenta, sin unirse a ella.

**Pasos**

1. Abra [Mis finanzas](https://fdittgen-png.github.io/deskilo/#/me/data?view=finances), toque los tres puntos de arriba y elija **Usar un código de facturación**.
2. Introduzca el código y elija **Comprobar el código**. Verá qué empresa le invita y a nombre de quién emite sus facturas.
3. Elija **Aceptar**. Las facturas aparecen en **Facturado como cliente**.

**Conviene saber**

- Las facturas se enumeran por empresa y por deudor: quien compra a título personal y para una empresa tiene dos listas, y dos deudores de una misma empresa nunca se suman. Los importes de monedas distintas tampoco se suman.
- Estas facturas no se cuentan con lo que debe como miembro y no figuran en sus listas de miembro ni en sus exportaciones.
- Un código que no puede usarse (erróneo, caducado, retirado o ya tomado por otra cuenta) recibe siempre la misma respuesta: pida uno nuevo a la empresa.
- Aceptar no le hace miembro de la empresa. La empresa puede terminar el acceso, y usted también; al terminar no se borra nada.
- Si ya pagó, elija **Declarar como pagado** junto al deudor y confirme: las facturas abiertas se declaran pagadas para ese deudor, y la empresa confirma el pago. Si la empresa lo rechaza, se muestra el motivo y no se registra nada; si la respuesta se pierde, declare de nuevo.
- Para pagar en línea, elija **Pagar** junto al deudor y confirme: el pago se abre para ese deudor por lo que aún deben sus facturas abiertas, con el proveedor de pagos de la empresa. Si la empresa no acepta pagos en línea, se le indica; un pago interrumpido puede continuarse desde las mismas facturas.

**Véase también:** [Sus finanzas en todos sus espacios](#sus-finanzas-en-todos-sus-espacios)

<!-- anchor: user.money.finances.standalone -->
### Pagar facturas sin mes

**Público:** Miembro

Una empresa le ha emitido facturas que no pertenecen a ningún mes. Cada una se paga con su propio **Pagar**, o varias juntas.

**Pasos**

1. Abra [Mis finanzas](https://fdittgen-png.github.io/deskilo/#/me/data?view=finances) y marque las facturas sin mes que quiere pagar juntas. Son de una empresa y una moneda.
2. La página indica cuántas ha marcado y su total: junto a la lista en una pantalla ancha, debajo de ella en un teléfono. Elija **Pagar** para pagar en línea, o **He pagado** si ya pagó de otra manera.
3. La confirmación enumera las facturas y un único total. Confirme: se abre un pago o se envía una sola declaración.

**Conviene saber**

- Las facturas sin mes y las mensuales no se pagan nunca juntas: una vez marcado un tipo, no se puede marcar el otro, y una línea lo dice. Si la empresa rechaza igualmente una mezcla, se le informa y no se cobra nada.
- El importe es lo que las facturas aún deben. Si cambió, actualice e inténtelo de nuevo.
- Si la respuesta se perdió por el camino, elija **Pagar** otra vez: es el mismo pago, encontrado de nuevo, nunca un segundo. Un pago solo figura como pagado cuando la empresa lo ha recibido.
- El dinero se contabiliza en el mes en que llega. Lo que una factura no toma sigue siendo su crédito en la empresa hasta que se asigne.
- Una empresa cuyo servicio de pago es demasiado antiguo lo dice antes de enviar nada.

**Véase también:** [Sus finanzas entre espacios](#sus-finanzas-en-todos-sus-espacios)

<!-- anchor: user.money.businesses -->
### Sus negocios de un vistazo

**Público:** Administrador/a · Propietario

Usted dirige o gestiona uno o varios negocios y quiere ver, desde Yo, lo que cada uno tiene aún por cobrar y lo que debe pagar.

**Pasos**

1. Abra [Mis finanzas](https://fdittgen-png.github.io/deskilo/#/me/data?view=finances) en Yo.
2. Elija **Mis negocios**, junto a **Recordatorios**. Esta opción aparece si puede leer las finanzas de un negocio. Cada negocio tiene una tarjeta con un bloque por moneda: **Por cobrar**, **Declarado, pendiente de confirmación**, **Recibido, aún sin conciliar** y **Pendiente de aprobación**.
3. Toque una cifra para ver las facturas que la forman, **Mostrar más** si hay más, y toque una factura para abrirla en su negocio.
4. Bajo **Por pagar**, **Proveedores** y **Gastos debidos a miembros** se listan por separado; toque cualquiera para ver las obligaciones que lo forman.

**Conviene saber**

- Las monedas nunca se suman, y nada se compensa con lo que el negocio debe. Un reembolso debido a clientes (**Reembolsos debidos a clientes**) es una línea aparte.
- Un importe por pagar retenido forma parte de lo que queda, no se añade.
- Un negocio que no se pudo leer lo dice, con **Reintentar**; eso no significa que no se deba nada. Un negocio cuyas finanzas no puede leer no aparece.
- Ser cliente de un negocio no da acceso a sus cifras. Abrir una fila solo le lleva al negocio: lo que puede hacer allí lo decide su rol.

**Véase también:** [Sus finanzas en todos sus espacios](#sus-finanzas-en-todos-sus-espacios)

<!-- anchor: user.money.invoicing -->
### La facturación de un vistazo

**Público:** Administrador/a de facturación · Propietario

Emite y reclama las facturas de todo el espacio y quiere saber por dónde empezar.

<p><img src="images/user-money-invoicing--summary.en.b37e2c0fb.jpg" width="280"></p>

*Por cobrar*

<details>
<summary>Captura completa (en inglés)</summary>

<p><img src="images/user-money-invoicing.en.b37e2c0fb.jpg" width="280"></p>

</details>

**Pasos**

1. Abra [Facturación](https://fdittgen-png.github.io/deskilo/#/invoices).
2. Lea **Por cobrar**: lo que está **Vencido** y lo que está **Aún no vencido**.
3. Avance por **Pendiente**: cada entrada se abre con **Ver**, hasta que dice **Todo está al día.**
4. Debajo, lea los clientes y sus facturas; pulse **Nueva** para una sola factura y **Más** para las demás herramientas.

**Conviene saber**

- Una factura nunca se edita ni se borra. Una errónea se corrige con una factura sustitutiva.
- Toda la rutina, desde facturar el mes hasta conciliar los pagos y pagar las notas de crédito, está en el capítulo 08: empiece por [La pantalla de Facturación](#la-pantalla-de-facturación).

**Véase también:** [Facturar el mes](#facturar-el-mes) · [Reglas de recordatorio](#reglas-de-recordatorio)

<!-- anchor: user.space.overview -->
## Su espacio, configurado por usted (Ajustes del espacio)

Este capítulo está dirigido a quienes dirigen un espacio: propietarios, copropietarios y los administradores en quienes confían para los ajustes. Aquí usted dibuja las plantas, decide quién puede entrar y cuándo, elige qué funciones existen, da al espacio su aspecto y sus palabras, y hace una copia de todo.

En este capítulo:
- [Dibuje sus plantas, salas y mesas](#editor-del-espacio-añadir-renombrar-y-eliminar-plantas)
- [Invite a personas con el ID del espacio](#el-id-del-espacio)
- [Indique cuándo está abierto el espacio](#días-de-apertura)
- [Active y desactive funciones](#activar-o-desactivar-procesos-enteros)
- [Rellene los ajustes del espacio](#país)
- [Dé al espacio sus colores y sus palabras](#vocabulario)
- [Decida quién puede hacer qué](#la-matriz-de-roles)
- [Ponga en marcha una tableta de pared y credenciales](#modo-quiosco-una-tableta-de-pared-para-registrar-la-llegada)
- [Mantenga una biblioteca de documentos](#añadir-un-documento-a-la-biblioteca)
- [Exporte e importe el espacio](#exportar-el-espacio-xml)

> **Consejo** La mayoría de las pantallas de este capítulo están en el menú, bajo **Espacio**, **Disponibilidad**, **Funciones** y **Roles**. Cada entrada solo aparece a quien tiene el permiso necesario, y algunas solo mientras su función está activada. Un administrador solo ve estas pantallas si el propietario le ha dado el permiso en la matriz de roles.

<!-- anchor: user.space.editor.levels -->
### Editor del espacio: añadir, renombrar y eliminar plantas

**Público:** Propietario · Administrador/a

Usted quiere dar al edificio sus plantas, en el orden que la gente espera. El **Editor del espacio** enumera todas las plantas del espacio.

<p><img src="images/user-space-editor-levels.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. Abra [Editor del espacio](https://fdittgen-png.github.io/deskilo/#/editor), o toque **Editar espacio** en la pantalla Reservar.
2. Toque **Añadir planta**, escriba el nombre y toque **Guardar**.
3. Arrastre el tirador a la izquierda de una planta para cambiar el orden.
4. Toque los tres puntos (**Acciones de la planta**) para **Cambiar nombre…** o **Eliminar** una planta.
5. Toque una planta para dibujar en ella.

**Conviene saber**

- Eliminar una planta borra todas las oficinas, mesas y asientos que contiene. La confirmación indica qué ocurre con las reservas que apuntan a ellos.
- La línea bajo cada planta le dice si es **Reservable por completo** o **No reservable por completo**.
- Sin ninguna planta, el editor dice **Aún no hay plantas. Añada la primera planta de su espacio.**

**Véase también:** [Reservar una planta entera](#permitir-reservar-una-planta-entera) · [Dibujar salas, mesas y asientos](#dibujar-salas-mesas-y-asientos)

<!-- anchor: user.space.editor.level-booking -->
### Permitir reservar una planta entera

**Público:** Propietario · Administrador/a

Usted quiere que un equipo pueda ocupar una planta completa durante un día.

<p><img src="images/user-space-editor-level-booking.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. En el [Editor del espacio](https://fdittgen-png.github.io/deskilo/#/editor), toque el botón de capas en la fila de la planta.
2. Active **Reservable por completo**.
3. Escriba el **Precio por media jornada**.
4. Toque **Guardar**.

**Conviene saber**

- El botón de capas aparece relleno cuando la planta es reservable por completo.
- Reservar una planta, oficina o mesa entera exige además la función **Reservas de mesa, oficina y planta**. Cada miembro necesita el derecho de reservar plantas; los administradores lo tienen automáticamente. Véase [Un interruptor de función](#un-interruptor-de-función).

**Véase también:** [Propiedades de oficinas y mesas](#dar-nombre-y-precio-a-una-oficina-o-una-mesa)

<!-- anchor: user.space.editor.rooms -->
### Dibujar salas, mesas y asientos

**Público:** Propietario · Administrador/a

Usted quiere que el plano en pantalla se parezca a la planta real. Todo está dentro de una sala: dibuja una sala, coloca mesas en ella y después asientos en las mesas.

<p><img src="images/user-space-editor-rooms.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. Abra una planta desde el [Editor del espacio](https://fdittgen-png.github.io/deskilo/#/editor). Una planta vacía ofrece **Dibujar la primera sala**.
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

**Véase también:** [Propiedades del asiento](#configurar-un-asiento) · [Transparencia de mesas](#transparencia-de-mesas)

<!-- anchor: user.space.editor.office -->
### Dar nombre y precio a una oficina o una mesa

**Público:** Propietario · Administrador/a

Usted quiere que una sala o una mesa tenga su propio nombre y que se pueda reservar de una sola vez.

<p><img src="images/user-space-editor-office.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. Seleccione la oficina o la mesa en la planta y toque **Propiedades**.
2. Cambie **Nombre de la oficina** (o **Nombre de la mesa**).
3. Active **Reservable en su totalidad** si alguien puede reservarla entera, con todo lo que contiene.
4. Escriba el **Precio por media jornada** que aparece.
5. Toque **Guardar**.

**Conviene saber**

- El campo del precio solo aparece mientras el interruptor está activado.
- Una sala reservable en su totalidad solo puede reservarse mientras no haya nada reservado dentro de ella.

**Véase también:** [Reservar una planta entera](#permitir-reservar-una-planta-entera) · [Propiedades del asiento](#configurar-un-asiento)

<!-- anchor: user.space.rental -->
### Alquilar un espacio

**Público:** Propietario · Administrador/a de facturación

Alquila una planta, una oficina, una mesa o un puesto de su empresa a una sociedad que no es miembro, por un número de horas, medias jornadas, días, semanas, meses o años, o por un tiempo libre, y quiere reservarlo y cobrarlo en un solo paso.

**Pasos**

1. Active **Alquiler de espacios** (con **Clientes facturados**) en la página de funciones.
2. Abra [Espacios y alquileres](https://fdittgen-png.github.io/deskilo/#/money/space-rental), en **Ventas y cobros** o desde la tarjeta **Tarifas de alquiler** en la página **Datos maestros**, y toque el espacio en **Espacios y tarifas**. **Añadir un precio** para cada línea de su tarifa: una **Unidad**, el tramo que cubre (**Desde**, **Hasta**; un **Hasta** vacío no tiene fin), **Por unidad** o **En total**, y su **Precio**. Por ejemplo: día 1–4 a 120 € cada uno, día desde 5 a 100 € cada uno, semana desde 1 a 450 € cada una.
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
- Con **Alquilar y facturar**, la factura de un alquiler repetido toma las fechas del mes de la primera. Las fechas posteriores esperan: cuando llega su día, el cliente está en **Pendiente**, en [Facturación](https://fdittgen-png.github.io/deskilo/#/invoices).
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

<p><img src="images/user-space-editor-seat.es.b8fa17aa9.jpg" width="280"></p>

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

**Véase también:** [Registro con credencial NFC](#registro-con-credencial-nfc)

<!-- anchor: user.workspace.code -->
### El ID del espacio

**Público:** Propietario · Administrador/a

Usted quiere que la gente encuentre su espacio y pida unirse. La pantalla **ID del espacio y QR** muestra la invitación de miembro: un código QR y el ID que hay detrás.

<p><img src="images/user-workspace-code.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. Abra [ID del espacio y QR](https://fdittgen-png.github.io/deskilo/#/workspace-code). Se muestra la pestaña **Invitación de miembro**.
2. Toque **Copiar ID** para pegar el ID donde quiera, o **Compartir como PNG** para imprimir o publicar el código QR.
3. Para elegir un ID fácil de recordar, toque **Cambiar el ID del espacio**, escriba de 4 a 20 letras o dígitos y toque **Guardar**.

**Conviene saber**

- El ID es único en todo DesKilo. Si ya está en uso, o no tiene de 4 a 20 letras o dígitos, la app dice **ID rechazado**.
- Quien escanea el código o escribe el ID pide unirse como miembro. Nadie entra sin aprobación.
- Cuando cambia el ID, el anterior deja de funcionar. Vuelva a imprimir el código QR.
- La pestaña **Invitación de administrador/a** es para propietarios y copropietarios.

**Véase también:** [Invitación de administrador/a](#invitar-a-un-administrador) · [Invitar a alguien](#invitar-a-alguien-con-un-mensaje)

<!-- anchor: user.workspace.code.admin -->
### Invitar a un administrador

**Público:** Propietario

Usted quiere incorporar a una persona que le ayude a dirigir el espacio. La pestaña **Invitación de administrador/a** le da un código para una sola persona.

<p><img src="images/user-workspace-code-admin.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. Abra [ID del espacio y QR](https://fdittgen-png.github.io/deskilo/#/workspace-code) y toque **Invitación de administrador/a**.
2. Entregue el código, o su QR, a la persona a quien va destinado.
3. Para el siguiente administrador, toque **Nuevo código de administrador/a**.

**Conviene saber**

- El código admite a una persona como administrador y después caduca.
- No existe una invitación de propietario. Solo un propietario puede conceder la propiedad, en **Miembros y planes**.

**Véase también:** [El ID del espacio](#el-id-del-espacio) · [La matriz de roles](#la-matriz-de-roles)

<!-- anchor: user.workspace.code.invite -->
### Invitar a alguien con un mensaje

**Público:** Propietario · Administrador/a

Usted quiere enviar una invitación amable y ya redactada en lugar de un código a secas.

<p><img src="images/user-workspace-code-invite.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. En [ID del espacio y QR](https://fdittgen-png.github.io/deskilo/#/workspace-code), toque **Invitar a alguien**.
2. Rellene **Nombre (opcional)**, **Apellido (opcional)** y, si quiere, el número de teléfono.
3. En **Roles al llegar**, toque cualquier rol que esta persona deba recibir al unirse.
4. Elija el **Idioma del mensaje**.
5. Envíelo con **WhatsApp**, **SMS** o **Compartir…**.

**Conviene saber**

- El mensaje explica los pasos: descargar, crear una cuenta, unirse. Está escrito en el idioma que elija y parte del definido como [Idioma del espacio](#idioma-del-espacio).
- Cada mensaje lleva su propio código personal. Puede escribir su propio texto en [Mensaje de invitación](#mensaje-de-invitación).

**Véase también:** [El ID del espacio](#el-id-del-espacio)

<!-- anchor: user.workspace.availability.open-weekdays -->
### Días de apertura

**Público:** Propietario · Administrador/a con el permiso

Usted quiere que el espacio esté abierto solo los días en que trabaja. La pantalla **Disponibilidad** empieza con los días de la semana.

<p><img src="images/user-workspace-availability--open-weekdays.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. Abra [Disponibilidad](https://fdittgen-png.github.io/deskilo/#/availability).
2. En **Días de apertura**, toque un día para abrirlo o cerrarlo.

**Conviene saber**

- Al menos un día de la semana debe quedar abierto.
- Se rechaza una reserva que toque un día de la semana cerrado, y el plano dibuja ese día como cerrado.

**Véase también:** [Días de cierre](#días-de-cierre) · [Granularidad](#granularidad)

<!-- anchor: user.workspace.availability.granularity -->
### Granularidad

**Público:** Propietario · Administrador/a con el permiso

Usted quiere que las reservas sigan un ritmo adecuado a su espacio: medios días, días completos o la hora que se quiera.

<p><img src="images/user-workspace-availability--granularity.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. Abra [Disponibilidad](https://fdittgen-png.github.io/deskilo/#/availability).
2. En **Granularidad de las reservas**, elija la forma de una reserva.

**Conviene saber**

- Las opciones son **Franja horaria libre**, **Franjas de 5 minutos**, **Franjas de 15 minutos**, **Franjas de 30 minutos**, **Franjas de 1 hora**, **Medios días (mañana y tarde)**, **Solo días completos** y **Horas reales (de–a exacto, medias/jornadas como atajos)**. **Horas reales** aparece cuando la función **Horario laboral** está activada.
- El plano, la hoja de reserva, un código escaneado y el quiosco ofrecen solo lo que permite la granularidad.

**Véase también:** [Horario de trabajo](#horario-de-trabajo)

<!-- anchor: user.workspace.availability.working-hours -->
### Horario de trabajo

**Público:** Propietario · Administrador/a con el permiso

Usted quiere que una mañana, una tarde y un día signifiquen lo mismo en todas partes.

<p><img src="images/user-workspace-availability--working-hours.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. Abra [Disponibilidad](https://fdittgen-png.github.io/deskilo/#/availability).
2. En **Horario de trabajo**, toque **Inicio de la jornada**, **Límite de media jornada** y **Fin de la jornada** y fije cada hora.
3. Con la granularidad de horas reales, fije también **Horas facturadas como media jornada** y **Horas facturadas como jornada completa**.

**Conviene saber**

- Las ventanas de media jornada y de jornada completa en las reservas, el registro de llegada y la facturación siguen este horario.
- La pequeña etiqueta bajo el título dice si el horario es el predeterminado del producto, viene de una plantilla o es suyo. **Volver a la plantilla** y **Volver al valor predeterminado** lo recuperan.
- La jornada debe seguir un orden: inicio, después el límite de media jornada y después el fin.
- Esta sección forma parte de la función **Horario de trabajo**.

**Véase también:** [Fuera del horario de apertura](#fuera-del-horario-de-apertura)

<!-- anchor: user.workspace.availability.closure-days -->
### Días de cierre

**Público:** Propietario · Administrador/a con el permiso

Usted quiere cerrar el espacio por una fiesta, una semana de agosto o un día para el fontanero, sin que nadie pueda reservar.

<p><img src="images/user-workspace-availability--closure-days.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. Abra [Disponibilidad](https://fdittgen-png.github.io/deskilo/#/availability) y vaya a **Días de cierre**.
2. Toque **Añadir día de cierre**, elija la fecha y, si quiere, un **Motivo (opcional)**.
3. Para quitar uno, toque la papelera que hay a su lado.

**Conviene saber**

- Se rechaza una reserva en un día de cierre y se muestra el motivo.
- Los días que ya están facturados no pueden convertirse en días de cierre con el generador de días festivos.

**Véase también:** [Días festivos](#días-festivos)

<!-- anchor: user.workspace.availability.public-holidays -->
### Días festivos

**Público:** Propietario · Administrador/a con el permiso

Usted quiere todos los días festivos de un año como días de cierre de una sola vez.

**Pasos**

1. En [Disponibilidad](https://fdittgen-png.github.io/deskilo/#/availability), bajo **Días de cierre**, toque **Añadir días festivos**.
2. Use las flechas para elegir el año. La hoja enumera las fechas que se convertirían en días de cierre.
3. Toque el botón de abajo para crearlos.
4. ¿Prefiere una lista de datos abiertos? Toque **Importar días festivos (datos abiertos)**, elija la región y confirme.

**Conviene saber**

- No se crea nada antes de que confirme, y los días que ya existen aparecen marcados.
- Los meses que ya están facturados se omiten.
- Estas entradas aparecen cuando la función **Días festivos** está activada. **Importar días festivos (datos abiertos)** requiere además la función **Importar días festivos**.
- Volver a importar el mismo año y la misma región muestra primero lo que cambió la fuente de datos abiertos: días renombrados, días que ya no indica (se quedan hasta que los quite) y fechas indicadas dos veces. Sus propios días de cierre nunca se sobrescriben, y los días nuevos empiezan sin marcar para que un festivo en el que abre siga abierto. Cada día importado muestra su fuente, año, región y última confirmación.

**Véase también:** [Días de cierre](#días-de-cierre)

<!-- anchor: user.workspace.availability.policies -->
### Políticas de reserva

**Público:** Propietario · Administrador/a con el permiso

Usted quiere flexibilizar o endurecer las reglas de reserva. Lo que fije aquí vale para todas las formas de reservar: la app, un código escaneado y el quiosco.

<p><img src="images/user-workspace-availability--policies.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. Abra [Disponibilidad](https://fdittgen-png.github.io/deskilo/#/availability) y vaya a **Políticas de reserva**.
2. Active o desactive las políticas que quiera.
3. En **Fuera del horario de apertura** y **Límites de reserva**, fije el resto.

**Conviene saber**

- Los dos interruptores están desactivados por defecto.
- Esta sección forma parte de la función **Políticas de reserva**.
- La línea **Lo que el plano distingue**, debajo, explica los estados que los miembros ven en el plano.

**Véase también:** [Permitir reservas pasadas](#permitir-reservas-pasadas) · [Los administradores pueden hacer el check-out de los miembros](#los-administradores-pueden-hacer-el-check-out) · [Límites de reserva](#límites-de-reserva)

<!-- anchor: user.workspace.availability.allow-past -->
### Permitir reservas pasadas

**Público:** Propietario · Administrador/a con el permiso

Usted quiere que los miembros puedan registrar una reserva a posteriori, en un espacio que anota la asistencia más tarde.

**Pasos**

1. En [Disponibilidad](https://fdittgen-png.github.io/deskilo/#/availability), bajo **Políticas de reserva**, active **Permitir reservas pasadas**.

**Conviene saber**

- Desactivada, se rechaza una reserva que ya terminó en un día anterior.
- Reservar una franja anterior el mismo día siempre está permitido.

**Véase también:** [Políticas de reserva](#políticas-de-reserva)

<!-- anchor: user.workspace.availability.admin-checkout -->
### Los administradores pueden hacer el check-out

**Público:** Propietario · Administrador/a con el permiso

Usted quiere que el personal cierre la sala por la tarde y ponga fin a los registros de llegada que la gente olvidó.

**Pasos**

1. En [Disponibilidad](https://fdittgen-png.github.io/deskilo/#/availability), bajo **Políticas de reserva**, active **Los administradores pueden hacer el check-out de los miembros**.

**Conviene saber**

- Desactivada, el check-out es estrictamente personal.
- Activada, un administrador puede poner fin al registro de llegada en curso de un miembro.

**Véase también:** [Políticas de reserva](#políticas-de-reserva)

<!-- anchor: user.workspace.availability.outside-hours -->
### Fuera del horario de apertura

**Público:** Propietario · Administrador/a con el permiso

Usted quiere decir qué ocurre cuando alguien llega temprano o se queda hasta tarde. Una sola respuesta vale para todas las granularidades.

<p><img src="images/user-workspace-availability--outside-hours.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. En [Disponibilidad](https://fdittgen-png.github.io/deskilo/#/availability), busque **Fuera del horario de apertura**.
2. Elija **Desactivado**, **Solo espontáneo**, **Libre** o **De pago**.

**Conviene saber**

- **Desactivado**: nada fuera del horario, ni reserva anticipada ni llegada sin reserva.
- **Solo espontáneo**: los registros de llegada sin reserva siguen siendo posibles, horas extra de la tarde incluidas, pero se rechaza reservar con antelación fuera del horario.
- **Libre**: permitido, nunca se cuenta ni se cobra.
- **De pago**: permitido y contado como un uso normal, salvo un día en que el miembro ya tenga una reserva ordinaria.
- Una reserva que toque el horario de trabajo es una reserva ordinaria.

**Véase también:** [Horario de trabajo](#horario-de-trabajo)

<!-- anchor: user.workspace.availability.limits -->
### Límites de reserva

**Público:** Propietario · Administrador/a con el permiso

Usted quiere decir con cuánta antelación se puede reservar, cuán corta o larga puede ser una reserva y cuántas puede tener cada persona a la vez.

<p><img src="images/user-workspace-availability--limits.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. En [Disponibilidad](https://fdittgen-png.github.io/deskilo/#/availability), busque **Reservas simultáneas por miembro** y use los botones de menos y más.
2. En **Límites de reserva**, fije el **Horizonte de reserva**, la **Serie más larga**, la **Duración mínima** y la **Duración máxima**.

**Conviene saber**

- **Serie más larga** es cuántos días después de su primera reserva puede durar una reserva periódica (180 días salvo que lo cambie). Un final posterior se rechaza.
- **Reservas simultáneas por miembro** es cuántas reservas superpuestas puede tener un miembro. Con 1 solo tiene un lugar a la vez.
- Una reserva termina el día en que empieza, de modo que un día completo es lo más largo que puede ser.
- El mínimo no puede superar el máximo; de lo contrario no se aceptaría ninguna reserva. La pantalla se lo advierte.
- Cada rechazo nombra el límite y su valor.

**Véase también:** [Políticas de reserva](#políticas-de-reserva)

<!-- anchor: user.features.processes -->
### Activar o desactivar procesos enteros

**Público:** Propietario · Copropietario

Usted quiere una vista de conjunto de lo que puede hacer el espacio y activar un área entera de una vez. La pantalla **Funciones** se abre con una tarjeta por cada proceso de negocio.

<p><img src="images/user-features-processes.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. Abra [Funciones](https://fdittgen-png.github.io/deskilo/#/features). Se muestra la vista **Procesos**.
2. Lea cada tarjeta: su estado, cuántos subprocesos están activos y cuántas funciones están activadas.
3. Abra una tarjeta y toque **Activar** o **Desactivar** para el proceso entero o un subproceso.
4. Lea la vista previa y confirme.

**Conviene saber**

- Una tarjeta está **Activa** cuando todas sus funciones funcionan, **Parcial** cuando algunas lo hacen, **Disponible** cuando aún no hay ninguna activada y **Requiere atención** cuando una función está activada pero espera un requisito que está desactivado.
- Los filtros **Todos**, **Activo**, **Disponible** y **Requiere atención** acotan las tarjetas, y **Buscar procesos y funciones** llega a todo.
- La vista previa enumera lo que se activa, lo que es **También necesarias** de otro proceso y lo que ya está activado. Desactivar algo que otras funciones necesitan se rechaza hasta que usted elija qué ocurre con ellas.

**Véase también:** [Un interruptor de función](#un-interruptor-de-función)

<!-- anchor: user.features.switch -->
### Un interruptor de función

**Público:** Propietario · Copropietario

Usted quiere activar o desactivar una sola función.

<p><img src="images/user-features-switches.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. Abra [Funciones](https://fdittgen-png.github.io/deskilo/#/features) y toque **Interruptores**.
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

**Véase también:** [Activar o desactivar procesos enteros](#activar-o-desactivar-procesos-enteros)

<!-- anchor: user.workspace.settings.business-kind -->
### ¿Qué tipo de negocio es?

**Público:** Propietario · Administrador/a con el permiso

Lleva un estudio, una consulta o un salón en lugar de un espacio de coworking y quiere que la aplicación se adapte. La guía de configuración lo pregunta en su primer paso; aquí puede cambiarlo más tarde.

<p><img src="images/user-workspace-settings--business-kind.es.b800f8256.jpg" width="280"></p>

**Pasos**

1. Abra [Espacio](https://fdittgen-png.github.io/deskilo/#/workspace-settings?section=business), sección **Negocio**.
2. Toque **¿Qué tipo de negocio es?**, elija un tipo y, si el negocio es varias cosas, marque otros tipos debajo (opcional).
3. Lea las listas **Se activa** y **Se desactiva**, desmarque lo que no quiera y pulse **Usar esto**. Si el negocio da clases o citas, la ficha pregunta también [¿Qué actividades ofrece?](Guia-de-puesta-en-marcha#qué-actividades-ofrece)

**Conviene saber**

- Cada tipo obtiene lo que necesita su primer día: servicios con categorías y precios, **Clientes facturados**, facturas del mes y **Facturas independientes**, **Facturas rectificativas**, **Gestión del IVA**, **Compras** y **Suministros desde gastos**. **Estudio**, **Consulta**, **Salón** y **Empresa de servicios** obtienen además pago en línea, mensajes y una página pública.
- Con **Clases y citas**, los miembros reservan las clases del horario ([Clases](#clases)) y, con **Citas**, una hora libre ([Citas](#reservar-una-cita)); también puede reservar para un cliente ([Reservar para un cliente](#reservar-para-un-cliente)). Con **Bonos de sesiones**, vende bonos, pruebas y sesiones sueltas con su factura ([Bonos y membresías](#bonos-y-membresías)).
- Un tipo sin plazas desactiva todo lo relativo a plazas — asientos, plano, quiosco, salas. Lo que se queda figura en **Sigue activado**.
- Nada cambia hasta **Guardar**; **Cancelar** lo deja todo como está. Elegir un tipo más tarde vuelve a proponer y nunca cambia nada en silencio.
- Una función aún no estable solo se activa si la marca; si no, actívela más tarde en **Funciones**.
- El coworking propone sus plazas, y desactivar las plazas no borra nada: vuelva a activarlas y el plano y las reservas regresan.

- **Autónomo** es para una persona que vende servicios a clientes: mantiene los lugares desactivados y activa la facturación, los clientes de facturación, los presupuestos y las compras, nunca un proveedor, mensajes ni una página pública.
- **Tienda** es para un negocio que compra, guarda en stock y vende mercancías. Mantiene los lugares desactivados y propone el stock (recepción, salida, lotes por fecha, puntos de reposición), los servicios como catálogo, las compras y los pedidos. También elige el **tipo de tienda** — comestibles, panadería, carnicería, floristería, tienda de barrio, venta al por mayor u otra tienda: cambia las palabras y los ejemplos, nunca lo que hace la aplicación. Si vende al peso, active **Las mercancías se venden al peso** en los ajustes del stock: un artículo nuevo se propone entonces en kilogramos. La caja (**Tickets de caja**, **Sesiones de caja y cierre del día**) se propone a cada tienda y se activa en Francia, Alemania, España y el Reino Unido, los países donde la aplicación tiene una caja; las etiquetas RFID se ofrecen, nunca se proponen.
- **Asociación** es para un club, una asociación o una cooperativa. Mantiene los lugares desactivados y propone una cuota por socio, las facturas, las compras, los mensajes, los documentos y los eventos. Un gasto o un pago espera una decisión; quien está solo decide solo.
- Me nombra el tipo que cada uno de sus negocios eligió, junto a su país y su moneda.
- La misma sección tiene la línea **Icono de la empresa**, una imagen o unas letras que acompañan a su nombre: véase [Icono de la empresa](#icono-de-la-empresa).

**Véase también:** [Funciones](#activar-o-desactivar-procesos-enteros)

<!-- anchor: user.workspace.settings.country -->
### País

**Público:** Propietario · Administrador/a con el permiso

Usted quiere que el espacio sepa dónde está establecido. **Espacio** muestra la lista de sus secciones: en un ordenador, la lista queda junto a la sección que está leyendo; en un teléfono, primero viene la lista y una sección se abre en su lugar.

<p><img src="images/user-workspace-settings--country.es.b800f8256.jpg" width="280"></p>

**Pasos**

1. Abra [Espacio](https://fdittgen-png.github.io/deskilo/#/workspace-settings?section=general), sección **Datos generales**.
2. Elija el **País**.
3. Toque **Guardar** al pie.

**Conviene saber**

- El país propone la moneda y la zona horaria, y decide qué tipos de IVA se ofrecen.
- En cuanto el espacio ha emitido un documento o registrado dinero, el país ya no se puede cambiar: al guardar se indica «La moneda y el país quedan fijados en cuanto el espacio ha emitido un documento o registrado dinero. No se ha guardado nada.»
- **Guardar** escribe todo el formulario junto. Si alguien cambió estos ajustes entretanto, no se guarda nada y lo que usted escribió se queda en pantalla.

**Véase también:** [Moneda y zona horaria](#moneda-y-zona-horaria)

<!-- anchor: user.workspace.settings.currency-timezone -->
### Moneda y zona horaria

**Público:** Propietario · Administrador/a con el permiso

Usted quiere que los precios y los días se cuenten como los cuenta su espacio.

<p><img src="images/user-workspace-settings--currency-timezone.es.b800f8256.jpg" width="280"></p>

**Pasos**

1. En [Espacio](https://fdittgen-png.github.io/deskilo/#/workspace-settings?section=general), bajo **Datos generales**, elija la **Moneda**.
2. Busque la **Zona horaria** y elíjala.
3. Toque **Guardar**.

**Conviene saber**

- La moneda se propone a partir del país. Puede cambiarla hasta que el espacio haya emitido un documento o registrado dinero; después queda fijada.
- La zona horaria no es cosmética: una jornada, un límite de media jornada y un día de cierre se cuentan en ella, así que un miembro en el extranjero ve el día del espacio y no el suyo.

**Véase también:** [País](#país)

<!-- anchor: user.workspace.settings.language -->
### Idioma del espacio

**Público:** Propietario · Administrador/a con el permiso

Usted quiere que las invitaciones y los documentos hablen el idioma de su comunidad.

<p><img src="images/user-workspace-settings--language.es.b800f8256.jpg" width="280"></p>

**Pasos**

1. En [Espacio](https://fdittgen-png.github.io/deskilo/#/workspace-settings?section=general), bajo **Datos generales**, abra **Idioma del espacio**.
2. Elija un idioma, o **Idioma de la app del remitente**.
3. Toque **Guardar**.

**Conviene saber**

- Las invitaciones se escriben por defecto en este idioma.
- No es el idioma de su propia app. Ese solo cambia lo que usted ve y está en sus ajustes personales.

**Véase también:** [Mensaje de invitación](#mensaje-de-invitación)

<!-- anchor: user.workspace.settings.paper -->
### Papel de los documentos

**Público:** Propietario · Administrador/a con el permiso

Usted quiere que sus facturas y cartas se impriman en el papel que usa su país.

<p><img src="images/user-workspace-settings--paper.es.b800f8256.jpg" width="280"></p>

**Pasos**

1. En [Espacio](https://fdittgen-png.github.io/deskilo/#/workspace-settings?section=general), bajo **Datos generales**, abra **Papel de los documentos**.
2. Mantenga el papel habitual de su país, o elija otro que este permita.
3. Toque **Guardar**.

**Conviene saber**

- Estados Unidos y Canadá imprimen en Carta EE. UU.; los demás países en A4, salvo que usted elija Carta EE. UU.
- En Suiza solo se ofrece A4: una factura termina con una sección de pago impresa en A4.
- En Carta EE. UU., la dirección se imprime para un sobre con ventana estadounidense n.º 10 (4 1/8 × 9 1/2 pulg., una ventana a la izquierda): doble la carta en tres, con el panel de la dirección hacia fuera, y colóquela en la parte inferior del sobre. Una ventana a la izquierda y una a la derecha significan esa única ventana; el destinatario dispone de cinco líneas; una dirección más larga se imprime completa al comienzo del texto y la ventana queda vacía.
- Una factura conserva el papel con el que se emitió. Cambiar de papel cambia las facturas emitidas después.
- Una carta, un recordatorio, un extracto o un informe se imprime en el papel elegido en el momento de imprimirlo.
- Si el espacio pasa a un país que no usa el papel elegido, sigue el papel habitual de ese país.

**Véase también:** [País](#país)

<!-- anchor: user.workspace.settings.master-data -->
### Datos maestros

**Público:** Propietario · Administrador/a con el permiso

Los datos maestros son las listas con las que está configurada su empresa y que leen sus selectores: las unidades, los tipos de IVA, los artículos, los proveedores y el resto. **Datos maestros** muestra cada tipo en un solo lugar, por grupos. Cada tarjeta nombra el tipo, dice en una línea qué es y cuántos registros contiene, y abre la pantalla que lo edita.

**Pasos**

1. En [Espacio](https://fdittgen-png.github.io/deskilo/#/workspace-settings?section=appearance), abra **Datos maestros**, o elija **Datos maestros** en **Configurar el espacio** del menú.
2. Escriba en **Buscar** para dejar solo las tarjetas cuyo nombre coincide.
3. Pulse una tarjeta y edite sus registros en la pantalla que abre.

**Conviene saber**

- Solo ve una tarjeta si puede abrir su pantalla: su función está activada y tiene su permiso.
- Un número que no se puede leer lo dice, con **Reintentar**; nunca se muestra como 0.

**Véase también:** [Importar datos de un archivo](#importar-datos-de-un-archivo)

<!-- anchor: user.workspace.master-data.measures -->
#### Medidas e impuestos

**Unidades de medida** con sus conversiones, y **Tipos de IVA**. Las unidades están siempre aquí, esté activada o no la función **Unidades de medida**.

<!-- anchor: user.workspace.master-data.catalogue -->
#### Catálogo

**Artículos**, **Grupos de artículos** y **Servicios**: lo que la empresa almacena y vende.

<!-- anchor: user.workspace.master-data.places -->
#### Ubicaciones y existencias

**Ubicaciones**, donde se guardan las mercancías, y **Cajas**: las cajas del mostrador, cada una con la disposición de sus teclas, y **Dispositivos**: los terminales de caja, cada uno conectado por su código QR o su código (véase [Dispositivos](#dispositivos)).

**Salas de sesiones**: véase [Salas de sesiones](#salas-de-sesiones).

<!-- anchor: user.workspace.master-data.partners -->
#### Socios comerciales

**Proveedores**, **Clientes facturados** y **Grupos de clientes**.

<!-- anchor: user.workspace.master-data.organisation -->
#### Organización

**Sedes**: las direcciones de la empresa y las plantas de cada una.

**Profesionales**: véase [Profesionales](#profesionales).

**Series de numeración**: cómo numera cada diario sus documentos (prefijo, fecha, dígitos, reinicio del contador), cuando la función **Series de numeración** está activa y tiene **Gestionar tarifas y reglas de facturación**. La tarjeta abre [Series de numeración](https://fdittgen-png.github.io/deskilo/#/settings/number-sequences).

**Políticas de conservación** y **Almacenes de datos**, cuando la empresa lleva sus registros de privacidad (consulte [Registros de privacidad](#registros-de-privacidad)).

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

**Véase también:** [Profesionales](#profesionales)

<!-- anchor: user.sessions.practitioners -->
### Profesionales

**Público:** Administrador/a · Propietario

Lleva quién da sus sesiones, los servicios de cada uno y cuándo trabaja.

**Pasos**

1. Abra **Datos maestros** y toque **Profesionales**.
2. Toque **Añadir un profesional**, rellene **Nombre mostrado** y **Unas líneas de presentación**, y elija los **Servicios que imparte**. Si la persona quizá ya está aquí, el formulario lo dice: [Quién ya está aquí](#quién-ya-está-aquí).
3. Añada su horario y sus excepciones (abajo) y guarde.

**Conviene saber**

- Solo se pueden elegir servicios ofrecidos como sesión: si no hay ninguno, la ficha lo dice.
- La página pública muestra a un profesional solo cuando él mismo lo ha aceptado; cambiar el nombre o las líneas lo vuelve a pedir.
- Un profesional nunca se borra: retírelo y recupérelo desde la lista de retirados. Antes, la tarea nombra los demás roles que conserva la persona; consulte [Roles aquí](#roles-aquí).
- **Cuenta** vincula a la persona con su membresía: ábrala, toque **Cambiar** y elija un miembro activo que todavía no sea profesional. Encuentra entonces las clases que da entre las suyas y recibe un aviso; **Retirar el vínculo** lo termina, y las liquidaciones confirmadas para ella siguen siendo suyas. Se escribe al momento, no con **Guardar**, y pide el derecho de gestionar los servicios y el derecho de gestionar los miembros.
- Un profesor con su propia empresa en la aplicación puede vincularse a ella, con su consentimiento: abra el profesor y use **Empresa vinculada** (para el código, vea [Trabajar con una empresa vinculada](#trabajar-con-una-empresa-vinculada)).

<!-- anchor: user.sessions.practitioners.hours -->
#### Horario y excepciones

**Horario semanal**: cada línea es un día con un inicio y un final; **Añadir horario** añade el día siguiente con la jornada de la empresa. **Excepciones**: una fecha con un inicio y un final, y **Trabaja en este horario** activado para horas de más o desactivado para horas no trabajadas. Dos líneas del mismo día pueden tocarse (9:00–12:00 y 12:00–14:00) pero nunca solaparse; una excepción necesita su fecha. Una línea que incumple una regla lo dice debajo, y no se guarda nada hasta corregirla.

**Ocupado en otro lugar**: quien enseña en su negocio puede hacerle saber cuándo está ocupado en otro negocio del mismo servidor. Usted conoce solo el inicio y el fin, como tiempo de ausencia: entonces no se ofrece ninguna cita ni se mueve una clase a esas horas. De un negocio de otro servidor no se sabe nada, y eso nunca significa que la persona esté libre. **Minutos necesarios entre dos lugares** (de 0 a 240): cuando una clase movida deja menos tiempo, la planificación indica que el tiempo para llegar es corto. Continúe con un motivo, que se conserva con el cambio, o vuelva al borrador. A los clientes no les afecta.

<!-- anchor: user.sessions.practitioners.engagements -->
#### Vínculos

Cómo trabaja la persona para el negocio, cada vínculo con sus fechas; pueden correr varios a la vez. Toque **Añadir un vínculo**, elija **Cómo trabaja aquí** — **Propietario**, **Empleado** (vinculado a un miembro del negocio), **Autónomo** o **Cedido por otro negocio** (cada uno vinculado a uno de sus proveedores) — y el día en que empieza en **Desde**; **Terminar** termina uno hoy. Dos vínculos del mismo tipo nunca se solapan, pero uno que termina un día y el siguiente que empieza ese día, sí. Un autónomo o una persona cedida necesita **Compras**: mientras esté desactivado, esas dos opciones aparecen en gris con el motivo. **También empleado** abre el miembro y **También proveedor** el proveedor, para quien puede leerlos: el miembro con el derecho sobre las nóminas, el proveedor con el derecho sobre las compras. Una persona de antes, o sin vínculo, se lee **Sin indicar**. Nada aquí factura ni paga a nadie. En **Servicios de este vínculo**, un vínculo puede nombrar los servicios que la persona imparte con él — empleada para las clases, autónoma para las clases particulares; ninguno elegido los cubre todos. Para cambiarlos, termine el vínculo y añada otro ese día.

Un vínculo también puede nombrar salas y horario, al añadirlo o más tarde: toque **Salas y horario** en él. Con **Salas** elegidas, la persona da sesiones con este vínculo solo en ellas; sin elegir ninguna, en **Todas las salas**. Con un **Horario semanal** propio, ese horario vale para las sesiones de este vínculo; sin él, vale el del profesional. La línea del vínculo nombra entonces sus salas e indica **horario propio**.

**Véase también:** [Salas de sesiones](#salas-de-sesiones) · [Ofrecido como sesión](#ofrecido-como-sesión)

<!-- anchor: user.sessions.practitioners.waiting -->
#### Sesiones a la espera de un vínculo

Bajo los profesionales, las sesiones por venir cuyo vínculo hay que elegir. Una sesión se imparte bajo el vínculo de su profesional vigente ese día que cubre su servicio, y lo toma sola cuando hay exactamente uno; **Sin indicar** solo cuenta si ningún vínculo indicado la cubre. Una sesión espera cuando **Varios vínculos sirven** — elija uno en **Impartida como** —, cuando su vínculo habrá terminado para entonces (terminar un vínculo lista sus sesiones por venir), o cuando **Ningún vínculo cubre este servicio ese día**: entonces cambie los vínculos del profesional. Una elección hecha sobre la de otra persona se rechaza y la lista se vuelve a leer. Una sesión completada conserva el vínculo bajo el que se impartió, aunque termine más tarde. El vendedor de una sesión es siempre el negocio; nada aquí factura ni paga a nadie.

<!-- anchor: user.sessions.timetable -->
### Horario

**Público:** Administrador/a · Propietario

Pone sus clases una vez en la semana; sus sesiones se crean para las próximas semanas.

**Pasos**

1. Abra **Datos maestros** y toque **Horario**.
2. Toque **Añadir una clase a la semana**, elija la **Clase** o **Clase nueva** (vea [Su primera clase](#su-primera-clase)), los **Docentes y organizadores** (o el **Profesional**, cuando una sola persona dirige cada clase), la **Sala** o **Aún sin sala**, y el **Día**. Ponga la **Hora de inicio**.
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

**Véase también:** [Planificar las clases en el Calendario](#planificar-las-clases-en-el-calendario) · [Profesionales](#profesionales) · [Salas de sesiones](#salas-de-sesiones)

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

**Véase también:** [Ofrecido como sesión](#ofrecido-como-sesión) · [Profesionales](#profesionales) · [Salas de sesiones](#salas-de-sesiones)

<!-- anchor: user.sessions.timetable.course -->
#### Un curso en el horario

Un curso es una serie de sesiones que se reservan y se pagan como una sola cosa: seis lunes por la tarde por un solo precio, por ejemplo.

1. Ofrezca el servicio como **Un curso** (vea [Ofrecido como sesión](#ofrecido-como-sesión)).
2. En **Horario**, toque **Añadir una clase a la semana** y elija ese servicio. El formulario pregunta entonces también por el curso.
3. Rellene **Título del curso** y **Número de sesiones**.
4. En **Precio de este curso**, escriba lo que cuesta el curso completo. Vacío, cuesta lo que cuesta su servicio.
5. Ponga el día, la hora y el **Primer día**, y guarde.

- El curso tiene una sesión por semana desde su primer día. Un día de cierre se salta: el curso conserva su número de sesiones.
- El curso tiene al menos tantas sesiones como ya se dieron o están reservadas.
- Un precio nuevo vale para quien reserve después. Quien ya reservó conserva el importe que aceptó.

**Véase también:** [Reservar un curso](#reservar-un-curso) · [Lista de asistencia](#lista-de-asistencia)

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

**Véase también:** [Profesionales](#profesionales) · [Lista de asistencia](#lista-de-asistencia)

<!-- anchor: user.sessions.planner -->
### Planificar las clases en el Calendario

**Público:** Administrador/a · Propietario

Una semana no es como las demás: falta un docente, una sala está ocupada, se añade una clase. Cámbiela en el Calendario; quien reserva no ve nada hasta que usted publique.

**Pasos**

1. Abra el [Calendario](https://fdittgen-png.github.io/deskilo/#/calendar) y elija **Clases**. Muestre los días como calendario, **Por sala**, **Por profesional** o como **Lista**.
2. Arrastre una clase a su nuevo día, su nueva hora, su nueva sala o su nuevo profesional. El Calendario pregunta si cambia solo esta fecha o cada semana desde ella.
3. Toque un hueco libre, o **Nueva clase**, para añadir una. Toque una clase para cambiar sus personas o sus plazas en esa fecha, o para elegir **Cancelar esta fecha**.
4. Cada cambio está en el borrador, debajo de los días. Toque **Revisar** para leer los cambios o quitar uno, y luego **Publicar**.

**Conviene saber**

- Quien reservó la fecha que usted mueve se cambia con la clase y recibe un aviso, salvo que los **Avisos de sesión** estén desactivados. En **Revisar** puede elegir otra cosa: **Mantener la clase como estaba**, **Moverla con las personas inscritas** o **Cancelarla para las personas inscritas**, que devuelve lo que pagó su plaza. Un cambio para cada semana deja como están las fechas ya reservadas.
- **Publicar** aplica todos los cambios o ninguno: si uno ya no encaja, el borrador se conserva y lo nombra. Después, una lista nombra las clases reservadas que se mantuvieron, se movieron o se cancelaron, y cada fecha que no se cambió porque su sala está ocupada.
- **Copiar la semana pasada** añade cada clase de la semana anterior que el horario no repite por sí mismo. Una clase ya copiada no se copia de nuevo.
- **Por proyecto** da a cada proyecto una fila con su trabajo fechado; un toque abre el proyecto. Se ofrece a quien emite facturas desde Ventas.

**Véase también:** [Horario](#horario) · [Reservar una sala](#reservar-una-sala) · [Día, semana, mes y lista en el Calendario](#día-semana-mes-y-lista-en-el-calendario)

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
- Si una de sus categorías de servicios es una [actividad](#una-categoría-que-es-una-actividad), los bonos están juntos bajo la actividad para la que sirven: al vender uno, al comprar una plaza en una clase y en esta página, con el catálogo activado o desactivado. Un bono para más de una está en **Varias actividades**, y uno para todo en **Todas las actividades**.
- Un cambio vale para la próxima venta. Lo que una persona ya tiene conserva las condiciones con que se vendió.
- Dos productos activos nunca se venden como el mismo artículo de caja.
- Si alguien cambió el producto desde que lo abrió, su cambio se rechaza y la lista se vuelve a leer.
- Un producto nunca se borra: toque **Retirar** para dejar de venderlo, y **Recuperar** desde la lista **Retirados**.

**Véase también:** [Salas de sesiones](#salas-de-sesiones)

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
- Un curso se reserva entero: todas sus sesiones, o ninguna ([Reservar un curso](#reservar-un-curso)).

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

**Véase también:** [Clases](#clases) · [Pedir unirse a una clase](#pedir-unirse-a-una-clase)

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
- Un curso se pide una vez, para todas sus sesiones, con **Pedir el curso** ([Reservar un curso](#reservar-un-curso)).
- Si la respuesta no llega, envíe de nuevo: la solicitud nunca se envía dos veces.

**Véase también:** [Clases](#clases)

<!-- anchor: user.sessions.held -->
### Mis bonos y abonos

**Público:** Miembro · Administrador/a · Propietario

Sus bonos, clases de prueba, sesiones sueltas y abonos en el negocio en el que está: lo que queda y hasta cuándo, y sus abonos mensuales.

**Pasos**

1. Abra **Clases** y toque **Mis bonos y abonos**, o elíjalo en el menú de los tres puntos de [Mis finanzas](https://fdittgen-png.github.io/deskilo/#/me/data?view=finances).
2. Cada bono muestra las sesiones que quedan de las vendidas y el día hasta el que es válido; un abono con cupo muestra las sesiones usadas esta semana o este mes.
3. En **Abonos mensuales**, cada uno muestra su precio al mes, el próximo mes facturado y el día en que una pausa, una cancelación o un fin tiene efecto.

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
- **Terminar el empleo** en su último día. Las condiciones que empezarían después se retiran; el formulario las nombra. Antes, la tarea nombra los demás roles que conserva la persona; consulte [Roles aquí](#roles-aquí).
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
- La asistencia se cierra 30 minutos después del final por defecto (ajuste **Clases: la asistencia sigue abierta tras el final durante**): después ya no se registra ni se marca a nadie, y quien no ha venido cuenta entonces como ausente según la regla de ausencias del negocio.
- Tras el cierre, una persona marcada como ausente que sí vino aún puede contar: toque **Comunicar un registro tardío** en su fila. Es una solicitud que deciden los validadores (regla de validación **Registro tardío en una clase**); la fila sigue en **No vino** hasta que se acepte. Aceptada, la persona cuenta como registrada y lo que gastó su plaza vuelve una vez; rechazada, nada cambia. Una plaza se revisa una sola vez, y no hay plazo para pedirlo.
- En una sesión de **Las mías** aún por venir, toque **Pedir un sustituto** si no puede impartirla. Añada una nota si lo desea y toque **Enviar la solicitud**: las personas que planifican las sesiones la reciben una sola vez y deciden sobre ella (regla de validación **Sustituto para una sesión**). Usted sigue siendo quien imparte la sesión hasta que la planificación lo cambie; mientras una solicitud está abierta, una segunda para la misma sesión se rechaza.
- Encima de las personas de una sesión figura su **Nota de la sesión**: una nota logística breve (la sala ha cambiado, las esterillas que hay que traer), de 500 caracteres como máximo. Toque **Escribir una nota** o **Modificar la nota** y luego **Guardar la nota**; la nota indica quién la escribió por última vez y cuándo, y una nota vacía la elimina. Quien imparte la sesión y quienes reservan para cualquier profesional la leen y la escriben; otro profesional no ve nada de ella. La salud de un cliente o los detalles de su caso nunca van aquí: pertenecen a la ficha del cliente.
- La palabra para las personas sigue el tipo de negocio (participantes, o clientes para una consulta o un salón) y se puede renombrar en **Vocabulario**.
- Una persona sin reserva ocupa una plaza de la sesión, y la falta de un bono no detiene a nadie en la puerta: una clase de pago toma lo que la persona tiene y, si no hay nada que tomar, la plaza queda **pendiente**. Lo mismo ocurre cuando usted reserva una clase para otra persona. Quien reserva para sí o se añade a sí mismo necesita un bono, como antes, igual que toda persona que añada su asistente.
- Quien gestiona la facturación o los servicios lee bajo cada nombre lo que ha pagado, **Bono · quedan 9** o **Suscripción**, o bien **Sin bono · 20,00 € IVA incluido pendiente**, y encima de las personas cuántas plazas están pendientes y por qué importe. Los demás no ven ningún importe ni nada sobre el pago. Una plaza pendiente se paga de tres maneras, en el menú de la fila en un teléfono: **Usar un bono** cuando la persona tiene uno, **Vender un bono**, cuya factura debe estar pagada antes de que el bono cuente, o **Cobrar esta clase**, que emite una sola factura de la clase a su precio con el IVA incluido y requiere el derecho de emitir facturas. Una plaza nunca se cobra dos veces. Anular la factura vuelve a dejar la plaza pendiente; un abono no. Una plaza cancelada a tiempo no debe nada, y una factura ya emitida por ella se abona; una cancelada tarde sin bono tampoco debe nada. Quien no vino debe la clase, salvo que sus reglas digan que una ausencia no cuesta nada. Las plazas reservadas antes de que la clase tuviera precio siguen siendo gratuitas.
- Una plaza de un curso nombra el curso y su único importe, **Curso: Breathwork · 90,00 £ pendiente por el curso completo**. **Cobrar este curso** emite una sola factura del curso completo; liquidado desde una tarde, queda pagado en todas. Un bono no paga un curso. Un curso que alguien canceló y aún debe aparece debajo de las personas de su primera sesión, en **Cursos cancelados, aún pendientes**, y se cobra allí.
- Quien gestiona la facturación y ve las listas de asistencia encuentra también las plazas pendientes en **Lo que le espera**: cuántas son y cuánto deben en total, con el IVA incluido, también las de días pasados. La línea abre la clase que lleva más tiempo esperando y desaparece cuando todas las plazas están pagadas. Un curso cuenta una vez, con su importe completo.
- Un nuevo cliente se guarda solo con su nombre: sin inicio de sesión, sin suscripción, sin afiliación. Dos clientes con el mismo nombre siguen siendo dos personas: elija el encontrado antes de añadir uno nuevo. Si alguien con ese nombre quizá ya está aquí, el formulario lo dice: [Quién ya está aquí](#quién-ya-está-aquí).
- Si se corta la conexión, toque de nuevo **Añadir y registrar la asistencia**: la persona nunca se añade dos veces.

<!-- anchor: user.sessions.reserve-room -->
### Reservar una sala

**Público:** Administrador/a · Propietario

Un profesional guarda una sala durante un tiempo, y nadie más recibe allí una clase, una cita ni una reserva.

**Pasos**

1. Abra **Lista de asistencia**, o **Clases** en el [Calendario](https://fdittgen-png.github.io/deskilo/#/calendar), vaya al día y toque **Reservar una sala**.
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

**Véase también:** [Lista de asistencia](#lista-de-asistencia) · [Horario](#horario)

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

**Véase también:** [Lista de asistencia](#lista-de-asistencia)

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
- Un nuevo cliente se guarda solo con su nombre: sin inicio de sesión, sin suscripción, sin afiliación. Si alguien con ese nombre quizá ya está aquí, el formulario lo dice: [Quién ya está aquí](#quién-ya-está-aquí).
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
4. Para vender antes de cualquier reserva, toque **Vender un bono**. Escriba el nombre del cliente y selecciónelo, elija el producto (cada uno muestra su precio con IVA y lo que da) y toque **Vender un bono**. Se emite la factura, y el bono cuenta en cuanto se paga.
5. Para una persona nueva, toque **Nuevo cliente** (en un teléfono, bajo ⋮) y reserve su primera clase o cita. Después está en la lista y puede venderle un bono.
6. Para su factura, abra a la persona y toque **Dirección y datos fiscales**: se abre el formulario de la ficha que ya tiene. Quien tiene una cuenta mantiene ambos en su propio perfil, y la página lo dice.

**Conviene saber**

- El personal con **Gestionar reservas de otros** o **Gestionar servicios y paquetes** ve a todos los clientes: una persona aparece en cuanto está reservada en una sesión o tiene algo. En **Tiene**, un bono muestra las sesiones restantes, uno congelado el día en que termina la congelación, y uno vendido y aún no pagado lo indica.
- Un profesional con **Ver las listas de asistencia de las clases**, **Registrar la asistencia a las clases** o **Reservar citas para mis clientes** ve solo a sus propios clientes, con su última visita con él. No ve nada de lo que tiene un cliente, ni cancelaciones tardías ni ausencias.
- La columna **Pendiente** y el filtro **Con importe pendiente** solo aparecen para quien tiene **Ver las finanzas del espacio** o **Emitir facturas y conciliar pagos**. Cada moneda va en su propia línea; los importes en dos monedas nunca se suman.
- Si falta un producto, créelo desde la venta con **Nuevo bono o membresía**, si puede gestionar los servicios. Una venta emite una factura: mientras las facturas a clientes estén desactivadas, se rechaza y lo dice. Si se corta la conexión, toque **Vender un bono** otra vez: se vende una sola vez.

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

<p><img src="images/user-workspace-settings--units.es.b800f8256.jpg" width="280"></p>

**Pasos**

1. En [Unidades de medida](https://fdittgen-png.github.io/deskilo/#/settings/units), a la que se llega desde **Datos maestros**, pulse **Nueva unidad**.
2. Rellene **Código de la unidad** (ya no podrá cambiarse), **Su nombre para la unidad**, **Mide** y **Una unidad equivale a** en la unidad base de lo que mide: 1000 para un km contado en m, 0,001 para un mm.
3. Si quiere, rellene **Código UN/ECE (para facturas electrónicas)**, que llevan las facturas electrónicas (KMT para un km).
4. Pulse **Guardar**.

**Conviene saber**

- Una unidad básica conserva su dimensión y su factor; puede darle su propio nombre.
- Una unidad en uso (un artículo contado con ella, un movimiento de stock, un presupuesto o una línea de factura) conserva para siempre su dimensión y su factor: una corrección es una unidad nueva. Una unidad que nadie usa puede archivarse (**Archivar**) y mostrarse de nuevo (**Mostrar de nuevo**).
- Una conversión es exacta: 2,5 km son 2500 m. Dos clases de unidad nunca se convierten, y un resultado que seis decimales no pueden contener se rechaza, nunca se redondea.
- Solo el propietario y los administradores autorizados a cambiar los ajustes del espacio mantienen las unidades.
- Las unidades están siempre aquí. La función **Unidades de medida** en **Funciones** decide si los presupuestos y las facturas ofrecen sus propias unidades y si los selectores de un artículo ofrecen todas las unidades; mientras está desactivada, solo ofrecen las unidades habituales.

**Véase también:** [Papel de los documentos](#papel-de-los-documentos)

<!-- anchor: user.workspace.settings.devices -->
### Dispositivos

**Público:** Propietario · Administrador/a con el permiso

Un terminal de caja es la pequeña pantalla del mostrador que cobra. Lo conecta a su empresa desde **Dispositivos**: la aplicación lee el código QR del terminal, muestra qué terminal es y le da el código que lo conecta a una caja. Después el terminal espera su aprobación.

**Pasos**

1. Active **Terminales de caja** en **Funciones** (necesita **Sesiones de caja y cierre del día** y está desactivado hasta que lo pida).
2. En el terminal, mantenga pulsado el botón **BOOT** 3 segundos: muestra su código QR y su código, por ejemplo 3DNGP-UN9CG. Un terminal aún no configurado los muestra por sí solo.
3. En [Dispositivos](https://fdittgen-png.github.io/deskilo/#/settings/devices), ponga el código QR delante de la cámara. Compare el terminal y su **Huella** con la pantalla del terminal.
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

1. Conecte el terminal a este dispositivo con un cable USB que transmita datos. Aparece en **Terminales en este dispositivo** en [Dispositivos](https://fdittgen-png.github.io/deskilo/#/settings/devices).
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

1. Conecte el terminal a este dispositivo con un cable USB que transmita datos. Aparece en **Terminales en este dispositivo** en [Dispositivos](https://fdittgen-png.github.io/deskilo/#/settings/devices) e indica el firmware que ejecuta.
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

1. En [Espacio](https://fdittgen-png.github.io/deskilo/#/workspace-settings?section=business), en **Negocio**, abra **Organización**.
2. Si el negocio aún no está en ninguna organización, toque **Hacer de este negocio la sede de una organización** y dele un nombre.
3. Toque **Añadir uno de mis negocios** para hacer de otro negocio del que es propietario una casa de la organización.
4. Toque **Sacar de la organización** junto a una casa para que vuelva a ser un negocio independiente.
5. Toque **Hacerla sede** junto a una casa de la que es propietario para convertirla en la sede. El propietario de otra casa ve **Salir de la organización** junto a ella.
6. Toque **Añadir una casa en el extranjero** para crear un negocio propio en otro país o en otra moneda: elija primero su país; su moneda, su zona horaria y el idioma de sus documentos se proponen a partir de él. El formulario dice qué viaja, qué llega inactivo para ponerle precio y qué no viaja. Toque **Crear la casa**: llega a ella, y su inicio muestra una vez cómo empezó.
7. En la nueva casa, su inicio muestra su primera tarea: primero los tipos de impuesto de su país y después **Ponga sus precios** para los servicios y paquetes que llegaron inactivos. Dé a cada uno un precio (0 lo hace gratuito) y un tipo, y actívelo; los tramos de cuota, el diseño y los enlaces de los documentos, las instrucciones de pago y la cuenta bancaria son propios de la casa. Toque **Hecho** cuando no quede nada.
8. En una casa de la que es propietario, active **Los miembros de las otras casas son bienvenidos aquí** para acoger al instante a un miembro de otra casa de la organización que lo pida, con las condiciones de esta casa para un nuevo miembro. Desactivado, la solicitud espera su decisión, que nombra la casa de la que viene la persona.

**Conviene saber**

- Cada casa muestra su país, su moneda y su propio rol en ella. Quién más es propietario de una casa se ve dentro de esa casa.
- Un miembro de una casa ve las otras casas de la organización en [Mis lugares](https://fdittgen-png.github.io/deskilo/#/me/spaces), bajo **Otras casas de** la organización, y toca **Pedir unirse**. Una pregunta dice antes lo que significa: su perfil se vuelve visible para esa casa, que es un negocio propio con sus propias condiciones, precios y moneda.
- En Mis lugares, las casas aparecen juntas bajo el nombre de la organización: primero la sede y después por país.
- Dentro de una casa, toque el nombre del negocio arriba para pasar a otra casa de la organización.
- Los importes en monedas distintas se muestran uno al lado del otro y nunca se suman.
- **Vista general** pone las cifras de las casas una al lado de otra. Cuando hay más de una casa, debajo de **Totales por moneda** se lee: **Incluye lo que estas empresas se han facturado entre sí.** Si una casa factura algo a otra, ese importe está en el total y no se descuenta.
- La sede sale la última: saque primero las demás casas.
- Solo un propietario del negocio y de la sede puede cambiar la organización.

**Véase también:** [País](#país)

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

**Véase también:** [Organización](#organización-1)

<!-- anchor: user.workspace.settings.address -->
### Dirección del membrete

**Público:** Propietario · Administrador/a con el permiso

Usted quiere su dirección postal en el papel que envía el espacio.

<p><img src="images/user-workspace-settings--address.es.b800f8256.jpg" width="280"></p>

**Pasos**

1. En [Espacio](https://fdittgen-png.github.io/deskilo/#/workspace-settings?section=general), bajo **Datos generales**, toque **Dirección del espacio**: se abre [Identidad legal y facturación electrónica](https://fdittgen-png.github.io/deskilo/#/legal-identity).
2. Rellene la calle, el código postal y la localidad, y toque **Guardar**.

**Conviene saber**

- La dirección se introduce una sola vez: las cartas, las facturas y las facturas electrónicas la toman de ahí.
- Solo un propietario puede cambiarla. Las demás personas que abren esta página la leen.

**Véase también:** [País](#país)

<!-- anchor: user.workspace.settings.whatsapp-group -->
### Grupo de WhatsApp

**Público:** Propietario · Administrador/a con el permiso

Tiene uno o varios grupos de WhatsApp, y cada persona debe encontrar los que son para ella.

<p><img src="images/user-workspace-settings-community--whatsapp-group.es.b254ff59b.jpg" width="280"></p>

**Pasos**

1. En [Espacio](https://fdittgen-png.github.io/deskilo/#/workspace-settings?section=community), abra **Comunidad e invitaciones**.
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

**Véase también:** [Mensaje de invitación](#mensaje-de-invitación)

<!-- anchor: user.workspace.settings.invitation-message -->
### Mensaje de invitación

**Público:** Propietario · Administrador/a con el permiso

Usted quiere que las invitaciones suenen como usted, en cada idioma que use.

<p><img src="images/user-workspace-settings-community--invitation-message.es.b254ff59b.jpg" width="280"></p>

**Pasos**

1. En [Espacio](https://fdittgen-png.github.io/deskilo/#/workspace-settings?section=community), abra **Comunidad e invitaciones**.
2. En **Idioma del mensaje**, elija el idioma del texto que está editando.
3. Escriba el texto. Toque una etiqueta como {firstName} o {inviteLink} para insertarla donde está el cursor.
4. Toque **Guardar**.

**Conviene saber**

- Deje el cuadro vacío para usar el mensaje integrado en ese idioma.
- La fila **Idioma del mensaje** solo dice qué borrador está en pantalla. No se guarda, y cada vez se abre en el idioma del espacio.
- Las etiquetas se rellenan al enviar una invitación. El código y el enlace los pone la app, así que no los pegue usted.

**Véase también:** [Invitar a alguien con un mensaje](#invitar-a-alguien-con-un-mensaje)

<!-- anchor: user.workspace.settings.new-members -->
### Empezar igual a los nuevos miembros

**Público:** Propietario · Administrador/a con el permiso

Usted quiere que todos los que se unan empiecen con la misma suscripción y la misma regla para cuando se agoten sus días.

<p><img src="images/user-workspace-settings-members--defaults.es.b800f8256.jpg" width="280"></p>

**Pasos**

1. En [Espacio](https://fdittgen-png.github.io/deskilo/#/workspace-settings?section=membership), abra **Nuevos miembros**.
2. Fije el porcentaje de **Suscripción** con los botones de menos y más.
3. Elija **Bloqueado al agotarse**, **Pago por uso** o **Debe comprar un paquete**.
4. Toque **Guardar**.

**Conviene saber**

- Hasta que usted elija, quien se une por su cuenta empieza al 100 % con las reservas bloqueadas una vez agotado el derecho. En un espacio sin plazas que reservar empieza sin plan.
- Ponga el porcentaje a 0 y se lee **Sin plan**: los nuevos miembros no pagan entonces ninguna cuota mensual.
- Una persona que usted añade empieza sin plan, salvo que elija uno en el formulario.
- La suscripción propia de cada miembro se fija después, en la página del miembro.

**Véase también:** [La suscripción de un miembro](#la-suscripción-de-un-miembro)

<!-- anchor: user.workspace.settings.calendar -->
### Configurar los calendarios

**Público:** Propietario · Administrador/a con el permiso

Un estudio planifica en pasos de cinco minutos, una oficina reserva por medias jornadas. Diga una vez cómo se ven los calendarios de su empresa y cuándo preguntan. Vale para el Calendario, el horario, las citas y las clases para reservar.

**Pasos**

1. Abra [Espacio](https://fdittgen-png.github.io/deskilo/#/workspace-settings), toque **Negocio** → **Valores de los ajustes** y vaya a **Reservas**.
2. Elija las **Horas mostradas** y los **Días de una semana**, y con qué se abre el Calendario: **Primera vista en el ordenador** y **Primera vista en el teléfono**.
3. Ponga **Paso al mover** y **Duración de una entrada nueva** en los minutos con los que trabaja su empresa.
4. En **Qué representa un color**, elija si un color significa la clase, la persona o la sala.

**Conviene saber**

- **Preguntar antes de mover** empieza en **Cuando afecta a otros**: su propia reserva se mueve al momento, la de otra persona tras una pregunta. **Deshacer** revierte un cambio.
- Con **Cambiar entradas en el propio calendario** desactivado, una entrada se abre para cambiarla y nada se mueve a mano.
- **Espacio para cada hora** puede mostrar más del día de una vez. En el ordenador, Ctrl y la rueda del ratón agrandan o reducen las horas solo para usted.

**Véase también:** [Día, semana, mes y lista en el Calendario](#día-semana-mes-y-lista-en-el-calendario) · [Horario](#horario)

<!-- anchor: user.workspace.settings.wording -->
### Vocabulario

**Público:** Propietario · Administrador/a con el permiso

Usted quiere que la app use sus palabras: otro nombre para un asiento, para un estado en el plano, para una pestaña.

<p><img src="images/user-workspace-settings-wording.es.b800f8256.jpg" width="280"></p>

**Pasos**

1. En [Espacio](https://fdittgen-png.github.io/deskilo/#/workspace-settings?section=appearance), abra **Apariencia y textos** y toque **Vocabulario**.
2. Encuentre una palabra con **Buscar una palabra**, o toque **Solo modificados** para ver lo que ha renombrado.
3. Toque el lápiz que hay a su lado y escriba su palabra, para cada idioma.

**Conviene saber**

- La palabra del producto sigue visible debajo de la suya, de modo que ve lo que sustituye.
- **Restablecer** quita su palabra en lugar de copiar la del producto. El término sigue entonces al producto cuando este cambia su redacción.
- Los términos están agrupados según dónde aparecen: **Leyenda**, **El espacio**, **Navegación**, **Reserva**, y **Sesiones** cuando su negocio ofrece sesiones.
- **Sesiones** reúne lo que usted ofrece y quién lo imparte. Su tipo de negocio aporta sus propias palabras: los profesionales de un estudio son profesores; una consulta da citas con terapeutas; un salón da citas con estilistas. Una palabra que usted escribe sustituye a la de su tipo de negocio. Bajo cada palabra, **Palabra de su tipo de negocio** señala la de su tipo de negocio y **Palabra del producto** la del producto.

**Véase también:** [Colores](#colores)

<!-- anchor: user.workspace.settings.colours -->
### Colores

**Público:** Propietario · Administrador/a con el permiso

Usted quiere que la app vista su color. Elija uno y la app deriva de él sus temas claro y oscuro.

<p><img src="images/user-workspace-settings-colours--colours.es.b254ff59b.jpg" width="280"></p>

**Pasos**

1. En [Espacio](https://fdittgen-png.github.io/deskilo/#/workspace-settings?section=appearance), abra **Apariencia y textos** y toque **Colores**. La fila está ahí mientras **Colores del espacio** esté activada en las funciones.
2. Toque uno de los colores, o escriba un código como #0F766E en **Color**.
3. Compruebe **Cómo se ve**, en **Claro** y **Oscuro**.
4. Toque **Guardar**. **Colores del producto** quita los suyos.

**Conviene saber**

- La app mantiene su propio contraste. Si un color fuera ilegible en algún sitio, se rechaza y la pantalla nombra la pareja de colores.
- En **Colores de las salas** puede añadir hasta ocho colores propios para las salas del plano.
- La marca DesKilo, los colores de los estados de los asientos y la franja que dice si un espacio es real o de prueba nunca se modifican.

**Véase también:** [Motivo](#motivo) · [Icono de la empresa](#icono-de-la-empresa)

<!-- anchor: user.workspace.settings.pattern -->
### Motivo

**Público:** Propietario · Administrador/a con el permiso

Usted quiere que su espacio se distinga fácilmente de los demás a los que pertenece una persona.

<p><img src="images/user-workspace-settings-colours--pattern.es.b254ff59b.jpg" width="280"></p>

**Pasos**

1. Abra [Colores](https://fdittgen-png.github.io/deskilo/#/settings/colours).
2. En **Motivo**, toque **Liso**, **Rayas**, **Lunares**, **Cuadrícula** u **Ondas**.

**Conviene saber**

- El motivo dibuja su color en la etiqueta de este espacio y mientras el espacio se abre. En Yo, en cambio, cada negocio aparece con uno de unos pocos colores fijos, para que una persona distinga sus fechas.
- Se guarda en cuanto lo toca.

**Véase también:** [Colores](#colores)

<!-- anchor: user.workspace.settings.branding -->
### Icono de la empresa

**Público:** Propietario · Administrador/a con el permiso

Usted quiere que se vea de un vistazo de qué empresa se trata. Cada empresa tiene un solo icono: su imagen, o una o dos letras sobre un color, o, mientras no se elige nada, las primeras letras de su nombre.

<p><img src="images/user-workspace-settings-branding.es.bc048e278.jpg" width="280"></p>

**Pasos**

1. Abra [Espacio](https://fdittgen-png.github.io/deskilo/#/workspace-settings?section=business), sección **Negocio**, y toque **Icono de la empresa**. El paso **Nombre, país y zona horaria** de la [guía de configuración](#configurar-un-negocio-con-la-guía-de-configuración-de-la-aplicación) tiene la misma línea, y [Colores](https://fdittgen-png.github.io/deskilo/#/settings/colours) ofrece la misma elección más abajo.
2. Para una imagen, vaya a **Imagen**, toque **Elegir una imagen** y tome un logotipo o una foto.
3. Se abre **Elegir el cuadrado**. Arrastre la imagen o muévala con las flechas, y cambie el **Tamaño de la imagen**, hasta que el cuadrado contenga lo importante. Para un logotipo ancho, active **Mostrar la imagen entera, con espacio alrededor**. Debajo ve el icono en tres tamaños, en **Claro** y en **Oscuro**. Toque **Usar esta imagen**.
4. Para unas letras, escriba una o dos en **Letras**, toque un color y después **Guardar**.
5. **Quitar** retira la imagen o las letras. **Listo** cierra el formulario.

<p><img src="images/user-workspace-settings-branding-square.es.bc048e278.jpg" width="280"></p>

**Conviene saber**

- La imagen va antes que las letras, y las letras van antes que las primeras letras del nombre. Puede elegir ambas: una vez quitada la imagen, vuelven sus letras.
- El icono acompaña al nombre en [Mis lugares](https://fdittgen-png.github.io/deskilo/#/me/spaces), donde pasa de una empresa a otra, en los mensajes, y junto a las reservas, las fechas y las clases. El menú muestra también la imagen bajo el nombre de la empresa. Nunca sustituye al logotipo de DesKilo.
- Una empresa es siempre un cuadrado de esquinas redondeadas, una persona es un círculo. El icono ayuda a distinguir las empresas; no prueba nada sobre quién es una empresa.
- Dos empresas nunca tienen las mismas letras sobre el mismo color: la app pide entonces otras. Quien no pertenece a la empresa ve solo las primeras letras de su nombre. Los datos propios de una foto, como dónde se tomó, no se conservan.

**Véase también:** [Colores](#colores) · [Mis lugares](#yo-su-día-y-sus-lugares)

<!-- anchor: user.workspace.settings.desk-transparency -->
### Transparencia de mesas

**Público:** Propietario · Administrador/a con el permiso

Usted dibujó el plano sobre una fotografía y quiere que la sala se transparente a través del mobiliario.

<p><img src="images/user-workspace-settings-appearance--desk-transparency.es.b254ff59b.jpg" width="280"></p>

**Pasos**

1. En [Espacio](https://fdittgen-png.github.io/deskilo/#/workspace-settings?section=appearance), abra **Apariencia y textos**.
2. Arrastre el control deslizante de **Transparencia de mesas**. El valor se muestra como *Opacidad*.
3. Toque **Guardar**.

**Conviene saber**

- Baje la opacidad para que la foto de fondo de una planta se vea a través de las mesas.
- Súbala al 100 % cuando los puestos importen más que la sala.

**Véase también:** [Dibujar salas, mesas y asientos](#dibujar-salas-mesas-y-asientos)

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

**Véase también:** [Dibujar salas, mesas y asientos](#dibujar-salas-mesas-y-asientos)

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

<p><img src="images/user-workspace-settings-public-page.es.b800f8256.jpg" width="280"></p>

**Pasos**

1. Abra [Página pública del espacio](https://fdittgen-png.github.io/deskilo/#/settings/public-page), o tóquela en **Espacio**, en **Negocio**.
2. Active **Visible en el directorio público**.
3. Elija el tipo de anfitrión y complete **Descripción**, **Dirección pública**, **Correo público**, **Teléfono público** y **Sitio web**.
4. Toque **Guardar y ver la vista externa**.

**Conviene saber**

- Los campos marcados **De la información del espacio** siguen los datos propios del espacio. **Usar la información del espacio** los restablece después de cambiarlos.
- **Restablecer todos los datos públicos con la información del espacio** sustituye cada campo que tiene un equivalente en el espacio.
- Los administradores pueden elegir por sí mismos si se muestran como administradores públicos.
- La página de un negocio de prueba lleva la marca **Prueba** para todos los visitantes. Mientras el lado real también está publicado, Descubrir muestra solo el real; la página del lado de prueba sigue abriéndose por su dirección.

**Véase también:** [Descubrir y la red pública](#descubrir)

<!-- anchor: user.roles.matrix -->
### La matriz de roles

**Público:** Propietario · Copropietario

Usted quiere decidir qué permisos tiene cada rol. **Roles** muestra una tarjeta por rol con una marca por cada permiso que tiene.

[Simulación en inglés](https://deskilo-studio-network.lively-yak-9409.chatgpt.site/?guide=es-access) · Sam puede dar clase sin acceder a las cuentas del estudio. Compara ese rol con el espacio de trabajo de su propio negocio.

<p><img src="images/user-roles-matrix.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. Abra [Roles](https://fdittgen-png.github.io/deskilo/#/roles).
2. En la tarjeta de un rol, marque o desmarque un permiso como **Gestionar roles y permisos**, **Gestionar miembros**, **Editar la configuración del espacio** o **Emitir facturas y conciliar pagos**.

**Conviene saber**

- Cada persona tiene exactamente un rol base: Usuario, Administrador, Copropietario o Propietario. Los demás roles se suman a él y nunca quitan nada.
- El propietario siempre tiene todos los permisos, por eso esa tarjeta está bloqueada. Un copropietario puede tener menos.
- Quien no puede gestionar roles ve la matriz en solo lectura, con **Su rol** resaltado.
- El servidor comprueba un permiso en todos los lugares, de modo que al desmarcarlo se quita en todas partes a la vez.
- La entrada **Roles** aparece cuando la función **Gestión de roles** está activada.

**Véase también:** [Roles que define este espacio](#roles-que-define-este-espacio) · [Copropietarios](#copropietarios)

<!-- anchor: user.roles.space -->
### Roles que define este espacio

**Público:** Propietario · Copropietario

Usted quiere roles adaptados a su espacio, como anfitrión o contable, además de los básicos.

<p><img src="images/user-roles-space.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. En [Roles](https://fdittgen-png.github.io/deskilo/#/roles), toque **Los roles de este espacio**, o abra [Roles que define este espacio](https://fdittgen-png.github.io/deskilo/#/settings/roles-of-this-space). Esta pantalla aparece cuando la función **Roles que define este espacio** está activada.
2. Toque **Añadir un rol**.
3. Dé un nombre al rol y elija **Lo que añade**.
4. Toque **Guardar el rol**.
5. Para dárselo a un miembro, abra la página del miembro, busque **Roles** y toque **Añadir un rol**.

**Conviene saber**

- Cada rol suma permisos a lo que sus titulares ya pueden hacer. Ninguno quita nada, y el propietario conserva siempre todos los permisos.
- Un rol que ya no quiera puede apartarse desactivando **En uso**.
- La clave del rol nunca cambia: las personas que lo tienen apuntan a ella.
- Nadie puede darse un rol a sí mismo. Un rol que gestiona roles solo puede darlo el propietario.

**Véase también:** [La matriz de roles](#la-matriz-de-roles)

<!-- anchor: user.roles.co-owners -->
### Copropietarios

**Público:** Propietario

Usted quiere que el espacio sobreviva si algún día se aparta.

**Pasos**

1. Abra [Miembros y planes](https://fdittgen-png.github.io/deskilo/#/members) y elija al miembro.
2. En **Copropiedad**, elija un copropietario activo o un sucesor.
3. Para traspasar ahora, elija **Promover a propietario ahora**.

**Conviene saber**

- Un copropietario activo tiene ya los permisos del propietario. Un sucesor, mostrado como **Sucesor**, espera y pasa a ser propietario cuando se activa o cuando el propietario se va.
- Si se va el último propietario, el mejor copropietario pasa a ser propietario automáticamente, el activo antes que el sucesor.
- Los copropietarios forman parte de la función **Copropietarios**.

**Véase también:** [Copropiedad](#copropiedad) · [La matriz de roles](#la-matriz-de-roles)

<!-- anchor: user.kiosk.mode -->
### Modo quiosco: una tableta de pared para registrar la llegada

**Público:** Propietario · Administrador/a

Usted quiere una tableta junto a la puerta donde la gente registre su llegada con una credencial.

**Pasos**

1. Cree una cuenta para la tableta, únala al espacio con ella y, en [Miembros y planes](https://fdittgen-png.github.io/deskilo/#/members), use **Convertir en quiosco** en ese miembro.
2. Asegúrese de que **Modo quiosco** está activado en [Funciones](https://fdittgen-png.github.io/deskilo/#/features).
3. En la tableta, abra la app. Pregunta **¿Iniciar el modo quiosco?**. Toque **Iniciar el modo quiosco**.
4. Un miembro toca un asiento, o **Esta planta**, y presenta una credencial: una tarjeta o un código QR impreso.

**Conviene saber**

- El modo quiosco nunca se inicia solo. **Ahora no — abrir la app normalmente** abre la app como de costumbre, lo que resulta práctico para la configuración.
- En modo quiosco la tableta solo muestra el plano. Para salir hay que reiniciar la tableta. Para que la cuenta vuelva a ser un miembro normal, use **Dispositivo quiosco** en **Ajustes** del dispositivo o **Revertir quiosco a miembro** en **Miembros y planes**.
- La hoja que se abre nombra la regla que sigue. En un día de cierre, el quiosco dice de entrada **El espacio está cerrado hoy**.
- La credencial es la confirmación: identifica al miembro, ejecuta la acción y la pantalla se despeja para la siguiente persona. Un asiento ocupado por otra persona muestra quién lo ocupa y le remite a la app.
- Donde la empresa decide sobre los espacios enteros, una planta reservada en la tableta espera esa decisión, como en la app. La tableta muestra entonces **Reservado. La empresa aún debe decidirlo.**
- Las credenciales tienen sus propias funciones, **Credenciales RFID / NFC** y las credenciales QR, ambas bajo **Modo quiosco**.
- Aquí no se puede mostrar una tableta de pared: el quiosco solo se inicia en un dispositivo marcado como tal.
- Con **Clases y citas** activadas, la tableta también registra la llegada a las sesiones. Una empresa con plazas conserva su plano y ofrece **Registro de sesiones** en la esquina; un estudio sin plazas muestra solo el registro en la entrada. La persona presenta su credencial y su llegada queda registrada en su plaza de la sesión abierta en ese momento. Una credencial desconocida o retirada, una persona sin sesión abierta y una tableta que ya no es un dispositivo quiosco se rechazan, cada una con su motivo. Si la respuesta no llega, presentar de nuevo la credencial es seguro: nadie queda registrado dos veces.

**Véase también:** [Registro con credencial NFC](#registro-con-credencial-nfc) · [Códigos QR de espacios (PDF)](#códigos-qr-de-espacios-pdf)

<!-- anchor: user.badges.nfc -->
### Registro con credencial NFC

**Público:** Propietario · Administrador/a

Usted quiere que los miembros registren su llegada acercando una tarjeta, sin teléfono.

<p><img src="images/user-badges-nfc.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. Abra [Credenciales RFID / NFC](https://fdittgen-png.github.io/deskilo/#/nfc-config).
2. Active **Activar registro por credencial NFC**.
3. Lea la línea **Este dispositivo**: indica si este dispositivo puede leer tarjetas.
4. Dé una tarjeta a cada miembro en [Miembros y planes](https://fdittgen-png.github.io/deskilo/#/members): abra las credenciales del miembro, toque **Registrar tarjeta** y acerque la tarjeta a la parte trasera del dispositivo.

**Conviene saber**

- Necesita un dispositivo Android con NFC. Los iPad no tienen NFC, y las credenciales QR siguen funcionando allí.
- El gestor de credenciales también permite emitir una **Nueva credencial**, **Revocar** una y **Guardar como PDF** para imprimir. Una credencial revocada puede eliminarse definitivamente.
- **Inicia mi sesión** está desactivado por defecto: una credencial que registra la llegada no inicia la sesión hasta que el miembro lo decida.
- Cada miembro también puede crear su propia credencial en sus ajustes personales.
- Seguridad del acceso con credencial: los PIN fallidos de todas las tarjetas del espacio comparten un límite, 50 por defecto durante la ventana de bloqueo (15 minutos por defecto). En los ajustes del espacio → Seguridad, un propietario puede reducirlo a 1–50. Al alcanzarlo, se pausa el acceso con credencial hasta que los intentos salgan de esa ventana y los propietarios reciben una alerta en los eventos. Los demás espacios siguen disponibles.
- Al gestionar las credenciales de un miembro, un aviso pide renovar el PIN si su longitud registrada está por debajo del mínimo actual o se desconoce porque se creó antes del registro de longitud. Los PIN antiguos siguen funcionando hasta que su titular los cambie; el gestor no muestra el PIN ni su hash.

**Véase también:** [Una tableta de pared para registrar la llegada](#modo-quiosco-una-tableta-de-pared-para-registrar-la-llegada)


<!-- anchor: user.documents.add -->
### Añadir un documento a la biblioteca

**Público:** Propietario · Administrador/a

Usted quiere reunir en un solo lugar sus estatutos, guías, cuentas y actas para los miembros que los necesitan. La biblioteca contiene enlaces, no archivos.

<p><img src="images/user-documents-add.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. Abra [Documentos](https://fdittgen-png.github.io/deskilo/#/documents) y toque el botón de más.
2. Rellene **Concepto** y **Enlace (https://…)**.
3. Elija **Almacenado en**, **Categoría** y **Visible para**.
4. Toque **Guardar**.

**Conviene saber**

- La biblioteca necesita la función **Biblioteca de documentos** y el permiso para gestionarla.
- Quite un documento con su papelera: antes pregunta **¿Quitar el documento?**
- Los miembros que pueden abrir la biblioteca ven los documentos que les corresponden, agrupados por categoría.

**Véase también:** [Título del documento](#título-del-documento) · [Enlace](#enlace) · [Visible para](#visible-para)

<!-- anchor: user.documents.title -->
### Título del documento

**Público:** Propietario · Administrador/a

Usted quiere que los miembros reconozcan un documento de un vistazo.

**Pasos**

1. En el formulario de añadir un documento, escriba el **Título**.

**Conviene saber**

- Un documento necesita un título y un enlace https://, o se rechaza **Guardar**.
- Escríbalo pensando en quien lo lee, pues es la línea que ve en la biblioteca.

**Véase también:** [Añadir un documento a la biblioteca](#añadir-un-documento-a-la-biblioteca)

<!-- anchor: user.documents.url -->
### Enlace

**Público:** Propietario · Administrador/a

Usted quiere que el documento se abra donde ya está.

**Pasos**

1. Pegue el enlace para compartir de su unidad en **Enlace (https://…)**.

**Conviene saber**

- DesKilo guarda el enlace, no el archivo. Los derechos de acceso se gestionan donde está el documento.
- El enlace debe empezar por https://.

**Véase también:** [Almacenado en](#almacenado-en)

<!-- anchor: user.documents.provider -->
### Almacenado en

**Público:** Propietario · Administrador/a

Usted quiere que los miembros vean dónde se guarda el documento.

**Pasos**

1. Elija **Almacenado en**: Google Drive, OneDrive, SharePoint, Dropbox, Nextcloud o un enlace.

**Conviene saber**

- Es una etiqueta con un icono. No se recupera nada por usted.

**Véase también:** [Enlace](#enlace)

<!-- anchor: user.documents.category -->
### Categoría

**Público:** Propietario · Administrador/a

Usted quiere que la biblioteca se lea como una estantería ordenada.

**Pasos**

1. Elija una **Categoría**: **Estatutos y legal**, **Guías y manuales**, **Estados financieros**, **Actas de reuniones** u **Otros documentos**.

**Conviene saber**

- La biblioteca agrupa los documentos bajo estos encabezados y solo muestra un encabezado que tenga algún documento.

**Véase también:** [Visible para](#visible-para)

<!-- anchor: user.documents.role -->
### Visible para

**Público:** Propietario · Administrador/a

Usted quiere algunos documentos para todos y otros solo para la junta.

**Pasos**

1. Elija **Visible para**: **Todos los miembros**, **Admins y propietarios** o **Solo propietarios**.

**Conviene saber**

- El servidor lo hace cumplir. Un miembro que no puede ver un documento no lo recibe en absoluto.

**Véase también:** [Añadir un documento a la biblioteca](#añadir-un-documento-a-la-biblioteca)

<!-- anchor: user.workspace.export.space-xml -->
### Exportar el espacio (XML)

**Público:** Propietario · Administrador/a con el permiso

Usted quiere un archivo con el plano y los ajustes, para guardarlo como copia de seguridad, reutilizarlo o llevarlo a otro espacio.

<p><img src="images/user-workspace-settings-tools--tools.es.b800f8256.jpg" width="280"></p>

**Pasos**

1. Abra [Espacio](https://fdittgen-png.github.io/deskilo/#/workspace-settings?section=tools) y vaya a **Plantillas y datos**.
2. Toque **Exportar el espacio (XML)**.

**Conviene saber**

- Contiene los ajustes y el plano. Nunca incluye miembros, reservas ni datos de dinero, ni el código de invitación ni las credenciales de pago.
- Con **Configuración en el archivo del espacio** activada, el archivo incluye también tarifas, tipos de IVA, reglas, roles, sus propias unidades, sus actividades, servicios y bonos, y las salas de clases. Un profesor, un cliente, un bono vendido y un contador no viajan nunca, y un precio conserva su moneda: un espacio que cuenta en otra pone los suyos.
- También viajan las listas que usted prepara: grupos y variantes de artículos, categorías de gastos, grupos de clientes, condiciones de pago, cargos, pases de invitado y los precios de los puestos. Los códigos de artículos, las recetas, los informes y todo lo de la caja se quedan, igual que un precio acordado con un profesor.
- El archivo se guarda en su dispositivo.

**Véase también:** [Importar el espacio (XML)](#importar-el-espacio-xml)

<!-- anchor: user.workspace.export.space-import -->
### Importar el espacio (XML)

**Público:** Propietario · Administrador/a con el permiso

Usted quiere aplicar a un espacio un archivo exportado.

**Pasos**

1. En [Espacio](https://fdittgen-png.github.io/deskilo/#/workspace-settings?section=tools), bajo **Plantillas y datos**, toque **Importar el espacio (XML)**.
2. Elija el archivo y lea la vista previa: plantas, oficinas, mesas, asientos y configuración.
3. Toque **Sustituir e importar**.

**Conviene saber**

- Sustituye el plano actual y sobrescribe los ajustes. No se puede deshacer.
- Lo que este espacio tiene con el mismo nombre queda como está, igual que lo que se cambió aquí. La vista previa nombra cada fila que no llega y por qué, y después **No aplicado** las nombra otra vez, con **Configurar** junto a lo que usted completa aquí. Una plantilla aplicada a un espacio responde igual y cita en **Aún por hacer aquí** las clases a las que aún les falta un profesor.
- Cuando un espacio ya tiene reservas, solo se aplica la configuración. El plano se conserva, y la app lo dice.
- Un archivo ilegible, o que no es de DesKilo, se rechaza con un mensaje claro.
- Cuando el archivo incluye una configuración y **Configuración en el archivo del espacio** está desactivada en este espacio, la app pregunta antes: **Activar y aplicar** la aplica, **Importar sin la configuración** importa el resto, y la vista previa indica entonces «Configuración: no aplicada.» Solo a quien puede cambiar la configuración se le ofrece activarla.

**Véase también:** [Exportar el espacio (XML)](#exportar-el-espacio-xml)

<!-- anchor: user.workspace.export.library -->
### Biblioteca de espacios

**Público:** Propietario · Copropietario · Administrador/a con el permiso

Usted quiere partir de una configuración que alguien ha preparado, o guardar la suya con un nombre. La biblioteca muestra las dos cosas, y puede mirar dentro de cada una antes de tomar nada.

**Pasos**

1. Active **Biblioteca de espacios** en [Funciones](https://fdittgen-png.github.io/deskilo/#/features).
2. Abra [Espacio](https://fdittgen-png.github.io/deskilo/#/workspace-settings?section=tools), vaya a **Plantillas y datos** y toque **Biblioteca de espacios**.
3. En **Partir de la biblioteca** encuentra lo que trae la app y lo que otros le ofrecen. En **Sus plantillas** encuentra lo que usted guardó.
4. Toque **Ver el contenido** en una tarjeta. Lee lo que trae la configuración, y **Todos los ajustes** los nombra uno por uno.

**Conviene saber**

- Una tarjeta dice cuántas plantas, mesas y asientos vienen con ella, o **Sin plano**. Debajo lee una descripción y quién puede verla.
- Mirar no cambia nada en su espacio.
- Quien puede abrir los ajustes del espacio ve la biblioteca. Solo un propietario o un copropietario activo guarda, toma y comparte.

**Véase también:** [Guardar este espacio como plantilla](#guardar-este-espacio-como-plantilla) · [Tomar una configuración de la biblioteca](#tomar-una-configuración-de-la-biblioteca) · [Compartir una configuración](#compartir-una-configuración)

<!-- anchor: user.workspace.export.library-save -->
### Guardar este espacio como plantilla

**Público:** Propietario · Copropietario

Usted quiere conservar la forma en que está configurado su espacio, para una segunda casa o para alguien que empieza.

**Pasos**

1. En la [biblioteca](https://fdittgen-png.github.io/deskilo/#/library), toque **Crear plantilla**.
2. Escriba un **Nombre de la plantilla**.
3. En **Lo que viaja**, desmarque las partes que deben quedarse con usted.
4. Lea lo que figura en **Nunca se publica**, y los nombres que viajan con el plano.
5. Elija en **Quién puede verla** y toque **Guardar**.

**Conviene saber**

- Sus precios viajan. Un espacio que cuenta en otra moneda no los toma.
- Las personas no viajan nunca, ni lo que reservaron o compraron, ni quién da una clase. Su dirección, sus números fiscales y legales, sus datos bancarios, sus sedes, sus diseños de documentos y los enlaces a sus documentos también se quedan con usted. Los **Textos de invitación** solo viajan si usted los marca.
- Cuando un texto nombra a una persona o contiene una dirección, un número o una cuenta, no se guarda nada. La app dice dónde está: quítelo allí y guarde de nuevo.
- Guardar de nuevo con el mismo nombre crea la versión siguiente, en lugar de la anterior. Quién puede verla no cambia, salvo que lo modifique en **Quién puede verla**.

**Véase también:** [Compartir una configuración](#compartir-una-configuración) · [Exportar el espacio (XML)](#exportar-el-espacio-xml)

<!-- anchor: user.workspace.export.library-take -->
### Tomar una configuración de la biblioteca

**Público:** Propietario · Copropietario

Usted quiere usar una configuración preparada sin perder lo que tiene. Una vista previa muestra primero cada parte, y usted decide.

**Pasos**

1. En la [biblioteca](https://fdittgen-png.github.io/deskilo/#/library), toque **Ver los cambios** en la tarjeta.
2. Lea el estado de cada parte: **Nuevo**, **Cambia lo que tiene**, **Ya es igual** o **Requiere atención**.
3. Marque lo que quiera. Lo nuevo ya está marcado. Lo que cambiaría algo que tiene no lo está, ni tampoco una parte que usted cambió aquí: indica **Personalizado aquí**.
4. Toque el botón que cuenta sus cambios. Para los precios y los roles, la app pregunta una vez más.

**Conviene saber**

- Lo que usted creó con el mismo nombre queda como está, y la vista previa lo nombra.
- Cuando cambió el nombre o quitó algo que trajo una versión anterior, la vista previa lo nombra en «Renombrado o quitado aquí». Marque esa parte y llega de nuevo, junto a lo que ya tiene.
- Lo que llega sin precio queda desactivado hasta que usted fije uno. Después, **No aplicado** nombra lo que no llegó, y **Aún por hacer aquí** lo que queda por hacer.
- Cuando hay una versión más nueva, la tarjeta lo dice y nombra la versión que usted usa. **Ver las novedades** abre la misma vista previa: nada se actualiza solo. Un lugar que tiene otro nombre en la versión nueva llega junto al antiguo.

**Véase también:** [Biblioteca de espacios](#biblioteca-de-espacios) · [Importar el espacio (XML)](#importar-el-espacio-xml)

<!-- anchor: user.workspace.export.library-share -->
### Compartir una configuración

**Público:** Propietario · Copropietario

Usted quiere que otros trabajen como usted: una persona, una empresa con la que está vinculado o todas las casas de su organización.

**Pasos**

1. En la [biblioteca](https://fdittgen-png.github.io/deskilo/#/library), abra el menú de la configuración en **Sus plantillas** y elija **Personas que invito**. La app muestra lo que contiene y le pide que confirme.
2. Abra otra vez el menú y toque **Compartir…**.
3. Escriba una **Dirección de e-mail** y toque **Invitar**, toque una empresa en **Empresas vinculadas**, o active «Todas las casas de» con el nombre de su organización.
4. Para retirarla, toque la cruz junto al nombre, o desactive las casas.

**Conviene saber**

- Con **Solo yo** nadie más la lee, aunque haya nombres en la lista. La ventana lo dice y ofrece abrirla. Con **Todos (la biblioteca)** puede leerla cualquiera que inicie sesión aquí.
- Una persona invitada la lee en cuanto inicia sesión con esa dirección. En una empresa vinculada y en las casas la lee quien las configura. Un propietario o un copropietario activo puede tomarla allí.
- Cuando termina el vínculo o una casa deja la organización, el acceso termina enseguida. Lo que se tomó antes se queda.
- Lo que otros tomaron es suyo. Cuando usted guarda una versión nueva, su biblioteca se lo dice, y ellos deciden.

**Véase también:** [Guardar este espacio como plantilla](#guardar-este-espacio-como-plantilla) · [Organización](#organización-1)

<!-- anchor: user.workspace.export.config-pdf -->
### Exportar la configuración (PDF)

**Público:** Propietario · Administrador/a con el permiso

Usted quiere un documento con todos los parámetros, para leerlo, firmarlo o entregarlo a un contable.

<p><img src="images/user-workspace-export-reports.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. Abra [Informes](https://fdittgen-png.github.io/deskilo/#/reports?section=documents) y elija **Documentos del espacio**.
2. Toque **Exportar configuración (PDF)**.

**Conviene saber**

- Es una instantánea completa de los ajustes, los miembros y el plano. Es un registro, no una copia de seguridad: solo el XML se puede volver a importar.

**Véase también:** [Exportar el espacio (XML)](#exportar-el-espacio-xml)

<!-- anchor: user.workspace.export.workspace-report -->
### Informe del espacio

**Público:** Propietario · Administrador/a con el permiso

Usted quiere el espacio como documento: sus lugares, precios y reglas.

**Pasos**

1. Abra [Informes](https://fdittgen-png.github.io/deskilo/#/reports?section=documents) y elija **Documentos del espacio**.
2. Toque **Informe del espacio**.

**Conviene saber**

- Lo genera la plantilla de espacio del editor de informes, de modo que su aspecto sigue el diseño que haya elegido.

**Véase también:** [Exportar la configuración (PDF)](#exportar-la-configuración-pdf)

<!-- anchor: user.workspace.export.space-qr -->
### Códigos QR de espacios (PDF)

**Público:** Propietario · Administrador/a con el permiso

Usted quiere una tarjeta QR en cada asiento, mesa, oficina y planta, para que la gente reserve o registre su llegada escaneándola.

**Pasos**

1. Abra [Informes](https://fdittgen-png.github.io/deskilo/#/reports?section=documents) y elija **Documentos del espacio**.
2. Toque **Códigos QR de espacios (PDF)**.
3. Elija **Tamaño de la tarjeta**, **Tamaño del código QR** e **Información en la tarjeta**, y toque **Guardar**.
4. Imprima, recorte y pegue cada tarjeta en su lugar.

**Conviene saber**

- Necesita la función **Códigos QR de espacios**.
- Escanear una tarjeta abre la misma hoja que muestra el quiosco.

**Véase también:** [Una tableta de pared para registrar la llegada](#modo-quiosco-una-tableta-de-pared-para-registrar-la-llegada)

<!-- anchor: user.workspace.export.excel -->
### Exportar los datos (Excel)

**Público:** Propietario · Administrador/a con el permiso

Usted quiere sus cifras en una hoja de cálculo para su propio análisis.

**Pasos**

1. Abra [Informes](https://fdittgen-png.github.io/deskilo/#/reports?section=documents) y elija **Documentos del espacio**.
2. Toque **Exportar datos (Excel)**.

**Conviene saber**

- Llega como un único ZIP: un libro con una pestaña para reservas, pagos, facturas, miembros y el plano, un manifiesto que cuenta las filas y los archivos guardados del espacio.
- El original de cada factura electrónica recibida está sin cambios, como XML o PDF, en la carpeta **e-invoices-received** del ZIP. Si alguno no se pudo leer, el archivo **manifest.json** lo nombra y dice por qué.
- Necesita la función **Exportación de datos (Excel)** y el permiso de exportar datos. Es solo una exportación: nada la vuelve a leer.

**Véase también:** [Exportar el espacio (XML)](#exportar-el-espacio-xml)

<!-- anchor: user.workspace.sites -->
### Sedes

**Público:** Propietario · Administrador/a

Usted dirige más de una dirección y quiere que cada planta y cada miembro pertenezcan a la correcta.

**Pasos**

1. Active **Sedes** en [Funciones](https://fdittgen-png.github.io/deskilo/#/features).
2. Abra [Sedes](https://fdittgen-png.github.io/deskilo/#/settings/sites) y toque **Añadir una sede**.
3. Rellene **Nombre de la sede**, **Calle y número**, **Código postal**, **Ciudad** y **País**. El formulario empieza con la dirección de su empresa: cámbiela por la de la sede. Solo el nombre es obligatorio.
4. Guarde y elija después las plantas que le pertenecen. **¿Desde cuándo?** pregunta el día en que la planta cambia de sede; se propone hoy.

**Conviene saber**

- **Sedes** no necesita plazas: un estudio o una tienda con una segunda dirección también la activa. Solo un negocio con plazas tiene niveles que elegir.
- La sede predeterminada lleva la dirección del espacio. La sede de origen de un miembro es la dirección que figura en sus documentos.
- Una planta se queda en su sede si dos contratos de alquiler en vigor fueran a cubrir entonces el mismo lugar. Dé primero al lugar un último día en uno de los contratos: véase [Los lugares que incluye un contrato de alquiler](#los-lugares-que-incluye-un-contrato-de-alquiler).
- Lo anterior a ese día se queda en la sede antigua: sus costes y sus reservas. **Sedes anteriores**, debajo de la planta, nombra cada una con sus días.
- Una planta cambia de sede hoy o en un día pasado, nunca en un período cerrado de los libros. El rechazo indica el primer día abierto.
- **Conocido desde** significa que la sede anterior a ese día no se registró. Los costes de un día anterior figuran en la primera sede conocida.
- **Eliminar esta sede** devuelve sus plantas y miembros a la sede predeterminada.
- Una sede que es su propia entidad legal puede llevar su propio registro y número de IVA.

<!-- anchor: user.people.overview -->
## Miembros, planes y facturación

Este capítulo está dirigido a propietarios y administradores de facturación. Sigue el dinero desde la persona hasta la lista de precios: quién está en su espacio y con qué plan, cómo se fija el precio de cada plan, qué más vende, cómo le pagan los miembros y los gastos que paga usted mismo.

En este capítulo:
- [Miembros y planes](#miembros-y-planes): la lista, la ficha del miembro y todo lo que puede configurar para una persona
- [Facturación](#tramos-de-tarifas): tramos de tarifas, niveles de suscripción, paquetes de días y calendario de facturación
- [Servicios y accesorios](#un-servicio): los extras que vende
- [Instrucciones de pago y pagos en línea](#medios-de-pago-e-instrucciones): cómo le pagan los miembros
- [Gastos programados](#gastos-programados): costes que se repiten solos

<!-- anchor: user.members.list -->
### Miembros y planes

**Público:** Administrador/a · Propietario

Quiere ver quién está en su espacio, con qué plan, y abrir a cualquier persona para cambiar su configuración.

<p><img src="images/user-members-list.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. Abra [Miembros y planes](https://fdittgen-png.github.io/deskilo/#/members) desde el menú.
2. Lea cada fila: el nombre, la parte del plan (o **Sin suscripción**), el rol y un estado cuando no es el habitual: **Pendiente**, **En pausa** o **Salido**.
3. Pulse una fila para abrir la [ficha del miembro](#la-ficha-del-miembro) de esa persona.

**Conviene saber**

- Cuando hay personas con un plan completo que nadie eligió, una línea encima de la lista dice cuántas son y cuánto cuestan esos planes al mes. **Verlos** las nombra; **Quitar estos planes** pone fin a los planes. Los meses ya facturados no cambian.
- Cuando hay cargos o pagos de una persona sin cuenta que nunca se contabilizaron, una tarjeta encima de la lista dice cuántos son, de quién y el importe. **Contabilizarlos** contabiliza exactamente ese importe; **Descartarlos** no contabiliza nada. Lo que una de sus reglas de validación deja a otra persona sigue pendiente, y un mensaje dice a quién espera. Si algo cambió desde que abrió la página, no se contabiliza nada y la tarjeta muestra el importe nuevo.
- Una fila muestra también las etiquetas **máx.** y **a la vez** cuando ha fijado un [límite de reservas](#límite-de-reservas) o más de una [reserva simultánea](#reservas-simultáneas).
- La lista no muestra ninguna dirección de correo; usted encuentra a una persona por su dirección y la lee en su página. En un ordenador, **Columnas**, encima de la tabla, añade la columna del correo solo para usted.
- Una tableta de pared conectada como quiosco lleva la marca **Dispositivo**, y una empresa que usted gestiona como perfil gestionado la marca **Empresa**. Los filtros **Personas**, **Dispositivos** y **Empresas** encima de la lista muestran un solo tipo a la vez.
- Según las funciones activadas, la barra superior (botones de icono con descripción emergente) ofrece **Notificar a todos los admins**, **Añadir un perfil gestionado** y, para los propietarios, **Invitar a un miembro** y **Facturación**.
- Los administradores también acceden a esta pantalla; los controles que cambian el dinero o los roles quedan en manos del propietario.

**Véase también:** [Invite a un miembro](#invite-a-un-miembro) · [Facturación](#tramos-de-tarifas)

<!-- anchor: user.members.invite -->
### Invite a un miembro

**Público:** Propietario

Quiere que alguien se una a su espacio.

**Pasos**

1. En [Miembros y planes](https://fdittgen-png.github.io/deskilo/#/members), pulse **Invitar a un miembro**.
2. Comparta el ID del espacio o su código QR, como se explica en [El ID del espacio](#el-id-del-espacio).
3. Cuando la persona solicite unirse, su fila aparece como **Pendiente**. Ábrala y elija **Aprobar membresía** o **Rechazar membresía**.

**Conviene saber**

- Al rechazar, puede añadir un breve comentario.
- Hasta que usted decida, la persona no tiene acceso al espacio.

**Véase también:** [Miembros pendientes y en pausa](#miembros-pendientes-y-en-pausa) · [Añada un perfil gestionado](#añada-un-perfil-gestionado)

<!-- anchor: user.members.managed -->
### Añada un perfil gestionado

**Público:** Administrador/a · Propietario

Alguien todavía no tiene cuenta, pero usted quiere reservar, facturar y gestionar en su nombre. Crea un perfil, lo gestiona usted y se lo entrega a la persona cuando se una.

<p><img src="images/user-members-managed.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. En [Miembros y planes](https://fdittgen-png.github.io/deskilo/#/members), pulse **Añadir un perfil gestionado**.
2. Rellene la identidad de la persona y guarde. La ficha del miembro lleva entonces una etiqueta **Gestionado**. En un espacio que reserva plazas, **Plan** indica con qué empieza la persona: **Sin plan**, salvo que elija un nivel con su precio al mes. Si la persona quizá ya está aquí, el formulario lo dice: [Quién ya está aquí](#quién-ya-está-aquí).
3. Para corregir los datos más tarde, abra la ficha del miembro y elija **Editar identidad**.
4. Cuando la persona esté lista, elija **Entregar a la persona**. Se crea un código personal vinculado a este perfil.
5. ¿Ha cambiado de opinión antes de que se use el código? Elija **Revocar la entrega**.

**Conviene saber**

- Si su espacio pide aprobación para los cambios de plan, un plan elegido aquí también la espera: hasta entonces la persona no tiene plan.
- Quien use el código se hace cargo del perfil, con sus reservas, facturas y suscripción, una vez que usted apruebe la membresía.
- Nadie puede enviar un mensaje a un miembro gestionado, porque nadie lo leería.
- La función debe estar activada en [Funciones](#un-interruptor-de-función).

**Véase también:** [La ficha del miembro](#la-ficha-del-miembro)

<!-- anchor: user.members.already-here -->
### Quién ya está aquí

**Público:** Administrador/a · Propietario

Usted añade una persona o una empresa que su negocio quizá ya conoce. El formulario lo dice antes de guardar, para que nadie figure dos veces en sus listas.

**Pasos**

1. Rellene el formulario de un nuevo cliente facturado, un perfil gestionado, un cliente, un profesional o un proveedor. Cada vez que sale de un campo, DesKilo compara lo que ha escrito con los registros de su negocio.
2. Lea la línea debajo del campo. Dice quién ya está aquí y como qué: «Sophie Martin ya está aquí: cliente desde marzo de 2026, 3 facturas». Encima aparece **Probablemente la misma persona o empresa** cuando coincide el NIF-IVA, el número de registro o el correo electrónico; **Podría ser la misma persona o empresa** cuando coincide el teléfono, o el nombre y el código postal.
3. Si es la misma, elija **Usar este registro**. Continúa con el registro que ya existe en lugar de crear otro. Si la persona está aquí con otra función, usted le añade la que falta.
4. Si no lo es, elija **Es otra persona**. La línea desaparece y, en cuanto guarda, DesKilo recuerda que no son la misma.

**Conviene saber**

- No se une nada: ninguno de los dos botones junta dos registros. Para unir dos fichas que ya existen, vea [Dos fichas de una misma persona](#dos-fichas-de-una-misma-persona).
- Cuando solo coincide el nombre, la línea es pequeña y no pregunta nada, porque muchas personas se llaman igual. Use el registro si es el correcto, o simplemente continúe.
- La línea nunca le detiene: puede guardar sin responder.
- Una empresa para la que quizá trabaja la persona, o una persona que quizá es contacto de la empresa, solo se nombra.
- Las líneas de [un archivo que usted importa](#importar-datos-de-un-archivo) se comparan del mismo modo, y cada una dice quién ya está aquí.

**Véase también:** [Clientes facturados](#clientes-facturados) · [Añada un perfil gestionado](#añada-un-perfil-gestionado) · [Profesionales](#profesionales)

<!-- anchor: user.members.page -->
### La ficha del miembro

**Público:** Administrador/a · Propietario

Quiere ver todo sobre una persona en una sola página: quién es, qué ha reservado, cómo contactarla, qué debe y cada ajuste que puede cambiar.

<p><img src="images/user-members-page--top.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. Pulse un miembro en [Miembros y planes](https://fdittgen-png.github.io/deskilo/#/members).
2. Lea la parte superior de la página: **Ahora mismo** muestra las próximas reservas, y después vienen los datos de contacto y la situación económica.
3. Use los botones bajo el nombre para una acción rápida. Según las funciones y sus permisos, verá algunos de estos: **Mensajes**, **Correo**, **Añadir un servicio** o **Enviar el acuerdo financiero**.
4. Vaya a **Gestionar** para cambiar la configuración de la persona, agrupada en **Membresía**, **Reglas de reserva**, **Facturación** y **Tarjetas y acceso**.

**Conviene saber**

- Cada fila de ajuste muestra su valor actual, así que rara vez necesita abrirla para saber la respuesta.
- Su propia ficha es más corta: nadie puede concederse derechos a sí mismo.
- Si la ficha no está activada en su espacio, las mismas acciones aparecen en una lista al pulsar la fila.
- **Roles aquí** muestra lo que la persona es para su negocio y permite añadir un rol; consulte [Roles aquí](#roles-aquí). Cuando un miembro se va, quienes gestionan los miembros saben qué funciones quedan sin él.
- **¿Está dos veces?** une dos fichas de la misma persona o empresa; consulte [Dos fichas de una misma persona](#dos-fichas-de-una-misma-persona).

**Véase también:** [Las acciones del miembro](#las-acciones-del-miembro) · [Roles y copropietarios](#la-matriz-de-roles)

<!-- anchor: user.members.roles-here -->
### Roles aquí

**Público:** Administrador/a · Propietario

Una persona puede ser varias cosas para su negocio: miembro, cliente, docente, con empleo, proveedor. Usted quiere verlas juntas, añadir una sin volver a escribir el nombre y terminar una sin tocar las demás.

**Pasos**

1. Abra la [ficha del miembro](#la-ficha-del-miembro) o la de un [cliente facturado](#clientes-facturados) y busque **Roles aquí**. Cada rol tiene una línea, con sus fechas cuando se conocen; pulse una línea con flecha para abrir su ficha.
2. Para dar a la persona un rol más, elíjalo en **Añadir un rol**. Se abre el formulario que ya conoce, relleno y vinculado a la persona.
3. Para terminar un rol, vaya a donde siempre se terminaba. Antes, la tarea nombra los roles que siguen y, si da clases, cuántas quedan previstas.
4. Marque un rol de esa lista para terminarlo hoy también. Las casillas empiezan vacías: lo que no marque sigue como está.

**Conviene saber**

- Solo ve los roles que tiene permiso para leer. **Añadir un rol** ofrece solo lo que falta, está activado y usted puede dar.
- Un rol no da acceso al espacio ni ningún permiso en la aplicación.
- Quien da clases o tiene empleo es primero miembro: ambos se ofrecen en la ficha de un miembro activo.
- Si un rol marcado no se puede terminar, se nombra y puede intentarlo de nuevo. Lo que ya terminó sigue terminado.
- Cuando un miembro se va, su ficha de docente sigue, ya sin vínculo con la persona.

**Véase también:** [Termine una membresía](#termine-una-membresía) · [Empleo y personal empleado](#empleo-y-personal-empleado)

<!-- anchor: user.members.two-records -->
### Dos fichas de una misma persona

**Público:** Administrador/a · Propietario

La misma persona o empresa está dos veces en sus listas, por ejemplo como miembro y como cliente facturado. Usted quiere una sola ficha que lo muestre todo, sin cambiar ningún documento.

**Pasos**

1. Abra una de las dos: su [ficha del miembro](#la-ficha-del-miembro) o su ficha entre los [clientes facturados](#clientes-facturados). En **¿Está dos veces?**, elija **Unir con otra ficha**.
2. Elija la segunda ficha. Puede buscar entre los miembros, los antiguos miembros y los clientes facturados; quienes comparten una palabra del nombre aparecen primero.
3. Lea **En qué se diferencian**. Se comparan el nombre, la empresa, la dirección, el país, el número de IVA, el número de registro, el correo electrónico, el teléfono y la forma de pago. Lo que usted no tiene derecho a leer se nombra, pero no se muestra.
4. Elija en **¿Qué ficha se queda?**. Esa ficha conserva sus propios datos. La otra pasa a ella y conserva también los suyos: no se borra nada. Un número de IVA o de registro que la ficha que se queda no tiene se toma de la otra. Si la ficha que se queda tiene acceso propio y ningún dato de facturación, el número sigue donde está: solo esa persona rellena su perfil. Al separar las fichas se retira, salvo que se haya cambiado desde entonces.
5. Lea **Qué ocurre** y elija **Unir**. Se abre la ficha que se queda, con una línea para la que se ha unido a ella.

**Lo que se traspasa.** Lo que está por venir pasa a la ficha que se queda: próximas clases, cursos con clases pendientes, bonos con sesiones restantes, suscripciones en curso, plazas reservadas, borradores de facturas, presupuestos y pedidos, y también las personas de contacto, direcciones adicionales y los códigos de artículo.

**Lo que se queda en la ficha anterior.** Las facturas emitidas, los pagos, los bonos agotados y las clases pasadas siguen donde se anotaron. Usted los ve junto con los de la ficha que se queda, y su importe pendiente cuenta ambos. Una factura emitida nunca se reescribe: conserva su número, su nombre y su dirección. Un pago puede liquidar una factura de cualquiera de las dos fichas, pero [Agrupar facturas en una](#agrupar-facturas-en-una) toma solo las facturas de una ficha cada vez.

**Cuando se rechaza.** La página da cada motivo. Si es posible al revés, lo dice.

- Ha elegido dos veces la misma ficha, o una que no representa a ninguna persona ni empresa: elija otra. Si una ya está unida, elija la ficha a la que pasó o sepárela primero.
- Las dos tienen su propio acceso, una de las dos da clases aquí o una está empleada aquí: siguen separadas.
- La ficha que pasa a la otra tiene el acceso o es de un miembro: deje que se quede esa ficha. También puede terminar primero una membresía.
- La ficha que pasa a la otra tiene un rol con derechos: quite primero el rol.
- Una es su propia ficha, tiene expedientes que usted no puede leer o datos que usted no ve: pídaselo a alguien que pueda.
- Los números de IVA o de registro son diferentes: corrija el incorrecto en su ficha.
- Una es una persona y la otra una empresa: si son lo mismo, indique la empresa en las dos fichas o en ninguna.
- Las dos están vinculadas a un negocio en DesKilo: termine primero uno de los dos vínculos.
- Las dos tienen reserva en la misma clase, o una plaza reservada no encaja con las reservas de la ficha que se queda: cancele una de las dos; una plaza también se puede mover.
- La ficha que pasa a la otra tiene algo abierto: un pedido, un presupuesto enviado o aceptado, cargos en ninguna factura, una solicitud que espera una decisión, un pago en curso o una sala alquilada para un día próximo. Termínelo primero.
- Algo debe conservarse sin cambios por ley: esa retención tiene que terminar primero.
- La aplicación no sabe nombrar el motivo: actualícela y vuelva a mirar.

**Volver a separar.** En la ficha que se queda, elija **Volver a separar** en la línea de la unión. La otra vuelve a ser una ficha propia y recupera lo que se había traspasado. Lo que usted haya añadido desde entonces a la ficha que se queda permanece allí. Si algo de lo traspasado se ha usado o cambiado, por ejemplo un bono, las dos siguen unidas y la página lo nombra.

**Conviene saber**

- **Clientes facturados** debe estar activado, y usted necesita los derechos **Gestionar miembros** y **Gestionar clientes facturados**. Quien solo gestiona miembros ve las uniones, pero no puede cambiarlas.
- Ningún acceso y ningún rol pasa a la otra ficha. Si alguien tenía [acceso a las facturas](#acceso-por-cuenta-de-un-cliente-facturado) de la ficha que pasa a la otra, ese acceso termina, y separar las fichas no lo devuelve.
- La ficha unida ya no se ofrece en listas ni búsquedas. Un enlace antiguo a ella dice que se unió, e **Ir a esa ficha** abre la que se queda.
- Un correo sobre una factura antigua, como un recordatorio, va a la dirección de correo de la ficha que se queda, si tiene una.

**Véase también:** [Roles aquí](#roles-aquí) · [Clientes facturados](#clientes-facturados) · [Termine una membresía](#termine-una-membresía)

<!-- anchor: user.members.actions -->
### Las acciones del miembro

**Público:** Administrador/a · Propietario

Quiere saber dónde está cada ajuste y quién puede cambiarlo.

<p><img src="images/user-members-actions--membership.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. Abra una [ficha del miembro](#la-ficha-del-miembro) y vaya a **Gestionar**.
2. En **Membresía**, elija **Pausar la membresía** o **Reactivar la membresía**, defina la [Copropiedad](#copropiedad), elija **Convertir en quiosco** o **Terminar la membresía** (véase [Termine una membresía](#termine-una-membresía)).
3. En **Reglas de reserva**, defina el [Límite de reservas](#límite-de-reservas), las [Reservas simultáneas](#reservas-simultáneas) y el [Tratamiento del IVA](#tratamiento-del-iva); el interruptor **Reservas de un espacio entero** aparece cuando la función está activada.
4. En **Facturación**, defina la [Suscripción](#la-suscripción-de-un-miembro), [Cuando se acaban los días](#cuando-se-acaban-los-días) y la [Negociación de precios](#negociación-de-precios).
5. En **Tarjetas y acceso**, abra **Credenciales** para emitir o revocar las credenciales de la persona.

**Conviene saber**

- Quien tiene el derecho de gestionar miembros pausa una membresía, la reactiva y cambia la suscripción. Si su empresa hace confirmar un cambio así, este espera hasta que alguien haya decidido. Lo que ocurre cuando se acaban los días y la copropiedad corresponden al propietario. Los administradores fijan los límites de reserva.
- La membresía de un propietario no se pausa: antes traspasa la empresa. La cuenta de un propietario o de un copropietario no se convierte en quiosco.
- Quien espera ser admitido lo es por la decisión de ingreso. Lo mismo vale para quien se fue y es readmitido: si su empresa hace confirmar los ingresos, espera entre las solicitudes, y quien lo pidió no decide solo. Una vez admitido, tiene lo que tiene un miembro nuevo. Si se rechaza la solicitud, su ficha queda como estaba.
- Nunca puede cambiar sus propios límites ni su copropiedad.
- La mayoría de estas filas solo se ofrecen para miembros activos.

**Véase también:** [Reglas de reserva](#límite-de-reservas) · [Grupo de facturación](#la-suscripción-de-un-miembro)

<!-- anchor: user.members.pending -->
### Miembros pendientes y en pausa

**Público:** Administrador/a · Propietario

Un recién llegado espera su decisión, o un miembro se toma un descanso, y quiere que el espacio los trate en consecuencia.

<p><img src="images/user-members-pending--membership.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. Abra el miembro cuya fila dice **Pendiente**.
2. Bajo **Membresía**, elija **Aprobar membresía** para dejar entrar a la persona, o **Rechazar membresía** para denegarlo.
3. Para poner en espera a un miembro activo, abra su ficha y elija **Pausar la membresía**.
4. Para reincorporarlo, elija **Reactivar la membresía**.

**Conviene saber**

- La decisión sobre un nuevo miembro también puede tomarse mediante las reglas de validación, como se explica en las [Reglas de validación](#reglas-de-validación-dominio-por-dominio).
- La pausa es cosa de los propietarios y conserva todo el historial.
- Un miembro que se fue aparece como **Salido** y no se puede pausar.
- Una pausa y un cambio de cuota cuentan por meses enteros, desde el primer mes cuyo primer día cae en su fecha o después; nada se prorratea. Un mes ya facturado conserva lo que dice su factura; un cambio cuenta desde el primer mes aún no facturado. Un mes en pausa desde su primer día no debe cuota de suscripción ni incluye medias jornadas; una pausa que empieza el 15 deja ese mes cobrado completo y libera el siguiente. La pestaña **Plan** de un miembro lista los cambios programados, con los meses cobrados y libres, y el primer extracto en que aparece un cambio de cuota. Al cambiar un plan, elija **Lo antes posible** o **Desde el primero de un mes**; una pausa toma el día en que empieza y, si se conoce, el día **De nuevo activo el**. Antes de aplicar, la tarea dice lo que el cambio supone en dinero y cuántas reservas caen en los meses liberados; una fecha imposible se rechaza con la más temprana posible.

**Véase también:** [Invite a un miembro](#invite-a-un-miembro)

<!-- anchor: user.members.leaving -->
### Termine una membresía

**Público:** Administrador/a · Propietario

Alguien deja su espacio. Usted termina su membresía y decide si le sigue facturando.

**Pasos**

1. Abra la [ficha del miembro](#la-ficha-del-miembro), vaya a **Gestionar** y elija **Terminar la membresía**. Necesita el derecho de gestionar miembros.
2. Lea qué termina y qué se conserva. La membresía termina hoy: la persona ya no puede abrir el espacio, usar aquí un distintivo ni reservar, y un cambio de tarifa o una pausa previstos quedan anulados. Las facturas emitidas y los importes pendientes quedan como están; las reservas ya hechas se conservan hasta que alguien las cancele.
3. En **¿Sigue siendo cliente?**, elija **Sí, conservar como cliente** para seguir facturando a la persona en la misma ficha, o **No, ya no es cliente**. Se propone sí cuando una factura sigue pendiente o un pedido sigue en curso, y el motivo figura debajo de la pregunta.
4. Elija **Terminar la membresía**.

**Conviene saber**

- **El último mes todavía se factura.** A quien se va se le factura el mes de su último día: la tarifa que tenía el primer día de ese mes, por el mes entero, y el uso tal como se reservó. Quien se va el día uno de un mes debe ese mes; quien estaba en pausa el día uno debe solo el uso. Los meses posteriores no se facturan. Terminado el mes, la persona aparece en [Facturar el mes](#facturar-el-mes) hasta que se factura; si faltan datos, la lista lo dice.
- Antes, la tarea nombra los demás roles que conserva la persona; consulte [Roles aquí](#roles-aquí).
- La pregunta aparece cuando **Clientes facturados** está activado y usted puede gestionar tanto los miembros como los clientes facturados. Quien ya es cliente lo sigue siendo, y la tarea lo dice. Un cliente no tiene acceso al espacio y no puede reservar nada.
- Si su espacio pide que un validador lo confirme, la persona sigue siendo miembro hasta que se decida. Su elección espera con la solicitud; si la solicitud se rechaza, se descarta.
- Puede decidirlo más tarde: en la ficha de la persona que se fue, elija **Conservar como cliente**, o **Recuperar como cliente** cuando su ficha se archivó. La membresía sigue terminada. No se ofrece si los datos de la persona se borraron.
- Nadie termina aquí su propia membresía, y un propietario traspasa antes el espacio.

**Véase también:** [Clientes facturados](#clientes-facturados) · [Miembros pendientes y en pausa](#miembros-pendientes-y-en-pausa)

<!-- anchor: user.members.subscription -->
### La suscripción de un miembro

**Público:** Propietario

Quiere definir a qué parte de los días del mes tiene derecho un miembro. Esa parte determina el tramo de tarifa, y el tramo fija el precio mensual.

<p><img src="images/user-members-subscription.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. Abra la ficha del miembro, vaya a **Facturación** y pulse **Suscripción**.
2. Elija **Sin suscripción**, uno de los niveles que ofrece, o escriba un número en **Personalizado (1–100)**.
3. Pulse un nivel para aplicarlo, o **Guardar** para un valor personalizado.

**Conviene saber**

- Los niveles ofrecidos son los que eligió en [Niveles de suscripción](#niveles-de-suscripción).
- Como propietario, siempre puede escribir un valor personalizado.
- **Sin suscripción** es para visitantes que compran bonos. No se puede combinar con el pago por uso: elija antes un bloque o un paquete.

**Véase también:** [Tramos de tarifas](#tramos-de-tarifas) · [Cuando se acaban los días](#cuando-se-acaban-los-días)

<!-- anchor: user.members.overage-policy -->
### Cuando se acaban los días

**Público:** Propietario

Quiere decidir qué ocurre cuando un miembro ha agotado todo su cupo mensual.

<p><img src="images/user-members-overage-policy.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. Abra la ficha del miembro, vaya a **Facturación** y pulse **Cuando se acaban los días**.
2. Elija **Bloquear más reservas**, **Cobrar el exceso (pago por uso)** o **Exigir comprar un paquete**.

**Conviene saber**

- El pago por uso aparece atenuado para un miembro sin suscripción, porque le permitiría reservar gratis.
- El precio del exceso procede del [tramo de tarifa](#exceso); los paquetes proceden de los [Paquetes de días](#paquetes-de-días).

**Véase también:** [La suscripción de un miembro](#la-suscripción-de-un-miembro)

<!-- anchor: user.members.reservation-limit -->
### Límite de reservas

**Público:** Administrador/a · Propietario

Quiere limitar cuántas reservas abiertas puede tener un miembro en total.

<p><img src="images/user-members-reservation-limit.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. Abra la ficha del miembro, vaya a **Reglas de reserva** y pulse **Límite de reservas**.
2. Pulse **Sin límite**, un valor predefinido (1, 2, 3, 5 o 10), o escriba un número en **Personalizado (1–100)**.
3. Pulse **Guardar** para un número personalizado.

**Conviene saber**

- Cuenta todas las reservas abiertas, sea cual sea su fecha. No es lo mismo que las [reservas simultáneas](#reservas-simultáneas), que cuentan las coincidencias en el tiempo.
- La lista muestra **máx.** y el número junto al miembro.
- No puede fijar su propio límite.

**Véase también:** [Límites de reserva](#límites-de-reserva)

<!-- anchor: user.members.simultaneous -->
### Reservas simultáneas

**Público:** Administrador/a · Propietario

Quiere permitir que un miembro tenga reservas que coinciden en el tiempo, por ejemplo dos puestos a la vez.

<p><img src="images/user-members-simultaneous.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. Abra la ficha del miembro, vaya a **Reglas de reserva** y pulse **Reservas simultáneas**.
2. Elija **Por defecto del espacio**, o un número: 1, 2, 3 o 5.

**Conviene saber**

- **Por defecto del espacio** sigue el número definido en [Disponibilidad](#políticas-de-reserva); uno significa un puesto cada vez.
- No es lo mismo que el [límite de reservas](#límite-de-reservas), que cuenta todas las reservas abiertas.
- No puede fijar el suyo propio.

**Véase también:** [Políticas de reserva](#políticas-de-reserva)

<!-- anchor: user.members.vat-treatment -->
### Tratamiento del IVA

**Público:** Administrador/a · Propietario

Quiere indicar a la aplicación qué es este miembro a efectos de IVA, para que sus facturas lleven el impuesto correcto.

<p><img src="images/user-members-vat-treatment.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. Abra la ficha del miembro, vaya a **Reglas de reserva** y pulse **Tratamiento del IVA**.
2. Elija **Automático**, **IVA nacional**, **Inversión del sujeto pasivo**, **Fuera de la UE** o **Comprador exento**.
3. Para **Comprador exento**, escriba el **Motivo de exención (impreso en la factura)**.
4. Pulse **Guardar**.

**Conviene saber**

- **Automático** aplica el lugar de prestación: un puesto, una oficina o una sala lleva su IVA para cualquier cliente; solo un servicio general (véase [Lugar de prestación de un servicio](#lugar-de-prestación-de-un-servicio)) aplica la inversión del sujeto pasivo para una empresa de otro país de la UE, o queda fuera del ámbito para una empresa fuera de la UE. Un consumidor paga su IVA viva donde viva. El diálogo muestra lo que el tratamiento elegido hace con cada tipo de línea.
- **Inversión del sujeto pasivo** está pensada solo para un miembro que compra servicios no vinculados a los locales: se aplica a todas las líneas.
- El mismo grupo ofrece **Condición del cliente** (**Empresa**, **Consumidor** o **Sin indicar**), que decide qué cláusulas de pago imprime una factura. Requiere el permiso de emitir facturas.
- **Inversión del sujeto pasivo**, **Fuera de la UE** y **Comprador exento** se registran, pero las facturas de esos miembros aún no se pueden emitir en la aplicación: se emiten fuera de la aplicación con su gestor.
- La función **IVA según el cliente** debe estar activada para que aparezca la fila de tratamiento del IVA, que ven los administradores y los propietarios; los tipos se definen en [Tipos de IVA](#fijar-los-tipos).

**Véase también:** [Régimen de IVA](#régimen-de-iva)

<!-- anchor: user.members.negotiation -->
### Negociación de precios

**Público:** Administrador/a de facturación · Propietario

Ha acordado con un miembro un precio distinto de su tarifa y quiere registrarlo como un acuerdo, en lugar de sobrescribir la tarifa.

<p><img src="images/user-members-negotiation.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. Abra la ficha del miembro, vaya a **Facturación** y pulse **Negociación de precios**.
2. Lea la tabla: la primera fila es la **Cuota mensual**, con lo que el miembro paga ahora y el precio nuevo al lado. **Añadir un servicio** trae una fila para un servicio o un paquete, y **Añadir** una para **Exceso por medio día** o **Descuento en suplementos**. Cambie solo los precios que difieren; la **Ocupación** está encima de la tabla.
3. Añada una **Nota** si es útil.
4. Pulse **Proponer para validación**.

**Conviene saber**

- Una fila igual a la tarifa no propone nada. Lo acordado hoy vuelve en forma de filas, con la tarifa al lado. La nueva cuota mensual figura encima del botón.
- El acuerdo espera su validación antes de aplicarse, como se explica en las [Reglas de validación](#reglas-de-validación-dominio-por-dominio).
- Para un mes entero vale un solo acuerdo: el último confirmado entre los que ya habían empezado el primer día del mes. Un acuerdo posterior vale desde su propio primer mes, con su ocupación; los meses anteriores conservan el suyo. El extracto y la factura de un mes cobran lo mismo.
- Mientras un precio propuesto espera, los precios del miembro dicen qué se propuso, desde cuándo y **A la espera de:** con los nombres. **Retirar** recupera su propia propuesta. Si usted es el propietario y nadie más puede decidir, **Decidirlo usted mismo** la resuelve, y queda registrado.
- Una vez activo, el miembro lo ve en su página de finanzas, con **Quién puede ver esto**. Quienes solo pueden consultar las negociaciones lo ven como **Solo lectura**.

**Véase también:** [Tramos de tarifas](#tramos-de-tarifas)

<!-- anchor: user.members.co-ownership -->
### Copropiedad

**Público:** Propietario

Quiere que alguien comparta la propiedad con usted, o que le sustituya si se va.

<p><img src="images/user-members-co-ownership.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. Abra la ficha del miembro, vaya a **Membresía** y pulse **Copropiedad**.
2. Elija **Sin copropiedad**, **Copropietario activo** o **Sucesor**.
3. Para convertir de inmediato a un copropietario en propietario de pleno derecho, elija **Promover a propietario ahora**.

**Conviene saber**

- Un copropietario activo tiene ya permisos de propietario y, si usted se va, asume el cargo automáticamente.
- Un sucesor pasa a ser propietario cuando se le promueve o cuando el propietario se va.
- En la lista de miembros, la fila muestra **Copropietario** o **Sucesor**.
- Requiere que la función **Copropietarios** esté activada, y no puede modificar su propia copropiedad.

**Véase también:** [La matriz de roles](#la-matriz-de-roles)

<!-- anchor: user.money.billing.fee-bands -->
### Tramos de tarifas

**Público:** Propietario · Administrador/a de facturación

Quiere fijar el precio de sus planes: lo que cuesta un mes para cada parte de los días y lo que cuesta una media jornada extra.

**Sin plazas**, la página pide un solo importe: **Cuota mensual**, lo que paga un miembro cada mes. Entonces no hay partes ni niveles de suscripción. **Paquetes de días** y el precio de una media jornada extra solo aparecen donde se reservan plazas. Un negocio que ya tiene varios tramos conserva su tabla.

<p><img src="images/user-money-billing-fee-bands--bands.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. Abra [Facturación](https://fdittgen-png.github.io/deskilo/#/billing) desde el menú.
2. Bajo **Tramos de tarifas**, la tabla muestra el rango, la cuota mensual y el exceso de cada tramo. Pulse un tramo para definir **Hasta %**, **Cuota mensual** y **Exceso** junto a la tabla, y pulse **Aplicar**.
3. Pulse **Añadir tramo** para dividir el último tramo. Para quitar un tramo, ábralo y pulse **Eliminar tramo**.
4. Si cobra IVA, elija el **Tipo de IVA** con el que se grava la tarifa. Se guarda con la página. A un negocio que no está registrado a efectos del IVA no se le pide ningún tipo en ninguna parte.
5. Pulse **Guardar** para guardar los tramos.

**Conviene saber**

- Cada fila empieza donde termina la anterior, y la última termina siempre en el 100 %. Si los tramos no encajan, la pantalla dice «Los tramos deben ser crecientes y terminar en 100 %.».
- Los precios son brutos: el IVA está incluido, cuando su espacio lo cobra.
- Al quitar un tramo, su rango se fusiona con el anterior.

**Véase también:** [La suscripción de un miembro](#la-suscripción-de-un-miembro) · [Niveles de suscripción](#niveles-de-suscripción)

<!-- anchor: user.money.billing.band-to -->
#### Hasta %

El límite superior del tramo, de 1 a 100. El siguiente tramo empieza donde termina este, de modo que un porcentaje siempre cae en un único tramo. El último tramo está fijado en 100.

<!-- anchor: user.money.billing.band-fee -->
#### Cuota mensual

Lo que cuesta un mes en este tramo. Cuando cobra IVA, la fila muestra la parte de IVA incluida.

<!-- anchor: user.money.billing.band-overage -->
#### Exceso

El precio de una media jornada por encima del cupo, para los miembros cuya política es el pago por uso.

<!-- anchor: user.money.billing.levels -->
### Niveles de suscripción

**Público:** Propietario · Administrador/a de facturación

Quiere elegir qué porcentajes ofrece cuando asigna un plan a alguien.

<p><img src="images/user-money-billing-fee-bands--levels.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. En [Facturación](https://fdittgen-png.github.io/deskilo/#/billing), busque **Niveles de suscripción**.
2. La tabla lista los niveles sugeridos (25 %, 50 %, 75 %, 100 %) y los suyos. Pulse un nivel sugerido para ofrecerlo o no, y pulse **Aplicar**.
3. Para añadir uno propio, pulse **Añadir nivel**, escriba un número en **Nivel (1–100)** y pulse de nuevo **Añadir nivel**.
4. Pulse **Guardar**.

**Conviene saber**

- Un negocio sin plazas, donde todos pagan lo mismo, no tiene niveles: fija una sola [Cuota mensual](#tramos-de-tarifas).
- Los niveles que elija son los que se ofrecen en la [Suscripción](#la-suscripción-de-un-miembro) de un miembro.
- Para quitar un nivel que haya añadido, ábralo y pulse **Quitar el nivel**.

**Véase también:** [Tramos de tarifas](#tramos-de-tarifas)

<!-- anchor: user.money.billing.level-value -->
#### Valor del nivel

Un porcentaje de 1 a 100: la parte de los días del mes que incluye el plan.

<!-- anchor: user.money.billing.custom-level -->
#### Permitir un valor negociado

El interruptor **Permitir un valor personalizado negociado** se guarda junto con los niveles. Como propietario, siempre puede escribir un porcentaje personalizado en la **Suscripción** de un miembro, diga lo que diga este interruptor.

<!-- anchor: user.money.billing.packages -->
### Paquetes de días

**Público:** Propietario · Administrador/a de facturación

Quiere vender bloques de días a los miembros que agotan su cupo.

<p><img src="images/user-money-billing-fee-bands--packages.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. En [Facturación](https://fdittgen-png.github.io/deskilo/#/billing), busque **Paquetes de días**. La tabla muestra los días, el precio y el tipo de IVA de cada paquete, y un interruptor. Pulse un paquete para corregirlo junto a la tabla.
2. Desactive un paquete para dejar de venderlo, o actívelo para volver a venderlo.
3. Para crear un paquete, siga [Nuevo bono](#nuevo-bono).

**Conviene saber**

- **Paquetes de días** solo aparece donde se reservan plazas.
- Los miembros cuya política es **Exigir comprar un paquete** compran estos cuando se les acaban los días.
- Un paquete que ya se ha vendido conserva su precio, sus días y su tipo. Para cambiarlos, desactívelo y añada uno nuevo.

**Véase también:** [Cuando se acaban los días](#cuando-se-acaban-los-días)

<!-- anchor: user.money.billing.package-new -->
### Nuevo bono

**Público:** Propietario · Administrador/a de facturación

Quiere añadir un bloque de días a su lista de precios.

<p><img src="images/user-money-billing-fee-bands--new.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. En [Facturación](https://fdittgen-png.github.io/deskilo/#/billing), bajo **Paquetes de días**, pulse **Añadir paquete**. Escriba el nombre, los días y el precio.
2. Si cobra IVA, elija su **Tipo de IVA**.
3. Pulse **Añadir paquete** para añadirlo.

**Conviene saber**

- El paquete está a la venta en cuanto aparece, activado.
- Cuando la función de bonos está activada, debajo hay una tabla de **Bonos**. Pulse un bono para corregirlo, o añada uno del mismo modo.
- Para vender un bono, abra la ficha del miembro y pulse **Vender un bono**. Elíjalo en la lista, que muestra su precio con IVA y su validez; el botón nombra el importe antes de pulsarlo.

**Véase también:** [Paquetes de días](#paquetes-de-días)

<!-- anchor: user.money.billing.package-name -->
#### Nombre del paquete

Lo que ven los miembros al comprar y lo que dice la línea de la factura.

<!-- anchor: user.money.billing.package-days -->
#### Días del paquete

Cuántos días concede el paquete, uno o más.

<!-- anchor: user.money.billing.package-price -->
#### Precio del paquete

El precio del paquete completo, bruto. La fila muestra los días, el precio y, cuando se aplica IVA, el IVA incluido.

<!-- anchor: user.money.billing.schedule -->
### Calendario de facturación

**Público:** Propietario · Administrador/a de facturación

Quiere elegir cuándo salen las dos facturas automáticas: la suscripción antes del mes y el consumo del mes después de este.


**Pasos**

1. Abra [Espacio](https://fdittgen-png.github.io/deskilo/#/workspace-settings?section=payments) y el grupo **Pagos y facturación**.
2. Pulse **Calendario de facturación**.
3. Bajo **Suscripción, por adelantado**, active o desactive **Emitir automáticamente** y elija **Días antes de que empiece el mes**. La línea de debajo le indica la fecha resultante.
4. Bajo **El mes recién terminado**, active o desactive **Emitir automáticamente**. Active **También cuando no hay nada que pagar** para enviar un documento a cero.
5. Pulse **Guardar**.

**Conviene saber**

- Cada mitad necesita tener su función activada en [Funciones](#un-interruptor-de-función): «Facturas de suscripción» y «Facturas de fin de mes».
- Por tanto, la factura de suscripción puede nombrar un mes que aún no ha empezado.
- Las facturas salen de noche, por sí solas. Una noche en la que la ejecución no tuvo lugar se recupera mientras dure el mes. No se emite nada de los meses anteriores: facture esos usted mismo en [La pantalla de Facturación](#la-pantalla-de-facturación).
- Debajo de los días lee cuándo fue la última ejecución, cuántas facturas emitió y cuántas no. Pulse ese número, o **Ver los motivos**, para ver para quién y por qué. La siguiente ejecución lo intenta de nuevo.
- La misma lista nombra los gastos previstos que no se registraron y las ejecuciones que fallaron. Solo ve los gastos previstos si puede ver los gastos.

**Véase también:** [Reglas de recordatorio](#reglas-de-recordatorio) · [Tramos de tarifas](#tramos-de-tarifas)

<!-- anchor: user.money.services.overview -->
### Un servicio

**Público:** Propietario · Administrador/a de facturación

Vende algo que no es un puesto: una taquilla, impresión, café. Lo da de alta una vez y lo añade al mes de un miembro con un toque.

<p><img src="images/user-money-services-overview.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. Abra [Servicios](https://fdittgen-png.github.io/deskilo/#/services) desde el menú.
2. Pulse un servicio para editarlo, o el botón más para crear un **Nuevo servicio**.
3. Rellene el [Nombre](#nombre-del-servicio), el [Precio](#precio-del-servicio) y, cuando cobre IVA, el **Tipo de IVA**.
4. Pulse **Guardar**.

**Conviene saber**

- Un servicio nunca se elimina, solo se desactiva, porque hay facturas que lo mencionan.
- Si otra persona cambió el mismo campo de un servicio mientras usted lo tenía abierto, no se sobrescribe nada: el formulario indica debajo del campo lo que está guardado ahora y lo que usted vio, y usted toma ese valor o conserva el suyo.
- Un servicio que procede de un stock muestra cuántas unidades quedan, o **Agotado**.
- Para registrar uno a un miembro, use **Añadir un servicio** en su ficha. Elija el servicio y la cantidad; el botón nombra el importe. El mes es el actual; **Otro mes** permite volver atrás.
- **Mostrar en nuestra página pública**: la página pública, su ficha en Descubrir y la búsqueda por servicio recogen los 12 primeros servicios públicos, en el orden de la lista de servicios (categoría y luego nombre). La lista indica cuántos servicios son públicos y señala los que la página no muestra.
- **Condiciones de comparación**: una vez público un servicio, indique por qué se entiende su precio, qué ofrece, para cuántas personas, quién puede contratarlo y los cargos adicionales. Los visitantes solo comparan su precio con el de otro lugar si se indica cada una de estas condiciones, en la misma moneda; una condición en **No indicado** muestra el servicio por separado, nunca clasificado.

**Véase también:** [Accesorios](#accesorios) · [La ficha del miembro](#la-ficha-del-miembro)

<!-- anchor: user.money.services.name -->
#### Nombre del servicio

Lo que dice la línea de la factura. Si lo renombra, solo cambian los documentos nuevos.

<!-- anchor: user.money.services.price -->
#### Precio del servicio

El precio de una unidad, bruto: el miembro paga exactamente esto, y el IVA forma parte de ello. El **Tipo de IVA** solo decide qué parte es impuesto.

<!-- anchor: user.money.services.supply -->
#### Lugar de prestación de un servicio

Dónde se debe el IVA de este servicio. **Vinculado a los locales**, el valor por defecto de un negocio que reserva espacios, mantiene su IVA para cualquier cliente: un puesto, una oficina, una sala y lo que se usa en el lugar tributan donde se encuentra el inmueble. Elija **Servicio general (no vinculado a los locales)** solo para lo que no está ligado al edificio, como la gestión del correo o una oficina virtual: para una empresa de otro país de la UE esa línea aplica entonces la inversión del sujeto pasivo, y para una empresa fuera de la UE queda fuera del ámbito; un consumidor sigue pagando su IVA. Cada cargo registrado conserva la elección vigente en ese momento. Un negocio que no reserva espacios empieza en cambio un servicio nuevo como servicio general, un valor por defecto que usted confirma: cada opción de la lista dice cómo tributa. Un servicio existente conserva su clase cuando usted activa o desactiva la reserva de espacios. El campo aparece cuando usted cobra IVA y la función **Lugar de prestación por servicio** está activada, o cuando su negocio no reserva espacios. Está detrás de **Más**, cuya línea dice la opción actual.

<!-- anchor: user.money.services.active -->
#### Activo

Al editar un servicio, el interruptor **Activo** decide si todavía se puede vender. Desactívelo para algo que ya no se ofrece; la lista lo atenúa y escribe **Inactivo**.

<!-- anchor: user.money.services.session -->
#### Ofrecido como sesión

Con la función **Clases y citas** activa, **Ofrecido como** indica si el servicio es **Una clase**, **Una cita** o **Un curso**, o **No es una sesión**. El tipo de negocio decide cuál aparece primero: un **Estudio** muestra primero **Una clase**, una **Consulta** o un **Salón** **Una cita**. Una sesión tiene una duración, y la **Capacidad habitual** va de 1 a 1000. **Nivel**, **Tipo de sala** y **Impartido en línea** son opcionales. Una forma de ofrecer que esta versión no conoce aparece como **Ofrecido de otra forma** y se conserva tal cual. Un servicio nuevo empieza con esa forma; elija otra en la lista. **Nivel** y **Tipo de sala** se eligen entre los que ya se usan, con **Nuevo nivel** y **Nuevo tipo** al final de la lista; **Cualquier sala** no pide ninguno. Cuando ninguna sala en uso es de ese tipo, el servicio lo dice, en la lista y en su formulario, con **Elegir un tipo de sala**: una cita no se puede reservar entonces, una clase se puede seguir planificando sin sala.

Una clase del horario cuesta lo que cuesta su servicio, IVA incluido: un bono, una membresía o una prueba paga la plaza. Un precio nuevo vale para las clases futuras que nadie ha reservado; una clase reservada conserva el precio al que se reservó. Una clase a 0 es gratuita, y una sesión de un curso no tiene precio propio. Quien reserva lee este precio junto a la clase, con su tipo de IVA, o que su bono la cubre. Las plazas aún sin pagar están en **Lo que le espera** para quien gestiona la facturación.

Con la función **Clases bajo solicitud** activa, una clase o un curso tiene también una **Forma de participar**: **Como lo fija el negocio** (el ajuste Clases: forma de participar, **Reservar una plaza** salvo que lo cambie), **Reservar una plaza** o **Bajo solicitud**. Bajo solicitud, una persona envía una solicitud y quien reserva para cualquiera la acepta o la rechaza; una solicitud aceptada reserva la plaza comprobando de nuevo las reglas de la clase, y una solicitud pendiente no retiene ninguna plaza. Una cita siempre se reserva. Los ajustes dicen cuándo se cierran las solicitudes antes del inicio (24 horas salvo que lo cambie), qué longitud puede tener el mensaje de una solicitud, quién decide (también el profesional, para sus propias sesiones, si lo desea) y qué hace aceptar cuando la clase está completa.

<!-- anchor: user.money.services.promotion -->
#### Promoción

Con la función **Precios promocionales** activa, un servicio o un artículo puede llevar un **Precio promocional**, con un **Primer día** y un **Último día**, ambos opcionales: vacío, no hay límite por ese lado. Mientras la fecha de su negocio esté entre ambos, la caja cobra el precio promocional, una línea de presupuesto o de factura elegida del catálogo lo toma, y una etiqueta de precio lo muestra con el precio normal encima, tachado. Un descuento en la caja se aplica sobre el precio promocional. El precio promocional es mayor que cero y menor que el precio normal, y el último día es el mismo que el primero o posterior; se rechaza un precio normal rebajado por debajo. Un tique o una factura conserva el precio cobrado: una corrección reembolsa ese precio, haya terminado o no la promoción. Vacíe el precio promocional para terminar una promoción.

<!-- anchor: user.money.accessories -->
### Accesorios

**Público:** Administrador/a · Propietario

Alquila equipamiento junto con un puesto, como un monitor o una silla, y cobra un suplemento por cada media jornada.

<p><img src="images/user-money-accessories-edit.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. Abra [Accesorios](https://fdittgen-png.github.io/deskilo/#/accessories) desde el menú.
2. Pulse un accesorio, o el botón más para un **Nuevo accesorio**.
3. Rellene **Nombre** y **Suplemento por media jornada**; elija el **Tipo de IVA** si su espacio cobra IVA.
4. Desactive **Activo** para dejar de ofrecerlo y pulse **Guardar**.

**Conviene saber**

- La lista muestra cada suplemento como un importe «por media jornada», o **Sin suplemento**.
- El suplemento se cobra por cada media jornada de uso del puesto: un día entero lo cuesta dos veces.
- Igual que los servicios, los accesorios se desactivan, nunca se eliminan.
- La función debe estar activada en [Funciones](#un-interruptor-de-función).

**Véase también:** [Un servicio](#un-servicio)

<!-- anchor: user.money.payments.methods -->
### Medios de pago e instrucciones

**Público:** Propietario · Administrador/a de facturación

Quiere que los miembros sepan cómo pagarle por transferencia o con una cartera digital, sin tener que enviarles los datos cada vez.

<p><img src="images/user-money-payments-methods.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. Abra [Instrucciones de pago](https://fdittgen-png.github.io/deskilo/#/payment-methods) desde el menú.
2. Rellene lo que proceda: **IBAN**, **Nombre del banco**, **Número de cuenta**, el código del banco, **BIC / SWIFT**.
3. Añada las carteras digitales que acepta: **Enlace o usuario de PayPal.me**, **Número de teléfono de Wero**, **Número de teléfono o usuario de Lydia**, **Wisetag o enlace de pago de Wise**.
4. Añada una **Indicación de referencia del pago** si los miembros deben citar algo.
5. Pulse **Guardar**.

**Conviene saber**

- Los miembros ven estos datos en un extracto sin pagar. Deje todo vacío para no mostrar nada.
- El campo del código bancario lleva el nombre propio de su país: sort code, routing number o código bancario.
- Este es un pago manual. Para que los miembros paguen con tarjeta dentro de la aplicación, véase [El proveedor de pago](#el-proveedor-de-pago).

**Véase también:** [Credenciales del proveedor](#credenciales-del-proveedor)

<!-- anchor: user.money.payments.provider -->
### El proveedor de pago

**Público:** Propietario

Quiere que los miembros paguen en línea una factura pendiente, en su propia cuenta de proveedor.

<p><img src="images/user-money-payments-provider.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. Active la función de pagos en línea en [Funciones](#un-interruptor-de-función).
2. Abra [Pagos en línea](https://fdittgen-png.github.io/deskilo/#/payment-config) desde el menú.
3. Busque el proveedor que utiliza: **PayPal**, **Tarjeta (Stripe)**, **Mollie — iDEAL, Bancontact…** o **Wero (con Mollie)**.
4. Rellene sus claves, como se explica en [Credenciales del proveedor](#credenciales-del-proveedor), y pulse **Guardar**.
5. Compruebe que la tarjeta dice **Configurado**.

**Conviene saber**

- Cada proveedor es una tarjeta distinta con una etiqueta de estado, **Configurado** o **Sin configurar**.
- Wero se paga a través de Mollie: introduzca la misma clave de API de Mollie y la misma URL de retorno en la tarjeta de Wero que en la de Mollie.
- Los proveedores cobran sus propias comisiones. La vía de transferencia manual sigue siendo gratuita.
- **Eliminar** borra un proveedor.

**Véase también:** [Medios de pago](#medios-de-pago-e-instrucciones)

<!-- anchor: user.money.payments.credentials -->
#### Credenciales del proveedor

Las claves proceden del propio panel del proveedor: **Client ID**, **Secreto**, **Entorno**, **ID de webhook** y **URL de retorno** para PayPal; **Clave secreta**, **Secreto de firma del webhook** y **URL de retorno** para Stripe; **Clave API** y **URL de retorno** para Mollie y Wero. Mantenga separadas las claves de prueba y las reales: todas las claves que introduzca deben pertenecer al mismo modo.

Un espacio real cobra solo con claves reales: con claves de prueba, el pago en línea de un miembro se rechaza. Para Stripe, el punto de conexión del webhook también escucha **charge.dispute.created** y **charge.refunded**: un pago que el proveedor revierte (un reembolso o una disputa) queda marcado como revertido, y usted corrige el saldo del miembro. Elija también **refund.created**, **refund.updated**, **refund.failed**, **charge.dispute.updated**, **charge.dispute.closed**, **charge.dispute.funds_withdrawn** y **charge.dispute.funds_reinstated**: cada reembolso y cada disputa se conserva entonces con su propio importe, y un pago vuelve a ser válido cuando su reembolso falló o su disputa se ganó. Un punto de conexión que solo envía los dos primeros sigue funcionando. El resumen indica cuántos de ellos nadie ha explicado todavía: véase [Devoluciones, reclamaciones y comisiones](#devoluciones-reclamaciones-y-comisiones).

Una instalación que solo ensaya los pagos puede definir `DESKILO_ALLOW_TEST_PAYMENTS=true` en el entorno de sus funciones: los pedidos se abren entonces con claves de prueba y se procesan los eventos en modo de prueba; nunca debe definirse en una instalación que cobra pagos reales.

Los secretos se guardan en el servidor y no vuelven a mostrarse. Uno ya guardado dice **Definido — déjelo en blanco para conservarlo**; escriba un valor nuevo para sustituirlo.

<!-- anchor: user.money.payments.reported -->
### Devoluciones, reclamaciones y comisiones

**Público:** Administrador/a de facturación · Propietario

Un proveedor de pagos comunicó algo después sobre un pago en línea. Usted quiere ver cuánto queda de ese pago.

<p><img src="images/user-money-payments-reported.es.b424f8897.jpg" width="280"></p>

**Pasos**

1. Abra [Pagos recibidos](https://fdittgen-png.github.io/deskilo/#/money/payments). **Diga qué fue esto** muestra lo que nadie ha explicado todavía.
2. Toque **Todas las devoluciones, reclamaciones y comisiones** para ver cada pago sobre el que el proveedor comunicó algo, y toque uno.
3. Lea lo que se pagó, cada comunicación con su día y su importe, y lo que queda.
4. Toque **Decir qué fue**, como se describe en [Decir qué fue una devolución o una reclamación](#decir-qué-fue-una-devolución-o-una-reclamación).

**Conviene saber**

- Una **Devolución** es dinero que el proveedor devolvió al cliente. Una **Reclamación ante el banco** significa que el cliente pidió a su banco que le devolviera el dinero: hasta que el banco decida, el importe cuenta como devuelto.
- Una devolución fallida o una reclamación ganada no cambia nada: el pago sigue siendo válido.
- **Una comisión del proveedor de pagos** es un coste suyo. No reduce lo que el cliente pagó.
- Si el proveedor no comunicó un importe, la página dice que no se sabe cuánto queda.

**Véase también:** [Decir qué fue una devolución o una reclamación](#decir-qué-fue-una-devolución-o-una-reclamación) · [El proveedor de pago](#el-proveedor-de-pago)

<!-- anchor: user.money.payments.say-what -->
### Decir qué fue una devolución o una reclamación

**Público:** Administrador/a de facturación · Propietario

Usted quiere que la próxima persona que abra el pago sepa por qué se devolvió el dinero.

<p><img src="images/user-money-payments-say-what.es.b424f8897.jpg" width="280"></p>

**Pasos**

1. En la página del pago, toque **Decir qué fue**.
2. Elija **Una factura rectificativa**, **Una devolución registrada aquí**, **Una comisión del proveedor de pagos** u **Otra cosa, con sus palabras**.
3. Responda a **¿Debe el cliente este dinero de nuevo?** Para una comisión no se pregunta.
4. Toque **Guardar**.

**Conviene saber**

- **Sí, el cliente lo debe de nuevo** no hace nada por sí solo: ningún asiento, ninguna factura, ningún mensaje. Para pedir el dinero otra vez, toque **Emitir una factura nueva** en la página del pago; al lado hay un texto preparado para la línea.
- Puede tocar **Cambiar la respuesta** en cualquier momento. Las respuestas anteriores se siguen pudiendo leer.
- Si el dinero vuelve y más tarde se retira otra vez, se le pregunta de nuevo. Si pierde una reclamación que ya había explicado, su respuesta se mantiene: compruebe entonces si sigue siendo correcta.
- Los clientes ven las devoluciones y reclamaciones de sus propios pagos y lo que queda, nunca la respuesta de usted.

**Véase también:** [Devoluciones, reclamaciones y comisiones](#devoluciones-reclamaciones-y-comisiones)

<!-- anchor: user.money.expenses.schedule -->
### Gastos programados

**Público:** Miembro · Administrador/a · Propietario

Paga algo que se repite, como internet o la electricidad. Lo describe una sola vez y la aplicación le presenta cada vencimiento.

<p><img src="images/user-money-expenses-schedule.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. Abra [Finanzas](https://fdittgen-png.github.io/deskilo/#/money) y la cara **Pagos**.
2. Pulse **Gastos programados**. Las programaciones existentes muestran su importe, su regla, su estado y la próxima fecha.
3. Pulse **Programar un gasto recurrente** y rellene el formulario, como se explica en [Qué](#qué) y en los campos siguientes.
4. Pulse **Programar**.

**Conviene saber**

- Una programación nueva está **Pendiente de validación** hasta que los validadores la confirman, y después **Activa**. También puede acabar **Rechazada** o **Terminada**.
- Cada vencimiento se le presenta después, antes de que cuente: confírmelo con el importe validado, o con otro importe y una explicación, que se valida de nuevo.
- Pulse **Terminar esta programación** para detener una. Las finalizadas figuran en **Finalizadas y rechazadas**.
- Si puede registrar facturas de proveedor, el formulario pregunta **Quién paga**. **Lo adelanto y me lo reembolsan** es la programación que se describe aquí. **La empresa paga al proveedor** crea en su lugar un contrato de la empresa, que nadie valida y cuyas facturas se aprueban: véase [Costes recurrentes](#costes-recurrentes).
- La función debe estar activada en [Funciones](#un-interruptor-de-función).

**Véase también:** [Reglas de validación](#reglas-de-validación-dominio-por-dominio)

<!-- anchor: user.money.expenses.what -->
#### Qué

<p><img src="images/user-money-expenses-what.es.b8fa17aa9.jpg" width="280"></p>

El nombre que lleva cada vencimiento, por ejemplo Internet. Escríbalo como quiera leerlo más adelante. **Importe** es lo que cuesta un vencimiento, y **Descripción** es un texto opcional para quien valida.

<!-- anchor: user.money.expenses.amount -->
#### Importe

Lo que cuesta un vencimiento, en la moneda de su espacio. Un importe distinto en el momento de la confirmación necesita una explicación y se valida de nuevo.

<!-- anchor: user.money.expenses.description -->
#### Descripción

Texto opcional para los validadores, como un número de contrato o una referencia del proveedor.

<!-- anchor: user.money.expenses.starts-on -->
#### Primer vencimiento

La fecha en que vence el primero. Todas las fechas posteriores se cuentan desde aquí.

<!-- anchor: user.money.expenses.every -->
#### Cada

El intervalo, un número y una unidad: días, semanas, meses o años. Cada 1 mes se lee «mensual».

<!-- anchor: user.money.expenses.times -->
#### Número de veces

El campo **Repeticiones (vacío = hasta la fecha de fin)**: cuántos vencimientos generar.

<!-- anchor: user.money.expenses.ends-on -->
#### Hasta

**Hasta (opcional)** es la fecha después de la cual ya no se genera nada. Con un número y una fecha a la vez, la serie se detiene en lo que llegue primero. Sin ninguno de los dos, continúa hasta que usted la termine.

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
| Mercancía vendida a un cliente en el extranjero, por una empresa en Francia o en Alemania | Facturada sin IVA cuando se cumplen [todas las condiciones](#mercancía-para-otro-país-sin-iva) | Los casos rechazados, con su gestor |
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

**Véase también:** [Emitir una factura](#emitir-una-factura) · [La plataforma de facturación electrónica](#la-plataforma-de-facturación-electrónica) · [Exportaciones contables](#exportaciones-contables) · [Régimen de IVA](#régimen-de-iva)

<!-- anchor: user.money.legal.identity -->
### Su identidad legal

**Público:** Propietario

Quiere que sus facturas le nombren correctamente: quién es, cómo está registrado y cómo cobra el IVA.

**Pasos**

1. Abra [Espacio](https://fdittgen-png.github.io/deskilo/#/workspace-settings?section=payments) y pulse **Identidad legal y facturación electrónica**, o vaya directamente a [Identidad legal y facturación electrónica](https://fdittgen-png.github.io/deskilo/#/legal-identity).
2. Trabaje de arriba abajo: primero el régimen de IVA, después los identificadores, la dirección y las **Menciones de facturación**.
3. Pulse **Guardar**: el botón sigue visible bajo la página y se ofrece en cuanto algo cambia. En una ventana ancha, el nombre de cada sección está junto a sus campos.

**Conviene saber**

- La pantalla solo muestra los campos que necesita su régimen de IVA: el motivo por el que no se cobra IVA solo se pregunta si no lo cobra. Si cambia el régimen, el formulario lo sigue.
- La penalización por demora, la indemnización por cobro y el descuento por pronto pago aparecen donde la ley de su país los exige en la factura a una empresa (Francia, por ejemplo).
- Un campo que su régimen o su país no usa sigue visible mientras tenga un valor: nada guardado se oculta nunca.
- Las facturas ya emitidas conservan la identidad con la que se firmaron. Un cambio se aplica a las siguientes.
- Solo los propietarios pueden abrir esta pantalla.

**Véase también:** [Régimen de IVA](#régimen-de-iva) · [Tipo de organización](#tipo-de-organización) · [Facturación electrónica](#la-plataforma-de-facturación-electrónica)

<!-- anchor: user.money.legal.seller-kind -->
### Tipo de organización

**Público:** Propietario

Usted dirige una empresa o una asociación sin ánimo de lucro, y sus facturas deben reflejarlo.

<p><img src="images/user-money-legal-seller-kind--f.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. Abra [Identidad legal y facturación electrónica](https://fdittgen-png.github.io/deskilo/#/legal-identity) y baje hasta **Menciones de facturación**.
2. Elija **Empresa** o **Asociación (sin ánimo de lucro)**.
3. Pulse **Guardar**.

**Conviene saber**

- Para una asociación, los textos de ejemplo cambian (por ejemplo, un registro como el RNA en lugar de un registro mercantil). Qué cláusulas de pago se imprimen depende de su país y de la condición del cliente, no del tipo de organización.
- Una asociación sin actividad comercial normalmente queda fuera del ámbito del IVA. La pantalla le avisa si elige «exento» para una asociación; confirme la opción correcta con su gestor.

**Véase también:** [Condición del cliente](#condición-del-cliente-por-defecto) · [Régimen de IVA](#régimen-de-iva)

<!-- anchor: user.money.legal.customer-capacity -->
### Condición del cliente por defecto

**Público:** Propietario

A las empresas clientes y a los particulares no se les deben las mismas cláusulas de pago. Usted define el valor por defecto del espacio.

<p><img src="images/user-money-legal-customer-capacity--f.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. En **Menciones de facturación**, busque **Condición del cliente por defecto**.
2. Elija **Sin indicar**, **Empresa** o **Consumidor**.
3. Pulse **Guardar**.

**Conviene saber**

- Los valores legales por defecto de penalización por demora, indemnización de cobro y descuento solo se aplican a clientes empresa de un espacio en Francia; para otros países no se imprime nada salvo lo que haya escrito usted. Un consumidor nunca recibe la indemnización de cobro.
- La condición propia de un miembro prevalece sobre este valor por defecto.
- Cada factura conserva las cláusulas con las que se emitió.

**Véase también:** [Penalización por demora](#penalización-por-demora) · [Indemnización de cobro](#indemnización-de-cobro)

<!-- anchor: user.money.legal.legal-form -->
### Forma jurídica y capital

**Público:** Propietario

Sus facturas indican la forma jurídica de su empresa y, si procede, su capital social.

<p><img src="images/user-money-legal-legal-form--f.es.b8fa17aa9.jpg" width="280"></p>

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

**Véase también:** [Registro mercantil](#registro-mercantil)

<!-- anchor: user.money.legal.registration -->
### Registro mercantil

**Público:** Propietario

Indica dónde está registrada su organización.

<p><img src="images/user-money-legal-registration--f.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. En **Menciones de facturación**, pulse **Registro mercantil**.
2. Escriba la línea de registro, por ejemplo «RCS Saint-Brieuc 680 357 910». Una asociación podría introducir un número RNA, y un SIRET si lo tiene.
3. Pulse **Guardar**.

**Conviene saber**

- Esta línea es una mención impresa en el documento. El identificador que necesita la propia factura electrónica es el [número de registro](#número-de-registro) o el [número de IVA](#número-de-iva), según su régimen.

**Véase también:** [Forma jurídica y capital](#forma-jurídica-y-capital)

<!-- anchor: user.money.legal.payment-terms -->
### Condiciones de pago

**Público:** Propietario

Indica cuándo vencen las facturas.

<p><img src="images/user-money-legal-payment-terms--f.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. En **Menciones de facturación**, pulse **Condiciones de pago**.
2. Escriba sus condiciones, por ejemplo «Pago en un plazo de 30 días desde la fecha de la factura».
3. Pulse **Guardar**.

**Conviene saber**

- Si lo deja vacío, las facturas imprimen «Pago a la recepción».
- Un miembro puede tener sus propias condiciones de pago; estas se imprimen en los documentos de ese miembro en su lugar.
- Los recordatorios no leen este texto: cuentan desde la fecha de la factura más **Días para pagar antes del primer recordatorio** en las reglas de recordatorio. Las condiciones de pago son solo lo que imprime el documento. El primero corresponde al día siguiente.

**Véase también:** [Reglas de recordatorio](#reglas-de-recordatorio)

<!-- anchor: user.money.legal.late-penalty -->
### Penalización por demora

**Público:** Propietario

Indica la penalización por pago tardío.

<p><img src="images/user-money-legal-late-penalty--f.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. En **Menciones de facturación**, pulse **Penalización por demora**.
2. Escriba su cláusula, o déjela vacía.
3. Pulse **Guardar**.

**Conviene saber**

- Si lo deja vacío, no se inventa nada por usted, salvo en un espacio en Francia que factura a un cliente empresa: entonces se imprime la redacción legal (tres veces el tipo de interés legal).
- Confirme con su gestor la cláusula que se aplica a su país.

**Véase también:** [Condición del cliente por defecto](#condición-del-cliente-por-defecto)

<!-- anchor: user.money.legal.recovery -->
### Indemnización de cobro

**Público:** Propietario

Indica la indemnización fija por costes de cobro.

<p><img src="images/user-money-legal-recovery--f.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. En **Menciones de facturación**, pulse **Indemnización de cobro**.
2. Escriba su cláusula, o déjela vacía.
3. Pulse **Guardar**.

**Conviene saber**

- Si lo deja vacío, la indemnización fija de 40 € solo se imprime en las facturas de un espacio en Francia a un cliente empresa.
- Un consumidor nunca recibe esta mención.

**Véase también:** [Condición del cliente por defecto](#condición-del-cliente-por-defecto)

<!-- anchor: user.money.legal.escompte -->
### Descuento por pronto pago

**Público:** Propietario

Indica si pagar antes da derecho a un descuento.

<p><img src="images/user-money-legal-escompte--f.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. En **Menciones de facturación**, pulse **Descuento por pronto pago**.
2. Escriba las condiciones de su descuento, o déjelo vacío.
3. Pulse **Guardar**.

**Conviene saber**

- Si lo deja vacío, las facturas de un espacio en Francia a un cliente empresa imprimen «Sin descuento por pronto pago»; en otros casos la línea se omite salvo que escriba una.

**Véase también:** [Condiciones de pago](#condiciones-de-pago)

<!-- anchor: user.money.legal.insurance -->
### Seguro profesional

**Público:** Propietario

Si su actividad le obliga a indicar su seguro profesional, se imprime en sus facturas.

<p><img src="images/user-money-legal-insurance--f.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. En **Menciones de facturación**, pulse **Seguro profesional**.
2. Escriba la aseguradora, la póliza y la cobertura geográfica tal como deben leerse.
3. Pulse **Guardar**.

**Conviene saber**

- No hay valor por defecto: un campo vacío no imprime nada.
- Si debe indicarlo o no depende de su actividad. Pregunte a su gestor.

**Véase también:** [Menciones particulares](#menciones-particulares)

<!-- anchor: user.money.legal.special-mentions -->
### Menciones particulares

**Público:** Propietario

Una línea propia que debe aparecer en todas las facturas.

<p><img src="images/user-money-legal-special-mentions--f.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. En **Menciones de facturación**, pulse **Menciones particulares**.
2. Escriba el texto.
3. Pulse **Guardar**.

**Conviene saber**

- No se imprime nada cuando el campo está vacío.
- Bajo las menciones, cuando la función **Ventanilla de dirección** está activada, **Ventanilla de dirección** fija dónde se coloca la dirección del destinatario para que se vea a través de un sobre con ventanilla.

**Véase también:** [La plantilla PDF de factura](#la-plantilla-pdf-de-factura)

<!-- anchor: user.money.vat.regime -->
### Régimen de IVA

**Público:** Propietario

Declara cuál es la situación de su organización respecto al IVA. La elección decide qué número necesitan sus documentos.

<p><img src="images/user-money-vat-regime--f.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. Abra [Identidad legal y facturación electrónica](https://fdittgen-png.github.io/deskilo/#/legal-identity).
2. En **¿Cobra IVA?**, elija **Nuestra actividad está fuera del IVA (asociación, organismo público)**, **Estamos por debajo del límite de las pequeñas empresas** o **Cobramos IVA**.
3. Pulse **Guardar**.

**Conviene saber**

- Fuera del ámbito del IVA: no se imprime ningún número de IVA; le identifica el número de registro.
- Por debajo del límite de las pequeñas empresas: su número de IVA si lo tiene; si no, su número de registro. Si cobra IVA, se le pide su número de IVA.
- Elegir el régimen es una decisión fiscal, no un ajuste del programa. Confírmela con su gestor antes de emitir facturas.
- En esta versión la aplicación emite facturas por sí misma para espacios en los Estados miembros de la Unión Europea, el Reino Unido, Suiza y Canadá, a clientes nacionales, sea cual sea la respuesta que elija de las tres. En España, Italia, Polonia y Rumanía, la plataforma nacional de facturación debe estar antes abierta para su empresa. En otros países, conserve aquí los extractos y emita las facturas fuera de la aplicación.

**Véase también:** [Número de IVA](#número-de-iva) · [Número de registro](#número-de-registro)

<!-- anchor: user.money.vat.small-business-limit -->
### El límite de las pequeñas empresas

**Público:** Propietario

Una empresa por debajo del límite de las pequeñas empresas no cobra IVA. DesKilo compara su volumen de negocio del año con los límites de su país y le avisa cuando se acerca a uno o lo supera.

**Pasos**

1. Abra [Facturación](https://fdittgen-png.github.io/deskilo/#/invoices) y despliegue **Avisos legales**. Si vende en una caja, el mismo aviso está en la página **Cierre del día**.
2. Lea su volumen de negocio, la parte de la caja, el límite y el día en que se superó.
3. Si el aviso dice que las ventas de la caja cuentan ahora, toque **He leído esto**. No vuelve a aparecer para ese límite y ese año.
4. Cuando termine su franquicia, cambie su respuesta a **¿Cobra IVA?** en [Identidad legal y facturación electrónica](https://fdittgen-png.github.io/deskilo/#/legal-identity).

**Conviene saber**

- Cuentan sus facturas y las ventas de su caja, sin IVA, según los días de su empresa. Se restan las facturas rectificativas y las correcciones de la caja. Una factura pagada en caja cuenta una vez, como factura.
- El aviso aparece para empresas de Alemania y de Francia. Un volumen de negocio exactamente igual al límite no lo ha superado.
- En Alemania, el primer límite termina la franquicia con el año y el segundo desde el día en que se supera.
- En Francia, una empresa que vende bienes tiene dos pares de límites: todo lo que vende frente a los límites de bienes, y solo sus servicios frente a los límites de servicios. Sin bienes, solo valen los límites de servicios.
- Las facturas que no dicen si vendieron bienes o un servicio cuentan como servicios. La comida consumida en el local y el alojamiento cuentan con los bienes en Francia, pero la aplicación no los reconoce.
- Las facturas y los tiques en otra moneda se nombran y no cuentan. La venta de equipo que usted utilizaba cuenta aquí, aunque la ley francesa la excluye: réstela usted.
- La ley alemana cuenta por el día del pago, mientras que la aplicación cuenta las facturas por su día de emisión.
- En Francia, en el año en que empieza, los límites se reducen a los días que quedan del año. La aplicación no conoce su primer día de actividad y muestra los límites completos.
- La aplicación nunca cambia por sí misma su ajuste de IVA y no decide qué venta es la primera con IVA. Pregunte a su oficina de impuestos.

**Véase también:** [Motivo por el que no se cobra IVA](#motivo-por-el-que-no-se-cobra-iva) · [Régimen de IVA](#régimen-de-iva)

<!-- anchor: user.money.vat.flat-rate -->
### Régimen a tanto alzado en Italia

**Público:** Propietario

Una empresa italiana que no cobra IVA indica qué régimen a tanto alzado tiene. La respuesta decide la mención de sus facturas y el código del régimen en sus facturas electrónicas.

**Pasos**

1. Abra [Identidad legal y facturación electrónica](https://fdittgen-png.github.io/deskilo/#/legal-identity).
2. En **¿Cobra IVA?**, elija una de las dos respuestas sin IVA.
3. En **¿Qué régimen a tanto alzado tiene?**, deje **El ordinario, o ninguno** o elija **El de las asociaciones (art. 86 del Decreto Legislativo 117/2017)**.
4. Pulse **Guardar**.

**Conviene saber**

- La pregunta solo aparece para una empresa en Italia que no cobra IVA. Si no elige nada, vale el régimen ordinario.
- El art. 86 es para las organizaciones de voluntariado y las asociaciones de promoción social inscritas que lo han elegido. La aplicación no lo comprueba: decídalo con su asesor.
- Con el art. 86 la factura imprime la referencia a ese artículo. Una factura electrónica escrita a partir del 11 de enero de 2027 indica el código RF21; escrita antes de ese día indica RF19, porque el formato no conoce otro hasta entonces.
- Una factura conserva el régimen con el que se emitió, y su factura rectificativa dice lo mismo, elija lo que elija después.

**Véase también:** [Motivo por el que no se cobra IVA](#motivo-por-el-que-no-se-cobra-iva) · [Régimen de IVA](#régimen-de-iva)

<!-- anchor: user.money.vat.reverse-charge -->
### Inversión del sujeto pasivo para empresas de la UE

**Público:** Propietario

Cuando cobra IVA y factura a una empresa de otro país de la UE, el impuesto puede correr a cargo del cliente.

<p><img src="images/user-money-vat-reverse-charge--f.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. Elija **Sujeto a IVA (cobra IVA)** como régimen.
2. Active o desactive **Inversión del sujeto pasivo para empresas de la UE**.
3. Pulse **Guardar**.

**Conviene saber**

- Activado: un servicio general (no vinculado a los locales) a una empresa de otro país de la UE aplica la inversión del sujeto pasivo. Un puesto, una oficina o una sala nunca: lleva su IVA, sea cual sea el número de IVA del cliente. La aplicación emite una factura así una vez que el número de IVA del cliente resultó válido en [VIES](#comprobación-del-número-de-iva-vies); si no, o con esa función desactivada, usted la emite fuera de la aplicación con su gestor.
- Desactivado: desactívelo si nunca factura a empresas del extranjero.
- La opción solo aparece con el régimen de sujeto a IVA.

**Véase también:** [Tratamiento del IVA de un miembro](#tratamiento-del-iva)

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

<p><img src="images/user-money-vat-due--f.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. Elija **Sujeto a IVA (cobra IVA)** como régimen.
2. En **Devengo del IVA**, conserve la primera opción, la regla legal de su país, o elija la opción que su país permite: **Con el cobro (criterio de caja)** en España, **Con la factura (criterio general)** en Francia.
3. Pulse **Guardar**.

**Conviene saber**

- La regla legal para los servicios: el cobro en Francia; el mes en que se presta el servicio en Alemania y España, los anticipos al cobrarse; la factura o el pago, lo que ocurra primero, en Italia, el Reino Unido y Canadá; la factura en Suiza.
- Con el cobro, una factura pagada a plazos cae en tantos periodos como pagos tuvo; con el criterio de caja, lo no cobrado se devenga el 31 de diciembre del año siguiente. Una nota de crédito cuenta al emitirse (con el cobro, al reembolsarse), nunca en el periodo de la factura que corrige.
- La elección se imprime en cada factura y determina por igual la [declaración de IVA](#preparar-la-declaración-del-iva), el informe de IVA y las exportaciones FEC y DATEV.
- Qué opción le corresponde es una cuestión fiscal para su gestor.
- Una factura conserva la regla que imprimió: emitida según cobros, espera al pago; con la opción por el devengo a la emisión, es exigible al emitirse, elija lo que elija después el espacio.
- En Italia, si ingresa el IVA cuando le pagan, la factura electrónica también lo dice: el régimen RF17 y un IVA que se devenga más tarde. Sigue la regla con la que se emitió la factura, como la frase impresa.

**Véase también:** [Preparar la declaración del IVA](#preparar-la-declaración-del-iva) · [Bienes y servicios en Francia](#bienes-y-servicios-en-francia)

<!-- anchor: user.money.vat.due-goods -->
### Bienes y servicios en Francia

**Público:** Propietario

Usted vende bienes y servicios en Francia y quiere saber en qué mes se devenga el IVA de cada uno. Siguen dos días distintos, también cuando una factura contiene ambos:

- Bienes: con su entrega, aunque la factura no esté pagada.
- Los gastos de entrega: con los bienes a los que acompañan, salvo que el gasto sea **Un servicio propio**: véase [Gastos de entrega](#gastos-de-entrega).
- Servicios: con su cobro. El pago de una parte de la factura cuenta para los servicios según su proporción en ella.
- Un anticipo: con su cobro, también para bienes.

**Pasos**

1. Abra [Identidad legal y facturación electrónica](https://fdittgen-png.github.io/deskilo/#/legal-identity). En **Devengo del IVA**, conserve **Servicios con el cobro, bienes con la entrega**. Si usted optó por los débitos, elija **Con la factura (criterio general)**: bienes y servicios tienen entonces un solo día, el de la factura.
2. Facture los bienes y los servicios como prefiera, por separado o juntos.
3. Abra [Declaración de IVA](https://fdittgen-png.github.io/deskilo/#/vat-declarations) y prepare la del mes: contiene los bienes entregados en él y el dinero cobrado por servicios.

Por ejemplo, una factura de diciembre contiene 600,00 € de bienes y 600,00 € de servicios, con el IVA del 20 % incluido, y la mitad se paga en enero. El IVA devengado es de 100,00 € en diciembre, por los bienes, y de 50,00 € en enero, por la mitad de los servicios. Los últimos 50,00 € siguen con el resto del dinero.

**Conviene saber**

- La factura lo dice en francés. Solo con servicios: «TVA acquittée sur les encaissements.» Con bienes y servicios: «TVA sur les prestations de services acquittée sur les encaissements.» Solo con bienes, no dice nada del día.
- Una factura emitida antes de esta regla conserva la que imprimió. Una nota de crédito sigue a la factura que abona.
- La regla sigue los textos oficiales franceses (CGI, art. 269, 2). Ningún profesional la ha confirmado todavía: pida a su gestor que la confirme para su empresa.

**Véase también:** [Cuándo se devenga el IVA](#cuándo-se-devenga-el-iva) · [Preparar la declaración del IVA](#preparar-la-declaración-del-iva)

<!-- anchor: user.money.vat.account -->
### Cuenta de IVA

**Público:** Propietario

Su gestor quiere que el IVA repercutido se contabilice en una cuenta concreta.

<p><img src="images/user-money-vat-account--f.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. Elija **Sujeto a IVA (cobra IVA)** como régimen.
2. Escriba su número de cuenta en **Cuenta de IVA**.
3. Pulse **Guardar**.

**Conviene saber**

- La exportación contable registra el IVA repercutido en esta cuenta. Si lo deja vacío, usa la 445710.

**Véase también:** [Exportaciones contables](#exportaciones-contables)

<!-- anchor: user.money.vat.number -->
### Número de IVA

**Público:** Propietario

Su número de identificación de IVA aparece en sus facturas y facturas electrónicas.

<p><img src="images/user-money-vat-number--f.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. Abra [Identidad legal y facturación electrónica](https://fdittgen-png.github.io/deskilo/#/legal-identity).
2. Escriba el número en **Número de IVA**.
3. Pulse **Guardar**.

**Conviene saber**

- El campo está junto al número de registro, responda lo que responda sobre el IVA. Fuera del IVA, le identifica el número de registro.
- Sus miembros tienen su propio número de IVA en sus ajustes, para sus documentos.

**Véase también:** [Número de registro](#número-de-registro)

<!-- anchor: user.money.vat.exemption-reason -->
### Motivo por el que no se cobra IVA

**Público:** Propietario

Cuando no se cobra IVA, la ley suele exigir que el motivo figure impreso en la factura.

<p><img src="images/user-money-vat-exemption-reason--f.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. Abra [Identidad legal y facturación electrónica](https://fdittgen-png.github.io/deskilo/#/legal-identity).
2. En **¿Cobra IVA?**, lea la frase que imprimen sus facturas. La aplicación la toma de su respuesta y de su país.
3. Para otro motivo, pulse **Usar otro texto** y escríbalo en **Motivo por el que no se cobra IVA**.
4. Pulse **Guardar**.

**Conviene saber**

- La aplicación propone la frase habitual. Su gestor confirma que es la que le corresponde.
- La frase se imprime en cada factura sin IVA, también en las de una pequeña empresa. La aplicación emite por sí misma estas facturas.
- En Italia, las frases del régimen a tanto alzado y del IVA al cobro citan la nueva ley desde el 1 de enero de 2027. Un documento emitido hasta el 31 de diciembre de 2026 conserva su frase, también en una copia y en una factura rectificativa posterior.

**Véase también:** [Régimen de IVA](#régimen-de-iva)

<!-- anchor: user.money.legal.legal-id -->
### Número de registro

**Público:** Propietario

Si está fuera del ámbito del IVA, su número de registro le identifica en las facturas electrónicas.

<p><img src="images/user-money-legal-legal-id--f.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. En **¿Cobra IVA?**, elija **Nuestra actividad está fuera del IVA (asociación, organismo público)**.
2. Escriba el número en **Número de registro**.
3. Pulse **Guardar**.

**Conviene saber**

- El campo está junto al número de IVA, responda lo que responda sobre el IVA.
- Una asociación suele usar su registro (por ejemplo, el RNA, o el SIRET si se le ha asignado).

**Véase también:** [Registro mercantil](#registro-mercantil)

<!-- anchor: user.money.legal.address -->
### Dirección estructurada

**Público:** Propietario

Una factura electrónica necesita su dirección en partes separadas, no en un único bloque de texto.

<p><img src="images/user-money-legal-address--f.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. Abra [Identidad legal y facturación electrónica](https://fdittgen-png.github.io/deskilo/#/legal-identity).
2. Rellene **Calle**, **Código postal** y **Ciudad**.
3. Pulse **Guardar**.

**Conviene saber**

- La calle parte de la dirección que ya figura en los ajustes de su espacio, de modo que la completa en lugar de volver a escribirla.
- No se pueden emitir facturas sin la dirección postal del espacio.

**Véase también:** [Dirección del membrete](#dirección-del-membrete)

<!-- anchor: user.money.vat.rates -->
### Fijar los tipos

**Público:** Propietario · Administrador/a de facturación

Enumera los tipos de IVA que pueden usar sus facturas. Lo que pagan los miembros no cambia: los precios incluyen el IVA y el impuesto se extrae de ellos.

<p><img src="images/user-money-vat-rates--f.es.b8fa17aa9.jpg" width="320"></p>

**Pasos**

1. Abra [IVA](https://fdittgen-png.github.io/deskilo/#/vat) (desde **Identidad legal y facturación electrónica**, pulse **Tipos de IVA**).
2. Con la lista vacía, pulse **Usar los tipos habituales** (si su país tiene un catálogo) para partir de los tipos de su país, o **Añadir un tipo** y rellene el nombre y **Tipo %** (de 0 a 99,99).
3. Pulse la estrella de exactamente un tipo para convertirlo en el tipo por defecto.
4. Pulse **Guardar**.

**Conviene saber**

- Los tipos habituales son un punto de partida. Qué operación va con qué tipo es una pregunta para su gestor.
- El tipo por defecto lo usan las suscripciones y todo lo que no tiene tipo propio.
- Un tipo que todavía usa una factura o un servicio se conserva, desactivado, en lugar de eliminarse.
- Si no hay ningún tipo por defecto en vigor mientras está sujeto a IVA, no se puede emitir ninguna factura; la pantalla de identidad legal lo advierte.
- Esta pantalla requiere la función **Gestión del IVA**; la entrada de tipos de IVA de la pantalla de identidad legal solo aparece con el régimen de sujeto a IVA.

**Véase también:** [Grupos de IVA](#grupos-de-iva) · [Cambio por ley](#cambiar-un-tipo-por-ley)

<!-- anchor: user.money.vat.groups -->
### Grupos de IVA

**Público:** Propietario · Administrador/a de facturación

Un grupo indica de qué clase es el tipo, para que la factura lo coloque en la categoría correcta.

<p><img src="images/user-money-vat-groups.es.b8fa17aa9.jpg" width="320"></p>

**Pasos**

1. Abra [IVA](https://fdittgen-png.github.io/deskilo/#/vat).
2. En cada tipo, cuando la función **Grupos de IVA** está activada, elija un **Grupo**: **General**, **Intermedio**, **Reducido**, **Superreducido**, **Tipo cero**, **Exento**, **No sujeto**, **Envase retornable (fuera del IVA)** o **Con impuestos especiales**.
3. Para un grupo exento o no sujeto, elija la **Mención de exención** que aparece: el artículo de la Directiva del IVA que lo exime, o **No sujeto al IVA**. La factura imprime su fórmula legal en el idioma de sus documentos; una mención escrita antes de la lista sigue visible hasta que elija una.
4. Pulse **Guardar**.

**Conviene saber**

- **Qué entra en cada grupo** enumera ejemplos para su país, solo a modo orientativo.
- Una línea fuera del IVA, como un envase retornable, no puede compartir documento con líneas gravadas; emítala por separado.

**Véase también:** [Fijar los tipos](#fijar-los-tipos)

<!-- anchor: user.money.vat.ch-return -->
### La declaración suiza: casillas 205 y 383

**Público:** Propietario · Administrador/a de facturación

Su espacio está en Suiza, y quiere las prestaciones por las que optó y el impuesto por adquisición en las casillas correctas.

**Pasos**

1. En [Identidad legal y facturación electrónica](https://fdittgen-png.github.io/deskilo/#/legal-identity), bajo **Alquiler y opción (Suiza)**, active **Solo alquilamos locales desnudos** si alquila locales sin servicios. Después active **Hemos optado (art. 22 LIVA suiza)** si optó, e introduzca **Opción efectiva desde (AAAA-MM-DD)**.
2. Registre un gasto comprado en el extranjero con **Comprado a un proveedor en el extranjero** activado.
3. Abra [Declaración de IVA](https://fdittgen-png.github.io/deskilo/#/vat-declarations) y prepare el periodo.
4. Descargue **Declaración MWST, XML eCH-0217 (carga en el ePortal)** y súbalo al ePortal.

**Conviene saber**

- La casilla 205 es la parte de su volumen de negocio (casilla 200) que es un alquiler desnudo gravado porque usted optó. Las líneas inmobiliarias de la factura dan esa parte. La declaración la sigue contando en la casilla 200.
- La casilla 383 es el impuesto por adquisición. Se declara como impuesto adeudado, y su parte deducible cuenta con el impuesto soportado. No forma parte del volumen de negocio.
- En el archivo eCH-0217, las prestaciones optadas se escriben como `opted`, y el impuesto por adquisición como un elemento `acquisitionTax` por tipo.
- Un/a operador/a que edita las casillas en **Datos de referencia fiscales** nombra las líneas adicionales de una casilla en **Otras categorías de líneas que suma (separadas por comas, p. ej. acquisition)**. La casilla 383 lleva `acquisition`.

**Véase también:** [Preparar la declaración del IVA](#preparar-la-declaración-del-iva) · [El IVA de un gasto](#el-iva-de-un-gasto)

<!-- anchor: user.money.vat.change-by-law -->
### Cambiar un tipo por ley

**Público:** Propietario · Administrador/a de facturación

Un tipo cambia a partir de una fecha determinada. Las operaciones antiguas conservan el valor antiguo; el nuevo se aplica desde ese día.

<p><img src="images/user-money-vat-change-by-law.es.b8fa17aa9.jpg" width="320"></p>

**Pasos**

1. Abra [IVA](https://fdittgen-png.github.io/deskilo/#/vat) y asegúrese de que el tipo está guardado.
2. Pulse el botón **Cambio por ley** del tipo.
3. Escriba **Nuevo tipo %** y la **Fecha de efecto**, como escribe las fechas o elegida en el calendario. Un día que no sea posterior al inicio del tipo actual se indica bajo el campo; no se pierde nada de lo escrito.
4. Pulse **Guardar** en el panel (una hoja en el teléfono) y después **Guardar** en la pantalla.

**Conviene saber**

- El tipo antiguo se cierra en esa fecha y se abre uno nuevo, con la estrella trasladada si era el tipo por defecto.
- Nada de lo ya emitido se reasigna.
- Después de un cambio del tipo, lo que un cliente pagó por anticipado conserva el tipo con el que se pagó en Francia y en el Reino Unido; en Alemania el tipo nuevo se aplica a toda la venta: véase [Un anticipo sobre un presupuesto](#un-anticipo-sobre-un-presupuesto).

**Véase también:** [Fijar los tipos](#fijar-los-tipos)

<!-- anchor: user.money.vat.declaration -->
### Preparar la declaración del IVA

**Público:** Propietario

Quiere el IVA de un periodo calculado a partir de sus facturas y cobros, listo para presentarlo ante la administración tributaria o entregarlo a su gestor. Quien lee las finanzas abre la página, lee las declaraciones y exporta sus archivos; solo el propietario prepara y presenta una declaración.

Lo que usted vende en caja está en las cifras de la declaración, cada venta y cada corrección en su día y con el tipo de su recibo. El dinero devuelto no cambia nada en el impuesto: lo hace la corrección anterior. Una factura pagada en caja cuenta una vez, como factura. También cuenta un día que nadie cerró, y la página lo nombra con su caja y su importe, porque todavía falta en sus libros. Una casilla con ventas en caja lo indica; si sus facturas suman hoy otro importe que al declarar, debajo están los dos importes.

Una declaración que usted presentó antes de que la caja estuviera en ella no cambia. La página dice cuántas ventas y correcciones faltan en ella y su total. Si usted no las ha declarado de otra forma, un propietario pulsa **Incluirlas en la próxima declaración**: la declaración siguiente las contiene entonces como corrección. Una venta que llega al servidor después de presentada la declaración pasa por sí sola a la siguiente.

<p><img src="images/user-money-vat-declaration.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. Abra [Declaración de IVA](https://fdittgen-png.github.io/deskilo/#/vat-declarations).
2. Elija el **Periodo** y pulse **Preparar**.
3. Abra el resultado con **PDF** o **Exportar XML**, o consulte el **Informe de IVA (PDF)** y el **Informe de IVA (CSV)**.
4. Presente usted mismo la declaración ante la administración tributaria (o a través de su gestor), pulse **Marcar como presentada** e introduzca la **Referencia del justificante de la administración tributaria**.

**Conviene saber**

- **En una declaración pueden faltar facturas.** La declaración nombra cada una, y antes de presentar la aplicación le pregunta: consulte [Facturas que faltan en la declaración de IVA](#facturas-que-faltan-en-la-declaración-de-iva).
- Solo existe con el régimen de sujeto a IVA. La nota de arriba indica cuándo se devenga el IVA del periodo.
- **El informe de IVA contiene la caja igual que la declaración**: una línea por cada día cerrado de una caja, por cada día que nadie cerró y por cada corrección, con su tipo y el número que tiene en sus libros. Los días sin cerrar, y lo que no está ni en la lista ni en la declaración, se nombran con su importe.
- El servidor calcula los importes a partir de las facturas, de los cobros registrados uno a uno y del devengo de cada factura. Cada tipo se desglosa por categoría: tipo general, inversión del sujeto pasivo, exenta y tipo cero quedan separadas. Las facturas de agrupación se excluyen; su cobro cuenta para las facturas que agrupan.
- **Las ventas sin IVA** figuran separadas por su clase en las declaraciones de Alemania, Francia, Suiza y España: bienes vendidos al extranjero, servicios para clientes en el extranjero, trabajos en inmuebles en el extranjero, ventas en las que el cliente debe el IVA y ventas exentas. Las declaraciones del Reino Unido e Italia cuentan los trabajos en inmuebles en el extranjero en el total de las ventas. Una declaración ya presentada conserva sus casillas. Si una declaración está preparada pero no presentada, prepárela de nuevo.
- En los demás países, **los trabajos en inmuebles en el extranjero** figuran en una línea aparte, con su importe sin IVA. Tributan donde está el inmueble y no figuran en ninguna casilla de la declaración. Indique el importe donde su oficina tributaria lo pida; en caso de duda, pregunte a su gestor.
- Una declaración pasa de **Borrador** a **Preparada** y luego a **Presentada**. Prepararla de nuevo sustituye los importes; una vez presentada, nada la modifica. Si una factura o un cobro del periodo ha cambiado desde la preparación, la aplicación se niega a marcarla como presentada hasta que la prepare de nuevo.
- La lista **Periodo** solo ofrece periodos de la duración elegida en **Periodo de declaración del IVA** en [Identidad legal y facturación electrónica](https://fdittgen-png.github.io/deskilo/#/legal-identity) — mensual, trimestral o anual; trimestral mientras usted no elija. Un periodo que se solapa con una declaración presentada no puede prepararse.
- **PDF** y **Exportar XML** listan las casillas del formulario de su país — el Modelo 303 español, la CA3 francesa, la UStVA alemana, la declaración británica, la declaración suiza del IVA, la declaración GST/HST canadiense, la liquidación periódica italiana — con cada importe redondeado como lo pide ese formulario: euros enteros en la CA3, euros sin céntimos en las bases de la UStVA, libras enteras en las casillas 6 a 9 británicas. Las ventas se desglosan por categoría (exportaciones, servicios intracomunitarios, exentas), el IVA deducible de bienes de inversión aparte del resto. Los demás países reciben una casilla por tipo.
- En Alemania y Francia, **Archivo ELSTER (UStVA)** y **Archivo EDI-TVA (CA3)** escriben la declaración preparada en el formato que admite el canal de presentación, a partir de las mismas casillas que el PDF. Entregue el archivo ELSTER a su programa de transmisión o a su asesor fiscal, el archivo EDI-TVA a su socio EDI; la aplicación no transmite nada. El archivo ELSTER pide la Steuernummer cada vez (no es el número de IVA) y cubre un mes o un trimestre; el archivo EDI-TVA toma el SIREN del número de registro o de un número de IVA francés.
- Un periodo presentado queda bloqueado. Si después cambia algo en él — una factura anulada, un cobro registrado tarde con una fecha anterior — la declaración presentada se queda como estaba, y la siguiente declaración que usted prepare lleva la diferencia como **Corrección de** ese periodo, en una línea propia. Presentar esa declaración registra la corrección, de modo que se declara una sola vez. En el formulario francés las correcciones van a las líneas 15 (IVA a reintegrar) y 21 (otro IVA deducible); en los demás países se suman a las casillas del tipo del periodo en curso.
- Con **IVA soportado** activado, la declaración también lista el **IVA deducible** de los gastos aprobados en el periodo, por tipo y aparte de las ventas, y los totales muestran el **IVA a ingresar** o el **IVA a compensar**. En los formularios va a la línea 20 de la CA3, a la Kz 66 de la UStVA, a la casilla 4 británica, a la cifra 400 suiza y a la línea 108 canadiense.
- La aplicación no transmite declaraciones: Francia presenta por EDI-TVA o el espacio profesional de impots.gouv, Alemania por ELSTER. La plataforma de facturación electrónica solo transporta facturas.
- Es una ayuda para la presentación, no un asesoramiento fiscal. Verifíquela con su contabilidad antes de presentarla.

**Véase también:** [Cuándo se devenga el IVA](#cuándo-se-devenga-el-iva) · [Exportaciones contables](#exportaciones-contables)

<!-- anchor: user.money.vat.left-out -->
### Facturas que faltan en la declaración de IVA

**Público:** Administrador/a · Propietario

Quiere que cada factura de proveedor aprobada cuente en la declaración de IVA. DesKilo deja fuera una factura mientras su IVA no es seguro, se la nombra y le permite indicar lo que falta.

**Pasos**

1. Abra [Declaración de IVA](https://fdittgen-png.github.io/deskilo/#/vat-declarations) y pulse **Abrir la declaración**. Encima de las casillas se lee, por ejemplo: «1 factura no está en esta declaración: IVA 444,00 €». Debajo está cada factura con su proveedor, su número y el motivo.
2. Pulse **Indicar el IVA deducible** junto a la factura.
3. Compruebe en cada línea el tipo de IVA, el IVA y la **Parte deducible (%)**, y active **Servicio comprado** si la línea lo es. Si la factura no tiene fecha, introduzca la **Fecha del documento**.
4. Pulse **Guardar**. La factura desaparece de la lista.
5. Si la declaración ya estaba preparada, pulse de nuevo **Preparar**, para que sus importes incluyan la factura.

**Conviene saber**

- **Por qué una factura queda fuera.** Lleva IVA, pero algo falta o no concuerda: «No se ha indicado el tipo de IVA.», «No se ha indicado la parte deducible.» o «El IVA no corresponde a su tipo.» Eso se corrige aquí. Si falta el tipo de cambio, o si la deducción del IVA está desactivada en la empresa, indicar el IVA no sirve y no se ofrece ningún botón.
- **Una factura sin fecha sí cuenta**, el día de su aprobación. Se nombra aparte, para que pueda introducir la fecha del papel.
- **Dónde más se encuentra.** **Indicar el IVA deducible** está también en la página de la factura y en **Compras**. En la tabla de una pantalla grande, la factura lleva una marca junto a su proveedor y el botón está en su fila. La lista de las facturas que faltan aparece también en [¿Cuadra el periodo?](#cuadra-el-periodo) una vez comprobado el periodo.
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

**Véase también:** [Preparar la declaración del IVA](#preparar-la-declaración-del-iva) · [Rellenar una factura de proveedor](#rellenar-una-factura-de-proveedor)

<!-- anchor: user.money.einvoice.overview -->
### La plataforma de facturación electrónica

**Público:** Propietario · Administrador/a de facturación

Indica a DesKilo dónde enviar sus facturas como archivos legibles por máquina.

<p><img src="images/user-money-einvoice-overview--f.es.bf4131303.jpg" width="280"></p>

**Pasos**

1. Abra [Plataforma de facturación electrónica](https://fdittgen-png.github.io/deskilo/#/einvoice-config) (también accesible desde **Identidad legal y facturación electrónica**).
2. Rellene **URL de subida** y **Token o credencial**, y los dos campos opcionales si su plataforma los pide.
3. Pulse **Guardar**. **Eliminar la plataforma** borra los ajustes.

**Conviene saber**

- Sirve cualquier plataforma que acepte una subida con un token: una plataforma homologada, un punto de acceso Peppol, una plataforma nacional.
- El token se guarda en el servidor y no vuelve a mostrarse.
- El archivo válido es una factura EN 16931. Si su país exige una plataforma, y cuál, es algo que debe confirmar con su gestor.
- Enviar el archivo es el segundo de tres pasos: véase [Lo que emite la aplicación y lo que queda en manos de su gestor](#lo-que-emite-la-aplicación-y-lo-que-queda-en-manos-de-su-gestor).
- En Italia, España, Polonia y Rumanía no se emite ninguna factura real antes de que el operador de la instalación haya registrado la autorización de producción de la plataforma nacional (en Italia el SdI): su referencia y su día, en **Canales nacionales de factura electrónica**, que el operador encuentra en los tres puntos de [Mis lugares](https://fdittgen-png.github.io/deskilo/#/me/spaces). Compruebe antes la conexión: **Enviar un documento de prueba** en el paso de facturación electrónica de la guía de configuración: la proforma del mes en curso de un miembro, con un número de prueba, va al entorno de pruebas de la plataforma con sus credenciales de prueba. Nada se emite, numera ni contabiliza. Cuando la plataforma lo acepta, el paso dice que la prueba está aceptada; no abre la emisión real. Unas credenciales nuevas u otra identidad del vendedor piden una nueva prueba y un nuevo registro. Un espacio que ya emitía con una prueba sigue emitiendo hasta que el operador registre su autorización.

**Véase también:** [Enviar una factura electrónica](#enviar-una-factura-electrónica) · [Recibir las facturas electrónicas de sus proveedores](#recibir-las-facturas-electrónicas-de-sus-proveedores) · [Identidad legal](#su-identidad-legal)

<!-- anchor: user.money.einvoice.endpoint -->
### URL de subida

**Público:** Propietario · Administrador/a de facturación

La dirección en la que su plataforma recibe las facturas.

<p><img src="images/user-money-einvoice-endpoint--f.es.bf4131303.jpg" width="280"></p>

**Pasos**

1. Abra [Plataforma de facturación electrónica](https://fdittgen-png.github.io/deskilo/#/einvoice-config).
2. Pegue la dirección en **URL de subida**, exactamente como la documenta su plataforma.
3. Pulse **Guardar**.

**Conviene saber**

- Procede de la documentación de su plataforma o de su proveedor.

**Véase también:** [Token o credencial](#token-o-credencial)

<!-- anchor: user.money.einvoice.token -->
### Token o credencial

**Público:** Propietario · Administrador/a de facturación

El secreto que demuestra a la plataforma que la subida es suya.

<p><img src="images/user-money-einvoice-token--f.es.bf4131303.jpg" width="280"></p>

**Pasos**

1. Abra [Plataforma de facturación electrónica](https://fdittgen-png.github.io/deskilo/#/einvoice-config).
2. Pegue la clave en **Token o credencial**.
3. Pulse **Guardar**.

**Conviene saber**

- Una vez guardado, la pantalla dice «Hay un token guardado». Escriba uno nuevo solo para sustituirlo.
- Se conserva en el servidor y nunca sale de él.

**Véase también:** [Cabecera de autenticación](#cabecera-de-autenticación)

<!-- anchor: user.money.einvoice.auth-header -->
### Cabecera de autenticación

**Público:** Propietario · Administrador/a de facturación

El nombre de la cabecera que lleva el token.

<p><img src="images/user-money-einvoice-auth-header--f.es.bf4131303.jpg" width="280"></p>

**Pasos**

1. Abra [Plataforma de facturación electrónica](https://fdittgen-png.github.io/deskilo/#/einvoice-config).
2. Si su plataforma espera otra cabecera distinta de la estándar, escriba su nombre en **Cabecera de autenticación (Authorization por defecto)**.
3. Pulse **Guardar**.

**Conviene saber**

- Si lo deja vacío, se usa **Authorization**.

**Véase también:** [Nombre del campo de archivo](#nombre-del-campo-de-archivo)

<!-- anchor: user.money.einvoice.file-field -->
### Nombre del campo de archivo

**Público:** Propietario · Administrador/a de facturación

El nombre del campo del formulario que lleva el archivo de la factura.

<p><img src="images/user-money-einvoice-file-field--f.es.bf4131303.jpg" width="280"></p>

**Pasos**

1. Abra [Plataforma de facturación electrónica](https://fdittgen-png.github.io/deskilo/#/einvoice-config).
2. Si su plataforma espera otro nombre de campo, escríbalo en **Nombre del campo de archivo (file por defecto)**.
3. Pulse **Guardar**.

**Conviene saber**

- Si lo deja vacío, se usa **file**.

**Véase también:** [URL de subida](#url-de-subida)

<!-- anchor: user.money.einvoice.customer-delivery -->
### Servicio de entrega al cliente

**Público:** Propietario · Administrador/a de facturación

Es posible que su cliente reciba sus facturas en otro lugar que no sea una plataforma gubernamental: su propio punto de acceso Peppol, un portal o un servicio de subida acordado.

<p><img src="images/user-money-einvoice-customer-delivery--f.es.bf4131303.jpg" width="280"></p>

**Pasos**

1. Abra [Plataforma de facturación electrónica](https://fdittgen-png.github.io/deskilo/#/einvoice-config).
2. En **Servicio de entrega al cliente**, rellene los mismos cuatro campos que arriba.
3. Pulse **Guardar**.

**Conviene saber**

- Es independiente de la plataforma gubernamental. Pueden configurarse ambas, y cada factura ofrece los dos envíos.

**Véase también:** [Enviar una factura electrónica](#enviar-una-factura-electrónica)

<!-- anchor: user.money.einvoice.uat -->
### Endpoint y token UAT

**Público:** Propietario · Administrador/a de facturación

Quiere hacer un ensayo antes de enviar facturas reales.

<p><img src="images/user-money-einvoice-uat--f.es.bf4131303.jpg" width="280"></p>

**Pasos**

1. Abra [Plataforma de facturación electrónica](https://fdittgen-png.github.io/deskilo/#/einvoice-config).
2. Bajo **Entornos de prueba (UAT / Dev)**, rellene **URL de subida UAT** y **Token o credencial UAT**.
3. Pulse **Guardar**.

**Conviene saber**

- La elección del entorno solo aparece al enviar mientras el modo desarrollador está activado.
- Un envío de prueba se registra como envío de prueba.

**Véase también:** [Endpoint y token Dev](#endpoint-y-token-dev)

<!-- anchor: user.money.einvoice.dev -->
### Endpoint y token Dev

**Público:** Propietario · Administrador/a de facturación

Un segundo endpoint de prueba, para desarrollo.

<p><img src="images/user-money-einvoice-dev--f.es.bf4131303.jpg" width="280"></p>

**Pasos**

1. Abra [Plataforma de facturación electrónica](https://fdittgen-png.github.io/deskilo/#/einvoice-config).
2. Bajo **Entornos de prueba (UAT / Dev)**, rellene **URL de subida Dev** y **Token o credencial Dev**.
3. Pulse **Guardar**.

**Conviene saber**

- Las mismas reglas que para UAT. El envío real va siempre al endpoint de producción.

**Véase también:** [Endpoint y token UAT](#endpoint-y-token-uat)

<!-- anchor: user.money.einvoice.send -->
### Enviar una factura electrónica

**Público:** Propietario · Administrador/a de facturación

Quiere entregar una factura emitida en su forma legible por máquina.

**Pasos**

1. Abra una factura en [Facturación](https://fdittgen-png.github.io/deskilo/#/invoices) y pulse **Factura electrónica (XML)**.
2. Lea la comprobación de la parte superior de la hoja: indica si el archivo está listo o qué falta.
3. Pulse **Enviar a la plataforma gubernamental**, **Enviar al servicio del cliente**, o descargue o comparta el archivo (**Descargar Factur-X (PDF)** lleva el XML dentro del PDF).

**Conviene saber**

- Si falta algo, la hoja lo enumera. **Completar la identidad legal** le lleva a la pantalla que lo corrige.
- Una factura firmada antes de que completara su identidad conserva lo que tenía al emitirse. Márquela como errónea y emita una sustitutiva si es importante.
- Qué canal debe usar un cliente depende de su país y del cliente. Confírmelo con su gestor.
- Si se pierde la respuesta de la plataforma cuando el documento pudo haberse enviado, la factura muestra **resultado desconocido** y ya no se ofrece **Enviar**. Compruebe el registro de la plataforma, pulse **Registrar lo ocurrido** e indique lo que encontró, por qué está seguro y qué comprobó. Quien pueda emitir facturas puede hacerlo una vez; no se envía nada con ello.
- Una factura que ya salió no se escribe de nuevo: si la envía otra vez, vale el archivo que salió, aunque las reglas hayan cambiado desde entonces. Si la plataforma la rechazó, corrija el error y envíela de nuevo: sale un archivo nuevo y el rechazado se conserva.

**Véase también:** [La plataforma de facturación electrónica](#la-plataforma-de-facturación-electrónica) · [La pantalla de Facturación](#la-pantalla-de-facturación)

<!-- anchor: user.money.einvoice.receive -->
### Recibir las facturas electrónicas de sus proveedores

**Público:** Propietario · Administrador/a con el permiso

Conecta su plataforma francesa una sola vez. A partir de ahí, las facturas electrónicas de sus proveedores llegan solas a DesKilo.

<p><img src="images/user-money-einvoice-receive--f.es.bf4131303.jpg" width="280"></p>

**Pasos**

1. Abra [Plataforma de facturación electrónica](https://fdittgen-png.github.io/deskilo/#/einvoice-config) y elija **Plataforma acreditada francesa (PA)** en **Canal**.
2. En **Plataforma francesa**, elija SUPER PDP e introduzca el **Identificador de cliente** y el **Secreto de cliente** de su cuenta. **Abrir una cuenta en SUPER PDP** le lleva a su página. Con **Otra plataforma con la interfaz estándar**, introduzca también sus direcciones.
3. Pulse **Guardar** y después **Comprobar la conexión**. Leerá a qué empresa pertenece la cuenta y si es una cuenta real o de prueba.
4. Mire **Recibir facturas de proveedores**. La primera comprobación correcta de su propia cuenta real lo activa. Con una cuenta de prueba, actívelo usted.

**Conviene saber**

- Mientras está activado, DesKilo pregunta cada hora a la plataforma si hay facturas nuevas. Debajo del interruptor lee cuándo preguntó por última vez y qué falló, si algo falló.
- Si desactiva el interruptor, se queda así: una comprobación posterior no lo vuelve a activar. En el lado de pruebas de una empresa está desactivado hasta que lo active allí.
- Si la comprobación dice que el número de empresa no es el suyo, use la cuenta de su propia empresa o corrija el número en su identidad legal.
- La recepción funciona en cuanto el servidor de su empresa tiene esta función; hasta entonces, la comprobación dice que la conexión aún no se puede comprobar. **Entrega de facturas al cliente** debe estar activada, y solo quien tiene el permiso **Gestionar integraciones** puede conectar la plataforma.

**Véase también:** [Facturas electrónicas recibidas](#facturas-electrónicas-recibidas) · [La plataforma de facturación electrónica](#la-plataforma-de-facturación-electrónica)

<!-- anchor: user.money.einvoice.received -->
### Facturas electrónicas recibidas

**Público:** Propietario · Administrador/a de facturación

Encuentra las facturas electrónicas de sus proveedores en un solo lugar y decide sobre cada una.

<p><img src="images/user-money-einvoice-received--f.es.bf4131303.jpg" width="280"></p>

**Pasos**

1. Abra **Facturas electrónicas recibidas** desde [Contabilidad e IVA](https://fdittgen-png.github.io/deskilo/#/money/accounting), o pulse la línea sobre las facturas electrónicas de proveedores en **Lo que le espera**. Si también se ocupa de las conexiones, la página se llama **Plataforma de facturación electrónica** y las facturas están debajo de los ajustes.
2. Mire en **Facturas de proveedores**. Lo que su plataforma ha entregado se lee al abrir la página y aparece ahí como **Por decidir**. Con eso no se aprueba ni se paga nada.
3. Para añadir una factura que ha recibido usted, pulse **Añadir una factura de proveedor (XML o PDF)** o suelte el archivo sobre la página. DesKilo lee un archivo XML al momento; en un PDF busca los datos de factura que lleva dentro. Después dice si la factura está en su bandeja, si ya estaba o si se ha apartado.
4. Pulse **Conciliar con un gasto** si el gasto ya se presentó, o **Rechazar** e indique un motivo.
5. Mire también en **Llegadas, fuera de su bandeja**: lo que hay ahí aún no está entre sus facturas, y dice por qué. Pulse **Guardar el archivo** para verlo, y **Archivar de todos modos** si la factura es para usted.

**Conviene saber**

- Una factura dirigida a otra empresa se aparta, igual que una que ya está aquí: la misma otra vez, o una cuyo número registró usted mismo con una factura de este proveedor. Espera ahí hasta que una persona decida.
- **El mismo número, pero no la misma.** Dos facturas pueden tener el mismo número, el mismo día y el mismo total y aun así ser distintas, por ejemplo en el vencimiento, las líneas o los datos bancarios. La segunda dice entonces **El mismo número que la factura del …, pero …** y nombra lo que difiere. No se ha apartado nada: las dos están aquí, y una persona decide cuál vale.
- Un archivo que no se puede leer se queda ahí con su motivo: un PDF sin datos de factura, un archivo dañado, totales que no cuadran. Guarde el archivo e introduzca la factura a mano.
- Un PDF puede ocupar 10 MB como máximo. Si añade otra vez el mismo PDF, no se guarda dos veces.
- Un proveedor que es una empresa vinculada solo se entera de su rechazo si usted lo ha activado: vea [Rechazar una factura y avisar al proveedor](#rechazar-una-factura-y-avisar-al-proveedor). Cualquier otro proveedor no se entera por DesKilo. Rechace la factura también en su plataforma.
- Quien ve las finanzas puede leer esta página sin ocuparse de las conexiones. Para archivar, conciliar y rechazar hace falta también el permiso **Aprobar gastos**: lo que ha llegado espera hasta que alguien con los dos abra la página.

**Véase también:** [Recibir las facturas electrónicas de sus proveedores](#recibir-las-facturas-electrónicas-de-sus-proveedores) · [La plataforma de facturación electrónica](#la-plataforma-de-facturación-electrónica)

<!-- anchor: user.money.reports.invoice-template -->
### La plantilla PDF de factura

**Público:** Propietario · Administrador/a de facturación

Quiere que sus facturas se parezcan a usted: logotipo, maquetación, redacción.

<p><img src="images/user-money-reports-invoice-template.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. Abra [Informes](https://fdittgen-png.github.io/deskilo/#/reports?section=templates) y la pestaña **Plantillas**.
2. Pulse **Editor de informes**.

**Conviene saber**

- La plantilla cambia solo el PDF. El XML de la factura electrónica nunca se toca.
- Una factura emitida conserva el original con el que se emitió: una plantilla cambiada después solo cambia las facturas emitidas más tarde. Las imágenes que hacen una factura más grande de lo que puede ser un original impiden conservar su original; use imágenes más pequeñas.
- Puede hacerlo cualquier persona con permiso para diseñar documentos.
- Una plantilla que no se genera nunca bloquea un documento: entra en juego la maquetación integrada. Esta imprime bajo los totales las menciones exigidas por la ley, como cuándo se devenga el IVA, las condiciones de pago y los recargos por demora; también lo hacen las facturas agrupadas que se imprimen detrás de una factura.

**Véase también:** [El editor de informes](#el-editor-de-informes)

<!-- anchor: user.money.reports.editor -->
### El editor de informes

**Público:** Propietario · Administrador/a de facturación

Diseña un documento sobre una página, en lugar de escribir código.

<p><img src="images/user-money-reports-editor.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. Abra [Editor de informes](https://fdittgen-png.github.io/deskilo/#/report-editor).
2. Elija el documento con las etiquetas (Factura, Proforma, Extracto, recordatorios y los demás informes).
3. En **Diseño**, pulse una línea para editarla, añada líneas o arrastre para reordenar. Pulse **Vista previa** para verlo con sus datos.
4. Pulse **Guardar**.

**Conviene saber**

- El modo **Marcado** edita las mismas bandas como texto.
- **Insertar imagen** coloca un logotipo, un sello o una firma de la biblioteca de imágenes.
- **Vista rápida** se genera al instante con su factura más reciente, o con datos de ejemplo si no hay ninguna. **Restablecer al modelo por defecto** recupera la maquetación integrada.
- **Exportar este diseño** e **Importar un diseño** llevan un diseño de entrada y de salida como archivo. **Maqueta posicionada (XML)** es para documentos que deben ajustarse a un sobre con ventanilla o a un formulario nacional.
- Si sale con trabajo sin guardar, se le pregunta antes.

**Véase también:** [Plantillas y modelos](#plantillas-ya-preparadas) · [Idiomas](#un-diseño-por-idioma)

<!-- anchor: user.money.reports.presets -->
### Plantillas ya preparadas

**Público:** Propietario · Administrador/a de facturación

Parte de un diseño terminado y cambia lo que quiera.

<p><img src="images/user-money-reports-presets.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. Abra [Editor de informes](https://fdittgen-png.github.io/deskilo/#/report-editor) y elija un documento.
2. Pulse **Plantillas** y elija **Profesional**, **Clásico**, **Sencillo**, **Detallado** o **Carta formal**.
3. Confirme la sustitución si la aplicación se lo pide, edite y **Guardar**.

**Conviene saber**

- Sustituir una maquetación se puede deshacer con **Deshacer**.
- Los informes estructurales (plan contable, credenciales, tarjetas QR) tienen una única maquetación incluida.
- Las plantillas de factura ya incluyen sus menciones legales. Aun así, imprimen únicamente lo que usted introdujo en [Menciones de facturación](#su-identidad-legal).

**Véase también:** [El editor de informes](#el-editor-de-informes)

<!-- anchor: user.money.reports.languages -->
### Un diseño por idioma

**Público:** Propietario · Administrador/a de facturación

Sus miembros leen sus documentos en su propio idioma.

<p><img src="images/user-money-reports-languages--f.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. Abra [Editor de informes](https://fdittgen-png.github.io/deskilo/#/report-editor).
2. Bajo el documento, elija **Predeterminado (todos los idiomas)** o uno de **EN**, **FR**, **DE**, **ES**, **IT**.
3. Edite las bandas para ese idioma y **Guardar**. **Usar la predeterminada para este idioma** elimina un diseño propio.

**Conviene saber**

- Un punto en un idioma significa que tiene su propio diseño; de lo contrario, hereda el predeterminado.
- El documento de un miembro se imprime en su idioma cuando existe un diseño para él; si no, en el idioma por defecto del espacio.

**Véase también:** [Idioma del espacio](#idioma-del-espacio)

<!-- anchor: user.invoicing.hub -->
### La pantalla de Facturación

**Público:** Propietario · Administrador/a de facturación

Abre la facturación y ve lo que le deben, lo que queda por hacer y las facturas de cada cliente.

<p><img src="images/user-invoicing-hub--tasks.en.b37e2c0fb.jpg" width="280"></p>

*Pendiente*

<details>
<summary>Captura completa (en inglés)</summary>

<p><img src="images/user-invoicing-hub.en.b37e2c0fb.jpg" width="280"></p>

</details>

**Pasos**

1. Abra [Facturación](https://fdittgen-png.github.io/deskilo/#/invoices).
2. Lea **Por cobrar**: lo que está **Vencido**, lo que está **Aún no vencido**, y las cifras **Facturado en** y **Cobrado en** de este mes.
3. Avance por **Pendiente**: cada entrada dice qué hacer y para cuántos, y se abre con **Ver**. Cuando no queda nada, dice **Todo está al día.**
4. Debajo, elija **Abiertas**, **Vencidas**, **Por confirmar**, **Pagadas** o **Facturas rectificativas**, y lea la lista por **Clientes** o por **Facturas**. **Buscar** encuentra un cliente o un número.
5. Pulse **Nueva** para una sola factura, y **Más** para **Facturas pagadas y cerradas**, **Mis propias facturas**, **Registro de facturas**, **Plantilla PDF de factura** y **Cómo funciona la facturación**.

**Conviene saber**

- Un cliente con alquileres hasta hoy que no están en ninguna factura tiene su propia entrada en **Pendiente**: su nombre, el número de alquileres, el importe y **Facturar**. El botón abre una factura nueva con esos alquileres; la página del cliente muestra la misma línea. Las fechas posteriores de un alquiler repetido esperan hasta que llega su día.
- Una factura que no se emitió por sí sola tiene una entrada en **Pendiente**; los gastos previstos y las ejecuciones que no se completaron tienen otra. **Ver los motivos** abre la lista: el cliente, el mes, el motivo y un botón. **Abrir cliente** lleva a la dirección que falta; de vuelta en la lista, pulse **Emitir**. La línea desaparece en cuanto existe la factura. Consulte [Calendario de facturación](#calendario-de-facturación).
- Una nota de crédito que la empresa debe nunca cuenta como lo que le deben: espera en **Pagar reembolsos**.
- Cada estado es una palabra además de un color: **Vence hoy**, **Pago recibido · por conciliar**, **Esperando la confirmación del cliente**, **En pausa**. Una factura está en retraso a partir del día siguiente a su vencimiento: solo entonces cuenta los días de retraso y se ofrece un recordatorio.
- Sus propias facturas están en sus finanzas, en **Mis propias facturas**.
- Una factura nunca se edita ni se borra: una errónea se corrige con una factura sustitutiva.
- Mientras la lista aún se está leyendo, dice **Aún no se ha leído todo.** en lugar de un número; cuenta cuando está completa.
- En el menú, el número junto a **Facturas** cuenta lo que le espera en las facturas de la empresa. El número junto a **Mis finanzas** se refiere solo a su propio dinero.

**Véase también:** [Facturar el mes](#facturar-el-mes) · [Seguir una factura](#seguir-una-factura)

<!-- anchor: user.invoicing.month -->
### Facturar el mes

**Público:** Propietario · Administrador/a de facturación

El mes que acaba de terminar tiene clientes por facturar, y los factura de una vez.

<p><img src="images/user-invoicing-month--review.en.b37e2c0fb.jpg" width="280"></p>

*Hay que completarlo*

<details>
<summary>Captura completa (en inglés)</summary>

<p><img src="images/user-invoicing-month.en.b37e2c0fb.jpg" width="280"></p>

</details>

**Pasos**

1. En [Facturación](https://fdittgen-png.github.io/deskilo/#/invoices), busque **Facturar** y el mes en **Pendiente**, y pulse **Ver**.
2. Lea la lista: cada cliente con algo por facturar está marcado, con su importe. **Todos** marca o desmarca todos a la vez.
3. Un cliente marcado **Hay que completarlo** dice lo que falta. Pulse **Completar**, complételo y vuelva: el cliente se lee de nuevo.
4. Pulse **Emitir** con el número y el importe.
5. Lea lo que pasó (**Emitida**, **Espera una validación** o **No hecho**) y pulse **Hecho**.

**Conviene saber**

- Un mes cuyos abonos superan sus cargos emite una nota de crédito: la empresa la debe, y espera en **Pagar reembolsos**.
- Un dato que falta a su empresa se dice una sola vez, arriba, con un solo **Completar**; no se emite nada mientras falte.
- Lo que no se hizo queda en **Pendiente**, y **Reintentar para estas** lo intenta de nuevo sin emitir nada dos veces.
- Quien se fue también aparece en la lista, con «Era miembro hasta» y el mes, hasta que se factura su último mes. Qué se factura por él: [Termine una membresía](#termine-una-membresía).
- **Ver la proforma** muestra la factura de un cliente antes de que exista.

**Véase también:** [La pantalla de Facturación](#la-pantalla-de-facturación) · [Pagar una nota de crédito](#pagar-una-nota-de-crédito)

<!-- anchor: user.invoicing.new-invoice -->
### Emitir una factura

**Público:** Propietario · Administrador/a de facturación

Factura un mes a un miembro.

<p><img src="images/user-invoicing-new-invoice.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. En [Facturación](https://fdittgen-png.github.io/deskilo/#/invoices), pulse **Nueva**. Para facturar un mes entero, vea [Facturar el mes](#facturar-el-mes).
2. Elija el **Miembro** y el mes. Las partidas proceden de lo registrado.
3. Active **Incluir el anexo detallado (asistencias, servicios, pagos)** si lo desea.
4. Pulse **Emitir factura**.

**Conviene saber**

- Las facturas se derivan de datos registrados y no se pueden componer a mano. La línea final es el **Saldo**.
- Un mes solo se puede facturar una vez por miembro, y un mes aún en curso le avisa de que las partidas pueden cambiar.
- Puede elegir a quien se fue para los meses en que era miembro. Los meses posteriores no se facturan aquí: hágale una [factura de bienes o servicios](#una-factura-de-cliente-sin-mes).
- Si falta un dato obligatorio, **Complete estos datos antes de emitir** lo enumera (dirección, número de IVA, fundamento de la exención, tipo de IVA; también el país del espacio, que debe ser un Estado miembro de la Unión Europea, el Reino Unido, Suiza o Canadá).
- En esta versión, la emisión en la aplicación está disponible para espacios en los Estados miembros de la Unión Europea, el Reino Unido, Suiza y Canadá, también para clientes en el extranjero: un puesto, una oficina o una sala lleva su IVA viva donde viva el cliente. Las facturas a un comprador exento, las de mercancía para el extranjero que no cumple [todas las condiciones](#mercancía-para-otro-país-sin-iva), y una inversión del sujeto pasivo sin comprobación VIES válida, se emiten fuera de la aplicación con su gestor, y un servicio general a un cliente en el extranjero requiere antes su condición (empresa o consumidor).
- Una factura emitida está firmada y es inmutable.

**Véase también:** [Asistente de cierre mensual](#el-asistente-de-cierre-mensual)

<!-- anchor: user.invoicing.projects -->
### Llevar un proyecto de cliente

**Público:** Propietario · Administrador/a de facturación

Usted crea un proyecto para un cliente, registra el trabajo hecho y ve lo que aporta y lo que cuesta.

<p><img src="images/user-invoicing-project-desk.es.b6547715b.jpg" width="560"></p>

**Pasos**

1. En **Ventas y cobros**, abra [Proyectos](https://fdittgen-png.github.io/deskilo/#/money/projects) y toque **Nuevo proyecto**.
2. Escriba el **Nombre** y elija el **Cliente**. Un cliente que aún no está en la lista se crea con **Nuevo cliente**, al final de ella. Lo demás es opcional.
3. Toque **Guardar**.

**Conviene saber**

- **La página de un proyecto tiene tres pestañas.** **Resumen**: cómo va el proyecto. **Trabajo**: todo lo registrado, con los botones para añadir. **Equipo**: el cliente, quién dirige el proyecto, los miembros y los proveedores. En una pantalla ancha, la página se abre junto a la lista. Mientras **Hitos del proyecto** esté activado, hay una cuarta: [Hitos](#hitos-y-precios-fijos).

<p><img src="images/user-invoicing-project-overview.es.b6547715b.jpg" width="280"></p>

- **Qué significan las cifras.** **Tiempo**: lo trabajado hasta hoy, de las **Horas previstas**. **Presupuesto**: listo para facturar, en un borrador o facturado, del **Presupuesto sin IVA**. **Por facturar**: lo que puede facturar ahora. **Sin pagar**: facturado y no pagado, con IVA; todas las demás van sin IVA. **Pedidos de clientes**: a cuánto ascienden los pedidos confirmados de este proyecto y cuánto de ello está facturado; la cifra aparece en cuanto hay un pedido así. **Margen**: las ventas y los pedidos de clientes facturados, menos los costes.
- El coste y el margen solo los ve quien tiene el permiso **Registrar facturas de proveedor**. Si un coste se escribió con IVA, en lugar del margen pone **Desconocido**.
- Una entrada cuya factura se anuló o se abonó por completo no cuenta como venta y no se vuelve a ofrecer. La página dice cuántas hay.
- **Qué cuenta, y cuántas veces.** Una factura de proveedor que sigue a un pedido de compra del proyecto es un coste en cuanto usted la envía; si un trabajo registrado nombra la misma factura, solo cuenta el coste de ese trabajo. Los documentos en otra moneda no están en las cifras, salvo una factura de proveedor cuyo tipo de cambio está registrado, y la página dice cuántos faltan.
- **Documentos**, debajo de las cifras, muestra los pedidos de clientes, las facturas y los abonos al cliente, los pedidos de compra y las facturas de proveedor: primero los cinco más recientes, y **Todos los documentos** muestra los demás. Cada uno abre su propia página. Sin el permiso **Registrar facturas de proveedor** no ve pedidos de compra ni facturas de proveedor.
- **Pedir algo para el proyecto.** **Nuevo pedido de compra**, en la parte superior del resumen, abre un pedido con el **Proyecto** ya rellenado; se ofrece a quien puede hacer pedidos, mientras el proyecto está abierto. En cada borrador puede elegir usted el **Proyecto**; los cerrados no se ofrecen. La factura del proveedor llega al proyecto por su pedido: indíquelo en la factura, en **Pedido de compra**.
- La **Cronología** muestra lo que viene después y lo último que se hizo. **Todo el trabajo** abre la pestaña **Trabajo**.
- En la pestaña **Trabajo**, toque **+ Tiempo**, **+ Venta**, **+ Compra**, **+ Persona** o **+ Evento**. El proyecto ya está elegido. En mitad de su jornada, toque un trabajo en el [Calendario](https://fdittgen-png.github.io/deskilo/#/calendar): su proyecto se abre en esta pestaña, donde está ese trabajo.
- **Quién hace qué.** En cuanto la empresa tiene varios miembros activos, un evento y un tiempo dicen quién lo hace. Un evento abierto que no hace nadie dice **nadie todavía**. En el formulario, el campo se llama **Quién lo hace**; con **Asignar** usted da un evento a otra persona.
- **Hecho** guarda en un evento el día en que se hizo; **Reabrir** lo deshace.
- **Dónde tiene lugar un evento.** Un evento tiene el campo **Lugar (opcional)**, por ejemplo «Obra, calle del Molino 12». El lugar aparece entonces en la línea del evento, en el calendario y en la página del miembro que lo hace. Cuando el evento se convierte en tiempo, la nota de ese tiempo nombra el lugar.
- **Reservar un espacio.** En la pestaña **Trabajo**, **Reservar un espacio** abre la [página de reserva](#reservar-una-plaza) para el proyecto. Elija el espacio y el horario como siempre. Cuando la reserva es firme, el proyecto muestra un evento con su día y su horario. **Reservar sin el proyecto** hace solo una reserva. El botón está mientras las reservas estén activadas y usted pueda hacerlas.
- **Una reserva, un evento.** Un evento con un espacio reservado toma el día y el horario de la reserva: cámbielos allí, con **Abrir la reserva**. Si la reserva se cancela, el evento se queda y lo indica. Si quita el evento, la reserva se mantiene. Quien no puede ver la reserva solo lee **Hay un espacio reservado**.
- **Una reserva sin proyecto.** Una reserva que esperaba una decisión, o que no pudo entrar en el proyecto, figura en **Reservas sin proyecto**. **Vincular esta reserva al proyecto** crea su evento, una sola vez aunque lo pida varias.
- **¿Ya ocupado?** Si introduce un evento a una hora en la que esa persona tiene otro trabajo, el formulario indica **También previsto** con ese trabajo. Es un aviso; puede guardar igualmente.
- En la pestaña **Equipo**, **Añadir al equipo** incorpora a un miembro o a un proveedor, con lo que hace. Un proveedor no recibe una cuenta por ello. Quien puede hacer pedidos abre un **Nuevo pedido de compra** desde la ficha de un proveedor del equipo; el proveedor y el proyecto ya están elegidos.
- **La tarifa de un miembro.** Mientras **Tiempo de los miembros** esté activado, los miembros del equipo [registran su propio tiempo](#registrar-su-tiempo-en-un-proyecto). En la pestaña **Equipo**, **Fijar tarifa** dice a qué precio se factura una hora suya. Sin tarifa, su tiempo cuenta en las horas y no es facturable; una tarifa nueva vale solo para el tiempo que se registre después.
- **El tiempo que espera.** En la pestaña **Trabajo**, **A la espera de una decisión** muestra el tiempo de los miembros que nadie ha aceptado todavía o que se les devolvió. No cuenta en ningún total ni llega a ninguna factura. Mientras haya tiempo en espera, el proyecto no se puede cerrar: quien puede decidir lo acepta o lo rechaza en [Eventos](https://fdittgen-png.github.io/deskilo/#/events).

<p><img src="images/user-invoicing-project-waiting.es.b2f8d7b70.jpg" width="280"></p>

- Escriba un tiempo como lo dice: «2 d», «7,5 h», «1:30» o «90 min». Un día son ocho horas, y el campo muestra cómo lo leyó, por ejemplo «2 días = 16 h». Un número solo son horas.
- Cuando el trabajo lo hace un autónomo, elija el proveedor y escriba el **Coste sin IVA / h** junto a su precio. Empieza con lo último que pidió ese proveedor en este proyecto o, si no, en otro.
- **Elegir el trabajo de una factura.** Toque **Facturar tiempo y ventas** en la parte superior del resumen. Todo lo que está listo hasta hoy aparece marcado, 100 líneas como máximo; el trabajo de un día posterior está en **Previsto para más tarde**, sin marca, y un evento programado no se ofrece. Debajo figuran el **Total sin IVA** de lo marcado y la **Fecha de la prestación**, el último día marcado. **Crear borrador** abre el borrador; revíselo y emítalo como cualquier factura.
- **Lo que no marca sigue listo** para la próxima factura. Una línea que quita del borrador también vuelve a estar lista. Nada se factura dos veces.
- **La factura del proveedor se prepara a la vez.** Debajo del total, una sola marca crea un borrador de factura para cada proveedor cuyo trabajo está marcado, con una línea por entrada. Sin esa marca, crea la factura más tarde con **Crear borrador** en la entrada.
- Esa factura añade el IVA, al tipo de la última factura de ese proveedor o, si no, a su propio tipo general. Compárela con el documento antes de enviarla. El proyecto sigue contando el coste que usted introdujo, aunque la factura indique otro importe. El trabajo de los proveedores y sus facturas solo se ven con el permiso **Registrar facturas de proveedor**.
- **No facturable**, en un tiempo o una venta aún por facturar, lo deja fuera de toda factura; su coste cuenta igualmente. El formulario del tiempo también lo ofrece, para las horas que trabaja para la propia empresa: entonces no pide ningún precio. **Facturable** lo deshace; si el tiempo no tiene precio, antes se le pide uno. Cuando el trabajo está en un borrador, no se ofrece ninguno de los dos.
- **Artículos en una venta.** Si lleva existencias, **Vendido de las existencias**, en el formulario de una venta, rellena el nombre, la unidad y el precio sin IVA de una unidad. Es el precio fijado para el día de la venta: con otro día se vuelve a pedir, salvo que haya escrito el suyo. Los artículos salen de las existencias con la factura.
- **Cerrar proyecto**, en la parte superior del resumen, pone fin al trabajo: ya no se puede añadir ni facturar nada, y todo sigue siendo legible. Mientras quede trabajo por facturar o en un borrador, el proyecto sigue abierto y dice cuánto falta: factúrelo o márquelo como **No facturable**, emita los borradores y ciérrelo después. **Reabrir** deshace el cierre.
- El **Inicio** es hoy hasta que lo cambie. Indique el **Fin** o una **Duración** en días, semanas o meses: cuenta lo último que escribió y calcula lo otro. Un nuevo inicio deja el fin donde está.
- **Más**, en el formulario, contiene la categoría, el **Responsable** (un miembro activo, cuando hay varios) y, con el permiso **Registrar facturas de proveedor**, el **Presupuesto de costes**. Si la empresa cobra IVA, hay dos campos más: el **Tipo de servicio**, que determina el IVA de qué país se aplica a los clientes en el extranjero, y el **Tipo de IVA** de los borradores de factura.

<p><img src="images/user-invoicing-project-more.es.b74cb7135.jpg" width="280"></p>

- **Trabajos en un edificio en el extranjero.** Estos trabajos tributan donde está el edificio, no donde está el cliente. Elija **Trabajos en un edificio o terreno** como **Tipo de servicio** y aparece un campo de país: **País del edificio**. Empieza con su propio país; en su país nada cambia. Para otro país, active **El cliente debe el IVA en este país** cuando sepa que es así. Los borradores de factura del proyecto toman ambos datos.
- **Un ejemplo.** Un pintor de Colonia pinta una oficina en Estrasburgo para una empresa francesa, por 1.200,00 sin IVA. Elige Francia y activa **El cliente debe el IVA en este país**. La factura es de 1.200,00, sin IVA.
- **Sin confirmar, o un cliente particular.** El proyecto se puede guardar, pero su factura no se emite. Confírmelo en la línea o corrija el país. A un cliente particular no se le puede facturar así: quizá tenga usted que registrarse a efectos de IVA en ese país. La aplicación no le registra en ningún sitio y no da ningún tipo de IVA de otro país. En caso de duda, pregunte a un gestor antes de facturar.
- **Otro cliente, otro país u otro tipo de servicio** anula la confirmación. Compruébelo entonces y actívela de nuevo.
- **Nueva categoría**, en **Más**, crea una categoría, para quien puede cambiar los ajustes de la empresa. Para añadir o renombrar una más tarde, abra **Ajustes**, luego **Datos maestros**, luego **Categorías de servicios**. Un proyecto anterior conserva sus propias palabras hasta que elija una categoría.
- Para cambiar un proyecto, toque **Editar proyecto** en el resumen. Si el cambio se rechaza, por ejemplo porque un nuevo periodo dejaría trabajo registrado fuera, el formulario dice por qué y conserva lo que escribió.
- **Cuando otra persona ha cambiado el proyecto entretanto.** Los cambios en campos distintos se conservan ambos. Si los dos cambiaron el mismo campo, el formulario lo nombra y no guarda nada. Toque otra vez **Guardar** para que valga lo que escribió, o **Volver a cargar el proyecto** para ver cómo está ahora; lo que escribió se pierde entonces.

**Véase también:** [Emitir una factura](#emitir-una-factura)

<!-- anchor: user.invoicing.project-time -->
### Registrar su tiempo en un proyecto

**Público:** Miembro · Administrador/a · Propietario

Ha trabajado en un proyecto y sus horas deben contar para él. Las mide con el cronómetro o las introduce usted mismo, y ve si se aceptaron. La página no le muestra ninguna tarifa ni ningún cliente.

<p><img src="images/user-invoicing-project-time.es.b13c41ead.jpg" width="280"></p>

**Pasos**

1. Abra [Tiempo](https://fdittgen-png.github.io/deskilo/#/time) en el menú y toque **Empezar**.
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
- **Quién puede registrar.** **Tiempo** está en el menú mientras **Tiempo de los miembros** esté activado en [Funciones](https://fdittgen-png.github.io/deskilo/#/features), para quien tiene el derecho **Anotar el propio tiempo en proyectos**. El formulario ofrece los proyectos abiertos cuyo equipo le nombra. Si no tiene tarifa en él, el formulario dice que ese tiempo se registra como no facturable; quien lleva el proyecto puede darle un precio más tarde. Si usted mismo emite facturas, no tiene que pedírselo a nadie: si ningún proyecto abierto le nombra, **Añadirme** en la página le incorpora a uno con su tarifa, o **Nuevo proyecto** crea el primero. Si solo falta la tarifa, el formulario ofrece **Fijar tarifa** junto a esa línea, y lo que escribió o cronometró se conserva.
- **Una sala para su trabajo.** **Reservar un espacio** en la página **Tiempo** abre la [página de reserva](#reservar-una-plaza); su reserva figura después en **Mis tareas**. **Vincular esta reserva a un proyecto** hace lo mismo con una reserva anterior. El tiempo que registre a partir de ella toma el día y el horario de la reserva.
- **Lo que el formulario rechaza.** Un día que aún no ha llegado, un día fuera de las fechas del proyecto y más de 24 horas en una entrada. Lo dice en el campo, antes de enviar nada.
- **Hasta que se acepta.** En **Mi tiempo** dice **A la espera de una decisión**; **Retirar** se lo devuelve. Un tiempo rechazado, o que nadie responde en siete días, también vuelve a usted: dice **Aún no cuenta: corríjalo o quítelo**, con el motivo si se dio alguno. Toque **Corregir y volver a enviar** o **Quitar**: hasta entonces no cuenta.
- **Aceptado**, el tiempo cuenta para el proyecto y usted ya no puede cambiarlo. Si su negocio no pide ninguna decisión, su tiempo queda aceptado en cuanto lo guarda.

**Véase también:** [Aceptar o rechazar una solicitud](#aceptar-o-rechazar-una-solicitud) · [Llevar un proyecto de cliente](#llevar-un-proyecto-de-cliente)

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
- La planificación contiene tareas e hitos. Un evento con su día y su **Lugar (opcional)**, como una reunión de obra, está en la pestaña **Trabajo** y en el [Calendario](https://fdittgen-png.github.io/deskilo/#/calendar).
- Un hito puede llevar el día que usted prometió: **Prometido para el**. Si se retrasa, el diagrama sigue mostrando ese día. El **Fin** del proyecto es su **Fecha límite** en el diagrama.
- Cuando una tarea está hecha, introduzca **Empezó realmente el** y **Terminó realmente el**: lo que la espera se planifica desde esos días.
- La planificación existe en cuanto **Planificación de proyectos** está activada, en [Funciones](https://fdittgen-png.github.io/deskilo/#/features). **Guardar como archivo de calendario** entrega sus días a Outlook, Calendario de Apple o Google Calendar.

**Véase también:** [Llevar un proyecto de cliente](#llevar-un-proyecto-de-cliente) · [Día, semana, mes y lista en el Calendario](#día-semana-mes-y-lista-en-el-calendario)

<!-- anchor: user.invoicing.project-milestones -->
### Hitos y precios fijos

**Público:** Propietario · Administrador/a de facturación

Usted acordó con un cliente qué entrega un proyecto y para cuándo, quizá cada parte a un precio fijo. Los hitos dicen cuánto está entregado y llevan el precio a una factura cuando la parte está lista.

**Pasos**

1. Active **Hitos del proyecto** en [Funciones](https://fdittgen-png.github.io/deskilo/#/features). La página de un proyecto tiene entonces la pestaña **Hitos**.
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

**Véase también:** [Llevar un proyecto de cliente](#llevar-un-proyecto-de-cliente) · [Planificar un proyecto](#planificar-un-proyecto)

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
- **En todos los proyectos**, el [Análisis de negocio](https://fdittgen-png.github.io/deskilo/#/bi) muestra **Horas en proyectos** y **Margen de los proyectos** del periodo elegido; una línea lleva a su proyecto. El margen necesita los permisos de ver las finanzas y de registrar facturas de proveedor. Allí una factura cuenta entera, también sus líneas escritas a mano, por lo que el margen puede diferir del de la página del proyecto.

**Véase también:** [Llevar un proyecto de cliente](#llevar-un-proyecto-de-cliente) · [Hitos y precios fijos](#hitos-y-precios-fijos) · [Registrar su tiempo](#registrar-su-tiempo-en-un-proyecto)

<!-- anchor: user.invoicing.open -->
### Seguir una factura

**Público:** Propietario · Administrador/a de facturación

Abre una factura y ve en qué punto está, lo que pasó y lo único que hay que hacer ahora.

<p><img src="images/user-invoicing-open--history.en.b37e2c0fb.jpg" width="280"></p>

*Lo que pasó*

<details>
<summary>Captura completa (en inglés)</summary>

<p><img src="images/user-invoicing-open.en.b37e2c0fb.jpg" width="280"></p>

</details>

**Pasos**

1. En [Facturación](https://fdittgen-png.github.io/deskilo/#/invoices), pulse un cliente y después la factura (o púlsela en la lista por **Facturas**).
2. Lea arriba lo que queda pendiente del total y cuándo vence, o **Pagada por completo**.
3. Lea **Lo que pasó**: la emisión, si se envió por correo y cuándo, el vencimiento, cada recordatorio, un pago que el cliente declaró, el pago.
4. Use la acción de abajo: **Pago recibido**, compartir el recordatorio con su nivel, **Confirmar el pago**, **Conciliar el pago** o **Devolver**.
5. Pulse **Más** para el PDF (**Ver el PDF**, **Descargar el PDF**, **Compartir el PDF**), **Pausar los recordatorios**, **Conciliar un pago** y las **Correcciones**: **Corregir con una factura sustitutiva**, **Anular esta factura, emitida por error**, **Dar por perdido el resto**.

**Registrar un pago.** El cliente paga en el mostrador o el dinero está en su cuenta: pulse **Pago recibido** en la factura. El **Importe** es lo que queda pendiente y el **Día** es hoy; cámbielos si fue distinto, pero el día nunca es posterior a hoy. El pago cuenta ese día, también en la declaración de IVA, mientras el mes esté abierto y su declaración no esté presentada; si no, cuenta desde hoy. Nunca cuenta antes del día de la factura. Elija **Cómo se pagó**: **Efectivo**, **Tarjeta**, **Transferencia**, **Cheque** u otra forma; la acordada en la factura, o la última usada, ya está elegida. Pulse **Añadir una nota** si la necesita y después **Guardar**. La factura de un pedido se paga igual, en su propia página.

**Una parte, o más de lo pendiente.** Antes de guardar, el formulario dice a qué lleva el importe: **La factura queda pagada**, cuánto queda por pagar o cuánto queda como saldo a favor del cliente. Después de una parte, **Pago recibido** sigue en la página para el resto. Un saldo a favor paga otra factura cuando usted lo concilia con ella.

**Cuando el pago espera.** Sin una regla de validación para los pagos, un pago que usted registra para un cliente cuenta enseguida. Con una regla puede esperar: la página dice entonces **Esperando la confirmación del cliente** o, si el cliente no tiene acceso, **Espera una segunda aprobación**. La segunda persona lo encuentra bajo **Esperando su confirmación**, véase [Aceptar o rechazar una solicitud](#aceptar-o-rechazar-una-solicitud). Un pago de su propia factura espera a otra persona, que pulsa **Confirmar el pago** o **No recibido** en la factura; si usted es propietario y la regla dice **La propiedad puede validar lo propio** y pide una sola persona, o si nadie más puede decidir, cuenta enseguida. Mientras un pago espera, no se puede registrar otro en esa factura.

**Conviene saber**

- **Por correo** envía la factura a la dirección de la ficha de facturación del cliente. Si no hay ninguna, va a la dirección de la cuenta del cliente o, para un miembro sin cuenta, a la del perfil que usted lleva por él. **Volver a enviar** la envía una vez más, a la dirección que figure entonces. Los recordatorios van a la misma dirección. Un correo aceptado por el proveedor no prueba que se haya leído.
- Si la página dice que el cliente no tiene dirección, o que una dirección no está completa, **Introducir la dirección de correo** abre la ficha donde se introduce. Un cliente con cuenta mantiene él mismo su dirección.
- Desde el lado de prueba la factura le llega a usted, no al cliente, y la página lo dice antes de enviar: véase [Para qué sirve un espacio de prueba](#para-qué-sirve-un-espacio-de-prueba).
- En pausa, no sale ningún recordatorio hasta que la reanude.
- Mientras otro pago espera su aprobación, no sale ningún recordatorio, ni compartido ni por correo, y **Dar por perdido el resto** no se ofrece. La página dice por qué. Rechace el pago y ambos vuelven.
- La sustitución o la anulación se ofrecen mientras no haya nada conciliado con la factura, **Dar por perdido el resto** en cuanto se haya pagado una parte. Una factura nunca se edita. Si su mercancía ha salido, la anulación pregunta dónde está: consulte [La mercancía de una factura anulada](#la-mercancía-de-una-factura-anulada).
- Un cliente que dice haber pagado espera su respuesta: compruebe su banco y después **Confirmar el pago** o **No recibido**. Solo quien puede decidirlo ahora tiene estos botones; los demás leen **Espera una segunda aprobación**.
- **Reglas fiscales aplicadas**, plegado bajo los importes, nombra las reglas fiscales fechadas con las que se hizo la factura o la nota de crédito: la regla, el día en que empieza su versión y el día para el que se leyó. Una nota de crédito nombra las de la factura que corrige. Un documento más antiguo no tiene esta parte. Para imprimir las líneas, ponga el campo `tax_rules` en su diseño de factura; ningún diseño incluido las imprime.

**Véase también:** [Compartir los recordatorios](#compartir-los-recordatorios) · [Conciliar un pago recibido](#conciliar-un-pago-recibido)

<!-- anchor: user.invoicing.reminders -->
### Compartir los recordatorios

**Público:** Propietario · Administrador/a de facturación

En su espacio los recordatorios se comparten a mano, y algunos están pendientes.

<p><img src="images/user-invoicing-reminders--queue.en.b37e2c0fb.jpg" width="280"></p>

*Recordatorios por compartir*

<details>
<summary>Captura completa (en inglés)</summary>

<p><img src="images/user-invoicing-reminders.en.b37e2c0fb.jpg" width="280"></p>

</details>

**Pasos**

1. En [Facturación](https://fdittgen-png.github.io/deskilo/#/invoices), busque **Compartir recordatorios a mano** en **Pendiente** y pulse **Ver**.
2. Cada línea nombra al cliente, el importe y el retraso, con su nivel (Recordatorio 1, …). **Vista previa** muestra la carta.
3. Pulse **Compartir** en una línea y envíe la carta como prefiera; el botón bajo la lista comparte la siguiente.
4. Si el cliente tiene dirección de correo, **Enviar por correo** la envía; un botón al final envía por correo cada línea que tiene dirección.
5. Pulse **Hecho** cuando la lista diga lo que se compartió.

**Conviene saber**

- Un recordatorio solo se registra en su factura cuando se compartió o se envió de verdad. Un envío que cerró no registra nada.
- Si hay dinero recibido aún sin asignar, la lista le pide comprobarlo primero (**Compruebe primero: dinero recibido y no asignado**): puede que el cliente ya haya pagado.
- Cuando los recordatorios salen solos, esta entrada no está en **Pendiente**; **Reglas** define cómo funcionan.
- **Conciliar** abre los pagos de ese cliente como una página sobre los recordatorios; Atrás vuelve a ellos tal como los dejó.

**Véase también:** [Reglas de recordatorio](#reglas-de-recordatorio) · [Recordatorios automáticos](#recordatorios-automáticos)

<!-- anchor: user.invoicing.payments -->
### Conciliar un pago recibido

**Público:** Propietario · Administrador/a de facturación

Un pago ya está en la cuenta del cliente, por ejemplo desde el extracto bancario, y usted indica qué facturas paga. Para registrar el dinero que llega para una factura, use **Pago recibido** en la factura: véase [Seguir una factura](#seguir-una-factura).

<p><img src="images/user-invoicing-payments--payment.en.b37e2c0fb.jpg" width="280"></p>

*Pagos por conciliar*

<p><img src="images/user-invoicing-payments--assignment.en.b37e2c0fb.jpg" width="280"></p>

*Asignar a facturas*

<details>
<summary>Captura completa (en inglés)</summary>

<p><img src="images/user-invoicing-payments.en.b37e2c0fb.jpg" width="280"></p>

</details>

**Pasos**

1. En [Facturación](https://fdittgen-png.github.io/deskilo/#/invoices), busque **Conciliar pagos** en **Pendiente** y pulse **Ver**, y después **Conciliar** en el cliente.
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

**Véase también:** [Seguir una factura](#seguir-una-factura) · [La página de un cliente y su estado de cuenta](#la-página-de-un-cliente-y-su-estado-de-cuenta)

<!-- anchor: user.invoicing.refunds -->
### Pagar una nota de crédito

**Público:** Propietario · Administrador/a de facturación

La empresa debe dinero a un cliente por una nota de crédito, y usted registra que se le devolvió.

<p><img src="images/user-invoicing-refunds--refund.en.b254ff59b.jpg" width="280"></p>

*La empresa debe este reembolso*

<details>
<summary>Captura completa (en inglés)</summary>

<p><img src="images/user-invoicing-refunds.en.b254ff59b.jpg" width="280"></p>

</details>

**Pasos**

1. En [Facturación](https://fdittgen-png.github.io/deskilo/#/invoices), busque **Pagar reembolsos** en **Pendiente** y pulse **Ver**.
2. Pulse el cliente y después la nota de crédito: indica **Reembolso pendiente** y **La empresa debe este reembolso**.
3. Pulse **Devolver**, compruebe el importe, el día y la forma, y pulse **Devolver**. [Devolver el importe de una rectificativa](#devolver-el-importe-de-una-rectificativa) explica el formulario.

**Conviene saber**

- Una nota de crédito nunca cuenta en **Por cobrar**.
- Una vez devuelto todo, la nota de crédito indica **Reembolsada** y sale de **Pendiente**.

**Véase también:** [Facturar el mes](#facturar-el-mes)

<!-- anchor: user.invoicing.customer -->
### La página de un cliente y su estado de cuenta

**Público:** Propietario · Administrador/a de facturación

Quiere todo sobre un cliente: lo que debe, sus facturas y un estado de cuenta para enviarle.

<p><img src="images/user-invoicing-customer--balance.en.b37e2c0fb.jpg" width="280"></p>

*Debe*

<p><img src="images/user-invoicing-customer--story.en.b37e2c0fb.jpg" width="280"></p>

*Historial*

<details>
<summary>Captura completa (en inglés)</summary>

<p><img src="images/user-invoicing-customer.en.b37e2c0fb.jpg" width="280"></p>

</details>

**Pasos**

1. En [Facturación](https://fdittgen-png.github.io/deskilo/#/invoices), pulse el cliente.
2. Lea lo que **Debe**, o **Nada pendiente**, y su saldo a favor si lo hay: pagos que ninguna factura ha tomado aún. Lo que se queda de una factura anulada figura ahí como **Entregado, sin facturar**: consulte [La mercancía de una factura anulada](#la-mercancía-de-una-factura-anulada).
3. Lea las **Facturas** y el **Historial**: emisiones, pagos, recordatorios compartidos, pagos declarados.
4. Pulse **Estado de cuenta** para las partidas abiertas a fecha de hoy, o **Extracto de un periodo** para los movimientos entre dos fechas con el saldo inicial y final.

**Conviene saber**

- Un estado de cuenta está en una sola moneda; si hay varias, usted elige cuál.
- Si no hay nada abierto, no hay estado de cuenta a fecha de hoy que imprimir.
- En un extracto de un periodo, los saldos anteriores al primer día registrado se reconstruyen a partir de los datos de hoy, y el extracto lo indica.
- Un pago figura en el día en que llegó el dinero. Por eso, el estado de un día anterior, impreso de nuevo, puede mostrar un pago que ha registrado desde entonces.

**Véase también:** [Conciliar un pago recibido](#conciliar-un-pago-recibido)

<!-- anchor: user.invoicing.wizard -->
### El asistente de cierre mensual

**Público:** Propietario · Administrador/a de facturación

Un único recorrido guiado para la rutina del dinero: emitir, enviar, recordar, registrar pagos, conciliar y cerrar.

<p><img src="images/user-invoicing-wizard.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. En [Facturación](https://fdittgen-png.github.io/deskilo/#/invoices), pulse **Más** y **Asistente de cierre mensual** (o abra el [Asistente de facturación](https://fdittgen-png.github.io/deskilo/#/invoicing/wizard)).
2. Elija la ejecución: **Inicio de mes** (suscripciones que los miembros pagan por adelantado, para el mes siguiente) o **Fin de mes** (uso, consumo y cargos extra del mes que acaba de terminar). La fecha propone una.
3. Siga los pasos: **Revisión**, **Emitir**, **Enviar**, **Recordar**, **Pagos**, **Conciliar**, **Cerrar**, **Resumen**.
4. Pulse **Siguiente** en cada paso y **Terminar** al final.

**Conviene saber**

- Puede desmarcar a un miembro para dejarlo fuera de un lote; los miembros ya cubiertos aparecen como hechos.
- **Resumen** enumera lo que hizo la ejecución, y lo que sigue abierto y a quién le toca actuar.
- Un paso sin nada que hacer lo indica.

**Véase también:** [La pantalla de Facturación](#la-pantalla-de-facturación) · [Agrupar facturas](#agrupar-facturas-en-una)

<!-- anchor: user.invoicing.settlement -->
### Agrupar facturas en una

**Público:** Propietario · Administrador/a de facturación

Un miembro tiene varias facturas abiertas y debería pagar una sola.

<p><img src="images/user-invoicing-settlement.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. En [Facturación](https://fdittgen-png.github.io/deskilo/#/invoices), pulse **Más** y **Agrupar facturas en una**.
2. Elija al menos dos facturas abiertas del mismo miembro.
3. Confirme. Se le pregunta si desea adjuntar las facturas agrupadas.

**Conviene saber**

- La nueva factura es la que se debe y se reclama. Las originales siguen siendo legibles detrás de ella.
- Las líneas y el IVA se trasladan; la declaración de IVA cuenta las originales una sola vez.
- Un pedido cuya factura está agrupada muestra el pago de la nueva factura y lleva a ella. Un pago se registra en la nueva factura, no en las originales, y no se envía ningún recordatorio de una original. En **Mis negocios** la nueva factura cuenta entre las no pagadas y las vencidas; las originales ya no.
- También sigue a la nueva factura aquello por lo que se hizo cada factura: cuando está pagada por completo, un pase es válido, una cita que esperaba su anticipo queda confirmada y una plaza en una clase queda reservada. Un pago parcial todavía no cambia nada.

**Véase también:** [Facturas abiertas](#seguir-una-factura)

<!-- anchor: user.invoicing.shared-expense -->
### Repartir un gasto compartido

**Público:** Propietario · Administrador/a de facturación

Un coste compartido por la comunidad se divide entre los miembros.

<p><img src="images/user-invoicing-shared-expense.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. Abra [Mis finanzas](https://fdittgen-png.github.io/deskilo/#/money) y pulse **Repartir un gasto**, junto a **Compras**.
2. Describa **El gasto** y después elija **Repartir por**: **Partes iguales**, **Suscripción**, **Uso** o **Clave propia**.
3. Compruebe las **Partes**, desmarque a quien quiera **Excluir** y pulse **Contabilizar las partes**.

**Conviene saber**

- Una vez contabilizadas (tras la validación, si una regla la exige), las partes se incorporan como líneas en la siguiente factura de uso de cada miembro.
- **Reversión — devolver como notas de crédito** devuelve el dinero.
- **Recordar esta regla** vuelve a proponer la regla ajustada el mes siguiente.

**Véase también:** [El asistente de cierre mensual](#el-asistente-de-cierre-mensual)

<!-- anchor: user.money.reminders.rules -->
### Reglas de recordatorio

**Público:** Propietario · Administrador/a de facturación

Decide cuándo y con qué frecuencia se reclama una factura vencida.

<p><img src="images/user-money-reminders-rules.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. En [Facturación](https://fdittgen-png.github.io/deskilo/#/invoices), pulse **Más** y **Reglas de recordatorio**.
2. Defina **Número de niveles de recordatorio**, **Días para pagar antes del primer recordatorio** y **Días entre recordatorios**.
3. Pulse **Guardar**.

**Conviene saber**

- Los recordatorios imprimen las menciones de pago que usted ha configurado.
- Un recordatorio queda registrado en la factura y aparece con la etiqueta **Recordado**.

**Véase también:** [Recordatorios automáticos](#recordatorios-automáticos) · [Condiciones de pago](#condiciones-de-pago)

<!-- anchor: user.money.reminders.automatic -->
### Recordatorios automáticos

**Público:** Propietario · Administrador/a de facturación

Quiere que los recordatorios salgan solos.

<p><img src="images/user-money-reminders-automatic.es.b8fa17aa9.jpg" width="280"></p>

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

**Véase también:** [Reglas de recordatorio](#reglas-de-recordatorio)

<!-- anchor: user.invoicing.register -->
### El registro de facturas

**Público:** Propietario · Administrador/a de facturación

Todas las facturas en una sola lista ordenable.

<p><img src="images/user-invoicing-register.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. Abra [Registro de facturas](https://fdittgen-png.github.io/deskilo/#/invoice-register).
2. Elija el **Año** o **Todos los años**.
3. Ordene por **Número**, **Fecha**, **Nombre** o **Importe**; el total está al final.

**Conviene saber**

- Los miembros ven las suyas; quienes emiten facturas ven las del espacio.
- La exportación contable empieza aquí.

**Véase también:** [Exportaciones contables](#exportaciones-contables)

<!-- anchor: user.money.accounting-journals -->
### Sus diarios contables

**Público:** Propietario

El programa de su gestor conoce sus diarios por sus propios códigos, y usted quiere que cada exportación los use.

<!-- image: user-money-accounting-journals -->

**Pasos**

1. Abra [Contabilidad e IVA](https://fdittgen-png.github.io/deskilo/#/money/accounting) y pulse **Diarios contables**.
2. Para **Ventas**, **Banco**, **Compras** y **Operaciones diversas**, introduzca el **Código** y la **Descripción** que usa su gestor.
3. Pulse **Guardar**. **Usar los códigos estándar** vuelve a poner los códigos estándar del país.

**Conviene saber**

- Cada exportación contable de la aplicación los usa: el FEC, el diario genérico, los libros mayores SAF-T y los libros impresos.
- Un código no tiene saltos de línea, tabuladores ni |, y dos diarios nunca comparten código; el formulario indica qué campo corregir.
- Un código cambiado también cambia los números de asiento de un periodo exportado de nuevo.
- Los envíos a Pennylane y Business Central también usan estos códigos; el diario debe existir allí con el mismo código.

**Véase también:** [Exportaciones contables](#exportaciones-contables)

<!-- anchor: user.invoicing.accounting-export -->
### Exportaciones contables

**Público:** Propietario · Administrador/a de facturación

Entrega a su gestor las facturas y los pagos del año.

Los archivos hechos a partir de los libros contienen los días cerrados de la caja. La lista para su asesor (CSV) tiene una línea por cada día cerrado y tipo de IVA y una por cada corrección; una factura pagada en caja figura una sola vez, como factura. Los demás archivos hechos a partir de las facturas no contienen ninguna venta en caja: antes de que elija un archivo, la aplicación dice cuántas faltan y su total. Un día que no ha cerrado todavía no está en los libros ni en la lista, y la carpeta para su asesor lo dice. Si usted solo vende en caja, también obtiene sus archivos: son del año más reciente con una factura o una venta en caja.

<p><img src="images/user-invoicing-accounting-export.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. Abra [Registro de facturas](https://fdittgen-png.github.io/deskilo/#/invoice-register) y pulse **Exportación contable**.
2. En **Exportación contable**, elija un formato, como **FEC (Francia, exigido en una inspección)**, **SAF-T (XML, internacional)**, **CSV contable**, **Pista de auditoría** o **Archivo del ejercicio (zip)**. La lista depende de su país; algunos países añaden el suyo, como **DATEV (Buchungsstapel)**.
3. En **Antes de guardar**, lea la comprobación y pulse **Guardar archivo e informe**. Si lleva libros en DesKilo, el CSV contable muestra primero [si el año cuadra](#cuadra-el-periodo).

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

**Véase también:** [Cuenta de IVA](#cuenta-de-iva) · [El registro de facturas](#el-registro-de-facturas)

<!-- anchor: user.money.accounting.period-check -->
### ¿Cuadra el periodo?

**Público:** Propietario · Administrador/a de facturación

Antes de que las cifras lleguen a su gestor, ve si un periodo cuadra: lo que los clientes debían al principio, lo que cambió y lo que deben al final.

Lo que usted vende en caja todavía no se comprueba aquí. Junto al resultado, también cuando todo cuadra, usted lee cuántas ventas faltan y su total; el informe del día tiene las cifras para los libros.

**Pasos**

1. Abra [Contabilidad e IVA](https://fdittgen-png.github.io/deskilo/#/money/accounting) y vaya a **¿Cuadra el periodo?**.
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
- La comprobación solo muestra. No corrige nada ni crea asientos.
- Con varias sedes, los asientos y las exportaciones se refieren solo a la sede elegida. Las demás partes se refieren a todo el negocio.

**Véase también:** [Exportaciones contables](#exportaciones-contables) · [Transferencias](#transferencias-el-vínculo-digital-con-su-sistema-contable)

<!-- anchor: user.invoicing.transfers -->
### Transferencias: el vínculo digital con su sistema contable

**Público:** Propietario · Administrador/a de facturación

Lleva sus registros de IVA en otro sistema contable y debe mostrar cómo llegaron allí las cifras, por ejemplo para el Making Tax Digital británico.

**Pasos**

1. Abra [Contabilidad e IVA](https://fdittgen-png.github.io/deskilo/#/money/accounting) y toque **Sistemas contables**.
2. Lea **Transferencias**: cada archivo entregado y cada documento enviado a una conexión en el periodo, cada uno con el SHA-256 de lo transmitido.
3. Entregue el **CSV contable** a su asesor. Su `report.json` cita la lista de Transferencias del año.

**Conviene saber**

- Un vínculo digital es un archivo o un envío por conexión registrado en **Transferencias**. Teclear cifras a mano en el otro sistema no es un vínculo digital.
- El SHA-256 prueba que el archivo que recibió el otro sistema es el que entregó DesKilo.
- Una lista vacía dice «No se entregó ni envió nada en este periodo.»

**Véase también:** [Exportaciones contables](#exportaciones-contables) · [Dónde se conservan los registros](#dónde-se-conservan-los-registros)

<!-- anchor: user.invoicing.accounting-maps -->
### Asignar sus registros al sistema contable

**Público:** Propietario · Administrador/a de facturación

Entrega documentos a Pennylane o a Business Central, y el otro sistema necesita saber qué cuenta, qué código de impuesto y qué cliente suyos representan cada uno de sus registros.

**Pasos**

1. Abra [Contabilidad e IVA](https://fdittgen-png.github.io/deskilo/#/money/accounting), toque **Sistemas contables** y luego las correspondencias de la conexión.
2. Toque **Añadir una correspondencia** y elija **Lo que se hace corresponder**: una cuenta, un código de impuesto, un cliente o un artículo.
3. Elija el registro de su propia contabilidad: la **Función en la contabilidad** de su plan de cuentas, el **Tipo de IVA** o el **Miembro, sede o proveedor**.
4. Indique el **Código en el sistema** (o su identificador) que usa el otro sistema y guarde.

**Conviene saber**

- Nunca escribe una clave. La aplicación la deduce del registro elegido: un registro renombrado conserva su asignación.
- Un tipo de IVA conserva su asignación cuando cambia su porcentaje; un documento se entrega con el código del tipo vigente en su fecha.
- Una función solo se ofrece si su plan de cuentas tiene una cuenta detrás.
- Una asignación cuyo registro se desactivó, se eliminó o nunca se encontró aparece con **Dado de baja — vuelva a asignarlo**, **Ya no existe — vuelva a asignarlo** o **Sin vincular a un registro — elija uno**. Se sigue leyendo al entregar documentos; ábrala y elija un registro para asignarla de nuevo.

**Véase también:** [Transferencias: el vínculo digital con su sistema contable](#transferencias-el-vínculo-digital-con-su-sistema-contable)

<!-- anchor: user.invoicing.chart-of-accounts -->
### La contabilidad

**Público:** Propietario · Administrador/a de facturación

Usted lleva las cuentas en DesKilo, o las lleva su asesor, y quiere los archivos del año con todos los documentos.

**Pasos**

1. Abra [Contabilidad](https://fdittgen-png.github.io/deskilo/#/money/accounting/chart) en **Caja y contabilidad**, o desde su tarjeta de la página **Datos maestros**. La página muestra cuatro pasos con su estado y se abre en el primero pendiente. Con varias sedes, elija la sede en la barra.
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

1. Abra [Contabilidad](https://fdittgen-png.github.io/deskilo/#/money/accounting/chart) y elija **Comisiones de los proveedores de pago**. Un proveedor sin elección muestra **Pendiente**.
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

**Véase también:** [¿Cuadra el periodo?](#cuadra-el-periodo) · [La contabilidad](#la-contabilidad)

<!-- anchor: user.invoicing.records-location -->
### Dónde se conservan los registros

**Público:** Propietario · Administrador/a de facturación · Operador/a

Algunos países dicen dónde guarda una empresa sus libros, y quiere saber qué indica la app sobre los suyos.

**Pasos**

1. Abra [Contabilidad](https://fdittgen-png.github.io/deskilo/#/money/accounting/chart) y elija **Quién lleva las cuentas**.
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
- **La declaración de IVA y la declaración francesa de ventas contienen las ventas de la caja**, también las de un día que nadie cerró. La francesa las da por día, por bienes o servicios y por tipo, con el número de recibos, y el dinero cobrado por servicios. Un recibo para una empresa detiene la declaración y se nombra: anule la venta en caja y haga una factura por ella. La declaración del impuesto sobre ventas de Estados Unidos no contiene nada de la caja y lo dice.

**Véase también:** [Transferencias: el vínculo digital con su sistema contable](#transferencias-el-vínculo-digital-con-su-sistema-contable)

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

**Véase también:** [Exportaciones contables](#exportaciones-contables)

<!-- anchor: user.invoicing.bi -->
### Análisis de negocio

**Público:** Propietario · Administrador/a de facturación

Observa cómo rinde el espacio.

**Pasos**

1. Abra [Análisis de negocio](https://fdittgen-png.github.io/deskilo/#/bi), o **Informes** en el menú.
2. Elija la **Duración del periodo** (**Semana**, **Mes**, **Trimestre**, **Año**), una comparación y, cuando se ofrezca, una agrupación.
3. Lea los análisis por área, como **Finanzas** (**Facturado**, **Cobrado**) y **Espacios y capacidad**.
4. Guarde una vista en **Vistas**, o pulse **Exportar a PDF**.

<p><img src="images/user-invoicing-bi--week.es.b7eabd466.jpg" width="280"></p>

**Análisis mostrados** elige qué análisis muestra la página y en qué orden: marque los que quiera y arrastre el asa de una fila para moverla (las flechas junto a ella hacen lo mismo con el teclado). Su elección se recuerda para usted en este espacio, en cualquier dispositivo, y se abre de nuevo la próxima vez; una dirección que nombra análisis, o una vista que abra, prevalece en esa visita. **Volver al estándar** la borra.

**Conviene saber**

- Solo ve los análisis que tiene permiso para leer.
- Cobrado son los pagos conciliados con facturas. No es un beneficio: en la cifra no entra ningún coste.
- Lo que usted vendió en caja está en una línea propia bajo **Facturado**, con las correcciones descontadas, y lo que la caja cobró, bajo **Cobrado**. Ninguno de los dos se suma a la cifra. Una factura pagada en caja está en **Cobrado** y no en la línea.
- El periodo actual es parcial; sus cifras todavía cambian.
- Debajo de una cifra hay como máximo una línea: la que cambia su significado, por ejemplo que el periodo no ha terminado o que algo no se cuenta.
- **Cómo se cuenta**, al final de la página, abre todo lo demás: primero, una sola vez, lo que las cifras tienen en común, y después las notas propias de cada cifra bajo su nombre. El PDF imprime las notas junto a cada cifra.

**Véase también:** [La pantalla de Facturación](#la-pantalla-de-facturación)

<!-- anchor: user.invoicing.bi-classes -->
### Las clases en el análisis

**Público:** Propietario · Administrador/a de facturación

Quiere saber si sus clases estaban llenas, qué ingresaron y cuánto tiempo dio clase cada profesor.

**Pasos**

1. Abra [Análisis de negocio](https://fdittgen-png.github.io/deskilo/#/bi) y elija el periodo. **Semana** va de lunes a domingo.
2. En el área de espacio y capacidad, lea **Ocupación de las clases**, **Asistencia**, **No vinieron**, **Cancelaciones tardías** y **Aún en espera al empezar**.
3. En el área de finanzas, lea **Facturado por las clases**, **Cobrado por las clases** y **Valor de las clases**.
4. Toque una cifra, o **Mostrar las filas de detrás**, para ver las clases, documentos, pagos o plazas que la forman. Una fila con flecha abre su clase. Si acordó honorarios con profesores autónomos, **Honorarios de la clase** figura junto al valor de una clase; no se le restan.
5. Elija **Profesor** en **Agrupar por** para comparar profesores.
6. En **Ocupación de las clases**, toque **Horas impartidas por profesor** para ver las horas de cada profesor en el periodo.

<p><img src="images/user-invoicing-bi-classes--rows.es.b7eabd466.jpg" width="280"></p>

**Conviene saber**

- **Valor de las clases** es lo que habían costado las plazas usadas. No es un segundo ingreso, y no se le resta ningún coste.
- Un profesor que cobra un porcentaje ve lo que valía la clase.
- Las cifras de pocos clientes no se muestran una por una.
- Las horas van del principio al final de cada clase dada. Una clase con dos profesores cuenta entera para ambos; las citas no se cuentan. Los nombres van en orden alfabético.
- Los importes requieren el derecho de ver las finanzas; los profesores y sus horas, el de ver datos personales.
- Un archivo contiene las cifras del periodo con sus notas: **Exportar a PDF** para la página, y un informe guardado también como **CSV (datos)** o **Libro (XLSX)**. Las filas de detrás de una cifra y las horas por profesor se leen en la página y no están en ningún archivo. Una semana no se puede exportar.

**Véase también:** [Análisis de negocio](#análisis-de-negocio)

<!-- anchor: user.invoicing.bi-costs -->
### Costes, vencimientos y costes compartidos en el análisis

**Público:** Propietario · Administrador/a de facturación

Quiere el lado de compras del análisis: lo que el espacio gastó, todavía debe y todavía espera pagar, y cómo los costes compartidos recaen en cada recurso.

**Pasos**

1. Abra [Análisis de negocio](https://fdittgen-png.github.io/deskilo/#/bi) y elija los meses.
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

**Véase también:** [Análisis de negocio](#análisis-de-negocio) · [El registro de equipos](#el-registro-de-equipos)

<!-- anchor: user.advanced.overview -->
## Avanzado

**Público:** Propietario · Operador/a

Lo que rodea al trabajo diario: la cara de pruebas de un espacio y la real, los asistentes, el grabador de tareas y sus visitas guiadas, la demo, las aplicaciones de cada dispositivo y qué hacer cuando algo no funciona.

En este capítulo:
- [Un espacio tiene dos caras](#un-espacio-tiene-dos-caras) · [Entre en una cara](#entre-en-la-cara-real-o-en-la-de-pruebas) · [Un espacio de prueba](#para-qué-sirve-un-espacio-de-prueba) · [Quién puede desplegar](#quién-puede-desplegar-y-entrar-en-la-cara-real) · [Despliegue entre las caras](#despliegue-entre-las-dos-caras) · [Situación del espacio y archivo del ejercicio](#situación-del-espacio-y-archivo-del-ejercicio)
- [Su propio servidor](#gestione-su-propio-servidor) · [Cuando una instalación exige una aplicación más reciente](#cuando-una-instalación-exige-una-aplicación-más-reciente) · [Publicar una nueva versión](#publicar-una-nueva-versión-primero-el-servidor)
- [Asistentes](#asistentes-qué-son) · [Conecte un asistente](#conecte-un-asistente) · [Aprobaciones](#aprobaciones-y-confirmaciones-de-los-asistentes) · [Qué pueden hacer los asistentes](#qué-pueden-hacer-los-asistentes-en-un-espacio) · [Informes de error](#informes-de-error)
- [El grabador de tareas](#el-grabador-de-tareas-y-las-visitas-guiadas) · [Grabe una tarea](#grabe-una-tarea) · [Revise una grabación](#revise-edite-y-exporte-una-grabación) · [Cree una guía](#cree-una-guía-a-partir-de-una-grabación) · [Siga una guía](#siga-una-guía) · [El menú circular](#el-menú-circular) · [Edite una guía](#edite-o-repare-una-guía) · [Privacidad de las grabaciones](#qué-conserva-una-grabación)
- [El espacio de demostración](#el-espacio-de-demostración) · [Modo grabación](#modo-grabación)
- [Plataformas](#deskilo-en-sus-dispositivos) · [Detalles de soporte](#detalles-de-soporte) · [Cuando algo no funciona](#cuando-algo-no-funciona)
- [Las palabras de la aplicación](#las-palabras-de-la-aplicación) · [Accesibilidad y teclado](#accesibilidad-y-teclado) · [Más ayuda](#dónde-obtener-más-ayuda)

<!-- anchor: user.advanced.environments -->
### Un espacio tiene dos caras

**Público:** Propietario

Quiere un lugar donde probar cosas sin tocar las reservas y facturas reales. Un espacio puede venir en pareja: una cara de pruebas y una cara real, con el mismo nombre.

<p><img src="images/user-advanced-environments.es.bee5c9eb1.jpg" width="280"></p>

**Pasos**

1. Al crear un espacio, deje marcada la opción **Crear la pareja prueba y real**. Ambas caras son suyas desde el primer segundo.
2. ¿Ya tiene un espacio suelto? Abra [Ajustes](https://fdittgen-png.github.io/deskilo/#/settings), vaya a **Gobernanza** y pulse **Crear su gemelo**. La configuración se copia una sola vez.
3. A partir de ahí, las dos caras son independientes. Solo un despliegue traslada algo de una a otra.

**Conviene saber**

- La cara de prueba se llama **Prueba — para ensayar**. La cara real es **Real — las facturas se deben**.
- Todo documento impreso en la cara de prueba lleva una marca de agua, para que no pueda confundirse con uno real.
- **Crear su gemelo** solo aparece cuando la función **Pares de entornos** está activada, y solo para el propietario. El despliegue entre los lados corresponde a quienes tienen los permisos de despliegue.
- Los miembros, las reservas, las facturas y los pagos nunca se copian entre las caras.

**Véase también:** [Entre en una cara](#entre-en-la-cara-real-o-en-la-de-pruebas) · [Un espacio de prueba](#para-qué-sirve-un-espacio-de-prueba)

<!-- anchor: user.advanced.enter-environment -->
### Entre en la cara real o en la de pruebas

**Público:** Todos

Quiere abrir un espacio por la cara que necesita. Su cuenta ve las dos caras de una pareja, cada una con su propio botón.

**Pasos**

1. Abra [Mis lugares](https://fdittgen-png.github.io/deskilo/#/me/spaces) y busque el negocio.
2. Pulse **Abrir** para la cara real, o **Abrir el negocio de prueba** para la cara donde practicar.
3. O abra [Perfiles](https://fdittgen-png.github.io/deskilo/#/profiles): la pareja es una sola tarjeta. Púlsela y después **Elegir un entorno** entre **Prueba** y **Real**.

**Conviene saber**

- Una cara a la que no puede entrar aparece atenuada y no hace nada.
- Quien es miembro de la cara real lo es siempre también de la cara de pruebas.
- Las reservas y las facturas de la cara de pruebas son para practicar. **Yo** señala cada negocio con datos de prueba y nunca suma sus facturas a lo que usted debe.

**Véase también:** [Quién puede desplegar](#quién-puede-desplegar-y-entrar-en-la-cara-real)

<!-- anchor: user.advanced.test-space -->
### Para qué sirve un espacio de prueba

**Público:** Propietario

Está a punto de cambiar precios, reglas o el plano y quiere ver antes el efecto. Hágalo en el espacio de prueba.

**Pasos**

1. Entre en la cara de pruebas con **Abrir el negocio de prueba**, en [Mis lugares](https://fdittgen-png.github.io/deskilo/#/me/spaces).
2. Configure, importe un archivo de espacio, invite a un colega, emita una factura de ensayo, mueva puestos, imprima.
3. Cuando esté bien, [despliéguelo en la cara real](#despliegue-entre-las-dos-caras).

**Conviene saber**

- El interruptor **Tipo de espacio** en [Ajustes](https://fdittgen-png.github.io/deskilo/#/settings) (bajo **Gobernanza**) indica de qué clase es un espacio. Solo lo ven los propietarios.
- Declarar real un espacio plantea **¿Declarar real este espacio?**: el banner desaparece y los documentos pierden su marca de agua. Las facturas ya emitidas conservan la marca de agua que tenían.
- Declárelo real solo cuando las facturas que salen del espacio se deban realmente.
- **Decidir como segunda persona (lado de prueba)**: en un lado de prueba que nunca fue real, su propietario toma las decisiones que esperan a una segunda persona: una solicitud, una factura de proveedor, un pago, un crédito, un abono. La página dice quién decidiría en el lado real, y el historial indica que se decidió en solitario en el lado de prueba. Un espacio que fue real sigue pidiendo a su segunda persona, también después de pasarlo a prueba.
- Una factura, un recordatorio o un pedido que usted envía por correo desde el lado de prueba le llega a usted, nunca al cliente ni al proveedor. Su asunto empieza por [Test], y la página lo dice antes de enviar. Una notificación del lado de prueba dice al principio que es una prueba.
- Bajo el interruptor **Tipo de espacio**, el lado de prueba de un par dice qué contiene. **Mostrar aquí nombres inventados** sustituye en la pantalla los nombres, las direcciones y las fotos por otros inventados, solo en este lado; nada de lo guardado cambia.
- Al invitar a alguien, puede elegir si también accede al espacio real: **Dar también acceso al espacio real**. En ambos casos se une al espacio de prueba.

**Véase también:** [Un espacio tiene dos caras](#un-espacio-tiene-dos-caras)

<!-- anchor: user.advanced.deploy-permissions -->
### Quién puede desplegar y entrar en la cara real

**Público:** Propietario · Copropietario

Usted decide quién puede tocar la cara real. Tres permisos de la matriz de roles lo controlan.

**Pasos**

1. Abra [Roles](https://fdittgen-png.github.io/deskilo/#/roles).
2. Busque **Entrar en el espacio real**, **Desplegar en el lado de prueba** y **Desplegar en el lado real**.
3. Active cada uno para los roles que lo necesiten.

**Conviene saber**

- Los propietarios y copropietarios tienen los tres. Los administradores tienen **Desplegar en el lado de prueba** y **Entrar en el espacio real**. Los miembros no tienen ninguno hasta que usted se lo conceda.
- Quien puede desplegar en la cara real puede desplegar siempre en la de prueba.
- Un rol solo entra en la cara real mientras tenga **Entrar en el espacio real**: en caso contrario se rechaza una invitación o una incorporación a la cara real, y la aplicación dice por qué.

**Véase también:** [La matriz de roles](#la-matriz-de-roles) · [Despliegue entre las caras](#despliegue-entre-las-dos-caras)

<!-- anchor: user.advanced.deploy -->
### Despliegue entre las dos caras

**Público:** Propietario · Copropietario · Administrador/a

Ha dejado lista la configuración en una cara y quiere que la otra la tenga.

**Pasos**

1. Colóquese en la cara en la que quiere escribir y abra [Ajustes](https://fdittgen-png.github.io/deskilo/#/settings) → **Gobernanza** → [Despliegue](https://fdittgen-png.github.io/deskilo/#/deployment).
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

**Véase también:** [Quién puede desplegar](#quién-puede-desplegar-y-entrar-en-la-cara-real)

<!-- anchor: user.advanced.status-archive -->
### Situación del espacio y archivo del ejercicio

**Público:** Propietario · Administrador/a · Administrador/a de facturación

Quiere ver de un vistazo lo que el espacio ha facturado y cobrado, y un archivo completo del año para sus registros.

**Pasos**

1. Abra [Situación del espacio](https://fdittgen-png.github.io/deskilo/#/money/status). Elija los meses en **Desde** y **Hasta**.
2. Lea **Facturado**, **Abonos**, **Pagos conciliados**, **Pagos recibidos**, **Gastos reembolsados**, **Gastos repartidos** y **Créditos concedidos**; **Neto** lo resume. Pulse la impresora para **Imprimir la situación**.
3. Para el archivo anual, elija **Archivo del ejercicio (zip)** en las exportaciones de facturas.

**Conviene saber**

- **Neto** no es un beneficio ni un saldo bancario. Los pagos conciliados y los recibidos se solapan, así que no los sume.
- La situación aparece cuando la función **Situación del espacio** está activada.
- Un espacio de prueba produce archivos marcados DEV: no son la contabilidad real.

**Véase también:** [Informe del espacio](#informe-del-espacio)

<!-- anchor: user.advanced.own-server -->
### Gestione su propio servidor

**Público:** Operador/a · Propietario

Quiere los datos de su comunidad en un servidor que usted controle, o pertenece a una organización que gestiona uno.

**Pasos**

1. Lea cómo se configura un servidor en [Cómo gestionar el suyo](#cómo-usar-el-suyo-propio).
2. En cada dispositivo, apunte la aplicación hacia él: [Su propio servidor](#su-propio-servidor).
3. Compruebe en [Privacidad y cuenta](https://fdittgen-png.github.io/deskilo/#/me/account) → **Servidores conectados**: enumera los servidores que usa esta cuenta.

**Conviene saber**

- La aplicación apunta a un solo servidor para iniciar sesión; **Este dispositivo usa** indica cuál. Los demás servidores a los que pertenece aparecen en **Servidores conectados**.
- Una invitación solo se comprueba en su propio servidor, así que únase a un espacio mientras la aplicación apunte al servidor que la emitió.
- Un operador puede activar los asistentes para toda la instalación; véase [Aprobaciones](#aprobaciones-y-confirmaciones-de-los-asistentes).

**Véase también:** [Su propio servidor](#su-propio-servidor)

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

**Véase también:** [Gestione su propio servidor](#gestione-su-propio-servidor) · [Plataformas](#deskilo-en-sus-dispositivos)

<!-- anchor: user.advanced.releases -->
### Publicar una nueva versión: primero el servidor

**Público:** Operador/a

Usted gestiona una instalación y llega una nueva versión de la aplicación. El servidor siempre se actualiza antes que la aplicación, y una aplicación antigua nunca queda fuera sin aviso.

**Pasos**

1. Actualice primero el servidor: aplique sus nuevas migraciones y después sus funciones. Para los miembros no cambia nada: una aplicación ya instalada sigue funcionando, porque el servidor solo añade.
2. Publique la aplicación. Antes de cualquier subida, el tren de publicación lee la instalación a la que entrega y se detiene, nombrando las migraciones que faltan, cuando la instalación va por detrás, rechaza la nueva aplicación o no se puede leer. Una vez publicada la aplicación, la versión del servidor indica en ella *Actualizado*, y una aplicación antigua indica *El servidor es más reciente que esta app: actualice la app cuando pueda*.
3. Registre el día en que la nueva aplicación está disponible en cada canal: [Perfiles](https://fdittgen-png.github.io/deskilo/#/profiles) → **Todos los espacios (operador de la plataforma)** → **Disponibilidad de las aplicaciones** → **Añadir un justificante**, un justificante por canal, con su prueba. Los canales que cuentan son los prometidos en **Ajustes de la plataforma (valores por defecto)** → **Técnico**.
4. Lea la elevación más temprana en **Disponibilidad de las aplicaciones**: el día en que la aplicación quedó disponible en el último canal prometido, más el **Plazo de soporte de las aplicaciones antiguas**. Mientras un canal prometido no tenga justificante, el número indica *Aún no toca* con los canales que faltan.
5. A partir de ese día, eleve la aplicación más antigua que acepta la instalación, en una migración propia que llame primero a `public.app_floor_raise_check(<número>)`. Antes de ese día, o mientras un canal prometido no tenga justificante, la migración se rechaza (DKY01) y no se aplica nada de ella. Una aplicación por debajo del nuevo mínimo muestra **Esta aplicación necesita una actualización** con cómo actualizarla en su plataforma; no se pierde nada de lo que el miembro introdujo.

**Conviene saber**

- Una aplicación más reciente que su servidor indica *Necesita una actualización: esta app necesita el esquema …*. Es el caso que evita el orden «primero el servidor».
- Para deshacer una elevación, vuelva a bajar la aplicación más antigua aceptada, o quite el límite, en una nueva migración: una aplicación bloqueada vuelve a funcionar en su próximo inicio o al volver al primer plano.
- El tren de publicación solo lee la instalación: no aplica ninguna migración ni cambia quién puede publicar.
- Nunca eleve la aplicación más antigua aceptada en la migración que necesita la nueva aplicación: los probadores de esa instalación quedarían bloqueados en cuanto se aplique.

**Véase también:** [Gestione su propio servidor](#gestione-su-propio-servidor) · [Disponibilidad de las aplicaciones](#disponibilidad-de-las-aplicaciones)

<!-- anchor: user.advanced.app-availability -->
### Disponibilidad de las aplicaciones

**Público:** Operador/a

Usted gestiona la instalación y registra desde cuándo cada aplicación está disponible en cada canal en el que la promete. El día en que se puede elevar la aplicación más antigua aceptada se cuenta desde estos justificantes.

<!-- image: user-advanced-app-availability -->

**Pasos**

1. Abra [Perfiles](https://fdittgen-png.github.io/deskilo/#/profiles) → **Todos los espacios (operador de la plataforma)** → **Disponibilidad de las aplicaciones**. Arriba figuran los canales prometidos y el plazo de soporte.
2. Cuando una aplicación esté disponible en un canal, toque **Añadir un justificante** e introduzca su **Número de compatibilidad**, el **Canal**, **Disponible desde** (hoy como muy tarde, contado en UTC) y la **Prueba**: una ficha de tienda, una página de versión o un commit servido.
3. Bajo cada número de compatibilidad, del más reciente al más antiguo, lea sus justificantes y, o bien *Elevación del mínimo como pronto* con su fecha, o bien *Aún no toca* con los canales prometidos que no tienen justificante de ese número ni de uno más reciente.
4. Para rectificar un justificante, toque **Corregir** en él: el mismo formulario, con su número y su canal, registra un justificante nuevo que nombra el que corrige.

**Conviene saber**

- Solo el propietario de la plataforma lee y registra los justificantes.
- La elevación más temprana es el día en que una aplicación de ese número o de uno más reciente quedó disponible en el último canal prometido, más el plazo de soporte.
- Un justificante nunca se modifica ni se elimina. De los justificantes de un mismo número y canal cuenta el día más tardío, así que una corrección nunca adelanta la elevación.
- Los canales prometidos son los ajustes de **Técnico** en **Ajustes de la plataforma (valores por defecto)**. Sin ninguno prometido, no se calcula ningún día y una migración que eleva el mínimo siempre se rechaza.

**Véase también:** [Publicar una nueva versión: primero el servidor](#publicar-una-nueva-versión-primero-el-servidor)

<!-- anchor: user.advanced.assistants -->
### Asistentes: qué son

**Público:** Todos

Un asistente de IA como Claude o ChatGPT puede consultar y reservar cosas por usted en DesKilo. Actúa como usted, solo en los espacios y para las acciones que usted apruebe.

<p><img src="images/user-advanced-assistants-policy.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. Abra [Asistentes](https://fdittgen-png.github.io/deskilo/#/assistants). **Su situación aquí** enumera lo que aún le falta: **Inicio de sesión con Google**, **Identidad para asistentes**, **Aprobación de la base de datos**, **Oferta del espacio de trabajo**, **Su rol**, **Su consentimiento**, **Servidor**.
2. Recorra la lista de arriba abajo; cada línea indica quién da el siguiente paso.

**Conviene saber**

- Participan varias personas: usted, el propietario o un administrador del espacio, un administrador de la base de datos y el operador de la instalación. Ninguna persona sola puede abrirlo todo.
- Activar los asistentes no concede nada a nadie por sí solo.
- Bajo **Asistentes conectados** ve lo que está conectado y puede **Desconectar** cada uno. **Su uso de asistentes hoy** cuenta **Solicitudes**, **Rechazadas**, **Aplicadas** y **Pendiente de validación**.

**Véase también:** [Conecte un asistente](#conecte-un-asistente)

<!-- anchor: user.advanced.assistants-connect -->
### Conecte un asistente

**Público:** Miembro · Administrador/a · Propietario

Quiere que su asistente trabaje con sus propias reservas y su cuenta.

**Pasos**

1. Abra [Conectar un asistente](https://fdittgen-png.github.io/deskilo/#/assistants/connect). Bajo **Antes de conectar**, cada línea debería decir **Hecho**.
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

**Véase también:** [Aprobaciones](#aprobaciones-y-confirmaciones-de-los-asistentes)

<!-- anchor: user.advanced.assistants-approve -->
### Aprobaciones y confirmaciones de los asistentes

**Público:** Propietario · Operador/a

Los asistentes se aprueban por capas, para que una persona no pueda activar uno por sí sola.

**Pasos**

1. El propietario del espacio (o quien gestione las integraciones) abre [Configuración de asistentes](https://fdittgen-png.github.io/deskilo/#/settings/assistant-setup) y la recorre: **Activar asistentes en este espacio de trabajo**, **Elegir qué pueden hacer los asistentes**.
2. Cada miembro lo pide una vez: **Solicitar aprobación**. Un administrador de la base de datos decide en [Aprobaciones de asistentes](https://fdittgen-png.github.io/deskilo/#/database/assistant-approvals) con **Aprobar** o **Rechazar**.
3. El operador de la instalación abre [Instalación: asistentes](https://fdittgen-png.github.io/deskilo/#/installation/assistants) y pulsa **Activar para todos los espacios**. La página enumera también los **Administradores de la base** y los **Clientes de asistente**, cada uno **Aprobado**, **Bloqueado** o **Pendiente de aprobación**.
4. Cuando un asistente envía una solicitud de gran impacto, se le pregunta: **Confirmar una solicitud del asistente**. **Confirmar** le permite enviar esa solicitud exacta una vez; **Rechazar** no hace nada.

**Conviene saber**

- Las aprobaciones y los cambios de la instalación requieren su segundo factor.
- La aprobación caduca; la pantalla le indica los días que quedan y usted vuelve a pedirla.
- Una solicitud confirmada sigue estando sujeta a las reglas de validación del espacio.
- Si no hay otro administrador de la base de datos, el operador aprueba el acceso, con un motivo, durante un máximo de 30 días.
- En **Dirección del visitante**, el operador indica qué cabecera de la petición da la dirección de un visitante de la búsqueda de disponibilidad: **Detrás de Cloudflare**, **Proxy propio** o **Ninguna**. El límite por visitante solo lee esa cabecera; con **Ninguna**, solo se aplica el tope de cada negocio.

**Véase también:** [Qué pueden hacer los asistentes](#qué-pueden-hacer-los-asistentes-en-un-espacio)

<!-- anchor: user.advanced.assistants-policy -->
### Qué pueden hacer los asistentes en un espacio

**Público:** Propietario · Administrador/a

Usted decide qué servicios ofrece un espacio a los asistentes.

**Pasos**

1. Abra [Acceso de asistentes](https://fdittgen-png.github.io/deskilo/#/settings/assistants).
2. Active **Ofrecer servicios de asistente**.
3. Bajo **Registros sobre los que puede actuar un asistente**, elija **Solo registros propios** o **Todo el espacio**.
4. Marque las operaciones, por grupos: **Reservas y cuenta propias**, **Solicitudes financieras**, **Solicitudes de membresía**, **Validaciones**, **Clases, citas y clientes**.
5. Pulse **Guardar**.

**Conviene saber**

- Las operaciones se leen como «Ver plazas libres», «Reservar una plaza por usted», «Registrar su entrada» o «Cancelar sus reservas que aún no han empezado».
- Los asistentes reciben respuestas minimizadas. **Detalles opcionales** permite autorizar más; cada persona sigue eligiendo por sí misma.
- Los asistentes ya conectados solo reciben servicios nuevos cuando cada persona vuelve a aprobar.
- Active primero la función **Interfaz MCP** en [Funciones](https://fdittgen-png.github.io/deskilo/#/features). Viene desactivada por defecto.
- Es para quienes tienen el permiso de integraciones; los propietarios siempre lo tienen.

**Véase también:** [Un interruptor de función](#un-interruptor-de-función)

<!-- anchor: user.advanced.error-reports -->
### Informes de error

**Público:** Operador/a

Usted opera la instalación y quiere ver qué falló en las apps conectadas a ella.

<!-- image: user-advanced-error-reports -->

**Pasos**

1. Abra [Instalación: asistentes](https://fdittgen-png.github.io/deskilo/#/installation/assistants).
2. Toque **Informes de error**. Los más recientes van primero.
3. Toque un informe para leer su pila, ocultada por la app. **Informes anteriores** lee los siguientes.

**Conviene saber**

- Un informe lleva como título el nombre que el programa da a la parte que falló; una app anterior no envía ninguno y entonces aparece allí el tipo de error. Debajo están el tipo de error y el lugar de la app, la versión de la app, la plataforma, la hora y su código. Nunca lleva lo que una persona escribió, una dirección de correo, el nombre de una persona ni una clave.
- Solo el operador de la instalación los lee; las empresas de la instalación nunca los ven.
- En los ajustes, **Informes de error por persona y hora**, **Tamaño máximo de un informe de error** y **Conservar los informes de error durante** fijan cuántos llegan, su tamaño y cuánto tiempo. Cada persona puede desactivar los informes en su dispositivo.

**Véase también:** [Enviar informes de error](#enviar-informes-de-error)

<!-- anchor: user.advanced.diagnostics -->
### Diagnóstico

**Público:** Operador/a

Usted gestiona la instalación y quiere ver, en un solo lugar, qué falló en las apps y en qué se va el tiempo de cada formulario.

**Pasos**

1. Abra **Lugares**. Como operador de la instalación verá **Diagnóstico** junto a **Crear un negocio**.
2. **Errores** lista los informes de error, primero los más recientes, como en Informes de error.
3. **Rendimiento** lista los formularios abiertos en el periodo elegido (el último día, la última semana o las dos últimas), primero los más lentos: cuántas veces se abrió cada uno, cuánto tardó normalmente en mostrarse y cuánto tardaron las aperturas lentas.
4. Toque un formulario para ver en qué se fue su tiempo: los datos que cargó, las llamadas al servidor, las tareas como un PDF y los fotogramas lentos, cada uno con su total, su caso lento y el más largo, y luego las esperas más largas del formulario.
5. **Empresas** muestra lo lleno que está el servidor: cuántas empresas tiene y cuántas admite, el tamaño de la base de datos, las personas con una cuenta y las tablas más grandes. **Cambiar el límite** fija el número y, con **Admitir nuevas empresas**, cierra o abre el servidor. Le pide su segundo factor. Debajo, **Otros servidores con los que trabaja este servidor** nombra los servidores cuyas empresas pueden conectarse con las de aquí: **Añadir servidor** y **Quitar servidor** cambian la lista.
6. **Tareas** muestra lo que el servidor hace por sí mismo, cuándo se ejecutó cada tarea por última vez y qué está atascado: [Las tareas de la instalación](#las-tareas-de-la-instalación).

**Conviene saber**

- Los tiempos solo llegan de las empresas que activaron **Tiempos de los formularios**, y solo de las personas cuyo interruptor de Privacidad permite los informes de error.
- Un tiempo nombra el formulario por su patrón de dirección y lo que esperó por su nombre, nunca un identificador, un valor escrito, una dirección de correo o un nombre; la instalación los limpia de nuevo antes de guardarlos.
- En los ajustes, **Tiempos de formularios por persona y hora**, **Tiempo de formulario más corto conservado**, **Conservar los tiempos de formularios** y **Tiempos de formularios por envío** fijan cuántos llegan y durante cuánto tiempo.
- Un servidor admite 50 empresas mientras usted no cambie el número; una empresa y su copia de prueba cuentan como una. Recibe un aviso al 80 por ciento y cuando el servidor está lleno. Un número menor o un servidor cerrado solo impide nuevas empresas: las que existen siguen funcionando.

**Véase también:** [Informes de error](#informes-de-error)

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

**Véase también:** [Diagnóstico](#diagnóstico) · [Quién hace qué](Guia-de-puesta-en-marcha#quién-hace-qué)

<!-- anchor: user.advanced.recorder -->
### El grabador de tareas y las visitas guiadas

**Público:** Todos

Quiere mostrar a alguien cómo se hace una tarea, o que se lo muestren. Grabe la tarea una vez, conviértala en una guía y sígala paso a paso en la aplicación real.

<p><img src="images/user-advanced-wizard.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. Abra el [Asistente de tareas](https://fdittgen-png.github.io/deskilo/#/task-wizard): en el menú en una pantalla ancha, o bajo **Ayuda** en [Privacidad y cuenta](https://fdittgen-png.github.io/deskilo/#/me/account).
2. **Guías** contiene sus propias guías y las que vienen con la aplicación, como **Reservar un puesto**.
3. **Grabaciones** enumera las tareas que ha grabado, y **Grabar una tarea** inicia una nueva.
4. **Herramientas** abre un archivo de tarea sin necesidad de cuenta.

**Conviene saber**

- Todo permanece en su dispositivo hasta que lo exporte.
- El grabador de tareas es una función (**Grabador de tareas**). Cuando está desactivada, el asistente de tareas no aparece en los menús.
- Debe haber iniciado sesión para grabar o seguir una guía.

**Véase también:** [Grabe una tarea](#grabe-una-tarea) · [Siga una guía](#siga-una-guía)

<!-- anchor: user.advanced.recorder-record -->
### Grabe una tarea

**Público:** Todos

Quiere capturar lo que hace, para que pueda convertirse en un documento o en una guía.

<p><img src="images/user-advanced-record.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. En el [Grabador de tareas](https://fdittgen-png.github.io/deskilo/#/task-recorder), lea **Antes de grabar**.
2. Pulse **Empezar a grabar**.
3. Haga la tarea como de costumbre, en cualquier pantalla del espacio o de [Yo](https://fdittgen-png.github.io/deskilo/#/me).
4. Use la barra que muestra **Grabando** para **Pausar**, **Reanudar**, **Añadir una nota** o **Detener**.

**Conviene saber**

- Una grabación dura hasta 500 pasos o 30 minutos, y se borra del dispositivo a los 30 días. Un archivo que haya exportado queda donde lo guardó. Se borra la próxima vez que se inicia la aplicación, no mientras mira la lista. Una grabación que no se puede leer queda en la lista hasta que la elimine.
- Cada paso nombra la pantalla, la acción y lo que respondió la aplicación, como **Reservado** o **Rechazado**.
- El inicio de sesión, el pago, los mensajes y otras pantallas protegidas dejan solo una marca.
- Si cambia a otra cuenta o espacio, la grabación termina.
- También se graba la página de un presupuesto, un pedido, un artículo o una factura. La grabación dice que había un presupuesto abierto, nunca cuál.

**Véase también:** [Privacidad de las grabaciones](#qué-conserva-una-grabación)

<!-- anchor: user.advanced.recorder-review -->
### Revise, edite y exporte una grabación

**Público:** Todos

Quiere comprobar lo que se capturó antes de compartirlo.

**Pasos**

1. En el [Asistente de tareas](https://fdittgen-png.github.io/deskilo/#/task-wizard), pulse una grabación en **Grabaciones**.
2. Lea los pasos. Pulse **Dejar fuera de la exportación** en cualquier paso que no desee; **Volver a incluir** lo recupera.
3. Mire **Lo que contendrá el archivo**.
4. Elija **Exportar un archivo**, **Exportar un paquete de tarea** o **Exportar como documento de Word**.

**Conviene saber**

- Dejar un paso fuera cambia solo la exportación. La grabación del dispositivo no cambia.
- Para leer un archivo de otra persona, use **Abrir un archivo de tarea** en el [Banco de trabajo de tareas](https://fdittgen-png.github.io/deskilo/#/task-workbench). No se sube nada y no hace falta cuenta.
- Un archivo dañado o creado por una versión más reciente se rechaza con un mensaje claro.
- **Borrar de este dispositivo** elimina la grabación; los archivos exportados no se tocan.

**Véase también:** [Cree una guía](#cree-una-guía-a-partir-de-una-grabación)

<!-- anchor: user.advanced.guide-make -->
### Cree una guía a partir de una grabación

**Público:** Todos

Quiere que otras personas sigan una tarea que usted grabó.

**Pasos**

1. En el [Asistente de tareas](https://fdittgen-png.github.io/deskilo/#/task-wizard), pulse **Crear una guía** junto a una grabación. O elija **Añadir una guía** → **Desde una de mis grabaciones** o **Desde un archivo o paquete de tarea**.
2. Revise el borrador. Cada paso está escrito tal como lo verá el lector.
3. Póngale un nombre en **Nombre de la guía**.
4. Pulse **Añadir a mis guías**.

**Conviene saber**

- La guía se conserva en su dispositivo bajo **Guías**. Una guía se puede editar o eliminar: **Eliminar esta guía** no toca su grabación.
- Una guía admite como máximo 100 pasos. Si la grabación tiene más, la aplicación indica cuántos y usted elige los que incluye en **Elegir los pasos**. La grabación los conserva todos.
- Si algo se rechazó y usted lo repitió, la guía lo pide una sola vez.
- Un paso que reserva espera la respuesta real. No se hace nada por el lector.
- **Guardar la guía** la escribe en un archivo que puede entregar.

**Véase también:** [Edite una guía](#edite-o-repare-una-guía)

<!-- anchor: user.advanced.guide-play -->
### Siga una guía

**Público:** Todos

Quiere que le acompañen en una tarea sobre las pantallas reales.

**Pasos**

1. En el [Asistente de tareas](https://fdittgen-png.github.io/deskilo/#/task-wizard), pulse **Iniciar la guía** junto a una de las guías.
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

**Véase también:** [El menú circular](#el-menú-circular)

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

**Véase también:** [Siga una guía](#siga-una-guía)

<!-- anchor: user.advanced.guide-edit -->
### Edite o repare una guía

**Público:** Todos

Una guía se lee mal, o un paso apunta a la página equivocada. Corríjalo en el borrador.

**Pasos**

1. En el [Asistente de tareas](https://fdittgen-png.github.io/deskilo/#/task-wizard), pulse **Editar** junto a su guía.
2. En un paso, pulse **Escribir el texto** y escriba su propio texto.
3. Bajo **Destino del paso**, elija la página a la que se refiere el paso. Pulse **Abrir y resaltar** para comprobarlo.
4. Con los botones de un paso puede subirlo o bajarlo, añadir una nota debajo, unirlo con el paso siguiente o eliminarlo. En **Si se rechaza**, escriba qué hacer entonces. **Deshacer** revierte el último cambio.
5. Active **El lector puede omitirlo** en un paso opcional.
6. Pulse **Guardar los cambios**.

**Conviene saber**

- Al salir con cambios se pregunta primero. Iniciar la guía o mostrar un paso conserva sus cambios: el [asistente de tareas](https://fdittgen-png.github.io/deskilo/#/task-wizard) los muestra en **Aún sin guardar**. Al cerrar la aplicación se pierden; guárdelos al terminar.
- Un paso marcado como **Una instrucción aún por escribir** necesita sus palabras. **Un paso que el grabador no puede describir** y **Haga este paso usted mismo** los hace el lector.
- Los pasos en pantallas protegidas, como el pago, piden al lector que los haga a solas.
- No puede hacer que una guía espere un resultado que su acción no tiene; esa parte es fija.
- Una guía que nombra pasos que esta versión no conoce se puede leer, pero no seguir.

**Véase también:** [Cree una guía](#cree-una-guía-a-partir-de-una-grabación)

<!-- anchor: user.advanced.recorder-privacy -->
### Qué conserva una grabación

**Público:** Todos

Quiere saber exactamente qué no deja rastro.

**Pasos**

1. Abra el [Grabador de tareas](https://fdittgen-png.github.io/deskilo/#/task-recorder).
2. Lea **Antes de grabar**.
3. Deje desactivado **Capturar valores (para informes de problemas)** salvo que se lo pida un desarrollador.

**Conviene saber**

- Normalmente una grabación nunca conserva lo que escribe, los nombres, los importes, los mensajes, los códigos ni las contraseñas.
- Con **Capturar valores** activado, conserva también lo que escribe y elige, para que un desarrollador pueda reproducir un problema. Las contraseñas, los datos de pago, las direcciones de correo y los números de teléfono siguen sin conservarse nunca. Al exportarla se le pregunta **Esta grabación contiene valores**.
- No se sube nada: usted decide qué exportar.
- Comparta un archivo solo con las personas que deban ver lo que usted introdujo.

**Véase también:** [Grabe una tarea](#grabe-una-tarea)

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

**Véase también:** [Modo grabación](#modo-grabación)

<!-- anchor: user.advanced.filming -->
### Modo grabación

**Público:** Propietario

Debe mostrar su espacio real —en un vídeo, una imagen o una charla— sin mostrar a sus miembros.

**Pasos**

1. Abra [Funciones](https://fdittgen-png.github.io/deskilo/#/features) y busque **Modo grabación**.
2. Actívelo. Un banner dice **Modo grabación — personas inventadas** en cada pantalla.
3. Grabe. Cuando termine, desactívelo de nuevo.

**Conviene saber**

- Cada nombre, correo, teléfono, dirección y fotografía se convierte en una persona inventada, la misma en todas partes. El plano, las reservas y las cifras siguen siendo reales.
- Mientras está activado, los formularios de identidad se niegan a guardar, para que los datos inventados no sobrescriban los reales.
- No puede ocultar lo que alguien haya escrito, como un mensaje o la etiqueta de un puesto. Lea la pantalla antes de grabar.
- Para una imagen que no necesita ser de este espacio, use [la demo](#el-espacio-de-demostración).

**Véase también:** [Un interruptor de función](#un-interruptor-de-función)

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

**Véase también:** [Su credencial](#su-credencial)

<!-- anchor: user.advanced.support -->
### Detalles de soporte

**Público:** Todos

Se pone en contacto con soporte y quiere enviar lo que les ayuda, sin exponer nada privado.

<p><img src="images/user-advanced-support.es.b8fa17aa9.jpg" width="280"></p>

**Pasos**

1. Abra [Ayuda](https://fdittgen-png.github.io/deskilo/#/help) y pulse el icono de soporte (**Detalles de soporte**).
2. Elija **Última hora** o **Últimas 24 horas**.
3. Pulse **Preparar vista previa** y lea lo que contiene: Vista previa: … bytes.
4. Pulse **Guardar** y envíe el archivo.

**Conviene saber**

- Solo se incluyen recuentos de eventos acotados y comprobaciones conocidas. Se excluyen las identidades, las direcciones de servidor, las credenciales, los registros de negocio y los logs en bruto.
- Un archivo compartido no se puede revocar.
- Si el contexto ha cambiado, la pantalla le pide preparar una nueva vista previa.
- Un operador puede ejecutar `doctor --support-json` para la parte del servidor.

**Véase también:** [Cuando algo no funciona](#cuando-algo-no-funciona)

<!-- anchor: user.advanced.troubleshooting -->
### Cuando algo no funciona

**Público:** Todos

Algo parece ir mal. Pruebe esto, por orden.

**Pasos**

1. Busque un mensaje en la pantalla; la mayoría dice qué hacer. «Algo salió mal. Inténtalo de nuevo.» merece un reintento.
2. Compruebe que está en la cara que cree: **Abrir** o **Abrir el negocio de prueba** en [Mis lugares](https://fdittgen-png.github.io/deskilo/#/me/spaces).
3. Compruebe [Funciones](https://fdittgen-png.github.io/deskilo/#/features): una función que falta en el menú suele ser una función desactivada. Solo un propietario puede cambiarla.
4. Compruebe el servidor en [Su propio servidor](#su-propio-servidor): **Este dispositivo usa** lo nombra.
5. Prepare los [Detalles de soporte](#detalles-de-soporte) y envíelos.

**Conviene saber**

- Lo que ve depende de su rol: una pantalla ausente puede ser un permiso. Pregunte a su propietario.
- Los administradores pueden activar el **Modo desarrollador** bajo **Avanzado** en [Ajustes](https://fdittgen-png.github.io/deskilo/#/settings). Añade una pantalla de [Desarrollador](https://fdittgen-png.github.io/deskilo/#/developer) donde **Exportar registro** y **Vaciar registro** ayudan a soporte. Se aplica a todos los miembros del espacio.
- También puede informar de un error desde la sección Acerca de de la aplicación: **Informar de un error / sugerir una función**.
- Una guía atascada en **Esperando el resultado…** significa que no llegó respuesta: compruebe el resultado antes de volver a intentarlo.

**Véase también:** [Detalles de soporte](#detalles-de-soporte)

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

**Véase también:** [Vocabulario](#vocabulario)

<!-- anchor: user.advanced.accessibility -->
### Accesibilidad y teclado

**Público:** Todos

Quiere que la aplicación se adapte a su forma de trabajar.

**Pasos**

1. Elija un aspecto en [Ajustes](https://fdittgen-png.github.io/deskilo/#/settings): **Tema**, **Idioma**, **Números y fechas**.
2. Para pantallas más tranquilas, active el ajuste de movimiento reducido de su dispositivo.
3. En un ordenador, pulse Escape en un asistente para retroceder.

**Conviene saber**

- El ajuste de movimiento reducido del dispositivo siempre prevalece sobre la función **Animaciones de la interfaz**; un propietario también puede desactivar esa función.
- Salir de un asistente con cambios sin guardar pregunta antes: **Seguir editando** o **Descartar**.
- Los controles llevan etiquetas de texto, de modo que un lector de pantalla los anuncia.
- En la web y en un ordenador, una ventana ancha muestra el menú junto al contenido.

**Véase también:** [Tema](#tema) · [Idioma de la aplicación](#idioma-de-la-app)

<!-- anchor: user.advanced.help -->
### Dónde obtener más ayuda

**Público:** Todos

Se ha atascado en un campo o en una pantalla.

**Pasos**

1. Pulse el **?** junto a un campo: la guía se abre en ese campo.
2. Abra [Ayuda](https://fdittgen-png.github.io/deskilo/#/help) para toda la guía; **Índice** salta a un capítulo.
3. Los consejos de una pantalla se pueden descartar con **Ocultar consejo**; **Consejo siguiente** y **Consejo anterior** los recorren, y **Más información** abre la guía.
4. Para volver a ver los consejos descartados, use **Volver a mostrar los consejos de ayuda** en sus ajustes.

**Conviene saber**

- La guía funciona sin conexión, en su idioma.
- Su administrador puede responder preguntas sobre su espacio; los Detalles de soporte ayudan cuando se trata de la aplicación.

**Véase también:** [Restaurar los consejos](#restaurar-los-consejos) · [Detalles de soporte](#detalles-de-soporte)
