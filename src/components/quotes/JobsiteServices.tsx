import { useFocusEffect, useRouter } from 'expo-router';
import { useCallback, useState } from 'react';
import { View } from 'react-native';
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
  jobsite,
  oneTime,
  active,
  onChanged,
}: {
  onChanged: () => Promise<void>;
  jobsite: string;
  oneTime: boolean;
  active: boolean;
}) {
  const router = useRouter();
  const { can, isSuperAdmin } = usePermissions();
  const { locale, profile } = useSession();
  const es = locale === 'es';
  const [data, setData] = useState<ServiceList | null>(null);
  const [busy, setBusy] = useState(false);
  const [failed, setFailed] = useState(false);
  const [history, setHistory] = useState(false);
  const [costs, setCosts] = useState<string | null>(null);
  const reload = useCallback(async () => {
    const result = await servicesFor(jobsite);
    setData(result);
    if (!result) setFailed(true);
  }, [jobsite]);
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
    await reload();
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
  const error = failed ? (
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
  function card(s: Service) {
    const state = serviceState(s, today),
      margin = serviceMargin(s);
    const visit = s.visit,
      day = s.day;
    return (
      <CardBlock key={s.id} style={{ paddingVertical: 14, gap: 10 }}>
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
        {quotes && (s.kind === 'extra' || (lead && site)) && (
          <AppButton
            variant="outline"
            label={'Quote · ' + s.version}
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
        {visit && day && schedule && (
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
        {s.amount !== null && (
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
        {margin && (
          <AppText size={14}>
            {es ? 'Personal aprobado' : 'Approved labor'} {money(s.labor)} · {es ? 'Gastos' : 'Expenses'}{' '}
            {money(margin.costs)}
            {'\n'}
            {es ? 'Margen provisional' : 'Provisional margin'} {money(margin.margin)}
          </AppText>
        )}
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
                        void change('service_expense', { p_service: s.id, p_expense: e.id, p_attach: !e.linked })
                      }
                    />
                  </View>
                ))}
              </>
            )}
          </>
        )}
      </CardBlock>
    );
  }
  const closed = data.services.filter((s) => s.closed);
  return (
    <View style={{ marginTop: 14, gap: 10 }}>
      <AppText weight="bold">{es ? 'Servicios puntuales' : 'One-time services'}</AppText>
      {error}
      {data.services.filter((s) => !s.closed).map(card)}
      {closed.length === data.services.length && (
        <AppText>
          {es ? 'Todos los servicios puntuales están en el historial.' : 'All one-time services are in history.'}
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
      {active &&
        oneTime &&
        data.commercial &&
        lead &&
        site &&
        quotes &&
        (data.walked || can('walkthroughs_hacer')) && (
          <AppButton
            variant="outline"
            label={
              data.walked
                ? es
                  ? 'Quote recurrente'
                  : 'Recurring quote'
                : es
                  ? 'Walkthrough para servicio recurrente'
                  : 'Walkthrough for recurring service'
            }
            onPress={() =>
              data.walked
                ? router.push({ pathname: '/leads/[id]/quote/[siteId]', params: { id: lead, siteId: site } })
                : router.push({ pathname: '/walkthrough/new', params: { lead, site } })
            }
          />
        )}
      {lead && can('leads_editar') && (
        <AppButton
          variant="outline"
          label={es ? 'Otra ubicación' : 'Another location'}
          onPress={() => router.push({ pathname: '/leads/[id]/new-site', params: { id: lead } })}
        />
      )}
    </View>
  );
}
