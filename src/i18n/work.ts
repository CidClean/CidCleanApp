import type { Locale } from './index';

/**
 * Textos del Schedule y Work (hito 6). APROBADO = de una decisión o muestra aprobada; D-200 = detalle menor del
 * ejecutor (listado en el reporte del hito 6).
 */
export const workEs = {
  title: 'Schedule y Work', // APROBADO (D-134)
  tabSchedule: 'Schedule', // APROBADO (flujo)
  tabApprove: 'Por aprobar', // APROBADO (D-053)
  tabApproved: 'Aprobados', // APROBADO (D-298)
  approvedOn: (date: string, name: string) => `Aprobado el ${date} por ${name}`, // APROBADO (D-298)
  approvedOnNoName: (date: string) => `Aprobado el ${date}`, // D-200 (si no se sabe quién)
  nothingApproved: 'No hay visitas aprobadas en este mes.', // D-200
  thisWeek: 'Esta semana', // APROBADO (D-093)
  nextWeek: 'Próxima semana', // APROBADO (D-093)
  previousWeek: 'Semana anterior', // D-200: flecha (lector de pantalla)
  followingWeek: 'Semana siguiente', // D-200
  noVisits: 'Sin visitas.', // D-200
  noStaff: 'Sin personal programado', // D-200
  approved: 'Aprobado', // D-200
  pendingChip: 'Pendiente', // APROBADO (D-053)
  urgent: 'Urgente', // APROBADO (D-131)
  gpsOut: 'GPS fuera de rango', // APROBADO (D-054)
  noLocation: 'Sin ubicación', // APROBADO (D-214)
  offline: 'Sin conexión', // D-200 (D-214: marcado sin internet)
  unscheduled: 'No programado', // D-200 (D-214)
  manual: 'Registrado por otro', // D-200 (D-052)
  open: 'Turno abierto', // D-200 (D-214)
  hours: { h: 'h' }, // D-231: duraciones en horas
  people: (n: number) => (n === 1 ? '1 persona' : `${n} personas`), // D-200
  nothingToApprove: 'No hay trabajos por aprobar.', // D-200

  // Visita (editar hora, duración y personal)
  visitTitle: 'Visita', // D-200
  newVisit: 'Nueva visita', // D-200
  jobsite: 'Jobsite', // APROBADO (flujo)
  day: 'Día', // D-200
  time: 'Hora', // APROBADO (D-072)
  duration: 'Duración', // D-200 (D-231: en horas)
  staff: 'Personal', // APROBADO (D-055)
  weekHours: (h: string) => `${h} esta semana`, // D-200 (solo para quien programa; el staff no lo ve, D-223)
  pendingTime: "Hora por definir",
  overlap: "Horario superpuesto",
  warn28: (names: string) => `${names}: 28 h o más esta semana.`, // D-200 (D-214: aviso desde 28 h)
  over32: (name: string) => `${name} pasaría de 32 h esta semana: no se puede programar.`, // D-200 (D-214)
  save: 'Guardar', // APROBADO (D-052)
  deleteVisit: 'Quitar visita', // D-200 (D-011: una visita que no se hará se quita)
  deleteTitle: '¿Quitar esta visita?', // D-200
  deleteBody: 'Se quita del schedule. Las visitas no se marcan como no realizadas.', // D-200 (D-011)
  confirmDelete: 'Quitar', // D-200
  errorLoad: 'No se pudo cargar el schedule. Inténtalo otra vez.', // D-200
  errorSave: 'No se pudo guardar. Inténtalo otra vez.', // APROBADO (D-195)
  errorWorked: 'Esta visita ya tiene trabajo registrado.', // D-200
  errorDuration: 'Elige la hora y la duración (de 0.25 h a 24 h).', // D-200 (D-231)
  registerOthers: 'Registrar trabajo', // D-200 (D-052)
  addPerson: 'Agregar persona', // D-200

  // Detalle por aprobar (D-109)
  workTitle: 'Trabajo', // D-200
  summary: (people: string, hours: string) => `${people} · ${hours} en total`, // D-200 (D-109: resumen)
  entryLine: (from: string, to: string) => `${from} a ${to}`, // APROBADO (muestra ronda 14: "6:00 PM a 9:00 PM")
  stillIn: 'sigue adentro', // D-200
  approve: 'Aprobar', // APROBADO (D-109)
  reviewGps: 'Marcar GPS revisado', // D-200 (D-214)
  gpsReviewed: 'GPS revisado', // D-200
  editHours: (name: string) => `Horas de ${name}`, // D-200: título de la ventana del lápiz
  clockInLabel: 'Entrada', // D-200 (D-052)
  clockOutLabel: 'Salida', // D-200 (D-052)
  noOut: 'Sin salida', // D-200
  errorOpen: 'Hay un turno abierto: ciérralo antes de aprobar.', // D-200
  errorGps: 'Falta revisar el GPS fuera de rango.', // D-200 (D-214)
  // "To approve" por visita (D-266, surveys/por-aprobar-por-visita-aprobado.html)
  cardTitle: (client: string, day: string) => `${client} · ${day}`, // APROBADO (D-266: "Cuenta · fecha")
  rowEdit: 'Edit', // APROBADO (D-266)
  rowNoShow: 'No show', // APROBADO (D-266)
  addPersonCard: '+ Agregar persona', // APROBADO (D-266)
  approveCard: 'Approve', // APROBADO (D-266)
  autoChip: 'Automático · sin acceso a la app', // APROBADO (D-266)
  missingIn: 'Falta clock in', // APROBADO (D-266)
  missingOut: 'Falta clock out', // APROBADO (D-266)
  missing: 'missing', // APROBADO (D-266)
  timeRange: (from: string, to: string) => `${from} – ${to}`, // APROBADO (D-266: "11:00 pm – 3:00 am")
  noPay: 'Sin pago asignado para este día', // D-200 (aviso ámbar, orden 45)
  noShowTitle: (name: string) => `¿No show de ${name}?`, // D-200
  noShowBody: 'Se quita de esta visita y se borra su registro (queda en el historial).', // D-200
  noShowList: 'No show', // D-200: quienes se quitaron, con Deshacer
  undo: 'Deshacer', // D-200
  addPersonTitle: 'Agregar persona', // D-200
  noOneToAdd: 'No hay más empleados activos para agregar.', // D-200
  errorMissing: 'Falta la hora de alguien: regístrala con Edit o marca No show.', // D-200
  errorNoWork: 'No hay trabajo registrado en esta visita.', // D-200
  errorHours: 'La salida debe ser después de la entrada.', // D-200
  distance: (m: number) => `A ${m} m del sitio`, // D-200

  // Staff (D-049 a D-051, D-165)
  locationReady: 'Ubicación lista', // APROBADO (D-049)
  locating: 'Buscando ubicación…', // D-200
  awayTitle: (m: number) => `Estás a ${m} m del sitio`, // APROBADO (D-051)
  retryLocation: 'Reintentar ubicación', // APROBADO (D-051)
  markAnyway: 'Marcar de todos modos', // APROBADO (D-051)
  clockedInAt: (t: string) => `Entrada ${t}`, // APROBADO (D-050: hora de entrada)
  clockOut: 'Marcar salida', // APROBADO (D-050)
  savedOffline: 'Sin conexión: se guardó en el teléfono y se enviará después.', // D-200 (D-214)
  errorClock: 'No se pudo marcar. Inténtalo otra vez.', // D-200
  notToday: 'Esta visita no es de hoy.', // D-200
  dayVisits: 'Visitas del día', // D-200 (D-165: tocar un día muestra sus visitas)
  done: 'Marcado', // D-200

  // Inicio del admin (D-111, D-214)
  homeApprove: (n: number) => (n === 1 ? '1 trabajo por aprobar' : `${n} trabajos por aprobar`), // APROBADO (D-223: "3 trabajos por aprobar")
  homeGps: (n: number) => (n === 1 ? '1 GPS fuera de rango' : `${n} GPS fuera de rango`), // D-200
  homeForgot: (n: number) => (n === 1 ? '1 entrada sin marcar' : `${n} entradas sin marcar`), // D-200 (D-214: a los 30 min)
  homeOpen: (n: number) => (n === 1 ? '1 turno abierto' : `${n} turnos abiertos`), // D-200 (D-214)

  // Horario del jobsite
  jobsiteTime: 'Hora de las visitas', // D-200 (D-214)
  jobsiteDuration: 'Duración de cada visita', // D-200 (D-231: en horas)
  jobsiteTimeNote: 'La hora y la duración se usan al armar cada semana en Schedule y Work → Semana.', // D-200 (D-232)
  jobsiteNoTime: 'Pon la hora y la duración para poder armar sus semanas.', // D-200 (D-232)
  jobsiteOther: 'Frecuencia Otra: en Schedule y Work → Semana se puede marcar cualquier día.', // D-200 (D-232)

  // Vistas del Schedule (D-231, orden 23)
  viewList: 'Lista', // APROBADO (orden 23, D-231)
  viewTable: 'Tabla', // APROBADO (orden 23, D-231)
  viewCalendar: 'Calendario', // APROBADO (orden 23, D-231)
  byEmployee: 'Empleado → días', // APROBADO (D-231)
  byDay: 'Día → empleados', // APROBADO (D-231)
  employee: 'Empleado', // D-200: encabezado de la primera columna
  unstaffed: 'Sin personal', // D-200: fila de visitas sin personal en la tabla
  share: 'Compartir', // APROBADO (D-231)
  shareSoon: 'No se puede compartir en este dispositivo.', // D-200 (D-319 7: sin el aviso de la 1.3.0)
  shareError: 'No se pudo compartir. Inténtalo otra vez.', // D-200
  pdfTitle: 'Horario semanal', // D-200: título del PDF
  pdfTitleMonth: 'Horario del mes', // D-200 (D-236)
  calDay: 'Día', // APROBADO (D-231)
  cal3: '3 días', // APROBADO (D-231)
  calWeek: 'Semana', // APROBADO (D-231)
  calMonth: 'Mes', // APROBADO (D-231)
  previous: 'Anterior', // D-200: flecha (lector de pantalla)
  next: 'Siguiente', // D-200
  more: (n: number) => `+${n}`, // D-200: más visitas en un día del mes

  // Modos del Schedule (D-232, surveys/schedule-simple-aprobado.html)
  modeSimple: 'Simple', // APROBADO (D-232)
  modeWeek: 'Semana', // APROBADO (D-232, orden 24: reemplaza "Equipos fijos")
  modeDetail: 'Detallado', // APROBADO (D-232)
  rangeToday: 'Hoy', // APROBADO (muestra D-232)
  range3: '3 días', // APROBADO (muestra D-232)
  rangeWeek: 'Semana', // APROBADO (muestra D-232)
  todayPrefix: 'Hoy · ', // APROBADO (muestra D-232)
  jobsitesCount: (n: number) => (n === 1 ? '1 jobsite' : `${n} jobsites`), // APROBADO (muestra D-232)
  noVisitsDay: 'Sin visitas', // APROBADO (muestra D-232)
  missingStaff: 'Falta asignar personal', // APROBADO (D-232)
  changeWho: (site: string) => `Cambiar quién va a ${site}`, // APROBADO (muestra D-232, lector de pantalla)
  cancel: 'Cancelar', // APROBADO (muestra D-232)
  weekHint: 'toca para marcar quién va cada día', // APROBADO (muestra D-232)
  saveWeek: 'Guardar semana', // D-200
  copyPrevious: 'Copiar semana anterior', // D-200 (orden 24)
  weekSaved: 'Semana guardada.', // D-200
  weekEmpty: 'Esta semana todavía no está guardada: marca quién va y guarda.', // D-200 (D-232: sin guardar se ve vacía)
  noTimeSite: 'Este jobsite no tiene hora ni duración de visita. Ponlas para armar su semana.', // D-234
  setTime: 'Poner hora', // APROBADO (D-234)
  changeTime: 'Cambiar hora', // D-200 (D-235)
  setTimeTitle: (name: string) => `Hora de las visitas de ${name}`, // D-234
  errorNoTime: 'Un jobsite no tiene hora ni duración de visita. Toca "Poner hora" en su tarjeta.', // D-234
  errorNoDay: 'Marcaste un día que ese jobsite no trabaja.', // D-234
  errorContract: (j: string) => `${j}: el contrato aún no está firmado por ambas partes. No se puede programar.`, // D-200 (D-283)
  noPeopleSite: 'Nadie asignado a este jobsite. Agrega a alguien para armar su semana.', // D-200
  noDay: (site: string, day: string) => `${site} no tiene visita el ${day}`, // APROBADO (muestra D-232, lector de pantalla)
  weekNote: 'Lo que guardes crea las visitas de esa semana. Los cambios de un día puntual se hacen tocando la tarjeta en Simple.', // D-200 (muestra D-232, sin generación 4 semanas)
  unsaved: 'Hay cambios sin guardar.', // D-200
};

