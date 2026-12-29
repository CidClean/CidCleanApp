CREATE OR REPLACE FUNCTION public.accounting_totals(p_from date, p_to date, p_jobsite uuid DEFAULT NULL::uuid, OUT expected numeric, OUT received numeric, OUT pending numeric, OUT staff numeric, OUT expenses numeric, OUT profit numeric)
 RETURNS record
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  f date := month_start(p_from);
  t date := month_end(p_to);
begin
  select coalesce(sum((income_figures(e)).total), 0), coalesce(sum((income_figures(e)).received), 0)
    into expected, received
    from income_expected e
   where e.month between f and t and (p_jobsite is null or e.jobsite_id = p_jobsite);
  pending := expected - received;
  select coalesce(sum(s.amount), 0) into staff from staff_cost_rows(f, t, p_jobsite) s;
  select coalesce(sum(x.amount), 0) into expenses
    from expenses x where x.spent_on between f and t and (p_jobsite is null or x.jobsite_id = p_jobsite);
  -- Payment includes sales tax. Profit excludes the tax on accepted services.
  profit := expected - staff - expenses - (
    select coalesce(sum(qv.tax),0) from income_extras x
    join quote_versions qv on qv.id=x.quote_version_id
    where x.month between f and t and (p_jobsite is null or x.jobsite_id=p_jobsite)
  );
end $function$
;

CREATE OR REPLACE FUNCTION public.jobsite_services(p_jobsite uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
  'month',x.month,'tax',case when finance then qv.tax end,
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
end $function$
;
