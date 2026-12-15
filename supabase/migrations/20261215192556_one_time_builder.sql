-- D-354. Compatible con clientes anteriores. Solo modifica borradores.
create function save_one_time_lines(p_version uuid, p_lines jsonb, p_date date, p_time time, p_scope text,
                                    p_valid_days integer, p_recipients text[]) returns void
language plpgsql security definer set search_path = public as $$
declare
  v quote_versions;
  t record;
  clean text[];
  v_scope text := nullif(btrim(coalesce(p_scope, '')), '');
  v_lines jsonb;
begin
  if not (has_permission('quotes_editar') and has_permission('quotes_ver_precios')) then
    raise exception 'No tienes permiso para armar quotes' using errcode = '42501';
  end if;
  select * into v from quote_versions where id = p_version for update;
  if v.id is null then raise exception 'El quote no existe' using errcode = 'P0002'; end if;
  if (select kind from quotes where id = v.quote_id) <> 'one_time' then raise exception 'No es un quote one-time' using errcode = '22023'; end if;
  if v.status <> 'draft' then raise exception 'Solo se edita un borrador' using errcode = '22023'; end if;
  if not quote_lines_valid(p_lines) or not (p_lines ?& array['services','addons','discounts'])
     or exists (select 1 from jsonb_array_elements((p_lines->'services') || (p_lines->'addons')) x
                where not (x ?& array['label','amount','taxable']))
     or exists (select 1 from jsonb_array_elements(p_lines->'discounts') x
                where not (x ?& array['label','kind','value'])) then
    raise exception 'Renglones no válidos' using errcode = '22023';
  end if;
  if v_scope is not null and length(v_scope) > 2000 then raise exception 'Alcance muy largo' using errcode = '22023'; end if;
  if p_valid_days is null or p_valid_days < 1 or p_valid_days > 30 then raise exception 'Vigencia no válida' using errcode = '22023'; end if;
  select coalesce(array_agg(distinct e), '{}') into clean
    from (select lower(btrim(x)) e from unnest(coalesce(p_recipients, '{}')) x) s where e <> '';
  if exists (select 1 from unnest(clean) e where e !~ '^[^\s@]+@[^\s@]+\.[^\s@]+$') or cardinality(clean) > 10 then
    raise exception 'Correo no válido' using errcode = '22023';
  end if;
  update quote_versions set lines = p_lines, service_date = p_date, service_time = p_time, scope = v_scope,
         valid_days = p_valid_days, recipients = clean
   where id = p_version;
  -- Totales con las líneas ya ajustadas por la regla residencial.
  select lines into v_lines from quote_versions where id = p_version;
  select * into t from quote_totals(v_lines, v.tax_rate);
  update quote_versions set subtotal = t.subtotal, discount = t.discount, tax = t.tax, total = t.total where id = p_version;
end $$;

create function preview_one_time_quote(p_version uuid) returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  v quote_versions;
  q quotes;
  l leads;
  s lead_sites;
  wv walkthrough_versions;
begin
  if not (has_permission('quotes_editar') and has_permission('quotes_ver_precios')) then
    raise exception 'Sin permiso' using errcode = '42501';
  end if;
  select * into v from quote_versions where id = p_version and status = 'draft';
  select * into q from quotes where id = v.quote_id and kind = 'one_time';
  if q.id is null or v.total is null or v.total <= 0 or jsonb_array_length(v.lines->'services') = 0 then
    raise exception 'Borrador no válido' using errcode = '22023';
  end if;
  select * into l from leads where id = q.lead_id;
  select * into s from lead_sites where id = q.site_id;
    if v.service_date is null or v.service_time is null then
      raise exception 'Falta la fecha y hora del servicio' using errcode = '22023';
    end if;
    if v.scope is null then raise exception 'Falta el alcance' using errcode = '22023'; end if;
    select * into wv from walkthrough_versions where walkthrough_id = q.walkthrough_id and version = v.walkthrough_version;
    return jsonb_build_object(
      'version_id', v.id, 'quote_id', v.quote_id, 'version', quote_version_label(v.minor), 'language', l.language,
      'company', lead_display_name(l.company, l.contact_name), 'site', lead_site_label(s.name, s.address),
      'address', coalesce(nullif(btrim(wv.data->'contact'->>'address'), ''), s.address, 'Naples, FL'),
      'frequency', null, 'extra', true, 'one_time', true, 'service_date', v.service_date,
      'visit_time', to_char(v.service_time, 'HH24:MI'), 'scope', v.scope,
      'contact_name', coalesce(nullif(btrim(wv.data->'contact'->>'contactName'), ''), nullif(btrim(l.contact_name), '')),
      'lines', v.lines, 'tax_rate', v.tax_rate, 'subtotal', v.subtotal, 'discount', v.discount, 'tax', v.tax, 'total', v.total,
      'valid_days', v.valid_days, 'expires_at', now() + make_interval(days => v.valid_days));
end $$;

revoke all on function save_one_time_lines(uuid,jsonb,date,time,text,integer,text[]), preview_one_time_quote(uuid) from public, anon;
grant execute on function save_one_time_lines(uuid,jsonb,date,time,text,integer,text[]), preview_one_time_quote(uuid) to authenticated;
