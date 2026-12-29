import { AddressReviewNote } from '@/components/AddressFields';
import { useAddressStrings } from '@/i18n/useAddressStrings';
import { emptyAddress, hasAddressErrors, type AddressErrors } from '@/lib/address';
import { Redirect, useFocusEffect, useLocalSearchParams, useRouter } from 'expo-router';
import { useCallback, useState } from 'react';
import { StyleSheet, View } from 'react-native';

import { FormScroll } from '@/components/FormScroll';
import { CardBlock } from '@/components/bento/Card';
import { AppAlert } from '@/components/AppAlert';
import { AppButton } from '@/components/AppButton';
import { AppText } from '@/components/AppText';
import { Checkbox } from '@/components/Checkbox';
import { Chip } from '@/components/Chip';
import { ClientFields, clientPayload, clientPhoneOk, clientAddressErrors, type ClientForm } from '@/components/clients/ClientFields';
import { formatPhone } from '@/lib/phone';
import { ListRow } from '@/components/ListRow';
import { BackHeader } from '@/components/bento/Header';
import { MainCard } from '@/components/bento/MainCard';
import { SendEmailBlock } from '@/components/sales/SendEmailBlock';
import { useSalesStrings } from '@/i18n/useSalesStrings';
import { useClientsStrings } from '@/i18n/useClientsStrings';
import { useStrings } from '@/i18n/useStrings';
import { canCreateLegacy, canEditClientData, canSeeAccounts, statusTone, type Client, type Jobsite } from '@/lib/clientRules';
import { fetchClient, fetchClientContracts, fetchJobsites, setClientAccountProvider, updateClient, type ClientContractDoc } from '@/lib/clientsApi';
import { useGoBack } from '@/lib/navigation';
import { usePermissions, useSession } from '@/lib/session';
import { sample, useTheme } from '@/theme';

/**
 * Cliente (D-210, diseño bajo D-208): encabezado con el nombre y la ficha "Previo a la app" si aplica; filas con los
 * datos de la empresa; "Editar" en la barra (como D-174); sus jobsites como en Cuentas. "Agregar jobsite" solo en
 * clientes previos: los demás jobsites nacen al aceptar un quote.
 */
