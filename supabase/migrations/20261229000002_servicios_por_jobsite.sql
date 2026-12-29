-- D-359. El total de cada versión aceptada se conserva. El recibo base sigue en income_expected.
alter table income_extras
 add column visit_id uuid unique references visits(id) on delete set null,
 add column paid_on date,
 add column paid_by uuid references profiles(id),
 add column completed_at timestamptz,
 add column completed_by uuid references profiles(id),
 add column unscheduled_time boolean not null default false;
alter table expenses add column service_id uuid references income_extras(id) on delete set null;
create index expenses_service on expenses(service_id) where service_id is not null;

-- Reconstruir únicamente lo que el cálculo previo ya consideraba cobrado.
update income_extras x set paid_on=e.received_on, paid_by=e.received_by
 from income_expected e where x.jobsite_id=e.jobsite_id and x.month=e.month
 and e.received and x.created_at<=e.received_at;
-- Solo si existe una única visita inequívoca para el one-time original.
update income_extras x set visit_id=(
 select (array_agg(v.id))[1] from visits v where v.jobsite_id=x.jobsite_id
 and v.local_date=x.service_date and not v.removed and not v.generated having count(*)=1)
 from quote_versions qv join quotes q on q.id=qv.quote_id
 where qv.id=x.quote_version_id and q.kind='one_time';

create or replace function income_figures(e income_expected, out base numeric, out extras numeric, out total numeric, out received numeric)
language sql stable security definer set search_path=public as $$
 select coalesce(e.adjusted_amount,e.amount,0), coalesce(sum(x.amount),0),
 coalesce(e.adjusted_amount,e.amount,0)+coalesce(sum(x.amount),0),
 (case when e.received then coalesce(e.adjusted_amount,e.amount,0) else 0 end)
 + coalesce(sum(x.amount) filter(where x.paid_on is not null),0)
 from income_extras x where x.jobsite_id=e.jobsite_id and x.month=e.month
$$;

-- Un recibo solo afecta a un servicio. La fecha anterior protege contra ediciones concurrentes.
create function service_receipt(p_id uuid,p_previous date,p_on date,p_reason text default null)
returns void language plpgsql security definer set search_path=public as $$
declare x income_extras;
begin
 if not coalesce(has_permission('ingresos_marcar_recibidos') and has_permission('ingresos_ver_registrar') and has_permission('clientes_ver_tarifa'),false)
 then raise insufficient_privilege; end if;
 select * into strict x from income_extras where id=p_id for update;
 if x.paid_on is distinct from p_previous or p_on>cc_today() or
   (x.paid_on is not null and nullif(trim(p_reason),'') is null) or length(p_reason)>500
 then raise exception 'Revisa la fecha y el motivo de corrección' using errcode='22023'; end if;
 if p_on is not distinct from x.paid_on then return; end if;
 update income_extras set paid_on=p_on,paid_by=case when p_on is not null then current_profile_id() end where id=x.id;
 insert into change_log(actor_id,action,entity,entity_id,detail)
 values(current_profile_id(),case when p_on is null then 'ingreso_pendiente' else 'ingreso_recibido' end,'jobsites',x.jobsite_id,
 jsonb_build_object('service',x.id,'month',x.month,'previous',x.paid_on,'fecha',p_on,'reason',p_reason));
end $$;

create function complete_punctual_service(p_id uuid) returns void
language plpgsql security definer set search_path=public as $$
declare x income_extras; v visits;
begin
 if not coalesce(is_admin_role() and has_permission('clientes_ver') and
 (has_permission('schedule_ver_editar') or has_permission('work_aprobar')),false) then raise insufficient_privilege; end if;
 select * into strict x from income_extras where id=p_id for update;
 select * into strict v from visits where id=x.visit_id and jobsite_id=x.jobsite_id and not removed for update;
 if v.local_date>cc_today() then raise exception 'Visita futura' using errcode='22023'; end if;
 if v.approved_at is not null or x.completed_at is not null then return; end if;
 update income_extras set completed_at=now(),completed_by=current_profile_id() where id=x.id;
 insert into change_log(actor_id,action,entity,entity_id,detail) values
 (current_profile_id(),'servicio_realizado','visits',v.id,jsonb_build_object('service',x.id,'day',v.local_date));
end $$;

create function service_closures() returns setof uuid language sql stable security definer set search_path=public as $$
 select j.id from jobsites j where has_permission('clientes_ver') and j.one_time
 and exists(select 1 from income_extras x where x.jobsite_id=j.id)
 and not exists(select 1 from income_extras x left join visits v on v.id=x.visit_id
 where x.jobsite_id=j.id and (v.id is null or v.removed or x.paid_on is null or coalesce(x.completed_at,v.approved_at) is null))
$$;

-- Un presupuesto recurrente y el original puntual pueden compartir ubicación. Cada uno conserva sus versiones.
alter table quotes drop constraint quotes_site_id_key;
alter table quotes add constraint quotes_site_kind_key unique(site_id,kind);

create function service_visit(p_id uuid, p_visit uuid) returns void
language plpgsql security definer set search_path=public as $$
declare x income_extras; k uuid;
begin
 if not coalesce(has_permission('schedule_ver_editar') and has_permission('clientes_ver'),false) then raise insufficient_privilege; end if;
 select * into strict x from income_extras where id=p_id for update;
 if x.visit_id is not null or x.service_date is null or not exists(select 1 from jobsites where id=x.jobsite_id and status='active') then raise exception 'Revisar visita' using errcode='22023'; end if;
 if p_visit is not null then
   select id into strict k from visits where id=p_visit and local_date=x.service_date and jobsite_id=x.jobsite_id and not removed and not generated for update;
 else
   insert into visits(jobsite_id,starts_at,minutes,local_date,generated,edited,created_by)
   values(x.jobsite_id,(x.service_date+time '09:00') at time zone cc_tz(),120,x.service_date,false,true,current_profile_id()) returning id into k;
 end if;
 update income_extras set visit_id=k,unscheduled_time=p_visit is null where id=x.id;
 insert into change_log(actor_id,action,entity,entity_id,detail) values
 (current_profile_id(),'servicio_vinculado','visits',k,jsonb_build_object('service',x.id));
end $$;

create function service_expense(p_service uuid,p_expense uuid,p_attach boolean) returns void
language plpgsql security definer set search_path=public as $$
declare j uuid;
begin
 if not coalesce(has_permission('gastos_ver') and has_permission('gastos_registrar_editar') and has_permission('clientes_ver'),false) then raise insufficient_privilege; end if;
 select jobsite_id into strict j from income_extras where id=p_service;
 update expenses set service_id=case when p_attach then p_service end where id=p_expense and jobsite_id=j
 and ((p_attach and service_id is null) or (not p_attach and service_id=p_service));
 if not found then raise exception 'Gasto no disponible'; end if;
 insert into change_log(actor_id,action,entity,entity_id,detail) values
 (current_profile_id(),'gasto_servicio','expenses',p_expense,jsonb_build_object('service',p_service,'attached',p_attach));
end $$;

