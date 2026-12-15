import { useRouter, useFocusEffect } from 'expo-router';
import { useCallback, useState } from 'react';
import { View } from 'react-native';

import { AppAlert } from '../AppAlert';
import { AppButton } from '../AppButton';
import { AppField } from '../AppField';
import { AppText } from '../AppText';
import { Chip } from '../Chip';
import { FormScroll } from '../FormScroll';
import { DateField, TimeField, type Clock } from '../PickerField';
import { TopBar } from '../TopBar';
import { Builder, Totals, lineActions, draftFrom } from './QuoteEditor';
import { clock12 } from './QuoteView';
import { useQuoteStrings } from '@/i18n/useQuoteStrings';
import { useSalesStrings } from '@/i18n/useSalesStrings';
import { useStrings } from '@/i18n/useStrings';
import { dateFromKey, formatShortDate } from '@/lib/leadRules';
import { useGoBack } from '@/lib/navigation';
import {
  SCOPE_MAX,
  money,
  oneTimeFormFrom,
  computeTotals, validateLines,
  quoteActions,
  shortDate,
  statusTone,
  validateOneTime,
  type OneTimeErrors,
  type OneTimeForm,
} from '@/lib/quoteRules';
import {
  previewOneTimeQuote, ensureOneTimeQuote,
  fetchOneTimeQuote,
  newQuoteVersion,
  saveOneTimeQuote,
  sendQuote,
  type OneTimeQuote,
} from '@/lib/quotesApi';
import { usePermissions, useSession } from '@/lib/session';
import { sample, useTheme } from '@/theme';

const toClock = (t: string | null): Clock | null => {
  const m = /^(\d{1,2}):(\d{2})/.exec(t ?? '');
  return m ? { hours: Number(m[1]), minutes: Number(m[2]) } : null;
};
const fromClock = (c: Clock) => `${String(c.hours).padStart(2, '0')}:${String(c.minutes).padStart(2, '0')}`;

/**
 * Quote one-time (orden 162, D-350 (4), survey leads-fuentes-aprobado pantalla 4): precio total, fecha y hora del
 * servicio y alcance; sin tarifa mensual ni contrato mensual; walkthrough opcional. Se envía con send-quote como un
 * extra (sin SOW) y el cliente acepta o rechaza en el portal.
 */