export default function ClientScreen() {
  const { id } = useLocalSearchParams<{ id: string }>();
  const router = useRouter();
  const goBack = useGoBack();
  const { colors } = useTheme();
  const strings = useStrings();
  const c = useClientsStrings();
  const s = useSalesStrings();
  const { access, can } = usePermissions();
  const { locale } = useSession();
  const [client, setClient] = useState<Client | null>(null);
  const [jobsites, setJobsites] = useState<Jobsite[]>([]);
  const [contracts, setContracts] = useState<ClientContractDoc[]>([]);
  const [failed, setFailed] = useState(false);
  const [form, setForm] = useState<ClientForm | null>(null);
  const [nameError, setNameError] = useState(false);
  const [phoneError, setPhoneError] = useState(false);
  const [saveError, setSaveError] = useState(false);
  const [saving, setSaving] = useState(false);
  const addressT = useAddressStrings();
  const [addressErrors, setAddressErrors] = useState<AddressErrors>({});
  const [providerError, setProviderError] = useState(false);

  const load = useCallback(async () => {
    const [cl, js] = await Promise.all([fetchClient(id), fetchJobsites(id)]);
    if (!cl.ok) {
      setFailed(true);
      return;
    }
    setFailed(false);
    setClient(cl.data);
    if (js.ok) {
      setJobsites(js.data);
      const docs = await fetchClientContracts(Object.fromEntries(js.data.map((j) => [j.id, j.name])));
      setContracts(docs.ok ? docs.data : []);
    }
  }, [id]);

  useFocusEffect(
    useCallback(() => {
      void load();
    }, [load]),
  );

  if (!canSeeAccounts(access)) return <Redirect href="/" />;

  async function save() {
    if (!form || saving) return;
    const missing = form.name.trim() === '';
    const badPhone = !clientPhoneOk(form);
    setNameError(missing);
    setPhoneError(badPhone);
    const addrErrors = clientAddressErrors(form);
    setAddressErrors(addrErrors);
    if (missing || badPhone || hasAddressErrors(addrErrors)) return;
    setSaving(true);
    setSaveError(false);
    const result = await updateClient(id, clientPayload(form));
    setSaving(false);
    if (!result.ok) {
      setSaveError(true);
      return;
    }
    setForm(null);
    await load();
  }

  async function toggleProvider(value: boolean) {
    if (!client || saving) return;
    setSaving(true);
    setProviderError(false);
    const r = await setClientAccountProvider(client.id, value);
    setSaving(false);
    if (!r.ok) {
      setProviderError(true);
      return;
    }
    await load();
  }

  const editAction =
    client && canEditClientData(access)
      ? form
        ? { label: strings.common.cancel, accessibilityLabel: strings.common.cancel, onPress: () => setForm(null) }
        : {
            label: strings.common.edit,
            accessibilityLabel: strings.common.edit,
            onPress: () =>
              setForm({ name: client.name, phone: formatPhone(client.phone), email: client.email ?? '', ...(client.addressParts ?? emptyAddress()), notes: client.notes ?? '' }),
          }
      : undefined;

  const value = (v: string | null) => (v && v.trim() !== '' ? v : c.client.none);

  return (
    <View style={{ flex: 1, backgroundColor: colors.background }}>
      <BackHeader onBack={goBack} backLabel={strings.common.back} action={editAction} />
      <FormScroll contentContainerStyle={{ paddingHorizontal: 16, paddingTop: 4, paddingBottom: 16 }} keyboardShouldPersistTaps="handled">
        {failed && !client ? <AppAlert tone="error" text={c.client.errorLoad} /> : null}
        {client ? (
          <>
            {/* D-226: tarjeta principal de marca con Llamar y Correo. */}
            <MainCard
              title={client.name}
              subtitle={`${c.client.barTitle} · ${c.list.jobsitesCount(jobsites.length)}`}
              chip={client.accountProvider ? c.accountProvider : client.legacy ? c.legacy : undefined}
              contact={{
                phone: client.phone,
                email: client.email,
                callLabel: s.detail.call,
                mailLabel: s.detail.mail,
                // Orden 132 (D-332 (5) por coherencia, D-200): Correo abre las plantillas del cliente.
                onMail: () => router.push({ pathname: '/send-email', params: { kind: 'client', id: client.id } }),
              }}
            />
            {form ? (
              <>
                <ClientFields form={form} onChange={setForm} c={c} nameError={nameError} phoneError={phoneError} addressErrors={addressErrors} />
                {saveError ? <AppAlert tone="error" text={c.client.errorSave} /> : null}
                <AppButton label={strings.common.save} onPress={() => void save()} disabled={saving} />
              </>
            ) : (
              <>
                <CardBlock>
                <ListRow title={c.client.phone} detail={client.phone ? formatPhone(client.phone) : c.client.none} />
                <ListRow title={c.client.email} detail={value(client.email)} />
                <ListRow title={c.client.address} detail={value(client.address)} />
                <ListRow title={c.client.notes} detail={value(client.notes)} last />
                </CardBlock>
                {/* D-301: dirección vieja sin separar. */}
                {client.addressNeedsReview ? <AddressReviewNote t={addressT} onEdit={editAction?.onPress} /> : null}
                {/* Orden 120 (D-321, D-323): Enviar correo con plantilla de clientes y su línea de tiempo. */}
                <SendEmailBlock kind="client" id={client.id} />
                {canEditClientData(access) ? (
                  <View style={{ marginTop: 10 }}>
                    <Checkbox label={c.accountProvider} checked={!!client.accountProvider} onChange={(v) => void toggleProvider(v)} />
                    <AppText size={sample.noteSize} color={colors.secondary} style={{ marginTop: 4 }}>
                      {c.accountProviderNote}
                    </AppText>
                    {providerError ? <AppAlert tone="error" text={c.accountProviderError} /> : null}
                  </View>
                ) : null}
                <AppText size={sample.labelSize} color={colors.secondary} style={styles.section}>
                  {c.client.jobsites}
                </AppText>
                {jobsites.length === 0 ? (
                  <AppText size={sample.noteSize} color={colors.secondary}>
                    {c.list.noJobsites}
                  </AppText>
                ) : null}
                {jobsites.length > 0 ? (
                <CardBlock>
                {jobsites.map((j, i) => (
                  <ListRow
                    key={j.id}
                    title={j.name}
                    detail={j.address}
                    right={<Chip label={j.oneTime && j.status === "active" ? c.list.oneTime : c.status[j.status]} tone={statusTone(j.status)} />}
                    last={i === jobsites.length - 1}
                    onPress={() => router.push({ pathname: '/jobsites/[id]', params: { id: j.id } })}
                  />
                ))}
                </CardBlock>
                ) : null}
                {/* D-319 (7): el contrato firmado se abre y se descarga también desde el cliente. */}
                {contracts.length > 0 ? (
                  <>
                    <AppText size={sample.labelSize} color={colors.secondary} style={styles.section}>
                      {c.client.contracts}
                    </AppText>
                    <CardBlock>
                      {contracts.map((d, i) => (
                        <ListRow
                          key={d.id}
                          title={c.client.contractRow(d.jobsite)}
                          detail={`v${d.version}`}
                          chevron
                          last={i === contracts.length - 1}
                          onPress={() =>
                            router.push({ pathname: '/viewer', params: { source: 'jobsite', documentId: d.id, title: c.client.contractRow(d.jobsite), download: '1' } })
                          }
                        />
                      ))}
                    </CardBlock>
                  </>
                ) : null}
                {client.leadId && can("leads_ver") && can("leads_editar") ? (
                  <AppButton variant="outline" label={locale === "es" ? "Otra ubicación" : "Another location"}
                    onPress={() => router.push({ pathname: "/leads/[id]/new-site", params: { id: client.leadId! } })} />
                ) : null}
                {(client.legacy || client.accountProvider) && canCreateLegacy(access) ? (
                  <View style={{ marginTop: 12 }}>
                    <AppButton
                      label={c.client.addJobsite}
                      variant="outline"
                      icon="plus"
                      onPress={() => router.push({ pathname: '/jobsites/new', params: { client: client.id } })}
                    />
                  </View>
                ) : null}
              </>
            )}
          </>
        ) : null}
      </FormScroll>
    </View>
  );
}

const styles = StyleSheet.create({
  header: { flexDirection: 'row', alignItems: 'center', gap: 8, marginBottom: 8 },
  section: { marginTop: 14, marginBottom: 2 },
});
