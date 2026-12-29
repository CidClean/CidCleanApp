-- D-354 a D-356. La decisión verbal identifica al empleado, sin firma del cliente.
alter table quote_decisions add column verbal_by uuid references profiles(id),
  alter column email drop not null, drop constraint quote_decisions_accept;
alter table quote_decisions add constraint quote_decisions_accept check (
  (verbal_by is null and email is not null and
    (kind <> 'accepted' or (signer_name is not null and signer_title is not null and read_confirmed)))
  or (verbal_by is not null and kind = 'accepted' and email is null and signer_name is null
    and signer_title is null and not read_confirmed and sow_read_at is null and acceptance_text is null
    and terms_document_id is null and portal_terms_version is null)
);

create or replace function quote_acceptance_copy(p_version uuid) returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'client_email', d.email, 'signer_name', d.signer_name, 'signer_title', d.signer_title, 'accepted_at', d.created_at,
    'acceptance_text', d.acceptance_text, 'portal_terms_version', d.portal_terms_version, 'ip', d.ip, 'user_agent', d.user_agent,
    'quote_number', quote_number_label(q.number), 'address', v.snapshot->>'address', 'pdf_path', v.pdf_path,
    'total', v.total, 'decision_id', d.id)
    from quote_decisions d join quote_versions v on v.id = d.version_id join quotes q on q.id = v.quote_id
   where d.version_id = p_version and d.kind = 'accepted' and d.verbal_by is null