export function OneTimeQuoteEditor({ siteId }: { siteId: string }) {
  const router = useRouter();
  const [draft, setDraft] = useState<ReturnType<typeof draftFrom> | null>(null);
  const [showErrors, setShowErrors] = useState(false);
  const goBack = useGoBack();
  const { colors } = useTheme();
  const strings = useStrings();
  const q = useQuoteStrings();
  const s = useSalesStrings();
  const { can } = usePermissions();
  const { locale } = useSession();
  const canEdit = can('quotes_editar') && can('quotes_ver_precios');
  const canSend = can('quotes_enviar');
  const [data, setData] = useState<OneTimeQuote | null>(null);
  const [form, setForm] = useState<OneTimeForm | null>(null);
  const [errors, setErrors] = useState<OneTimeErrors>({});
  const [notice, setNotice] = useState<{ tone: 'ok' | 'error' | 'warning'; text: string } | null>(null);
  const [failed, setFailed] = useState(false);
  const [busy, setBusy] = useState(false);

  const load = useCallback(async () => {
    let r = await fetchOneTimeQuote(siteId);
    if (r.ok && !r.data.quoteId && canEdit) {
      const made = await ensureOneTimeQuote(siteId);
      if (made.ok) r = await fetchOneTimeQuote(siteId);
    }
    if (!r.ok) {
      setFailed(true);
      return;
    }
    setFailed(false);
    setData(r.data);
    const v = r.data.versions[0];
    const next = v ? draftFrom(v) : null;
    if (next) {
      // Legacy drafts copied the first 200 characters of scope into one generated service.
      const [first] = next.lines.services;
      if (first?.label === 'One-time service' && first.description &&
          first.description === v.scope?.slice(0, 200) && next.lines.services.length === 1) {
        next.lines = { ...next.lines, services: [{ ...first, description: '' }] };
      }
      if (r.data.residential) {
        next.taxRate = '0';
        next.lines = { ...next.lines,
          services: next.lines.services.map(l => ({ ...l, taxable: false })),
          addons: next.lines.addons.map(l => ({ ...l, taxable: false })) };
      }
    }
    setDraft(next);
    setShowErrors(false);
    setForm(oneTimeFormFrom(r.data.versions[0] ?? null));
  }, [siteId, canEdit]);

  useFocusEffect(
    useCallback(() => {
      void load();
    }, [load]),
  );

  const latest = data?.versions[0] ?? null;
  const actions = quoteActions(latest, { edit: canEdit, send: canSend });
  const set = <K extends keyof OneTimeForm>(k: K, v: OneTimeForm[K]) => form && setForm({ ...form, [k]: v });

  const totals = draft && computeTotals(draft.lines, Number(draft.taxRate));
  const invalid = draft && validateLines(draft.lines);
  function openPdf(path: string, version: string) {
    router.push({ pathname: '/viewer', params: { source: 'quote-file', path, title: q.version(version),
      fileName: `Cid Clean - Quote ${data?.quoteNumber ?? ''} v${version}.pdf`, download: '1' } });
  }

  function ready() {
    setShowErrors(true);
    if (!form || !totals || !invalid) return false;
    const found = validateOneTime({ ...form, price: String(totals.total) });
    setErrors(found);
    return !invalid.noService && !invalid.lines.size && !Object.keys(found).length;
  }

  async function preview() {
    if (busy || !latest || !ready()) return;
    setBusy(true);
    setNotice(null);
    try {
      if (!await save()) return;
      const path = await previewOneTimeQuote(latest.id);
      if (path) openPdf(path, latest.version);
      else setNotice({ tone: 'error', text: q.errorSave });
    } finally { setBusy(false); }
  }

  async function save(): Promise<boolean> {
    setShowErrors(true);
    if (!latest || !form || !draft || invalid?.lines.size) return false;
    const r = await saveOneTimeQuote(latest.id, {
      lines: draft.lines,
      date: form.date,
      time: form.time,
      scope: form.scope,
      validDays: form.validDays,
      recipients: latest.recipients,
    });
    if (!r.ok) setNotice({ tone: 'error', text: q.errorSave });
    return r.ok;
  }

  async function onSave() {
    if (busy) return;
    setBusy(true);
    setNotice(null);
    if (await save()) {
      await load();
      setNotice({ tone: 'ok', text: q.saved });
    }
    setBusy(false);
  }

  async function onSend() {
    if (busy || !latest || !form) return;
    if (actions.edit && !ready()) return;
    if (!latest.contactEmail && latest.recipients.length === 0) {
      setNotice({ tone: 'error', text: q.oneTime.noEmail });
      return;
    }
    setBusy(true);
    setNotice(null);
    if (actions.edit && !(await save())) {
      setBusy(false);
      return;
    }
    const r = await sendQuote(latest.id);
    await load();
    setNotice(!r.ok ? { tone: 'error', text: q.errorSend } : r.data.failed > 0 ? { tone: 'warning', text: q.sentMailFailed } : { tone: 'ok', text: q.sentOk(r.data.sent) });
    setBusy(false);
  }

  async function onResend() {
    if (busy || !latest) return;
    setBusy(true);
    const r = await sendQuote(latest.id, true);
    setBusy(false);
    setNotice(!r.ok || r.data.failed > 0 ? { tone: 'error', text: q.errorSend } : { tone: 'ok', text: q.sentOk(r.data.sent) });
  }

  async function onNewVersion() {
    if (busy || !data?.quoteId) return;
    setBusy(true);
    const r = await newQuoteVersion(data.quoteId);
    if (!r.ok) setNotice({ tone: 'error', text: q.errorSave });
    await load();
    setBusy(false);
  }

  const dateText = (key: string) => {
    const d = dateFromKey(key);
    const short = formatShortDate(d, s);
    return d.getFullYear() === new Date().getFullYear() ? short : `${short} ${d.getFullYear()}`;
  };

  return (
    <View style={{ flex: 1, backgroundColor: colors.background }}>
      <TopBar title={q.oneTime.title} onBack={goBack} backLabel={strings.common.back} />
      <FormScroll contentContainerStyle={{ padding: 12, gap: 4 }} keyboardShouldPersistTaps="handled">
        {failed ? <AppAlert tone="error" text={q.errorLoad} /> : null}
        {data ? (
          <AppText size={sample.noteSize} color={colors.secondary} style={{ marginBottom: 6 }}>
            {[data.quoteNumber, data.company, data.site].filter(Boolean).join(' · ')}
          </AppText>
        ) : null}
        {latest && latest.status !== 'draft' ? (
          <View style={{ gap: 6, marginBottom: 8 }}>
            <View style={{ flexDirection: 'row', alignItems: 'center', gap: 8 }}>
              <Chip label={q.status[latest.status]} tone={statusTone(latest.status)} />
              <AppText size={sample.noteSize} color={colors.secondary}>
                {q.version(latest.version)}
              </AppText>
            </View>
            {latest.totals ? (
              <AppText weight="heavy" size={22}>
                {money(latest.totals.total)}
              </AppText>
            ) : null}
            {latest.serviceDate ? (
              <AppText size={14}>{[shortDate(`${latest.serviceDate}T12:00:00`, locale), clock12(latest.serviceTime)].filter(Boolean).join(' · ')}</AppText>
            ) : null}
            {latest.scope ? <AppText size={14}>{latest.scope}</AppText> : null}
          </View>
        ) : null}
        {data?.versions.map(v => v.pdfPath ? (
          <AppButton key={v.id} label={q.viewPdf + ' · ' + q.version(v.version)} variant="outline"
            onPress={() => openPdf(v.pdfPath!, v.version)} />
        ) : null)}
        {form && actions.edit && draft && totals ? (
          <>
            <Builder q={q} draft={draft} setDraft={setDraft} residential={data?.residential}
              suggest={{ services: [], addons: [], discounts: [] }} showErrors={showErrors} errors={invalid}
              {...lineActions(draft, setDraft, data?.residential)} />
            <Totals q={q} totals={totals} taxRate={draft.taxRate} once />
            {errors.price && !invalid?.noService ? <AppAlert tone="error" text={q.oneTime.errorPrice} /> : null}
            <DateField
              label={q.oneTime.date}
              value={form.date}
              onChange={(key) => set('date', key)}
              format={dateText}
              placeholder={strings.common.noDate}
              calendar={{ months: s.schedule.months, weekDays: s.schedule.weekDays, previousMonth: s.schedule.previousMonth, nextMonth: s.schedule.nextMonth }}
              error={errors.date ? q.oneTime.errorDate : null}
            />
            <TimeField
              label={q.oneTime.time}
              value={toClock(form.time)}
              onChange={(c) => set('time', fromClock(c))}
              format={(c) => clock12(fromClock(c))}
              placeholder={strings.common.pickTime}
              strings={{ hour: strings.common.hour, minutes: strings.common.minutes, done: strings.common.done }}
              error={errors.time ? q.oneTime.errorTime : null}
            />
            <AppField
              label={q.oneTime.scope}
              value={form.scope}
              onChangeText={(v) => set('scope', v.slice(0, SCOPE_MAX))}
              multiline
              textAlignVertical="top"
              style={{ minHeight: 96 }}
              error={errors.scope ? q.oneTime.errorScope : null}
            />
            <AppText size={sample.noteSize} color={colors.secondary} style={{ marginBottom: 8 }}>
              {q.oneTime.note}
            </AppText>
            {data?.residential ? (
              <AppText size={sample.noteSize} color={colors.secondary} style={{ marginBottom: 8 }}>
                {q.oneTime.residentialTax}
              </AppText>
            ) : null}
          </>
        ) : null}
        {notice && notice.tone !== 'ok' ? <AppAlert tone={notice.tone} text={notice.text} /> : null}
        {notice && notice.tone === 'ok' ? (
          <AppText size={sample.noteSize} color={colors.brandText} style={{ marginBottom: 8 }}>
            {notice.text}
          </AppText>
        ) : null}
        {actions.edit ? <AppButton label={q.preview + ' · PDF'} variant="outline" onPress={() => void preview()} disabled={busy} /> : null}
        {actions.edit ? <AppButton label={q.saveDraft} variant="outline" onPress={() => void onSave()} disabled={busy} /> : null}
        {actions.send ? <AppButton label={q.oneTime.send} onPress={() => void onSend()} disabled={busy} /> : null}
        {actions.resend ? <AppButton label={q.resend} variant="outline" onPress={() => void onResend()} disabled={busy} /> : null}
        {actions.newVersion ? (
          <AppButton label={latest?.status === 'expired' ? q.renew : q.newVersion} variant="outline" onPress={() => void onNewVersion()} disabled={busy} />
        ) : null}
      </FormScroll>
    </View>
  );
}
