import { useState } from 'react';
import { View } from 'react-native';
import { AppButton } from '../AppButton';
import { AppField } from '../AppField';
import { AppText } from '../AppText';
import { KeyDateField } from '../UsDateField';
import { useSession } from '@/lib/session';
import { todayKey } from '@/lib/accountingRules';
import { serviceChange } from '@/lib/punctualApi';

export function ServiceReceipt({
  id,
  paid,
  editable,
  refresh,
}: {
  id: string;
  paid: string | null;
  editable: boolean;
  refresh: () => Promise<void>;
}) {
  const es = useSession().locale === 'es';
  const [open, setOpen] = useState(false);
  const [date, setDate] = useState<string | null>(paid ?? todayKey());
  const [reason, setReason] = useState('');
  const [busy, setBusy] = useState(false);
  const [failed, setFailed] = useState(false);
  async function save(on: string | null) {
    if (busy || (paid && !reason.trim())) return;
    setBusy(true);
    const ok = await serviceChange('service_receipt', {
      p_id: id,
      p_previous: paid,
      p_on: on,
      p_reason: reason.trim() || null,
    });
    setFailed(!ok);
    if (ok) {
      setOpen(false);
      setReason('');
    }
    await refresh();
    setBusy(false);
  }
  return (
    <View style={{ gap: 8 }}>
      <AppText size={14}>
        {paid ? (es ? 'Cobrado · ' : 'Paid · ') + paid : es ? 'Pendiente de cobro' : 'Payment pending'}
      </AppText>
      {editable && (
        <AppButton
          variant="outline"
          disabled={busy}
          onPress={() => {
            setOpen(!open);
            setDate(paid ?? todayKey());
            setFailed(false);
            setReason('');
          }}
          label={
            open
              ? es
                ? 'Cancelar'
                : 'Cancel'
              : paid
                ? es
                  ? 'Corregir cobro'
                  : 'Correct payment'
                : es
                  ? 'Registrar cobro'
                  : 'Record payment'
          }
        />
      )}
      {editable && open && (
        <>
          <KeyDateField label={es ? 'Fecha de cobro' : 'Payment date'} value={date} onChange={setDate} />
          {!!paid && (
            <AppField
              label={es ? 'Motivo de corrección' : 'Reason for correction'}
              value={reason}
              onChangeText={setReason}
            />
          )}
          {failed && (
            <AppText>{es ? 'Revisa el estado y la fecha del cobro.' : 'Check payment status and date.'}</AppText>
          )}
          <AppButton
            label={es ? 'Guardar cobro' : 'Save payment'}
            disabled={busy || !date || date === paid || date > todayKey() || (!!paid && !reason.trim())}
            onPress={() => void save(date)}
          />
          {!!paid && (
            <AppButton
              variant="outline"
              label={es ? 'Revertir cobro' : 'Reverse payment'}
              disabled={busy || !reason.trim()}
              onPress={() => void save(null)}
            />
          )}
        </>
      )}
    </View>
  );
}
