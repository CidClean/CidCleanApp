# Cid Clean — Flujo completo de la app

Versión vigente del flujo. Si algo cambia, se edita aquí y se registra en `../decisions.md`; la versión anterior pasa a `../archive/`.

## Visión general

La app cubre todo el ciclo de una cuenta de Cid Clean, del lead al profit, en dos sectores unidos por el Jobsite.

- **Ventas:** Lead → Walkthrough → Quote y SOW → Aceptación.
- **Operaciones:** Cliente y Jobsites, Empleados, Schedule, Work registration y Accounting.

Cuando se acepta el quote de un sitio nace el Cliente con su Jobsite. Desde ahí, horario, horas trabajadas y dinero cuelgan del Jobsite.

**Fuera de la app:** (el SOW y el contrato se generan en la app con el texto del abogado, D-283 y D-317), facturación y cobro (Accounting solo registra el ingreso), pago a empleados (la app solo calcula lo que se debe) y todo portal de cliente después de la aceptación del quote.

## Ventas 1: Lead

Un lead es una empresa con datos justos para hacer contacto, y su meta es conseguir una visita al sitio con el encargado.

- **Fuentes (D-347):** website, registro manual, anuncios (Meta: Facebook e Instagram; TikTok) y agentes de IA (Muse, Grok u otros). Anuncios y agentes llegan por una sola entrada segura con clave por fuente; Make conecta Meta, TikTok y el correo de los agentes.
- **Entrada según origen (D-348):** lo que trae un agente de IA entra en frío (Nuevo); lo que llega por anuncio o website entra como potencial (Interesado, con aviso). La lista distingue potenciales y fríos a simple vista (diseño D-350: franja y etiqueta ámbar para potenciales, etiqueta gris azulada para fríos, filtro All / Potential / Cold). Fuentes y claves se gestionan en Mi cuenta → Lead sources (Super Admin).
- **Duplicados y prioridad (D-352):** un lead no se repite aunque llegue por varios medios: se junta por email o teléfono con el lead abierto. Lo potencial (website, anuncios) manda sobre lo frío: un frío que vuelve a llegar como potencial pasa a Interesado (o solo cambia de temperatura si ya está en venta) y avisa; un frío nunca baja a un potencial.
- **Tipo de servicio (D-349):** Recurrente (tarifa mensual) u One-time (precio único). Residencial solo en One-time, y ahí la empresa no es obligatoria. El quote one-time lleva precio total, fecha y alcance; al aceptarse nace el cliente con un proyecto one-time de una sola visita en el Schedule y un ingreso único en Accounting (D-350).
- **Cierre one-time (D-359):** conservar la ficha del cliente y su historial. Mantener el servicio en Activos mientras esté programado, pendiente de realizar o realizado con cobro pendiente. Archivar solo el servicio realizado y cobrado. Recuperar en Activos los realizados sin cobrar. Desde la ficha se puede consultar quote, personal y rentabilidad, editar datos, registrar realización y cobro, y cotizar otro servicio puntual o recurrente sin duplicar el cliente.
- **Resumen One-Time (D-360):** tarjeta del mes del servicio con acceso al Accounting del Jobsite, importe, cobro, personal aprobado y margen sobre ingreso sin impuesto del servicio. Incluir los gastos del Jobsite del periodo una sola vez. Debajo, estado del servicio, pago, fecha y quote. Cobros en Income, vínculos en Expenses, personal y visitas en Staff y Schedule, quote recurrente en ⋯ y otra ubicación en el cliente.
- **Extras en un Jobsite existente (D-359):** ampliar + Extra quote para gestionar visita, personal, costos, realización, aceptación verbal y cobro independiente del extra. Conservar el Jobsite, la tarifa, la frecuencia y el contrato recurrentes. Un extra aceptado por el portal o verbalmente (D-354 a D-356) genera una visita y un ingreso independiente. Confirmar la realización desde el día de la visita corresponde a Admin y Super Admin con acceso operativo. Aprobar la visita también acredita realización. Registrar realización no aprueba nómina. El anticipo completo no cierra el trabajo pendiente. Revertir el cobro reabre solo el servicio afectado. Se conservan permisos de Accounting, costos y personal.
- **Datos:** empresa (salvo residencial one-time), persona de contacto, teléfono, email, fuente y notas. Nada más específico en esta etapa.
- **Estados (automáticos, D-332 y D-333):** en frío, Nuevo → Esperando respuesta (al abrir el correo) → Follow up (7 días sin respuesta: toca escribir) → Esperando respuesta → 2nd follow up (30 días desde el primer contacto: toca escribir) → Esperando respuesta → Sin respuesta (14 días después: la app avisa y el dueño decide). El botón "Respondió" pasa el lead a Interesado en cualquier momento; un lead del sitio web entra directo a Interesado. Después, automáticos: Walkthrough agendado → Walkthrough hecho → Quote enviado → Negociación → Ganado o Perdido (con motivo de la lista de partida). "Cambiar estado" queda en el menú del lead solo para corregir. Copia visual: `../surveys/flujo-leads-aprobado.html`.
- **Walkthrough agendado:** se registra como cita, no solo como estado.
- **Seguimiento:** Inicio muestra cuántos leads toca escribir hoy; la lista de Leads va en pestañas Hoy, Por contactar, Esperando, En venta y Cerrados, y cada fila trae "Escribir" (vista previa con la plantilla del paso) y "Respondió".
- **Varios sitios:** un lead puede tener varios sitios, cada uno con su propio walkthrough y su propio quote.
- **Cliente existente con sitio nuevo:** el walkthrough se crea directo desde el cliente, sin pasar por lead, y entra al mismo flujo de walkthrough y quote.
- **Asignación:** por ahora solo el dueño hace los walkthroughs, así que los leads no se asignan.