create function service_expense_guard() returns trigger language plpgsql set search_path=public as $$
begin
 if new.jobsite_id is distinct from old.jobsite_id then new.service_id:=null; end if;
 return new;
end $$;
create trigger service_expense_site before update of jobsite_id on expenses for each row execute function service_expense_guard();

create function jobsite_services(p_jobsite uuid) returns jsonb language plpgsql security definer set search_path=public as $$
declare
 finance boolean:=has_permission('clientes_ver_tarifa') and has_permission('ingresos_ver_registrar');
 costs boolean:=has_permission('personal_ver_costo');
 sched boolean:=has_permission('schedule_ver_editar');
 j jobsites;
begin
 if has_permission('clientes_ver') is not true then raise insufficient_privilege; end if;
 select * into strict j from jobsites where id=p_jobsite;
 if (finance or costs or has_permission('gastos_ver')) and exists(select 1 from income_extras where jobsite_id=j.id) then
   insert into change_log(actor_id,action,entity,entity_id,detail) values(current_profile_id(),'servicios_abiertos','jobsites',j.id,jsonb_build_object('income',finance,'staff',costs));
 end if;
 return jsonb_build_object('today',cc_today(),'site',j.site_id,'lead',(select lead_id from clients where id=j.client_id),
 'commercial',j.cleaning_type='non_residential','walked',exists(select 1 from walkthroughs where site_id=j.site_id and current_version>=1),
 'services',coalesce((select jsonb_agg(jsonb_build_object(
  'id',x.id,'label',x.label,'kind',q.kind,'quote',q.id,'version',quote_version_label(qv.minor),
  'day',coalesce(v.local_date,x.service_date),'visit',case when not v.removed then v.id end,
  'removed',coalesce(v.removed,false),'timePending',x.unscheduled_time,
  'done',coalesce(x.completed_at,v.approved_at) is not null,
  'closed',v.id is not null and not v.removed and coalesce(x.completed_at,v.approved_at) is not null and x.paid_on is not null,
  'amount',case when finance then x.amount end,'paid',case when finance then x.paid_on end,
  'staff',case when sched or has_permission('work_aprobar') then
    (select string_agg(p.full_name,', ' order by p.full_name) from profiles p where p.id in
      (select profile_id from visit_staff where visit_id=v.id and not no_show union select profile_id from service_days where visit_id=v.id union select profile_id from work_entries where visit_id=v.id)) end,
  'labor',case when costs then
    coalesce((select sum(amount) from service_days where visit_id=v.id and status='approved'),0)+
    coalesce((select sum(pay_amount) from work_entries where visit_id=v.id and v.approved_at is not null),0) end,
  'expenses',case when has_permission('gastos_ver') then coalesce((select jsonb_agg(jsonb_build_object(
    'id',e.id,'label',coalesce(e.note,e.spent_on::text),'amount',e.amount,'linked',e.service_id=x.id) order by e.spent_on desc)
    from expenses e where e.jobsite_id=j.id and (e.service_id=x.id or (e.service_id is null and month_start(e.spent_on)=x.month))),'[]'::jsonb) end,
  'candidates',case when sched and x.visit_id is null then (select jsonb_agg(jsonb_build_object('id',a.id,'time',to_char(a.starts_at at time zone cc_tz(),'HH24:MI'),'approved',a.approved_at is not null))
    from visits a where a.jobsite_id=j.id and not a.generated and not a.removed and a.local_date=x.service_date and not exists(select 1 from income_extras t where t.visit_id=a.id)) end
 ) order by x.service_date desc,x.created_at desc)
 from income_extras x left join visits v on v.id=x.visit_id left join quote_versions qv on qv.id=x.quote_version_id
 left join quotes q on q.id=qv.quote_id where x.jobsite_id=j.id),'[]'::jsonb));
end $$;

revoke all on function jobsite_services(uuid),service_closures(),service_receipt(uuid,date,date,text),service_visit(uuid,uuid),service_expense(uuid,uuid,boolean),complete_punctual_service(uuid) from public,anon;
grant execute on function jobsite_services(uuid),service_closures(),service_receipt(uuid,date,date,text),service_visit(uuid,uuid),service_expense(uuid,uuid,boolean),complete_punctual_service(uuid) to authenticated;

-- Nunca mover un cobro por reprogramar la visita. Se mantiene el mes de la fecha cotizada.
create function service_time_confirmed() returns trigger language plpgsql security definer set search_path=public as $$
begin
 if (new.local_date<>old.local_date or new.starts_at<>old.starts_at) and exists(select 1 from income_extras where visit_id=new.id and completed_at is not null)
 then raise exception 'Servicio ya realizado' using errcode='22023'; end if;
 update income_extras set unscheduled_time=false where visit_id=new.id and unscheduled_time;
 return new;
end $$;
create trigger service_time after update of starts_at on visits for each row execute function service_time_confirmed();
revoke all on function service_time_confirmed(),service_expense_guard() from public,anon,authenticated;

CREATE OR REPLACE FUNCTION public.apply_quote_decision(v quote_versions, p_kind text, p_reason uuid, v_note text, p_actor uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
  q quotes;
  l leads;
  s lead_sites;
  wv walkthrough_versions;
  j jobsites;
  service_visit_id uuid;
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
    select * into j from jobsites where id = q.jobsite_id for update;
    v_company := (select name from clients where id = j.client_id);
    v_site := j.name;
    if p_kind = 'accepted' then
      -- Compatibilidad D-238 con versiones ya enviadas sin fecha. No alterar la versión firmada.
      v.service_date:=coalesce(v.service_date,cc_today());
      -- No duplicar una visita manual que pueda corresponder a un trabajo ya realizado.
      if j.status<>'terminated' and jobsite_contract_ready(j.id) and not exists(
         select 1 from visits candidate where candidate.jobsite_id=j.id and not candidate.generated and not candidate.removed
         and candidate.local_date=v.service_date and not exists(select 1 from income_extras x where x.visit_id=candidate.id)
      ) then
        insert into visits(jobsite_id,starts_at,minutes,local_date,generated,edited,created_by)
        values(j.id,(v.service_date+coalesce(v.service_time,time '09:00')) at time zone cc_tz(),120,v.service_date,false,true,p_actor)
        returning id into service_visit_id;
      end if;
      v_month := month_start(v.service_date);
      insert into income_expected (jobsite_id, month) values (j.id, v_month) on conflict (jobsite_id, month) do nothing;
      insert into income_extras (jobsite_id, month, amount, label, service_date, quote_version_id, visit_id)
      values (j.id, v_month, v.total,
              coalesce((select string_agg(x->>'label', ', ') from jsonb_array_elements(v.lines->'services') x), 'Extra'),
              v.service_date, v.id, service_visit_id);
      update income_extras set unscheduled_time=(v.service_time is null) where quote_version_id=v.id;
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
              v.service_date, false, true, null) returning id into service_visit_id;
      insert into change_log (actor_id, action, entity, entity_id, detail)
      values (null, 'visita_agregada', 'jobsites', v_jobsite,
              jsonb_build_object('name', lead_site_label(s.name, s.address), 'day', v.service_date, 'minutos', 120, 'one_time', true));
    end if;
    -- Ingreso único el mes del servicio (como un extra); sin tarifa mensual (jobsite_rates), no hay ingreso mensual.
    v_month := month_start(coalesce(v.service_date, cc_today()));
    insert into income_expected (jobsite_id, month) values (v_jobsite, v_month) on conflict (jobsite_id, month) do nothing;
    insert into income_extras (jobsite_id, month, amount, label, service_date, quote_version_id, visit_id)
    values (v_jobsite, v_month, v.total, 'One-time service', v.service_date, v.id, service_visit_id);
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
      -- Una conversión nace de un quote mensual aceptado y conserva el Jobsite.
      update jobsites set contract_status='pending',contract_accepted_at=now(),cleaning_type=l.cleaning_type,
        frequency=case when one_time then wv.data->'frequency' else frequency end,
        walkthrough_id=case when one_time then q.walkthrough_id else walkthrough_id end,
        walkthrough_version=case when one_time then v.walkthrough_version else walkthrough_version end,
        est_hours_per_visit=case when one_time then walkthrough_site_hours(wv.data) else est_hours_per_visit end,
        start_date=case when one_time then null else start_date end,
        one_time=false,one_time_on=null where id=v_jobsite;
      insert into jobsite_rates(jobsite_id,monthly_rate,quote_version_id,set_by)
       values(v_jobsite,v.total,v.id,v.sent_by) on conflict(jobsite_id) do update
       set monthly_rate=excluded.monthly_rate,quote_version_id=excluded.quote_version_id,set_by=excluded.set_by,set_at=now();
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