export type WorkStrings = typeof workEs;

export const workEn: WorkStrings = {
  title: 'Schedule & Work',
  tabSchedule: 'Schedule',
  tabApprove: 'To approve',
  tabApproved: 'Approved', // APROBADO (D-298)
  approvedOn: (date: string, name: string) => `Approved on ${date} by ${name}`, // APROBADO (D-298)
  approvedOnNoName: (date: string) => `Approved on ${date}`,
  nothingApproved: 'No approved visits this month.',
  thisWeek: 'This week',
  nextWeek: 'Next week',
  previousWeek: 'Previous week',
  followingWeek: 'Following week',
  noVisits: 'No visits.',
  noStaff: 'No staff scheduled',
  approved: 'Approved',
  pendingChip: 'Pending',
  urgent: 'Urgent',
  gpsOut: 'GPS out of range',
  noLocation: 'No location',
  offline: 'Offline',
  unscheduled: 'Not scheduled',
  manual: 'Recorded by someone else',
  open: 'Shift open',
  hours: { h: 'h' },
  people: (n: number) => (n === 1 ? '1 person' : `${n} people`),
  nothingToApprove: 'Nothing to approve.',
  visitTitle: 'Visit',
  newVisit: 'New visit',
  jobsite: 'Jobsite',
  day: 'Day',
  time: 'Time',
  duration: 'Length',
  staff: 'Staff',
  weekHours: (h: string) => `${h} this week`,
  pendingTime: "Time TBD",
  overlap: "Overlapping shift",
  warn28: (names: string) => `${names}: 28 h or more this week.`,
  over32: (name: string) => `${name} would go over 32 h this week: can't be scheduled.`,
  save: 'Save',
  deleteVisit: 'Remove visit',
  deleteTitle: 'Remove this visit?',
  deleteBody: 'It is removed from the schedule. Visits are never marked as not done.',
  confirmDelete: 'Remove',
  errorLoad: "Couldn't load the schedule. Try again.",
  errorSave: "Couldn't save. Try again.",
  errorWorked: 'This visit already has work recorded.',
  errorDuration: 'Choose the time and length (0.25 h to 24 h).',
  registerOthers: 'Record work',
  addPerson: 'Add person',
  workTitle: 'Work',
  summary: (people: string, hours: string) => `${people} · ${hours} total`,
  entryLine: (from: string, to: string) => `${from} to ${to}`,
  stillIn: 'still in',
  approve: 'Approve',
  reviewGps: 'Mark GPS reviewed',
  gpsReviewed: 'GPS reviewed',
  editHours: (name: string) => `${name}'s hours`,
  clockInLabel: 'In',
  clockOutLabel: 'Out',
  noOut: 'No clock out',
  errorOpen: 'There is an open shift: close it before approving.',
  errorGps: 'The out-of-range GPS still needs review.',
  cardTitle: (client: string, day: string) => `${client} · ${day}`,
  rowEdit: 'Edit',
  rowNoShow: 'No show',
  addPersonCard: '+ Add person',
  approveCard: 'Approve',
  autoChip: 'Automatic · no app access',
  missingIn: 'Missing clock in',
  missingOut: 'Missing clock out',
  missing: 'missing',
  timeRange: (from: string, to: string) => `${from} – ${to}`,
  noPay: 'No pay assigned for this day',
  noShowTitle: (name: string) => `Mark ${name} as no show?`,
  noShowBody: 'They are removed from this visit and their record is deleted (it stays in the history).',
  noShowList: 'No show',
  undo: 'Undo',
  addPersonTitle: 'Add person',
  noOneToAdd: 'No more active employees to add.',
  errorMissing: "Someone's time is missing: enter it with Edit or mark No show.",
  errorNoWork: 'There is no work recorded on this visit.',
  errorHours: 'Clock out must be after clock in.',
  distance: (m: number) => `${m} m from the site`,
  locationReady: 'Location ready',
  locating: 'Finding location…',
  awayTitle: (m: number) => `You're ${m} m from the site`,
  retryLocation: 'Retry location',
  markAnyway: 'Clock in anyway',
  clockedInAt: (t: string) => `Clocked in ${t}`,
  clockOut: 'Clock out',
  savedOffline: 'Offline: saved on the phone and will be sent later.',
  errorClock: "Couldn't clock in. Try again.",
  notToday: "This visit isn't today.",
  dayVisits: "Day's visits",
  done: 'Done',
  homeApprove: (n: number) => (n === 1 ? '1 job to approve' : `${n} jobs to approve`),
  homeGps: (n: number) => (n === 1 ? '1 GPS out of range' : `${n} GPS out of range`),
  homeForgot: (n: number) => (n === 1 ? '1 missed clock in' : `${n} missed clock ins`),
  homeOpen: (n: number) => (n === 1 ? '1 open shift' : `${n} open shifts`),
  jobsiteTime: 'Visit time',
  jobsiteDuration: 'Length of each visit',
  jobsiteTimeNote: 'The time and length are used when planning each week in Schedule & Work → Week.',
  jobsiteNoTime: 'Set the time and length to plan its weeks.',
  jobsiteOther: 'Frequency Other: any day can be marked in Schedule & Work → Week.',

  viewList: 'List',
  viewTable: 'Table',
  viewCalendar: 'Calendar',
  byEmployee: 'Employee → days',
  byDay: 'Day → employees',
  employee: 'Employee',
  unstaffed: 'No staff',
  share: 'Share',
  shareSoon: "Sharing isn't available on this device.",
  shareError: "Couldn't share. Try again.",
  pdfTitle: 'Weekly schedule',
  pdfTitleMonth: 'Monthly schedule',
  calDay: 'Day',
  cal3: '3 days',
  calWeek: 'Week',
  calMonth: 'Month',
  previous: 'Previous',
  next: 'Next',
  more: (n: number) => `+${n}`,

  modeSimple: 'Simple',
  modeWeek: 'Week',
  modeDetail: 'Detailed',
  rangeToday: 'Today',
  range3: '3 days',
  rangeWeek: 'Week',
  todayPrefix: 'Today · ',
  jobsitesCount: (n: number) => (n === 1 ? '1 jobsite' : `${n} jobsites`),
  noVisitsDay: 'No visits',
  missingStaff: 'Staff still needed',
  changeWho: (site: string) => `Change who goes to ${site}`,
  cancel: 'Cancel',
  weekHint: 'tap to mark who goes each day',
  saveWeek: 'Save week',
  copyPrevious: 'Copy previous week',
  weekSaved: 'Week saved.',
  weekEmpty: "This week isn't saved yet: mark who goes and save.",
  noTimeSite: 'This jobsite has no visit time or length. Set them to plan its week.',
  setTime: 'Set time',
  changeTime: 'Change time',
  setTimeTitle: (name: string) => `Visit time for ${name}`,
  errorNoTime: 'A jobsite has no visit time or length. Tap "Set time" on its card.',
  errorNoDay: "You marked a day that jobsite doesn't work.",
  errorContract: (j: string) => `${j}: the contract isn't signed by both parties yet. It can't be scheduled.`,
  noPeopleSite: 'Nobody is assigned to this jobsite. Add someone to plan its week.',
  noDay: (site: string, day: string) => `${site} has no visit on ${day}`,
  weekNote: 'Saving creates that week\'s visits. One-off changes for a day are made by tapping the card in Simple.',
  unsaved: 'There are unsaved changes.',
};

export function getWorkStrings(locale: Locale): WorkStrings {
  return locale === 'es' ? workEs : workEn;
}