## Ventas 2: Walkthrough

El walkthrough recoge la información específica de un sitio mientras se camina, y es la base del quote, el SOW y el contrato. Debe ser rápido: se toman notas sobre la marcha, un walkthrough por sitio.

1. **Sitio y contacto:** dirección, persona de contacto y datos generales del lugar.
2. **Áreas:** por cada área se captura type, nombre (por defecto `Type ##`, editable después), size, condición, special request, notas y fotos.
3. **Frecuencia:**
    - Diaria.
    - Semanal: se marcan los días (L M X J V S D). Dos días marcados significan dos veces por semana.
    - Más abierta, por ejemplo dos veces al mes: selector de días preferidos, como los días 1 y 15 de cada mes o viernes alternos.
4. **Notas internas (no salen al cliente):** personal necesario, horas estimadas por visita (número, llena el jobsite) y suministros.
5. **Datos del sitio (D-318):** tipo de lugar, pies cuadrados aprox. y horario de servicio, precargados si vienen del sitio web.
5. **Resumen:** revisión y corrección antes de cerrar. Al cerrar se genera el resumen descargable en PDF.

**Sin internet:** el walkthrough se llena completo en el sitio, fotos incluidas, y se sincroniza cuando haya señal.

## Ventas 3: Quote, SOW y portal del cliente

El quote se arma desde el walkthrough y se envía por email a un portal seguro donde el cliente decide. Hay un quote por sitio. El quote aceptado es el punto de partida del cobro, no un invoice. Un servicio extra para una cuenta (por ejemplo, un día más) es otro quote para esa cuenta, que el cliente acepta o no; también puede acordarse de palabra. El invoice se hace fuera de la app por ahora, con la tarifa del quote más los extras del periodo (D-237). El quote de un extra se hace desde el jobsite con "Nuevo quote", sin walkthrough, y va al portal como cualquier otro; si el cliente lo acepta, su monto se suma al ingreso esperado del mes del servicio (D-238).

