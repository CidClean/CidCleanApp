import { useFocusEffect, useRouter } from 'expo-router';
import { useCallback, useState } from 'react';
import { View } from 'react-native';
import { DataRow } from '../DataRow';
import { AppAlert } from '../AppAlert';
import { AppText } from '../AppText';
import { AppButton } from '../AppButton';
import { CardBlock } from '../bento/Card';
import { Chip } from '../Chip';
import { ServiceReceipt } from '../accounting/ServiceReceipt';
import { serviceChange, servicesFor } from '@/lib/punctualApi';
import { serviceMargin, serviceState, type ServiceList, type Service } from '@/lib/punctual';
import { money } from '@/lib/accountingRules';
import { useSession, usePermissions } from '@/lib/session';

export function JobsiteServices({
  supplied,
  staffOnly,
  formatDay,
  expensesPeriod,
  jobsite,
  oneTime,
  active,
  onChanged,
}: {
  onChanged: () => Promise<void>;
  supplied?: ServiceList | null;
  staffOnly?: boolean;
  formatDay?: (date: string) => string;
  expensesPeriod?: { from: string; to: string };
  jobsite: string;
  oneTime: boolean;
  active: boolean;
}) {
  const router = useRouter();
  const { can, isSuperAdmin } = usePermissions();
  const { locale, profile } = useSession();
  const es = locale === 'es';
  const [local, setData] = useState<ServiceList | null>(null);
  const data = supplied === undefined ? local : supplied;
  const [busy, setBusy] = useState(false);
  const [failed, setFailed] = useState(false);
  const [history, setHistory] = useState(false);
  const [costs, setCosts] = useState<string | null>(null);
  const reload = useCallback(async () => {
    if (supplied !== undefined) return;
    const result = await servicesFor(jobsite);
    setData(result);
    if (!result) setFailed(true);
  }, [jobsite, supplied]);
  useFocusEffect(
    useCallback(() => {
      setFailed(false);
      void reload();
    }, [reload]),
  );
  async function change(action: Parameters<typeof serviceChange>[0], args: Record<string, unknown>) {
    if (busy) return;
    setBusy(true);
    const ok = await serviceChange(action, args);
    setFailed(!ok);
    if (supplied !== undefined) await onChanged();
    else await reload();
    setBusy(false);
  }
  const states = es
    ? {
        review: 'Revisar visita',
        closed: 'Realizado y cobrado',
        pending: 'Realizado · Pendiente de cobro',
        done: 'Realizado',
        scheduled: 'Programado',
        due: 'Pendiente de realizar',
      }
    : {
        review: 'Review visit',
        closed: 'Completed & paid',
        pending: 'Completed · Payment pending',
        done: 'Completed',
        scheduled: 'Scheduled',
        due: 'Pending completion',
      };
  const schedule = can('schedule_ver_editar');
  const complete = (isSuperAdmin || profile?.role === 'admin') && (schedule || can('work_aprobar'));
  const quotes = can('quotes_ver') || can('quotes_editar') || can('quotes_enviar');
  const error =
    failed || supplied === null ? (
      <AppAlert
        tone="error"
        text={
          es
            ? 'No se pudo actualizar el servicio. Revisa la visita y los permisos.'
            : 'Could not update service. Check visit and permissions.'
        }
      />
    ) : null;
  if (!data || !data.services?.length) return error;
  const { today, site, lead } = data;
  function expenseLinks(s: Service) {
    return (
      <>
        {s.expenses && can('gastos_registrar_editar') && (
          <>
            <AppButton
              variant="outline"
              label={es ? 'Vincular gastos' : 'Link expenses'}
              onPress={() => setCosts(costs === s.id ? null : s.id)}
            />
            {costs === s.id && (
              <>
                <AppText size={13}>
                  {es
                    ? 'Gastos del Jobsite registrados en Accounting durante el mes del servicio.'
                    : 'Jobsite expenses recorded in Accounting in the service month.'}
                </AppText>
                {s.expenses.map((e) => (
                  <View key={e.id} style={{ gap: 6 }}>
                    <AppText>
                      {e.label} · {money(e.amount)}
                    </AppText>
                    <AppButton
                      disabled={busy}
                      variant="outline"
                      label={e.linked ? (es ? 'Desvincular' : 'Unlink') : es ? 'Vincular' : 'Link'}
                      onPress={() =>
                        void change('service_expense', {
                          p_service: s.id,
                          p_expense: e.id,
                          p_attach: !e.linked,
                        })
                      }
                    />
                  </View>
                ))}
              </>
            )}
          </>
        )}
      </>
    );
  }
  if (expensesPeriod)
    return (
      <View style={{ gap: 8 }}>
        {error}
        {data.services
          .filter((s) => {
            const month = (s.month ?? s.day)?.slice(0, 7);
            return month && month >= expensesPeriod.from && month <= expensesPeriod.to && s.expenses?.length;
          })
          .map((s) => (
            <CardBlock key={s.id}>
              <AppText>
                {s.label} · {s.day}
              </AppText>
              {expenseLinks(s)}
            </CardBlock>
          ))}
      </View>
    );
  function card(s: Service) {
    const state = serviceState(s, today),
      margin = serviceMargin(s);
    const visit = s.visit,
      day = s.day;
    return (
      <CardBlock key={s.id} style={{ paddingVertical: 14, gap: 10 }}>
        {staffOnly ? (
          <>
            <AppText weight="bold">
              {s.label} · {day && formatDay?.(day)}
            </AppText>
            {!!s.staff && <AppText>{s.staff}</AppText>}
            {s.labor != null && (
              <AppText>
                {es ? 'Personal aprobado' : 'Approved labor'} · {money(s.labor)}
              </AppText>
            )}
          </>
        ) : oneTime ? (
          <>
            <AppText weight="bold">
              {s.kind === 'extra' ? s.label : es ? 'Detalles del servicio' : 'Service details'}
            </AppText>
            <DataRow
              label={es ? 'Servicio' : 'Service'}
              value={s.done && state !== 'review' ? states.done : states[state]}
            />
            {s.amount !== null && (
              <DataRow
                label={es ? 'Pago' : 'Payment'}
                value={s.paid ? (es ? 'Recibido' : 'Received') : es ? 'Pendiente' : 'Pending'}
              />
            )}
            {day && (
              <DataRow label={es ? 'Fecha del servicio' : 'Service date'} value={formatDay?.(day) ?? day} />
            )}
          </>
        ) : (
          <>
            <AppText weight="bold">
              {s.kind === 'one_time' ? (es ? 'Servicio puntual' : 'One-time service') : s.label}
            </AppText>
            <Chip label={states[state]} tone={s.done ? 'success' : 'warning'} />
            <AppText size={14}>
              {[
                day,
                s.timePending && !s.done ? (es ? 'Hora por definir' : 'Time TBD') : null,
                s.amount !== null ? money(s.amount) : null,
              ]
                .filter(Boolean)
                .join(' · ')}
            </AppText>
            {!!s.staff && <AppText size={14}>{s.staff}</AppText>}
          </>
        )}
        {!staffOnly && quotes && (s.kind === 'extra' || (lead && site)) && (
          <DataRow
            last
            label="Quote"
            value={s.version}
            right={<AppText>›</AppText>}
            onPress={() =>
              s.kind === 'extra'
                ? router.push({
                    pathname: '/jobsites/[id]/quote/[quoteId]',
                    params: { id: jobsite, quoteId: s.quote },
                  })
                : router.push({
                    pathname: '/leads/[id]/one-time-quote/[siteId]',
                    params: { id: lead!, siteId: site! },
                  })
            }
          />
        )}
        {(!oneTime || staffOnly) && visit && day && schedule && (
          <AppButton
            variant="outline"
            label={es ? 'Visita y personal' : 'Visit & staff'}
            onPress={() => router.push({ pathname: '/schedule/visit/[id]', params: { id: visit, day } })}
          />
        )}
        {!visit && !s.removed && schedule && day && active && (
          <>
            {s.candidates?.map((v) => (
              <AppButton
                key={v.id}
                variant="outline"
                disabled={busy}
                label={(es ? 'Vincular visita · ' : 'Link visit · ') + v.time + (v.approved ? ' ✓' : '')}
                onPress={() => void change('service_visit', { p_id: s.id, p_visit: v.id })}
              />
            ))}
            <AppButton
              variant="outline"
              disabled={busy}
              label={es ? 'Crear visita separada' : 'Create separate visit'}
              onPress={() => void change('service_visit', { p_id: s.id, p_visit: null })}
            />
          </>
        )}
        {visit && day && day <= today && !s.done && complete && (
          <AppButton
            disabled={busy}
            label={es ? 'Marcar como realizado' : 'Mark as completed'}
            onPress={() => void change('complete_punctual_service', { p_id: s.id })}
          />
        )}
        {!oneTime && s.amount !== null && (
          <ServiceReceipt
            key={s.id + s.paid}
            id={s.id}
            paid={s.paid}
            editable={can('ingresos_marcar_recibidos')}
            refresh={async () => {
              await reload();
              await onChanged();
            }}
          />
        )}
        {!oneTime && margin && (
          <AppText size={14}>
            {es ? 'Personal aprobado' : 'Approved labor'} {money(s.labor)} · {es ? 'Gastos' : 'Expenses'}{' '}
            {money(margin.costs)}
            {'\n'}
            {es ? 'Margen provisional' : 'Provisional margin'} {money(margin.margin)}
          </AppText>
        )}
        {!oneTime && expenseLinks(s)}
      </CardBlock>
    );
  }
  if (staffOnly)
    return (
      <View style={{ gap: 10 }}>
        {error}
        {data.services.map(card)}
      </View>
    );
  const closed = data.services.filter((s) => s.closed);
  return (
    <View style={{ marginTop: oneTime ? 0 : 14, marginBottom: oneTime ? 12 : 0, gap: 10 }}>
      {!oneTime && <AppText weight="bold">{es ? 'Servicios puntuales' : 'One-time services'}</AppText>}
      {error}
      {data.services.filter((s) => !s.closed).map(card)}
      {closed.length === data.services.length && (
        <AppText>
          {es
            ? 'Todos los servicios puntuales están en el historial.'
            : 'All one-time services are in history.'}
        </AppText>
      )}
      {!!closed.length && (
        <AppButton
          variant="outline"
          label={
            (history ? '− ' : '+ ') +
            (es ? 'Historial de servicios' : 'Service history') +
            ' (' +
            closed.length +
            ')'
          }
          onPress={() => setHistory(!history)}
        />
      )}
      {history && closed.map(card)}
    </View>
  );
}