$$;
CREATE OR REPLACE FUNCTION public.get_site_quote(p_site uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  q quotes;
  prices boolean := has_permission('quotes_ver_precios');
  sow boolean := has_permission('sow_contratos_subir_ver');
  w walkthroughs;
  wv walkthrough_versions;
  res jsonb;
begin
  if not (has_permission('quotes_ver') or has_permission('quotes_editar') or has_permission('quotes_enviar')) then
    raise exception 'No tienes permiso para ver quotes' using errcode = '42501';
  end if;
  perform expire_quotes();
  perform jobsite_contracts_expire();
  select * into w from walkthroughs where site_id = p_site;
  select * into wv from walkthrough_versions where walkthrough_id = w.id and version = w.current_version;
  select * into q from quotes where site_id = p_site;
  if q.id is null then
    return jsonb_build_object('quote_id', null, 'walkthrough_closed', coalesce(w.current_version, 0) > 0, 'versions', '[]'::jsonb,
                              'frequency', wv.data->'frequency', 'address', nullif(btrim(wv.data->'contact'->>'address'), ''));
  end if;
  -- Quien ve el quote decidido lo da por visto en el Inicio (D-209: pendiente en el Inicio).
  update quote_versions set decision_seen_at = now()
   where quote_id = q.id and decided_at is not null and decision_seen_at is null;
  select jsonb_build_object(
    'quote_id', q.id, 'quote_number', quote_number_label(q.number),
    'cleaning_type', (select cleaning_type from leads where id = q.lead_id), 'walkthrough_closed', coalesce(w.current_version, 0) > 0,
    'frequency', wv.data->'frequency', 'address', nullif(btrim(wv.data->'contact'->>'address'), ''),
    'versions', coalesce(jsonb_agg(jsonb_build_object(
      'id', v.id, 'version', quote_version_label(v.minor), 'minor', v.minor, 'status', v.status,
      'lines', case when prices then v.lines else (
          select jsonb_build_object(
            'services', coalesce((select jsonb_agg(x - 'amount') from jsonb_array_elements(v.lines->'services') x), '[]'),
            'addons', coalesce((select jsonb_agg(x - 'amount') from jsonb_array_elements(v.lines->'addons') x), '[]'),
            'discounts', coalesce((select jsonb_agg(x - 'value') from jsonb_array_elements(v.lines->'discounts') x), '[]'))) end,
      'tax_rate', v.tax_rate, 'valid_days', v.valid_days,
      'subtotal', case when prices then v.subtotal end, 'discount', case when prices then v.discount end,
      'tax', case when prices then v.tax end, 'total', case when prices then v.total end,
      'contact_email', v.contact_email, 'recipients', to_jsonb(v.recipients),
      'has_sow', v.sow_path is not null, 'sow_path', case when sow then v.sow_path end,
      'pdf_path', case when prices then v.pdf_path end,
      'sent_at', v.sent_at, 'expires_at', v.expires_at, 'viewed_at', v.viewed_at, 'decided_at', v.decided_at, 'contract_status', quote_contract_status(v.id),
      'sent_by', (select full_name from profiles where id = v.sent_by),
      'decision', (select jsonb_build_object('kind', d.kind, 'verbal', d.verbal_by is not null, 'name', d.signer_name, 'title', d.signer_title,
                     'reason_es', r.label_es, 'reason_en', r.label_en, 'note', d.note, 'at', d.created_at, 'email', d.email)
                     from quote_decisions d left join lost_reasons r on r.id = d.reason_id where d.version_id = v.id)
    ) order by v.minor desc), '[]'::jsonb))
    into res
    from quote_versions v where v.quote_id = q.id;
  return res;
end $function$;

CREATE OR REPLACE FUNCTION public.quote_versions_json(p_quote uuid, prices boolean, sow boolean)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(jsonb_agg(jsonb_build_object(
      'id', v.id, 'version', quote_version_label(v.minor), 'minor', v.minor, 'status', v.status,
      'lines', case when prices then v.lines else (
          select jsonb_build_object(
            'services', coalesce((select jsonb_agg(x - 'amount') from jsonb_array_elements(v.lines->'services') x), '[]'),
            'addons', coalesce((select jsonb_agg(x - 'amount') from jsonb_array_elements(v.lines->'addons') x), '[]'),
            'discounts', coalesce((select jsonb_agg(x - 'value') from jsonb_array_elements(v.lines->'discounts') x), '[]'))) end,
      'tax_rate', v.tax_rate, 'valid_days', v.valid_days, 'service_date', v.service_date, 'service_time', to_char(v.service_time, 'HH24:MI'), 'scope', v.scope,
      'subtotal', case when prices then v.subtotal end, 'discount', case when prices then v.discount end,
      'tax', case when prices then v.tax end, 'total', case when prices then v.total end,
      'contact_email', v.contact_email, 'recipients', to_jsonb(v.recipients),
      'has_sow', v.sow_path is not null, 'sow_path', case when sow then v.sow_path end,
      'pdf_path', case when prices then v.pdf_path end,
      'sent_at', v.sent_at, 'expires_at', v.expires_at, 'viewed_at', v.viewed_at, 'decided_at', v.decided_at, 'contract_status', quote_contract_status(v.id),
      'sent_by', (select full_name from profiles where id = v.sent_by),
      'decision', (select jsonb_build_object('kind', d.kind, 'verbal', d.verbal_by is not null, 'name', d.signer_name, 'title', d.signer_title,
                     'reason_es', r.label_es, 'reason_en', r.label_en, 'note', d.note, 'at', d.created_at, 'email', d.email)
                     from quote_decisions d left join lost_reasons r on r.id = d.reason_id where d.version_id = v.id)
    ) order by v.minor desc), '[]'::jsonb)
    from quote_versions v where v.quote_id = p_quote
$function$;


-- Ambos canales llegan aquí después de bloquear la versión y registrar la decisión.
create function apply_quote_decision(v quote_versions, p_kind text, p_reason uuid, v_note text, p_actor uuid)
returns jsonb language plpgsql set search_path = public as $function$
declare
  q quotes;
  l leads;
  s lead_sites;
  wv walkthrough_versions;
  j jobsites;
  v_client uuid;
  v_jobsite uuid;
  v_terms uuid;
  v_open int;
  v_month date;
  v_company text;
  v_site text;
  a record;
begin
  update quote_versions set status = p_kind::quote_status, decided_at = now() where id = v.id;

  select * into q from quotes where id = v.quote_id;

  if q.kind = 'extra' then
    select * into j from jobsites where id = q.jobsite_id;
    v_company := (select name from clients where id = j.client_id);
    v_site := j.name;
    if p_kind = 'accepted' then
      v_month := month_start(coalesce(v.service_date, cc_today()));
      insert into income_expected (jobsite_id, month) values (j.id, v_month) on conflict (jobsite_id, month) do nothing;
      insert into income_extras (jobsite_id, month, amount, label, service_date, quote_version_id)
      values (j.id, v_month, v.total,
              coalesce((select string_agg(x->>'label', ', ') from jsonb_array_elements(v.lines->'services') x), 'Extra'),
              v.service_date, v.id);
      insert into change_log (actor_id, action, entity, entity_id, detail)
      values (null, 'ingreso_extra_agregado', 'jobsites', j.id,
              jsonb_build_object('name', j.name, 'month', v_month, 'amount', v.total, 'version', quote_version_label(v.minor)));
    end if;
    insert into change_log (actor_id, action, entity, entity_id, detail)
    values (p_actor, case p_kind when 'accepted' then 'quote_aceptado' when 'rejected' then 'quote_rechazado'
                              else 'quote_cambios_pedidos' end,
            'quotes', q.id, jsonb_build_object('version', quote_version_label(v.minor), 'company', v_company, 'extra', true));
    return jsonb_build_object(
      'kind', p_kind, 'company', v_company, 'site', v_site, 'version', quote_version_label(v.minor), 'lead_id', null,
      'quote_id', q.id, 'jobsite_id', null, 'extra', true, 'extra_jobsite_id', j.id, 'sow_path', v.sow_path,
      'sender_email', (select email from profiles where id = v.sent_by),
      'sender_language', (select language from profiles where id = v.sent_by))
    || case when p_kind = 'accepted' then coalesce(quote_acceptance_copy(v.id), '{}'::jsonb) else '{}'::jsonb end;
  end if;

  select * into l from leads where id = q.lead_id for update;
  select * into s from lead_sites where id = q.site_id;

  -- Orden 162 (D-350 (4)): al aceptar un one-time nace el cliente (la persona si es residencial), un jobsite marcado
  -- one-time sin tarifa mensual ni contrato mensual, una sola visita en el Schedule en la fecha y hora del servicio y
  -- el ingreso único del mes del servicio. Rechazar o pedir cambios siguen como el quote del sitio (abajo).
  if q.kind = 'one_time' and p_kind = 'accepted' then
    select id into v_client from clients where lead_id = l.id;
    if v_client is null then
      insert into clients (lead_id, name, phone, email, address_line1, address_line2, city, state, zip, created_by)
      values (l.id, lead_display_name(l.company, l.contact_name), nullif(btrim(l.phone), ''), nullif(lower(btrim(l.email)), ''),
              s.address_line1, s.address_line2, s.city, s.state, s.zip, v.sent_by)
      returning id into v_client;
      insert into change_log (actor_id, action, entity, entity_id, detail)
      values (null, 'cliente_creado', 'clients', v_client, jsonb_build_object('company', lead_display_name(l.company, l.contact_name)));
    end if;
    select id into v_jobsite from jobsites where site_id = s.id for update;
    if v_jobsite is null then
      insert into jobsites (client_id, site_id, name, address, address_line1, address_line2, city, state, zip,
                            contact_name, contact_phone, contact_email, created_by, cleaning_type,
                            contract_status, contract_accepted_at, start_date, one_time, one_time_on)
      values (v_client, s.id, lead_site_label(s.name, coalesce(format_address(s.address_line1, s.address_line2, s.city, s.state, s.zip), s.address)),
              coalesce(format_address(s.address_line1, s.address_line2, s.city, s.state, s.zip), s.address, 'Naples, FL'),
              s.address_line1, s.address_line2, s.city, s.state, s.zip,
              nullif(btrim(l.contact_name), ''), nullif(btrim(l.phone), ''), coalesce(v.contact_email, nullif(lower(btrim(l.email)), '')),
              v.sent_by, l.cleaning_type, 'both_signed', now(), v.service_date, true, v.service_date)
      returning id into v_jobsite;
      insert into change_log (actor_id, action, entity, entity_id, detail)
      values (null, 'jobsite_creado', 'jobsites', v_jobsite,
              jsonb_build_object('company', lead_display_name(l.company, l.contact_name), 'name', s.name, 'one_time', true));
    else
      update jobsites set one_time = true, one_time_on = v.service_date, start_date = v.service_date,
                          status = 'active', contract_status = 'both_signed', contract_accepted_at = now()
       where id = v_jobsite;
    end if;
    -- Una sola visita (como "agregar visita" del Schedule, D-230: 120 min por defecto; el personal se asigna allí).
    if v.service_date is not null then
      insert into visits (jobsite_id, starts_at, minutes, local_date, generated, edited, created_by)
      values (v_jobsite, (v.service_date + coalesce(v.service_time, time '09:00')) at time zone cc_tz(), 120,
              v.service_date, false, true, null);
      insert into change_log (actor_id, action, entity, entity_id, detail)
      values (null, 'visita_agregada', 'jobsites', v_jobsite,
              jsonb_build_object('name', lead_site_label(s.name, s.address), 'day', v.service_date, 'minutos', 120, 'one_time', true));
    end if;
    -- Ingreso único el mes del servicio (como un extra); sin tarifa mensual (jobsite_rates), no hay ingreso mensual.
    v_month := month_start(coalesce(v.service_date, cc_today()));
    insert into income_expected (jobsite_id, month) values (v_jobsite, v_month) on conflict (jobsite_id, month) do nothing;
    insert into income_extras (jobsite_id, month, amount, label, service_date, quote_version_id)
    values (v_jobsite, v_month, v.total, 'One-time service', v.service_date, v.id);
    insert into change_log (actor_id, action, entity, entity_id, detail)
    values (null, 'ingreso_extra_agregado', 'jobsites', v_jobsite,
            jsonb_build_object('name', lead_site_label(s.name, s.address), 'month', v_month, 'amount', v.total,
                               'version', quote_version_label(v.minor), 'one_time', true));
    if l.status <> 'won' then update leads set status = 'won' where id = l.id; end if;
    insert into change_log (actor_id, action, entity, entity_id, detail)
    values (p_actor, 'quote_aceptado', 'quotes', q.id,
            jsonb_build_object('version', quote_version_label(v.minor), 'company', lead_display_name(l.company, l.contact_name), 'one_time', true));
    return jsonb_build_object(
      'kind', p_kind, 'company', lead_display_name(l.company, l.contact_name), 'site', lead_site_label(s.name, s.address),
      'version', quote_version_label(v.minor), 'lead_id', l.id, 'quote_id', q.id, 'jobsite_id', v_jobsite, 'extra', false,
      'one_time', true, 'sow_path', null,
      'sender_email', (select email from profiles where id = v.sent_by),
      'sender_language', (select language from profiles where id = v.sent_by))
      || coalesce(quote_acceptance_copy(v.id), '{}'::jsonb);
  end if;

  if p_kind = 'accepted' then
    -- Nace el Cliente (uno por lead) con este Jobsite (D-209).
    select id into v_client from clients where lead_id = l.id;
    if v_client is null then
      -- D-319 (3): nace con el teléfono y el correo del lead y con la dirección del primer sitio (la del walkthrough
      -- si la tiene completa; si no, la del sitio del lead), todo editable después.
      select * into wv from walkthrough_versions where walkthrough_id = q.walkthrough_id and version = v.walkthrough_version;
      a := walkthrough_address_parts(wv.data, s);
      insert into clients (lead_id, name, phone, email, address_line1, address_line2, city, state, zip, created_by)
      values (l.id, lead_display_name(l.company, l.contact_name), nullif(btrim(l.phone), ''), nullif(lower(btrim(l.email)), ''),
              a.line1, a.line2, a.city, a.state, a.zip, v.sent_by)
      returning id into v_client;
      insert into change_log (actor_id, action, entity, entity_id, detail)
      values (null, 'cliente_creado', 'clients', v_client, jsonb_build_object('company', lead_display_name(l.company, l.contact_name)));
    end if;
    select * into wv from walkthrough_versions where walkthrough_id = q.walkthrough_id and version = v.walkthrough_version;
    a := walkthrough_address_parts(wv.data, s);
    -- D-283: si el sitio ya tiene jobsite (versión nueva tras "Requiere actualización"), se reabre el plazo de 15 días.
    select id into v_jobsite from jobsites where site_id = s.id for update;
    if v_jobsite is null then
      -- D-319: el jobsite toma la dirección completa (partes), sq ft, tipo de lugar, horario de servicio y horas
      -- estimadas por visita del walkthrough (data->'site', orden 111).
      insert into jobsites (client_id, site_id, name, address, address_line1, address_line2, city, state, zip,
                            sqft, facility_type, service_schedule, est_hours_per_visit,
                            contact_name, contact_phone, contact_email, frequency,
                            walkthrough_id, walkthrough_version, created_by, cleaning_type, contract_status, contract_accepted_at)
      values (v_client, s.id, lead_site_label(s.name, coalesce(format_address(a.line1, a.line2, a.city, a.state, a.zip), s.address)),
              coalesce(format_address(a.line1, a.line2, a.city, a.state, a.zip),
                       nullif(btrim(wv.data->'contact'->>'address'), ''), s.address, 'Naples, FL'),
              a.line1, a.line2, a.city, a.state, a.zip,
              coalesce(walkthrough_site_int(wv.data, 'sqft'), s.sqft),
              coalesce(nullif(wv.data->'site'->>'facilityType', ''), s.facility_type),
              nullif(left(btrim(coalesce(wv.data->'site'->>'schedule', '')), 200), ''),
              walkthrough_site_hours(wv.data),
              nullif(btrim(wv.data->'contact'->>'contactName'), ''), nullif(btrim(wv.data->'contact'->>'phone'), ''),
              coalesce(nullif(lower(btrim(wv.data->'contact'->>'email')), ''), v.contact_email),
              wv.data->'frequency', q.walkthrough_id, v.walkthrough_version, v.sent_by, l.cleaning_type, 'pending', now())
      returning id into v_jobsite;
      insert into jobsite_rates (jobsite_id, monthly_rate, quote_version_id, set_by) values (v_jobsite, v.total, v.id, v.sent_by);
      insert into change_log (actor_id, action, entity, entity_id, detail)
      values (null, 'jobsite_creado', 'jobsites', v_jobsite, jsonb_build_object('company', lead_display_name(l.company, l.contact_name), 'name', s.name));
    else
      update jobsites set contract_status = 'pending', contract_accepted_at = now(), cleaning_type = l.cleaning_type
       where id = v_jobsite;
      update jobsite_rates set monthly_rate = v.total, quote_version_id = v.id, set_by = v.sent_by, set_at = now()
       where jobsite_id = v_jobsite;
      insert into change_log (actor_id, action, entity, entity_id, detail)
      values (null, 'contrato_pendiente', 'jobsites', v_jobsite, jsonb_build_object('company', lead_display_name(l.company, l.contact_name), 'name', s.name,
              'version', quote_version_label(v.minor)));
    end if;
    if l.status <> 'won' then
      update leads set status = 'won' where id = l.id;
    end if;
  elsif p_kind = 'changes_requested' then
    if l.status not in ('won', 'lost') then update leads set status = 'negotiation' where id = l.id; end if;
  else
    -- Perdido solo cuando no queda ningún sitio abierto (D-209): todos con su último quote rechazado.
    select count(*) into v_open
      from lead_sites ls
      left join quotes qq on qq.site_id = ls.id
      left join lateral (select status from quote_versions x where x.quote_id = qq.id order by x.minor desc limit 1) lv on true
     where ls.lead_id = l.id and (lv.status is null or lv.status <> 'rejected');
    if v_open = 0 and l.status not in ('won', 'lost') then
      update leads set status = 'lost', lost_reason_id = p_reason, lost_note = v_note where id = l.id;
    end if;
  end if;

  insert into change_log (actor_id, action, entity, entity_id, detail)
  values (p_actor, case p_kind when 'accepted' then 'quote_aceptado' when 'rejected' then 'quote_rechazado'
                            else 'quote_cambios_pedidos' end,
          'quotes', q.id, jsonb_build_object('version', quote_version_label(v.minor), 'company', lead_display_name(l.company, l.contact_name)));

  return jsonb_build_object(
    'kind', p_kind, 'company', lead_display_name(l.company, l.contact_name), 'site', lead_site_label(s.name, s.address),
    'version', quote_version_label(v.minor), 'lead_id', l.id, 'quote_id', q.id, 'jobsite_id', v_jobsite, 'extra', false,
    'sow_path', v.sow_path,
    'sender_email', (select email from profiles where id = v.sent_by),
    'sender_language', (select language from profiles where id = v.sent_by))
    || case when p_kind = 'accepted' then coalesce(quote_acceptance_copy(v.id), '{}'::jsonb) else '{}'::jsonb end;
end $function$;

revoke all on function apply_quote_decision(quote_versions,text,uuid,text,uuid) from public, anon, authenticated;

CREATE OR REPLACE FUNCTION public.portal_decide(p_session_hash text, p_kind text, p_name text, p_title text, p_reason uuid, p_note text, p_read_confirmed boolean, p_ip text, p_user_agent text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  ses quote_portal_sessions;
  v quote_versions;
  v_terms uuid;
  v_note text := nullif(btrim(coalesce(p_note, '')), '');
begin
  perform expire_quotes();
  select * into ses from quote_portal_sessions where token_hash = p_session_hash and expires_at > now();
  if ses.token_hash is null then raise exception 'Sesión vencida' using errcode = '42501'; end if;
  select * into v from quote_versions where id = ses.version_id for update;
  if v.status not in ('sent', 'viewed') then raise exception 'El quote ya no está abierto' using errcode = '22023'; end if;
  if p_kind not in ('accepted', 'rejected', 'changes_requested') then raise exception 'Decisión no válida' using errcode = '22023'; end if;
  if v_note is not null and length(v_note) > 2000 then raise exception 'Nota muy larga' using errcode = '22023'; end if;
  if p_reason is not null and not exists (select 1 from lost_reasons where id = p_reason and active) then
    raise exception 'Motivo no válido' using errcode = '22023';
  end if;
  if p_kind = 'accepted' then
    -- D-283: solo dentro de los 30 días desde el envío (además de expire_quotes).
    if quote_accept_until(v) is null or now() >= quote_accept_until(v) then
      raise exception 'El quote venció' using errcode = '22023';
    end if;
    -- D-239: sin SOW (quote de extra) no hay nada que abrir.
    if v.sow_path is not null and ses.sow_opened_at is null then raise exception 'Abre el SOW para poder continuar' using errcode = '22023'; end if;
    if not coalesce(p_read_confirmed, false) or btrim(coalesce(p_name, '')) = '' or btrim(coalesce(p_title, '')) = ''
       or length(p_name) > 120 or length(p_title) > 120 then
      raise exception 'Faltan datos para aceptar' using errcode = '22023';
    end if;
  elsif p_kind = 'rejected' and p_reason is null then
    raise exception 'Falta el motivo' using errcode = '22023';
  elsif p_kind = 'changes_requested' and p_reason is null and v_note is null then
    raise exception 'Falta el motivo o la nota' using errcode = '22023';
  end if;

  select id into v_terms from terms_documents where kind = 'portal' order by version desc limit 1;
  insert into quote_decisions (version_id, kind, email, signer_name, signer_title, reason_id, note, sow_read_at,
                               read_confirmed, terms_document_id, ip, user_agent,
                               portal_terms_version, acceptance_text)
  values (v.id, p_kind, ses.email, nullif(btrim(coalesce(p_name, '')), ''), nullif(btrim(coalesce(p_title, '')), ''),
          p_reason, v_note, ses.sow_opened_at, coalesce(p_read_confirmed, false),
          case when p_kind = 'accepted' then v_terms end, left(p_ip, 100), left(p_user_agent, 400),
          case when p_kind = 'accepted' and quote_acceptance_text(v.id) is not null then '1.0' end,
          case when p_kind = 'accepted' then quote_acceptance_text(v.id) end);
  return apply_quote_decision(v, p_kind, p_reason, v_note, null);
end $function$;

create function accept_quote_verbally(p_version uuid) returns void
language plpgsql security definer set search_path = public as $$
declare
  v quote_versions;
  actor uuid := current_profile_id();
begin
  if actor is null or is_admin_role() is not true then
    raise exception 'Solo administradores' using errcode = '42501';
  end if;
  select * into v from quote_versions where id = p_version for update;
  if v.id is null or v.status not in ('sent','viewed') or v.sent_at is null
     or quote_accept_until(v) is null or clock_timestamp() >= quote_accept_until(v)
     or not exists (select 1 from quotes where id = v.quote_id and kind in ('site','one_time'))
     or exists (select 1 from quote_versions newer where newer.quote_id = v.quote_id and newer.minor > v.minor)
  then raise exception 'Se requiere el último quote enviado y vigente' using errcode = '22023';
  end if;
  insert into quote_decisions(version_id, kind, verbal_by) values (v.id, 'accepted', actor);
  perform apply_quote_decision(v, 'accepted', null, null, actor);
end $$;
revoke all on function accept_quote_verbally(uuid) from public, anon;
grant execute on function accept_quote_verbally(uuid) to authenticated;