- **Contenido:** services, add-ons, descuentos y tax (tasa predeterminada de 6%, editable). Cada servicio y add-on lleva una casilla "gravable" que decide el dueño.
- **Envío:** por email, con acceso al portal mediante OTP.
- **SOW:** se genera en la app con la Parte A del abogado, llenado desde el walkthrough y el quote, editable antes de enviar y con aclaraciones propias del sitio; es el mismo SOW del contrato (D-317, D-318). El cliente está obligado a leerlo antes de poder decidir.
- **Descargas:** el cliente puede descargar el quote y el SOW.
- **Acepta:** se registran nombre y cargo de quien acepta.
- **Flujo verbal (D-355):** Marcar el quote como aceptado verbalmente sin preguntas adicionales. Mantener el flujo habitual de servicios recurrentes y one-time. El trabajo se registra como realizado por el proceso habitual y el pago queda pendiente de recibir. La aceptación no registra un cobro.
- **Aceptación verbal (D-354):** Para convertir un lead en cliente por aceptación verbal se exige un quote enviado y vigente. Solo se puede aceptar esa versión, por el monto exacto enviado, sin editarlo. Se excluyen los quotes expirados y la conversión directa sin quote.
- **Rechaza:** se pide el motivo, de la misma lista que los motivos de lead perdido, y una nota opcional.
- **Negociación:** se envía una nueva versión (1.1, 1.2...) y las anteriores quedan guardadas.
- **Vigencia:** 30 días por defecto, editable en cada quote. Al vencer pasa a Expirado, y el lead recuerda el seguimiento antes de que venza.
- **Contrato:** documento aparte, creado fuera de la app. La app lo retiene y lo guarda.

Cuando el cliente acepta el quote de un sitio, el lead pasa a Ganado y nace el Cliente con ese Jobsite.

## Operaciones 1: Cliente y Jobsite

Un Cliente puede tener varios Jobsites, y cada Jobsite es único. Los datos de contacto vienen del walkthrough.

Cada Jobsite guarda:

- Dirección, contacto principal y contacto de emergencia.
- Resumen del walkthrough, editable y versionado.
- SOW, editable y versionado.
- Contrato y documentos.
- Frecuencia del servicio.
- **Tarifa al cliente:** un monto total mensual, sin importar cuántos empleados vayan. El ingreso se registra cada mes.
- Estado: activo, pausado o terminado.

Si cambia el alcance de un Jobsite, se genera un quote nuevo.

## Operaciones 2: Empleados

Cada empleado tiene un perfil con su tipo de trabajador, sus permisos y su pago en cada jobsite donde trabaja.

**Perfil**

- Datos personales y tipo de trabajador: W-2 o 1099.
- Rol de partida (admin, supervisor, empleado), como plantilla de permisos.
- Si tiene acceso a la app. Si no, un supervisor o admin registra su trabajo.
- Idioma: inglés por defecto, o español.
- Los 1099 guardan sus documentos (W-9 y certificado de seguro).
- Al crear un empleado con acceso a la app se le envía la invitación sola; mientras no entre, su perfil lo muestra y permite reenviarla (D-172). A un empleado creado sin acceso se le puede dar después con "Invitar a la app" en su perfil, escribiendo su correo (D-242). Desactivarlo conserva su historial (D-173).

**Pago por jobsite** (un mismo empleado puede tener pagos distintos en varios jobsites)

- **Por hora**, con horas garantizadas opcionales. Con 3 h garantizadas a $18/h, si trabaja 2.2 h se le pagan 3 h. Si trabaja más de 3 h, se le paga lo real.
- **Tarifa fija**, por visita, por semana o por mes.

**Alertas**