CREATE OR REPLACE FUNCTION public.accept_quote_verbally(p_version uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
     or not exists (select 1 from quotes where id = v.quote_id and kind in ('site','one_time','extra'))
     or exists (select 1 from quote_versions newer where newer.quote_id = v.quote_id and newer.minor > v.minor)
  then raise exception 'Se requiere el último quote enviado y vigente' using errcode = '22023';
  end if;
  insert into quote_decisions(version_id, kind, verbal_by) values (v.id, 'accepted', actor);
  perform apply_quote_decision(v, 'accepted', null, null, actor);
end $function$;

CREATE OR REPLACE FUNCTION public.ensure_one_time_quote(p_site uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_quote uuid;
  v_kind text;
  w walkthroughs;
  l leads;
  v_contact text;
begin
  if not (has_permission('quotes_editar') and has_permission('quotes_ver_precios')) then
    raise exception 'No tienes permiso para armar quotes' using errcode = '42501';
  end if;
  select id, kind into v_quote, v_kind from quotes where site_id = p_site and kind='one_time';
  if v_quote is null and exists(select 1 from quotes where site_id=p_site and kind='site') then raise exception 'Quote recurrente existente'; end if;
  if v_quote is not null then
    if v_kind <> 'one_time' then raise exception 'El sitio ya tiene un quote mensual' using errcode = '22023'; end if;
    return v_quote;
  end if;
  select l2.* into l from lead_sites s join leads l2 on l2.id = s.lead_id where s.id = p_site;
  if l.id is null then raise exception 'El sitio no existe' using errcode = 'P0002'; end if;
  if l.service <> 'one_time' then raise exception 'El lead no es one-time' using errcode = '22023'; end if;
  select * into w from walkthroughs where site_id = p_site and current_version >= 1;
  if w.id is not null then
    select nullif(btrim(lower(data->'contact'->>'email')), '') into v_contact
      from walkthrough_versions where walkthrough_id = w.id and version = w.current_version;
  end if;
  v_contact := coalesce(v_contact, nullif(lower(btrim(l.email)), ''));
  insert into quotes (kind, site_id, lead_id, walkthrough_id, created_by)
  values ('one_time', p_site, l.id, w.id, current_profile_id()) returning id into v_quote;
  insert into quote_versions (quote_id, minor, walkthrough_version, contact_email, created_by)
  values (v_quote, 0, coalesce(w.current_version, 0), v_contact, current_profile_id());
  insert into change_log (actor_id, action, entity, entity_id, detail)
  values (current_profile_id(), 'quote_creado', 'quotes', v_quote,
          jsonb_build_object('lead_id', l.id, 'site_id', p_site, 'one_time', true));
  return v_quote;
end $function$;

CREATE OR REPLACE FUNCTION public.ensure_quote(p_site uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_quote uuid;
  w walkthroughs;
  v_lead uuid;
  v_contact text;
begin
  if not (has_permission('quotes_editar') and has_permission('quotes_ver_precios')) then
    raise exception 'No tienes permiso para armar quotes' using errcode = '42501';
  end if;
  select id into v_quote from quotes where site_id = p_site and kind='site';
  if v_quote is not null then return v_quote; end if;
  if exists(select 1 from quotes where site_id=p_site and kind='one_time') and not exists(
     select 1 from jobsites where site_id=p_site and one_time and status='active' and cleaning_type='non_residential')
  then raise exception 'El servicio original debe estar aceptado y ser comercial'; end if;
  select lead_id into v_lead from lead_sites where id = p_site;
  if v_lead is null then
    raise exception 'El sitio no existe' using errcode = 'P0002';
  end if;
  select * into w from walkthroughs where site_id = p_site;
  if w.id is null or w.current_version < 1 then
    raise exception 'El walkthrough del sitio no está cerrado' using errcode = '22023';
  end if;
  select nullif(btrim(lower(data->'contact'->>'email')), '') into v_contact
    from walkthrough_versions where walkthrough_id = w.id and version = w.current_version;
  insert into quotes (site_id, lead_id, walkthrough_id, created_by)
  values (p_site, v_lead, w.id, current_profile_id()) returning id into v_quote;
  insert into quote_versions (quote_id, minor, walkthrough_version, contact_email, created_by)
  values (v_quote, 0, w.current_version, v_contact, current_profile_id());
  insert into change_log (actor_id, action, entity, entity_id, detail)
  values (current_profile_id(), 'quote_creado', 'quotes', v_quote,
          jsonb_build_object('lead_id', v_lead, 'site_id', p_site));
  return v_quote;
end $function$;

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
  select * into q from quotes where site_id = p_site and kind='site';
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

CREATE OR REPLACE FUNCTION public.lead_quotes(p_lead uuid)
 RETURNS TABLE(site_id uuid, walkthrough_closed boolean, status quote_status, version text)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not (has_permission('quotes_ver') or has_permission('quotes_editar') or has_permission('quotes_enviar')) then
    raise exception 'No tienes permiso para ver quotes' using errcode = '42501';
  end if;
  perform expire_quotes();
  return query
    select s.id, coalesce(w.current_version, 0) > 0, lv.status, quote_version_label(lv.minor)
      from lead_sites s
      left join walkthroughs w on w.site_id = s.id
      left join quotes q on q.site_id = s.id and q.kind=case when (select service from leads where id=p_lead)='one_time' then 'one_time' else 'site' end
      left join lateral (select * from quote_versions v where v.quote_id = q.id order by v.minor desc limit 1) lv on true
     where s.lead_id = p_lead
     order by s.created_at;
end $function$;

CREATE OR REPLACE FUNCTION public.list_income(p_from date, p_to date, p_jobsite uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform accounting_range_valid(p_from, p_to);
  if not (has_permission('ingresos_ver_registrar') and has_permission('clientes_ver_tarifa')) then
    raise exception 'No tienes permiso para ver ingresos' using errcode = '42501';
  end if;
  perform generate_accounting();
  insert into change_log (actor_id, action, entity, entity_id, detail)
  values (current_profile_id(), 'ingresos_abiertos', case when p_jobsite is null then 'income_expected' else 'jobsites' end, p_jobsite,
          jsonb_build_object('desde', month_start(p_from), 'hasta', month_start(p_to)));
  return coalesce((
    select jsonb_agg(jsonb_build_object(
      'id', e.id, 'jobsite_id', e.jobsite_id, 'jobsite', j.name, 'client', c.name, 'month', e.month,
      'amount', e.amount, 'adjusted_amount', e.adjusted_amount, 'adjust_note', e.adjust_note,
      'adjusted_by', (select full_name from profiles where id = e.adjusted_by), 'adjusted_at', e.adjusted_at,
      'base', f.base, 'extras_total', f.extras, 'total', f.total, 'received_amount', f.received,
      'received', e.received, 'received_on', e.received_on,
      'extras', coalesce((select jsonb_agg(jsonb_build_object('id', x.id, 'label', x.label, 'amount', x.amount,
                                                              'service_date', x.service_date, 'created_at', x.created_at,
                                                              'paid_on', x.paid_on, 'after_received', false)
                                           order by x.created_at)
                            from income_extras x where x.jobsite_id = e.jobsite_id and x.month = e.month), '[]'::jsonb))
      order by e.month desc, c.name, j.name)
      from income_expected e
      join jobsites j on j.id = e.jobsite_id
      join clients c on c.id = j.client_id
      cross join lateral income_figures(e) f
     where e.month between month_start(p_from) and month_start(p_to) and (p_jobsite is null or e.jobsite_id = p_jobsite)), '[]'::jsonb);
end $function$;

CREATE OR REPLACE FUNCTION public.set_income_received(p_id uuid, p_received boolean, p_on date)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  e income_expected;
begin
  if not (has_permission('ingresos_marcar_recibidos') and has_permission('ingresos_ver_registrar') and has_permission('clientes_ver_tarifa')) then
    raise exception 'No tienes permiso para marcar ingresos' using errcode = '42501';
  end if;
  select * into e from income_expected where id = p_id for update;
  if e.id is not null and e.amount is null and e.adjusted_amount is null then raise exception 'Usa el cobro del servicio' using errcode='22023'; end if;
  if e.id is null then raise exception 'El ingreso no existe' using errcode = 'P0002'; end if;
  if p_received then
    if p_on is null or p_on > cc_today() then raise exception 'Fecha de cobro no válida' using errcode = '22023'; end if;
    update income_expected set received = true, received_on = p_on, received_by = current_profile_id(), received_at = now() where id = p_id;
  else
    if not e.received then return; end if;
    update income_expected set received = false, received_on = null, received_by = null, received_at = null where id = p_id;
  end if;
  insert into change_log (actor_id, action, entity, entity_id, detail)
  values (current_profile_id(), case when p_received then 'ingreso_recibido' else 'ingreso_pendiente' end, 'jobsites', e.jobsite_id,
          jsonb_build_object('name', (select name from jobsites where id = e.jobsite_id), 'month', e.month, 'fecha', p_on));
end $function$;

CREATE OR REPLACE FUNCTION public.adjust_income(p_id uuid, p_amount numeric, p_note text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  e income_expected;
  v_note text := nullif(btrim(coalesce(p_note, '')), '');
begin
  if not (has_permission('ingresos_ver_registrar') and has_permission('clientes_ver_tarifa')) then
    raise exception 'No tienes permiso para ajustar ingresos' using errcode = '42501';
  end if;
  select * into e from income_expected where id = p_id for update;
  if e.id is not null and e.amount is null and e.adjusted_amount is null then raise exception 'Usa el cobro del servicio' using errcode='22023'; end if;
  if e.id is null then raise exception 'El ingreso no existe' using errcode = 'P0002'; end if;
  if e.received then raise exception 'El ingreso ya está marcado como recibido' using errcode = '22023'; end if;
  if p_amount is null or p_amount < 0 or p_amount > 10000000 then raise exception 'Monto no válido' using errcode = '22023'; end if;
  if v_note is null then raise exception 'La nota es obligatoria' using errcode = '22023'; end if;
  if length(v_note) > 500 then raise exception 'Nota muy larga' using errcode = '22023'; end if;
  update income_expected
     set adjusted_amount = round(p_amount, 2), adjust_note = v_note, adjusted_by = current_profile_id(), adjusted_at = now()
   where id = p_id;
  insert into change_log (actor_id, action, entity, entity_id, detail)
  values (current_profile_id(), 'ingreso_ajustado', 'jobsites', e.jobsite_id,
          jsonb_build_object('name', (select name from jobsites where id = e.jobsite_id), 'month', e.month,
                             'antes', coalesce(e.adjusted_amount, e.amount), 'despues', round(p_amount, 2), 'nota', v_note));
end $function$;

CREATE OR REPLACE FUNCTION public.profit_and_loss(p_year integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  y0 date;
  y1 date;
  v_income numeric;
  v_1099 numeric;
  v_w2 numeric;
  v_exp jsonb;
  v_exp_total numeric;
  v_lines jsonb;
begin
  if not has_permission('dashboard_global') then
    raise exception 'No tienes permiso para ver el Profit & Loss' using errcode = '42501';
  end if;
  if p_year is null or p_year < 2000 or p_year > 2100 then
    raise exception 'Año no válido' using errcode = '22023';
  end if;
  y0 := make_date(p_year, 1, 1);
  y1 := make_date(p_year, 12, 31);

  select coalesce(round(sum(x.net), 2), 0) into v_income from (
    -- Mensualidad cobrada (ajustada si se ajustó), sin el tax del quote de la tarifa.
    select coalesce(e.adjusted_amount, e.amount, 0)
             * coalesce((select case when qv.total > 0 then (qv.total - qv.tax) / qv.total end
                           from jobsite_rates r join quote_versions qv on qv.id = r.quote_version_id
                          where r.jobsite_id = e.jobsite_id), 1) net
      from income_expected e
     where e.received and e.received_on between y0 and y1
    union all
    -- Servicio cobrado según su propio recibo.
    select x.amount * coalesce((select case when qv.total > 0 then (qv.total - qv.tax) / qv.total end
                                  from quote_versions qv where qv.id = x.quote_version_id), 1)
      from income_extras x where x.paid_on between y0 and y1) x;

  select coalesce(sum(s.amount) filter (where p.worker_type = '1099'), 0),
         coalesce(sum(s.amount) filter (where p.worker_type is distinct from '1099'), 0)
    into v_1099, v_w2
    from staff_cost_rows(y0, y1, null) s join profiles p on p.id = s.profile_id;

  select coalesce(jsonb_agg(jsonb_build_object('category_id', z.id, 'label_es', z.label_es, 'label_en', z.label_en,
                                               'line', z.schedule_c_line, 'amount', z.amount) order by z.sort), '[]'::jsonb),
         coalesce(sum(z.amount), 0)
    into v_exp, v_exp_total
    from (select k.id, k.label_es, k.label_en, k.sort, k.schedule_c_line, round(sum(x.amount), 2) amount
            from expenses x join expense_categories k on k.id = x.category_id
           where x.spent_on between y0 and y1
           group by k.id) z;

  -- Vista por línea del Schedule C: 1, 11, 26 y las de gastos, en el orden del formulario; 31 es la ganancia neta.
  select jsonb_agg(jsonb_build_object('line', l.line, 'name', schedule_c_name(l.line), 'amount', l.amount)
                   order by l.ord, l.line)
    into v_lines
    from (
      select '1' line, 1 ord, v_income amount
      union all
      select ln, case when ln ~ '^\d+$' then ln::int else substring(ln from '^\d+')::int end, sum(amt)
        from (select '11' ln, v_1099 amt where v_1099 <> 0
              union all select '26', v_w2 where v_w2 <> 0
              union all select e->>'line', (e->>'amount')::numeric from jsonb_array_elements(v_exp) e) g
       group by ln
    ) l;

  insert into change_log (actor_id, action, entity, entity_id, detail)
  values (current_profile_id(), 'profit_and_loss_abierto', 'accounting', null, jsonb_build_object('year', p_year));

  return jsonb_build_object(
    'year', p_year, 'basis', 'cash',
    'income', v_income,
    'contract_labor', round(v_1099, 2),
    'wages', round(v_w2, 2),
    'expenses', v_exp,
    'expenses_total', round(v_exp_total, 2),
    'net', round(v_income - v_1099 - v_w2 - v_exp_total, 2),
    'schedule_c', v_lines || jsonb_build_array(jsonb_build_object('line', '31', 'name', schedule_c_name('31'),
                                                                  'amount', round(v_income - v_1099 - v_w2 - v_exp_total, 2))));
end $function$;

CREATE OR REPLACE FUNCTION public.accounting_export(p_kind text, p_from date, p_to date)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  rows jsonb;
  m date;
begin
  perform accounting_range_valid(p_from, p_to);
  if not has_permission('reportes_exportar') then
    raise exception 'No tienes permiso para exportar reportes' using errcode = '42501';
  end if;
  if p_kind = 'profit' and not has_permission('dashboard_global')
     or p_kind = 'staff' and not has_permission('personal_ver_costo')
     or p_kind = 'expenses' and not has_permission('gastos_ver')
     or p_kind = 'income' and not (has_permission('ingresos_ver_registrar') and has_permission('clientes_ver_tarifa')) then
    raise exception 'No tienes permiso para este reporte' using errcode = '42501';
  end if;
  perform generate_accounting();
  if p_kind = 'profit' then
    rows := '[]'::jsonb;
    m := month_start(p_from);
    while m <= month_start(p_to) loop
      rows := rows || (select jsonb_build_object('month', m, 'expected', x.expected, 'received', x.received, 'pending', x.pending,
                                                 'staff', x.staff, 'expenses', x.expenses, 'profit', x.profit)
                         from accounting_totals(m, m, null) x);
      m := (m + interval '1 month')::date;
    end loop;
  elsif p_kind = 'staff' then
    select coalesce(jsonb_agg(jsonb_build_object('month', s.month, 'employee', p.full_name, 'worker_type', p.worker_type,
                                                 'jobsite', j.name,
                                                 'hours', case when p.worker_type = '1099' then null else round(s.minutes / 60.0, 2) end,
                                                 'days', case when p.worker_type = '1099' then s.days end, 'amount', s.amount)
                              order by s.month, p.full_name, j.name), '[]'::jsonb) into rows
      from staff_cost_rows(p_from, p_to, null) s join profiles p on p.id = s.profile_id join jobsites j on j.id = s.jobsite_id;
  elsif p_kind = 'expenses' then
    select coalesce(jsonb_agg(jsonb_build_object('month', z.month, 'category_es', z.label_es, 'category_en', z.label_en, 'amount', z.amount)
                              order by z.month, z.sort), '[]'::jsonb) into rows
      from (select month_start(x.spent_on) as month, k.label_es, k.label_en, k.sort, sum(x.amount) amount
              from expenses x join expense_categories k on k.id = x.category_id
             where x.spent_on between month_start(p_from) and month_end(p_to)
             group by 1, 2, 3, 4) z;
  elsif p_kind = 'income' then
    select coalesce(jsonb_agg(jsonb_build_object('month', e.month, 'client', c.name, 'jobsite', j.name || f.suffix, 'expected', f.total,
                                                 'received', f.received, 'pending', f.total - f.received,
                                                 'received_on', f.paid, 'adjust_note', f.note)
                              order by e.month, c.name, j.name), '[]'::jsonb) into rows
      from income_expected e join jobsites j on j.id = e.jobsite_id join clients c on c.id = j.client_id
      cross join lateral (
        select ''::text suffix, coalesce(e.adjusted_amount,e.amount) total,
        case when e.received then coalesce(e.adjusted_amount,e.amount) else 0 end received,e.received_on paid,e.adjust_note note
        where coalesce(e.adjusted_amount,e.amount) is not null
        union all select ' · '||x.label,x.amount,case when x.paid_on is not null then x.amount else 0 end,x.paid_on,null
        from income_extras x where x.jobsite_id=e.jobsite_id and x.month=e.month) f
     where e.month between month_start(p_from) and month_start(p_to);
  else
    raise exception 'Reporte no válido' using errcode = '22023';
  end if;
  insert into change_log (actor_id, action, entity, entity_id, detail)
  values (current_profile_id(), 'reporte_exportado', 'accounting', null,
          jsonb_build_object('kind', p_kind, 'desde', month_start(p_from), 'hasta', month_start(p_to)));
  return rows;
end $function$;

CREATE OR REPLACE FUNCTION public.admin_home()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_today date := cc_today();
  v_week date := week_monday(cc_today());
  tot record;
  v_month jsonb;
  v_receivable jsonb;
  v_approve jsonb;
  v_visits jsonb;
  v_hours jsonb;
  v_pipeline jsonb;
  v_accounts jsonb;
  v_rate boolean := has_permission('clientes_ver_tarifa');
begin
  if current_profile_id() is null then raise exception 'Sin sesión' using errcode = '42501'; end if;

  if has_permission('dashboard_global') or (has_permission('ingresos_ver_registrar') and v_rate) then
    perform generate_accounting();
    select * into tot from accounting_totals(v_today, v_today);
    if has_permission('dashboard_global') then
      v_month := jsonb_build_object('month', month_start(v_today), 'expected', tot.expected, 'staff', tot.staff,
                                    'expenses', tot.expenses, 'profit', tot.profit,
                                    'margin', case when tot.expected > 0 then round(tot.profit * 100 / tot.expected, 1) end);
    end if;
    v_receivable := jsonb_build_object('month', month_start(v_today), 'pending', tot.pending,
      'count', (select count(*) from income_expected e where e.month = month_start(v_today) and (income_figures(e)).received < (income_figures(e)).total));
  end if;

  if has_permission('work_aprobar') then
    select jsonb_build_object('visits', count(*),
             'shifts', coalesce(sum((select count(*) from work_entries w where w.visit_id = v.id and v.approved_at is null)
                                    + (select count(*) from service_days d where d.visit_id = v.id and d.status <> 'approved')), 0),
             'service_days', coalesce(sum((select count(*) from service_days d where d.visit_id = v.id and d.status = 'pending')), 0),
             'urgent', count(*) filter (where v.local_date < v_today - 1))
      into v_approve
      from visits v where visit_pending_approval(v);
  end if;

  if has_permission('schedule_ver_editar') or has_permission('work_registrar_por_otros') then
    select coalesce(jsonb_agg(jsonb_build_object('id', v.id, 'jobsite', j.name, 'starts_at', v.starts_at, 'minutes', v.minutes,
             'staff', coalesce((
               select jsonb_agg(jsonb_build_object('profile_id', p.id, 'name', p.full_name, 'worker_type', p.worker_type,
                                                   'clock_in', w.clock_in, 'clock_out', w.clock_out, 'service_day', d.status)
                                order by p.full_name)
                 from profiles p left join work_entries w on w.visit_id = v.id and w.profile_id = p.id
                 left join service_days d on d.visit_id = v.id and d.profile_id = p.id
                where p.id in (select s.profile_id from visit_staff s where s.visit_id = v.id
                               union select x.profile_id from work_entries x where x.visit_id = v.id
                               union select y.profile_id from service_days y where y.visit_id = v.id)), '[]'::jsonb))
             order by v.starts_at), '[]'::jsonb)
      into v_visits
      from visits v join jobsites j on j.id = v.jobsite_id
     where not v.removed and v.local_date = v_today;
  end if;

  -- Horas de esta semana: solo W-2 (D-275); tope 32 h.
  if has_permission('schedule_ver_editar') then
    select coalesce(jsonb_agg(jsonb_build_object('profile_id', z.id, 'name', z.full_name, 'programmed_minutes', z.prog,
             'worked_minutes', z.worked) order by z.prog desc, z.full_name), '[]'::jsonb)
      into v_hours
      from (select p.id, p.full_name, programmed_minutes(p.id, v_week) prog,
                   coalesce((select sum(round(extract(epoch from (w.clock_out - w.clock_in)) / 60))::int
                               from work_entries w join visits v on v.id = w.visit_id
                              where w.profile_id = p.id and w.clock_out is not null
                                and v.local_date between v_week and v_week + 6), 0) worked
              from profiles p where p.active and p.worker_type is distinct from '1099') z
     where z.prog > 0 or z.worked > 0;
  end if;

  if has_permission('leads_ver') then
    v_pipeline := jsonb_build_object('open', (select count(*) from leads where status not in ('won', 'lost')),
                                     'quote_sent', (select count(*) from leads where status = 'quote_sent'));
  end if;

  if has_permission('clientes_ver') then
    v_accounts := jsonb_build_object('active', (select count(*) from jobsites where status = 'active'),
                                     'at_risk', case when v_rate then (select count(*) from jobsites_at_risk()) end);
  end if;

  return jsonb_build_object('month', v_month, 'receivable', v_receivable, 'to_approve', v_approve, 'today', v_visits,
                            'week_hours', v_hours, 'week_start', v_week, 'pipeline', v_pipeline, 'accounts', v_accounts);
end $function$;

CREATE OR REPLACE FUNCTION public.notifications_scan()
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  n int := 0;
  r record;
  v_today date := cc_today();
  v_sunday date := week_monday(cc_today());
begin
  perform expire_quotes();
  -- Orden 130 (D-333): plazos del flujo de leads (Follow up, 2nd follow up y Sin respuesta con aviso).
  perform lead_followups_advance();

  for r in
    select v.id, v.starts_at, j.name jobsite, s.profile_id from visits v join jobsites j on j.id = v.jobsite_id join visit_staff s on s.visit_id = v.id
     where not v.removed and v.starts_at > now() and v.starts_at <= now() + interval '2 hours'
  loop
    n := n + notify_profiles(array[r.profile_id], 'visit_soon', jsonb_build_object('jobsite', r.jobsite, 'time', cc_time(r.starts_at)),
                             jsonb_build_object('pathname', '/'), false, 'soon:' || r.id);
  end loop;

  for r in
    select v.id, j.name jobsite, p.full_name, s.profile_id from visit_staff s join visits v on v.id = s.visit_id
      join jobsites j on j.id = v.jobsite_id join profiles p on p.id = s.profile_id
     where not v.removed and v.local_date = v_today and v.starts_at + interval '30 minutes' <= now()
       and not s.no_show and p.has_app_access and p.worker_type is distinct from '1099'
       and not exists (select 1 from work_entries w where w.visit_id = v.id and w.profile_id = s.profile_id)
  loop
    n := n + notify_permission(array['work_registrar_por_otros'], 'clock_in_forgotten', jsonb_build_object('jobsite', r.jobsite, 'name', r.full_name),
                               jsonb_build_object('pathname', '/schedule', 'params', jsonb_build_object('tab', 'schedule')), false,
                               'cin:' || r.id || ':' || r.profile_id);
  end loop;

  for r in
    select w.id, j.name jobsite, p.full_name, v.local_date from work_entries w join visits v on v.id = w.visit_id
      join jobsites j on j.id = v.jobsite_id join profiles p on p.id = w.profile_id
     where w.clock_out is null
       -- D-245: 30 minutos después de que termina la visita (un turno de noche cruza la medianoche).
       and v.starts_at + make_interval(mins => v.minutes) + interval '30 minutes' <= now()
  loop
    n := n + notify_permission(array['work_editar'], 'clock_out_forgotten', jsonb_build_object('jobsite', r.jobsite, 'name', r.full_name, 'day', r.local_date),
                               jsonb_build_object('pathname', '/schedule', 'params', jsonb_build_object('tab', 'approve')), false, 'cout:' || r.id);
  end loop;

  for r in
    select v.id, v.status, v.expires_at, q.kind, q.lead_id, q.jobsite_id,
           coalesce(l.company, c.name) company, coalesce(nullif(btrim(s.name), ''), s.address, j.name) site
      from quote_versions v join quotes q on q.id = v.quote_id
      left join leads l on l.id = q.lead_id left join lead_sites s on s.id = q.site_id
      left join jobsites j on j.id = q.jobsite_id left join clients c on c.id = j.client_id
     where (v.status in ('sent', 'viewed') and v.expires_at <= now() + interval '3 days')
        or (v.status = 'expired' and v.expires_at > now() - interval '2 days')
  loop
    n := n + notify_permission(array['quotes_ver'], case when r.status = 'expired' then 'quote_expired' else 'quote_expiring' end,
      jsonb_build_object('company', r.company, 'site', r.site, 'day', local_day(r.expires_at)),
      case when r.kind = 'extra' then jsonb_build_object('pathname', '/jobsites/[id]', 'params', jsonb_build_object('id', r.jobsite_id))
           else jsonb_build_object('pathname', '/leads/[id]', 'params', jsonb_build_object('id', r.lead_id)) end,
      true, (case when r.status = 'expired' then 'qexpd:' else 'qexp:' end) || r.id);
  end loop;

  for r in
    select f.id, f.due_on, f.lead_id, l.company from lead_followups f join leads l on l.id = f.lead_id
     where f.done_at is null and f.due_on <= v_today and l.status not in ('won', 'lost')
  loop
    n := n + notify_permission(array['leads_ver'], 'followup_due', jsonb_build_object('company', r.company, 'day', r.due_on),
      jsonb_build_object('pathname', '/leads/[id]', 'params', jsonb_build_object('id', r.lead_id)), true, 'fu:' || r.id || ':' || r.due_on);
  end loop;

  for r in
    select v.id, j.name jobsite, v.local_date from visits v join jobsites j on j.id = v.jobsite_id
     where (v.approved_at is null and exists (select 1 from work_entries w where w.visit_id = v.id)
       and not exists (select 1 from work_entries w where w.visit_id = v.id and w.clock_out is null))
        or exists (select 1 from service_days d where d.visit_id = v.id and d.status = 'pending')
  loop
    n := n + notify_permission(array['work_aprobar'], 'work_to_approve', jsonb_build_object('jobsite', r.jobsite, 'day', r.local_date),
      jsonb_build_object('pathname', '/schedule/work/[id]', 'params', jsonb_build_object('id', r.id)), true, 'appr:' || r.id);
  end loop;

  for r in
    select j.id, j.name from jobsites j, lateral jobsite_margin_calc(j.id) m
     where j.status = 'active' and m.rate is not null and m.cost > 0 and m.cost >= m.rate
  loop
    n := n + notify_permission(array['clientes_ver_tarifa'], 'margin_alert', jsonb_build_object('jobsite', r.name),
      jsonb_build_object('pathname', '/jobsites/[id]', 'params', jsonb_build_object('id', r.id)), false,
      'margin:' || r.id || ':' || month_start(v_today));
  end loop;

  for r in
    select p.id, p.full_name, wk.sunday, programmed_minutes(p.id, wk.sunday) mins
      from profiles p, (values (v_sunday), (v_sunday + 7)) wk(sunday)
     where p.active and not p.is_super_admin and programmed_minutes(p.id, wk.sunday) >= 28 * 60
  loop
    n := n + notify_permission(array['schedule_ver_editar'], 'hours_32',
      jsonb_build_object('name', r.full_name, 'hours', trim(to_char(round(r.mins / 60.0, 2), 'FM990.99'), '.')),
      jsonb_build_object('pathname', '/schedule'), false, 'h32:' || r.id || ':' || r.sunday);
  end loop;

  if v_today = month_end(v_today) and extract(hour from now() at time zone cc_tz()) >= 8 then
    perform generate_accounting();
    if (select count(*) from income_expected e where e.month = month_start(v_today) and (income_figures(e)).received < (income_figures(e)).total) > 0 then
      n := n + notify_permission(array['ingresos_marcar_recibidos', 'clientes_ver_tarifa'], 'income_unmarked',
        jsonb_build_object('month', month_start(v_today),
                           'count', (select count(*) from income_expected e where e.month = month_start(v_today) and (income_figures(e)).received < (income_figures(e)).total)),
        jsonb_build_object('pathname', '/accounting/income',
                           'params', jsonb_build_object('from', to_char(v_today, 'YYYY-MM'), 'to', to_char(v_today, 'YYYY-MM'))),
        false, 'inc:' || month_start(v_today));
    end if;
  end if;
  return n;
end $function$;

CREATE OR REPLACE FUNCTION public.week_visit(p_jobsite uuid, p_day date)
 RETURNS visits
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select * from visits where jobsite_id = p_jobsite and local_date = p_day and not removed and not exists(select 1 from income_extras x where x.visit_id=visits.id) order by starts_at, created_at limit 1
$function$;

CREATE OR REPLACE FUNCTION public.week_plan(p_sunday date)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not has_permission('schedule_ver_editar') then
    raise exception 'No tienes permiso para ver el schedule' using errcode = '42501';
  end if;
  if p_sunday is null or week_monday(p_sunday) <> p_sunday then
    raise exception 'La semana empieza en domingo' using errcode = '22023';
  end if;
  return jsonb_build_object(
    'sunday', p_sunday,
    'staff', coalesce((select jsonb_agg(jsonb_build_object('id', p.id, 'name', p.full_name) order by p.full_name)
                         from profiles p where p.active and not p.is_super_admin), '[]'::jsonb),
    'jobsites', coalesce((select jsonb_agg(x order by x->>'client', x->>'name') from (
      select jsonb_build_object(
        'id', j.id, 'name', j.name, 'client', c.name,
        'start_time', j.visit_start_time, 'minutes', j.visit_minutes,
        'days', (select coalesce(jsonb_agg(i order by i), '[]'::jsonb) from generate_series(0, 6) i
                  where jobsite_works_on(j.id, p_sunday + i)),
        'locked', (select coalesce(jsonb_agg(i order by i), '[]'::jsonb) from generate_series(0, 6) i
                    where p_sunday + i < cc_today()
                       or exists (select 1 from visits v where v.id = (week_visit(j.id, p_sunday + i)).id
                                    and (v.approved_at is not null or exists (select 1 from work_entries w where w.visit_id = v.id)))),
        'cells', (select jsonb_object_agg(i::text, coalesce((select jsonb_agg(s.profile_id order by s.profile_id) from visit_staff s
                                                             where s.visit_id = (week_visit(j.id, p_sunday + i)).id), '[]'::jsonb))
                    from generate_series(0, 6) i),
        'people', coalesce((select jsonb_agg(jsonb_build_object('id', p.id, 'name', p.full_name, 'assigned', t.assigned)
                                             order by t.assigned desc, p.full_name)
            from (select profile_id, bool_or(assigned) assigned from (
                    select a.profile_id, true assigned from jobsite_assignments a
                     where a.jobsite_id = j.id and a.start_date <= p_sunday + 6 and (a.end_date is null or a.end_date >= p_sunday)
                    union all
                    select s.profile_id, false from visit_staff s join visits v on v.id = s.visit_id
                     where v.jobsite_id = j.id and not exists(select 1 from income_extras x where x.visit_id=v.id) and not v.removed and v.local_date between p_sunday and p_sunday + 6) u
                  group by profile_id) t
            join profiles p on p.id = t.profile_id and p.active), '[]'::jsonb)) x
        from jobsites j join clients c on c.id = j.client_id
       where j.status = 'active') t), '[]'::jsonb));
end $function$;

CREATE OR REPLACE FUNCTION public.schedule_range(p_from date, p_to date)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not has_permission('schedule_ver_editar') then
    raise exception 'No tienes permiso para ver el schedule' using errcode = '42501';
  end if;
  if p_to < p_from or p_to - p_from > 62 then raise exception 'Rango no válido' using errcode = '22023'; end if;
  perform generate_visits();
  return coalesce((
    select jsonb_agg(jsonb_build_object(
      'id', v.id, 'jobsite_id', j.id, 'jobsite', j.name || coalesce((select ' · '||x.label from income_extras x where x.visit_id=v.id), ''), 'client', c.name, 'day', v.local_date, 'starts_at', v.starts_at,
      'pending_time',coalesce((select x.unscheduled_time from income_extras x where x.visit_id=v.id),false),
      'overlap',exists(select 1 from visits other join visit_staff os on os.visit_id=other.id join visit_staff vs on vs.profile_id=os.profile_id and vs.visit_id=v.id
          where other.id<>v.id and not other.removed and not vs.no_show and not os.no_show
          and other.starts_at<v.starts_at+make_interval(mins=>v.minutes) and v.starts_at<other.starts_at+make_interval(mins=>other.minutes)),
      'minutes', v.minutes, 'generated', v.generated, 'approved', v.approved_at is not null,
      'worked', exists (select 1 from work_entries w where w.visit_id = v.id),
      'staff', coalesce((select jsonb_agg(jsonb_build_object('id', p.id, 'name', p.full_name,
                          'week_minutes', programmed_minutes(p.id, week_monday(v.local_date))) order by p.full_name)
                         from visit_staff s join profiles p on p.id = s.profile_id where s.visit_id = v.id), '[]'::jsonb))
      order by v.starts_at, j.name)
      from visits v join jobsites j on j.id = v.jobsite_id join clients c on c.id = j.client_id
     where not v.removed and v.local_date between p_from and p_to), '[]'::jsonb);
end $function$;

CREATE OR REPLACE FUNCTION public.my_schedule()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  me uuid := current_profile_id();
  mon date := week_monday(cc_today());
begin
  if me is null then raise exception 'Sin sesión' using errcode = '42501'; end if;
  perform generate_visits();
  return coalesce((
    select jsonb_agg(jsonb_build_object(
      'id', v.id, 'jobsite', j.name || coalesce((select ' · '||x.label from income_extras x where x.visit_id=v.id), ''), 'address', j.address, 'day', v.local_date, 'starts_at', v.starts_at, 'minutes', v.minutes,
      'scheduled', exists (select 1 from visit_staff s where s.visit_id = v.id and s.profile_id = me),
      'entry', (select jsonb_build_object('id', w.id, 'clock_in', w.clock_in, 'clock_out', w.clock_out)
                  from work_entries w where w.visit_id = v.id and w.profile_id = me),
      'service_day', (select jsonb_build_object('id', d.id, 'status', d.status, 'note', d.note)
                        from service_days d where d.visit_id = v.id and d.profile_id = me))
      order by v.starts_at)
      from visits v join jobsites j on j.id = v.jobsite_id
     where not v.removed and (v.local_date between mon and mon + 13
            or exists (select 1 from work_entries w where w.visit_id = v.id and w.profile_id = me and w.clock_out is null))
       and (exists (select 1 from visit_staff s where s.visit_id = v.id and s.profile_id = me)
            or (v.local_date = cc_today() and exists (select 1 from jobsite_assignments a where a.jobsite_id = v.jobsite_id and a.profile_id = me
                                                     and a.start_date <= v.local_date and (a.end_date is null or a.end_date >= v.local_date)))
            or exists (select 1 from work_entries w where w.visit_id = v.id and w.profile_id = me)
            or exists (select 1 from service_days d where d.visit_id = v.id and d.profile_id = me))), '[]'::jsonb);
end $function$;

CREATE OR REPLACE FUNCTION public.visit_card(v visits)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object(
    'id', v.id, 'jobsite_id', v.jobsite_id, 'jobsite', j.name || coalesce((select ' · '||x.label from income_extras x where x.visit_id=v.id), ''), 'client', c.name, 'day', v.local_date,
    'starts_at', v.starts_at, 'minutes', v.minutes, 'approved', v.approved_at is not null,
    'w2_pending', visit_w2_pending(v),
    'ended', v.starts_at + make_interval(mins => v.minutes) <= now(),
    'urgent', visit_pending_approval(v) and v.local_date < cc_today() - 1,
    'rows', coalesce((
      select jsonb_agg(jsonb_build_object(
        'profile_id', p.id, 'name', p.full_name, 'worker_type', p.worker_type, 'entry_id', w.id,
        'clock_in', w.clock_in, 'clock_out', w.clock_out,
        'in_status', w.in_status, 'out_status', w.out_status,
        'status', case when p.worker_type = '1099' then
                         case when d.id is null then 'day_missing' when d.status = 'approved' then 'day_approved'
                              when d.status = 'needs_correction' then 'day_correction' else 'day_pending' end
                       when w.id is null then 'missing'
                       when w.in_status = 'auto' then 'auto'
                       when w.unscheduled then 'unscheduled'
                       when w.in_status in ('out_of_range', 'no_location') or w.out_status in ('out_of_range', 'no_location') then 'gps'
                       when w.in_offline or w.out_offline then 'offline'
                       when w.recorded_by is not null or w.in_status = 'manual' then 'manual'
                       else 'ok' end,
        'distance_m', greatest(w.in_distance_m, w.out_distance_m), 'offline', coalesce(w.in_offline or w.out_offline, false),
        'unscheduled', coalesce(w.unscheduled, d.unscheduled, false), 'manual', w.recorded_by is not null,
        'gps_pending', coalesce(work_gps_pending(w), false), 'gps_reviewed', w.gps_reviewed_at is not null,
        'has_app_access', p.has_app_access, 'has_pay', visit_has_pay(v.id, p.id),
        'pay_amount', case when p.worker_type = '1099' then d.amount else w.pay_amount end,
        'service_day', case when d.id is null then null else jsonb_build_object(
          'id', d.id, 'status', d.status, 'note', d.note, 'marked_at', d.marked_at,
          'self_marked', d.marked_by = d.profile_id, 'amount', d.amount, 'amount_edited', d.amount_edited,
          'expected_amount', service_day_pay(v.id, p.id)) end)
        order by p.full_name)
        from profiles p
        left join work_entries w on w.visit_id = v.id and w.profile_id = p.id
        left join service_days d on d.visit_id = v.id and d.profile_id = p.id
       where p.id in (select s.profile_id from visit_staff s where s.visit_id = v.id and not s.no_show
                      union select x.profile_id from work_entries x where x.visit_id = v.id
                      union select y.profile_id from service_days y where y.visit_id = v.id)), '[]'::jsonb),
    'no_show', coalesce((select jsonb_agg(jsonb_build_object('profile_id', p.id, 'name', p.full_name) order by p.full_name)
        from visit_staff s join profiles p on p.id = s.profile_id
       where s.visit_id = v.id and s.no_show
         and not exists (select 1 from work_entries x where x.visit_id = v.id and x.profile_id = s.profile_id)
         and not exists (select 1 from service_days y where y.visit_id = v.id and y.profile_id = s.profile_id)), '[]'::jsonb))
  from jobsites j join clients c on c.id = j.client_id where j.id = v.jobsite_id
$function$;
