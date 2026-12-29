import { supabase } from './supabase';
import type { ServiceList } from './punctual';

export async function servicesFor(jobsite: string): Promise<ServiceList | null> {
  try {
    const { data, error } = await supabase.rpc('jobsite_services', { p_jobsite: jobsite });
    return error ? null : (data as ServiceList);
  } catch {
    return null;
  }
}
export async function serviceChange(
  action: 'service_receipt' | 'service_visit' | 'complete_punctual_service' | 'service_expense',
  args: Record<string, unknown>,
) {
  try {
    return !(await supabase.rpc(action, args)).error;
  } catch {
    return false;
  }
}