- **Margen:** salta cuando el costo del trabajo aprobado del mes en curso en un jobsite iguala o supera lo que cobra el cliente (D-243; antes era el costo proyectado de todo el personal). No hay porcentaje mínimo, y suministros y equipo no entran en esta alerta.
- **Salario mínimo:** a un empleado W-2 pagado por hora no se le puede asignar menos de $15/h, el mínimo de Florida desde el 30 de septiembre de 2026.
- **Horas semanales:** no se permiten horas extra. La app avisa antes de llegar a 32 h semanales, sumando todos los jobsites. Aplica a todo el staff, W-2 y 1099.

## Operaciones 3: Schedule y Work registration

El Schedule es lo planificado y el Work es lo realmente trabajado. Son independientes: que Staff A esté programado no garantiza que sea quien trabaje.

**Schedule**

- El horario se arma y se guarda semana por semana (D-232): por jobsite se marca quién va cada día de la semana elegida, y al guardar se crean las visitas de esa semana con la hora y duración del jobsite. Las visitas no se generan solas.
- Si un jobsite no tiene hora y duración, se ponen ahí mismo en la vista Semana, en una ventana al centro, y se guardan en el jobsite (D-234).
- Vistas del Schedule (D-235): Simple (Hoy, 3 días con ayer, hoy y mañana, y Semana de domingo a sábado), Semana (la cuadrícula para armar y guardar) y Detallado (tabla Empleado → días, por semana o por mes; el mes en bloques de una semana, D-236).
- Schedule & Work está en el menú para todos los jobsites y también dentro de cada jobsite, filtrado a ese jobsite, con las mismas vistas y Por aprobar; ahí reemplaza la pestaña Horario (D-235).
- Se edita en cualquier momento (cambios y reemplazos).
- Los empleados ven solo la semana actual y la siguiente, aunque haya horario más adelante, y reciben aviso si algo cambia.
- Las visitas siempre se realizan. Si una no va a hacerse, se quita del schedule, así que no existe el estado "no realizada".

**Work registration**

- Solo se registra sobre una visita programada. La lista de empleados parte de lo programado y se ajusta. Ejemplo: programados A, B y C, trabajaron A, C y D.
- Cada empleado hace clock in y clock out desde la app. Si no tiene acceso, un supervisor o admin registra por él.
- **GPS:** el clock in se valida contra la dirección del jobsite. Si falla o queda fuera de rango, se permite y queda marcado para revisión del admin.
- **Aprobación:** el admin revisa y aprueba. Solo el trabajo aprobado cuenta para nómina y Accounting.
- Al aprobar, la app calcula el pago de cada empleado: horas reales, horas garantizadas o tarifa fija.

## Operaciones 4: Accounting

Accounting registra ingresos, costo de personal y gastos, globales y por cuenta (una cuenta es un jobsite), y los resume en un dashboard.

- **Ingresos:** cada mes se registra el ingreso esperado de cada jobsite. Antes de marcarlo como recibido, quien tenga el permiso de ingresos puede ajustar el monto a mano con una nota obligatoria (por ejemplo, un extra hablado de palabra), y el cambio queda en el historial (D-238). Al recibirlo se marca como recibido con la fecha real. El ingreso cuenta en el mes en que se registra, no en el que se cobra, y el dashboard muestra lo recibido y lo pendiente.
- **Personal:** el costo sale automático del trabajo aprobado (horas reales, garantizadas o tarifa fija), agrupado por mes, empleado y jobsite. La app calcula lo que se debe y no registra si ya se pagó.
- **Gastos:** categoría, fecha y monto. Pueden ser de un jobsite o globales de Cid Clean. Los registra quien tenga el permiso, por defecto el dueño y los administradores.
- **Gastos recurrentes:** seguro, vehículos y software se configuran una vez y se generan solos cada mes. Cada uno se puede pausar.
- **Dashboard:** ingresos, personal, gastos y profit, vistos de forma global, por cuenta y por periodo.

La facturación al cliente se maneja fuera de la app.

## Roles y permisos

Los permisos se marcan uno por uno al crear el perfil de cada miembro del staff. El rol (Admin, Supervisor, Empleado) es solo una plantilla de partida que se puede ajustar: un admin puede quedar sin acceso a lo que se cobra por cuenta, por ejemplo.

Solo hay un **Super Admin**, con todos los permisos. Nadie puede dar un permiso que no tiene, y gestionar permisos es en sí un permiso.

| Área | Permisos |
| --- | --- |
| Ventas | Ver, crear-editar y eliminar leads · hacer walkthroughs · ver, crear-editar y enviar quotes · ver precios de los quotes · subir y ver SOW y contratos |
| Clientes y jobsites | Ver clientes y jobsites · editar datos y contactos · editar walkthrough y SOW (versionados) · ver tarifa al cliente · cambiar estado |
| Empleados | Ver lista · invitar y crear · editar y desactivar · ver pagos y tarifas · asignar a jobsites y definir su pago · gestionar permisos · gestionar documentos de empleados |
| Schedule y Work | Ver y editar el schedule completo · registrar trabajo por otros · editar registros de trabajo · aprobar trabajo · revisar alertas de GPS |
| Accounting | Ver y registrar ingresos y marcarlos como recibidos · ver costo de personal · ver, registrar y editar gastos · gestionar gastos recurrentes · ver dashboard global · ver dashboard por cuenta · exportar reportes · ver estadísticas (D-252) |
| Sistema | Configuración general (vigencia de quotes, categorías de gastos, motivos de lead perdido; solo el Super Admin) · ver historial de cambios · transferir el rol de Super Admin (solo el Super Admin) |

Todo empleado puede ver su propio horario (semana actual y siguiente) y hacer su clock in y clock out, sin necesitar permisos adicionales.

## Notificaciones

Cada notificación llega solo a quien tiene el permiso relacionado. Cada persona elige en su perfil por qué canal las recibe: push, email o dentro de la app.

| Área | Notificaciones |
| --- | --- |
| Ventas | Seguimiento de lead pendiente · walkthrough agendado · quote por vencer o expirado · quote visto, aceptado o rechazado · nueva versión solicitada |
| Schedule | Horario nuevo o cambiado · visita en las próximas horas · empleado removido (sin confirmación de visitas, D-214) |
| Work | Trabajo pendiente de aprobar · clock in con GPS fuera de rango · clock in o out olvidado · trabajo aprobado |
| Accounting | Ingreso esperado sin marcar como recibido · alerta de margen · gasto recurrente generado |
| Empleados | Alerta de 32 h semanales · pago por hora por debajo del mínimo |
| Sistema | Invitación de staff · cambio de permisos · nueva versión de términos y condiciones por aceptar |

## Legal y términos y condiciones (Florida)

Cid Clean opera en Naples, Florida (Collier County). Esta sección no es asesoría legal: lo que sigue se confirma con un CPA o abogado.

- **Sales tax:** la limpieza de edificios no residenciales es un servicio gravable en Florida, con 6% estatal, solo en limpieza no residencial; la residencial no lleva impuesto (D-283). Collier no tiene recargo de condado. En la app, cada servicio y add-on del quote lleva una casilla "gravable" que decide el dueño. La app no automatiza exenciones.
- **Salario mínimo:** $15/h desde el 30 de septiembre de 2026. La app alerta si a un empleado W-2 pagado por hora se le asigna menos.
- **W-2 y 1099:** ambos tipos conviven, y cada perfil lleva el suyo. En Florida pesa cómo se trata realmente al trabajador, no lo que diga el contrato.

**Textos legales (rev. 3, D-275 a D-285)**

Redactados con el abogado, solo en inglés, en `../legal/rev3/`: Staff Terms, Client Portal Terms, Privacy Policy, SOW y Service Agreement, Prospect Email Footer e Independent Contractor Agreement. Lo que cambian en la app está en `../legal/rev3/cambios_app_rev3.pdf` y en D-275 a D-285: los 1099 trabajan por días de servicio sin horas ni GPS; los W-2 marcan con ubicación obligatoria; aceptar el quote no es contrato; plazos de retención con borrado automático; ICA firmado antes del primer trabajo.

Sources: [FL DOR, sales tax on cleaning services](https://floridarevenue.com/forms_library/current/gt800015.pdf) · [Rule 12A-1.0091](https://floridasalestax.com/florida-sales-tax-rules/12a-1-0091) · [Florida county surtax rates 2026](https://www.floridasalestax.com/florida-tax-law-blog/2026/august/florida-county-surtax-rates-for-2026-the-complet/) · [Florida minimum wage $15](https://www.hrmorning.com/news/florida-minimum-wage/) · [Worker classification in Florida](https://www.epgdlaw.com/?p=598)

## Listas de partida

- **Tipos de área del walkthrough:** Baño, Oficina, Lobby, Cocina, Sala de juntas, Pasillo, Recepción, Escaleras, Almacén y Otro.
- **Motivos de lead perdido:** Precio, Eligió a otra compañía, Sin respuesta, Ya no necesita el servicio, Cambió el alcance, Trabajo muy grande o muy pequeño, Fuera de la zona de servicio y Otro. Se editan en Ajustes y la misma lista sirve para el rechazo del quote.
- **Categorías de gastos (D-130):** Suministros, Equipo, Seguro, Vehículos, Software y Otro. Se editan en Ajustes.

## Pendientes del inicio

El inicio muestra solo los pendientes de las áreas donde la persona tiene permiso, ordenados por lo más urgente. Es Urgente (D-131) un quote que vence en 3 días o menos, un trabajo por aprobar con más de 1 día de espera, un trabajo con GPS fuera de rango y un jobsite con margen en riesgo.

## Reglas transversales y alcance

**Reglas que aplican a toda la app**

- **Idioma:** inglés y español, con inglés por defecto.
- **Sin internet:** el walkthrough funciona sin conexión y sincroniza después.
- **Versionado:** walkthrough, SOW, quotes y términos y condiciones guardan sus versiones anteriores.
- **Auditoría:** historial de cambios visible para quien tenga el permiso. Registra los cambios importantes (tarifas, permisos, estados y aprobaciones) y cada vez que alguien abre tarifas o documentos sensibles.
- **Permisos:** todo acceso y toda notificación dependen de los permisos del perfil.
- **Volver (D-345, D-346):** toda pantalla muestra la flecha de volver cuando hay una pantalla anterior; la flecha y el botón atrás del teléfono llevan siempre a la pantalla anterior, sin recorridos forzados. Las páginas públicas (quote, ICA, contrato, W-9) no llevan flecha.

**Fuera de esta versión**

- Facturación y cobro al cliente.
- Registro del pago a empleados.
- Datos de acceso físico al jobsite (llaves, códigos, parking).
- Checklist de tareas por visita.
- Renovaciones y fechas de fin de contrato.
- Portal del cliente después de la aceptación del quote.

## Próximos pasos

1. **Survey visual:** varias opciones por cada detalle de la app, hasta los más pequeños (esquinas de botones, colores, tipografía).
2. **Survey de seguridad.**
3. **Arquitectura:** se escoge al final, con todo lo anterior definido.

## Datos una sola vez y Documentos (D-317 a D-320)

- Un dato capturado en un paso anterior (sitio web → lead → walkthrough → quote → cliente, jobsite y contactos → contrato) no se vuelve a pedir: llega llenado y editable. Cada dato va en su campo.
- Todo documento que la app genera o guarda se puede descargar, en Android y en la web, con su nombre legible (D-296); lo descarga quien puede verlo.
- Menú → Documentos: biblioteca central con búsqueda y filtros (Todos, Quotes, SOW, Contratos, Walkthroughs, Personal, Reportes). Cada persona ve solo lo que ya puede ver según sus permisos. Copia visual: `../surveys/sow-documentos-aprobado.html`.
