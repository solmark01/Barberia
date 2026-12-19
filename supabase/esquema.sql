-- ============================================================
-- Solmark Barbería · Página de turnos online
-- Ejecutar UNA vez en Supabase -> SQL Editor -> Run
-- ============================================================

create extension if not exists pgcrypto;

-- ---------- Tablas ----------

create table if not exists public.shops (
  id uuid primary key default gen_random_uuid(),
  slug text unique not null check (slug ~ '^[a-z0-9][a-z0-9-]{1,38}[a-z0-9]$'),
  name text not null default '',
  address text not null default '',
  phone text not null default '',
  -- { "0": [], "1": [["09:00","19:00"]], ... }  (0 = domingo)
  horario jsonb not null default '{}'::jsonb,
  servicios jsonb not null default '[]'::jsonb,
  barberos jsonb not null default '[]'::jsonb,
  duracion int not null default 30 check (duracion between 5 and 240),
  zona text not null default 'America/Argentina/Buenos_Aires',
  logo text not null default '',
  activo boolean not null default true,
  creado timestamptz not null default now(),
  actualizado timestamptz not null default now()
);

-- Clave de cada barbería para administrar su página (nunca se expone).
create table if not exists public.shop_keys (
  shop_id uuid primary key references public.shops(id) on delete cascade,
  secret_hash text not null
);

-- Códigos de reserva de los clientes de cada barbería.
create table if not exists public.clientes_web (
  shop_id uuid not null references public.shops(id) on delete cascade,
  code text not null,
  nombre text not null default '',
  telefono text not null default '',
  activo boolean not null default true,
  actualizado timestamptz not null default now(),
  primary key (shop_id, code)
);

-- Turnos reservados desde la web.
create table if not exists public.turnos_web (
  id uuid primary key default gen_random_uuid(),
  shop_id uuid not null references public.shops(id) on delete cascade,
  code text not null default '',
  telefono text not null default '',
  cliente_nombre text not null default '',
  fecha date not null,
  hora time not null,
  barbero text not null default '',
  servicio text not null default '',
  estado text not null default 'pendiente' check (estado in ('pendiente','importado','cancelado','confirmado')),
  creado timestamptz not null default now()
);

create index if not exists turnos_web_shop_estado on public.turnos_web (shop_id, estado);
create unique index if not exists turnos_web_slot
  on public.turnos_web (shop_id, fecha, hora, barbero) where estado <> 'cancelado';

-- ---------- Vistas públicas (solo datos no sensibles) ----------

create or replace view public.shops_publicos as
  select slug, name, address, phone, horario, servicios, barberos, duracion, logo
  from public.shops
  where activo;

create or replace view public.turnos_ocupados as
  select s.slug, t.fecha, t.hora, t.barbero
  from public.turnos_web t
  join public.shops s on s.id = t.shop_id
  where t.estado <> 'cancelado'
    and t.fecha >= (now() at time zone s.zona)::date
    and s.activo;

-- ---------- Permisos: nada se lee directo de las tablas ----------

revoke all on public.shops, public.shop_keys, public.clientes_web, public.turnos_web
  from anon, authenticated;
grant select on public.shops_publicos, public.turnos_ocupados to anon, authenticated;

-- ---------- Funciones (validan clave o código ellas mismas) ----------

create or replace function public._shop_por_secreto(p_slug text, p_secret text)
returns uuid
language plpgsql security definer set search_path = public, extensions as $$
declare v uuid;
begin
  if p_secret is null or length(p_secret) < 16 then return null; end if;
  select s.id into v
  from shops s join shop_keys k on k.shop_id = s.id
  where s.slug = lower(trim(p_slug)) and k.secret_hash = crypt(p_secret, k.secret_hash);
  return v;
end $$;

revoke execute on function public._shop_por_secreto(text, text) from public, anon, authenticated;

-- Crear o actualizar la página de la barbería.
create or replace function public.shop_guardar(
  p_slug text,
  p_secret text,
  p_config jsonb,
  p_slug_anterior text default null
) returns jsonb
language plpgsql security definer set search_path = public, extensions as $$
declare
  v_slug text := lower(trim(p_slug));
  v_id uuid;
  v_old uuid;
  c jsonb := coalesce(p_config, '{}'::jsonb);
begin
  if p_secret is null or length(p_secret) < 16 then
    return jsonb_build_object('ok', false, 'error', 'Clave inválida');
  end if;
  if v_slug !~ '^[a-z0-9][a-z0-9-]{1,38}[a-z0-9]$' then
    return jsonb_build_object('ok', false, 'error', 'Dirección inválida: letras, números y guiones (3 a 40).');
  end if;

  -- Si cambió la dirección, la movemos en el mismo registro.
  if p_slug_anterior is not null and lower(trim(p_slug_anterior)) <> '' and lower(trim(p_slug_anterior)) <> v_slug then
    v_old := _shop_por_secreto(p_slug_anterior, p_secret);
    if v_old is not null then
      if exists (select 1 from shops where slug = v_slug and id <> v_old) then
        return jsonb_build_object('ok', false, 'error', 'Esa dirección ya está en uso.');
      end if;
      update shops set slug = v_slug, actualizado = now() where id = v_old;
    end if;
  end if;

  select id into v_id from shops where slug = v_slug;
  if v_id is null then
    insert into shops (slug) values (v_slug) returning id into v_id;
    insert into shop_keys (shop_id, secret_hash) values (v_id, crypt(p_secret, gen_salt('bf')));
  elsif _shop_por_secreto(v_slug, p_secret) is null then
    return jsonb_build_object('ok', false, 'error', 'Esa dirección ya está en uso.');
  end if;

  update shops set
    name = coalesce(nullif(c->>'name', ''), name),
    address = coalesce(c->>'address', address),
    phone = coalesce(c->>'phone', phone),
    horario = coalesce(c->'horario', horario),
    servicios = coalesce(c->'servicios', servicios),
    barberos = coalesce(c->'barberos', barberos),
    duracion = coalesce((c->>'duracion')::int, duracion),
    logo = coalesce(c->>'logo', logo),
    activo = true,
    actualizado = now()
  where id = v_id;

  return jsonb_build_object('ok', true, 'slug', v_slug);
end $$;

-- Leer la configuración de una página (para reconectarla en otro celular).
create or replace function public.shop_config(p_slug text, p_secret text)
returns jsonb
language plpgsql security definer set search_path = public, extensions as $$
declare v_id uuid := _shop_por_secreto(p_slug, p_secret); v jsonb;
begin
  if v_id is null then return jsonb_build_object('ok', false); end if;
  select jsonb_build_object(
    'ok', true, 'slug', slug, 'name', name, 'address', address, 'phone', phone,
    'horario', horario, 'servicios', servicios, 'barberos', barberos, 'duracion', duracion, 'logo', logo
  ) into v from shops where id = v_id;
  return v;
end $$;

-- Subir/actualizar los códigos de los clientes (lista completa).
create or replace function public.subir_clientes(p_slug text, p_secret text, p_clientes jsonb)
returns jsonb
language plpgsql security definer set search_path = public, extensions as $$
declare v_id uuid := _shop_por_secreto(p_slug, p_secret); v_codes text[];
begin
  if v_id is null then return jsonb_build_object('ok', false, 'error', 'Clave inválida'); end if;
  if jsonb_array_length(coalesce(p_clientes, '[]'::jsonb)) > 5000 then
    return jsonb_build_object('ok', false, 'error', 'Demasiados clientes para subir de una vez.');
  end if;

  with datos as (
    select upper(trim(x->>'code')) as code,
           coalesce(x->>'nombre', '') as nombre,
           coalesce(x->>'telefono', '') as telefono
    from jsonb_array_elements(coalesce(p_clientes, '[]'::jsonb)) x
    where upper(trim(coalesce(x->>'code', ''))) ~ '^[A-Z0-9]{4,16}$'
  )
  insert into clientes_web (shop_id, code, nombre, telefono, activo, actualizado)
  select v_id, code, left(nombre, 80), left(telefono, 30), true, now() from datos
  on conflict (shop_id, code) do update
    set nombre = excluded.nombre, telefono = excluded.telefono, activo = true, actualizado = now();

  select coalesce(array_agg(upper(trim(x->>'code'))), '{}')
    into v_codes
    from jsonb_array_elements(coalesce(p_clientes, '[]'::jsonb)) x;

  update clientes_web set activo = false
  where shop_id = v_id and activo and not (code = any(v_codes));

  return jsonb_build_object('ok', true);
end $$;

-- ¿El código existe? Devuelve solo el nombre de pila.
create or replace function public.validar_codigo(p_slug text, p_code text)
returns jsonb
language plpgsql security definer set search_path = public, extensions as $$
declare v_nombre text;
begin
  select c.nombre into v_nombre
  from clientes_web c join shops s on s.id = c.shop_id
  where s.slug = lower(trim(p_slug)) and s.activo
    and c.code = upper(trim(p_code)) and c.activo;
  if v_nombre is null then return jsonb_build_object('ok', false); end if;
  return jsonb_build_object('ok', true, 'nombre', split_part(v_nombre, ' ', 1));
end $$;

-- Reservar un turno desde la página web (libre: nombre y WhatsApp, sin código).
create or replace function public.reservar(
  p_slug text,
  p_nombre text,
  p_telefono text,
  p_fecha date,
  p_hora time,
  p_barbero text default '',
  p_servicio text default ''
) returns jsonb
language plpgsql security definer set search_path = public, extensions as $$
declare
  v_shop shops%rowtype;
  v_nombre text := left(trim(coalesce(p_nombre, '')), 80);
  v_tel text := regexp_replace(coalesce(p_telefono, ''), '[^0-9]', '', 'g');
  v_barbero text := trim(coalesce(p_barbero, ''));
  v_dow int;
  v_rangos jsonb;
  v_ok boolean := false;
  v_hoy date;
  v_ahora time;
  v_r record;
  v_id uuid;
  v_pend int;
begin
  select * into v_shop from shops where slug = lower(trim(p_slug)) and activo;
  if not found then
    return jsonb_build_object('ok', false, 'error', 'La barbería no está disponible.');
  end if;

  v_hoy := (now() at time zone v_shop.zona)::date;
  v_ahora := (now() at time zone v_shop.zona)::time;

  if length(v_nombre) < 2 then
    return jsonb_build_object('ok', false, 'error', 'Escribí tu nombre.');
  end if;
  if length(v_tel) < 6 then
    return jsonb_build_object('ok', false, 'error', 'Escribí tu número de WhatsApp.');
  end if;

  if p_fecha is null or p_hora is null then
    return jsonb_build_object('ok', false, 'error', 'Elegí día y hora.');
  end if;
  if p_fecha < v_hoy then
    return jsonb_build_object('ok', false, 'error', 'Esa fecha ya pasó.');
  end if;
  if p_fecha > v_hoy + 90 then
    return jsonb_build_object('ok', false, 'error', 'Solo se puede reservar hasta 90 días adelante.');
  end if;
  if p_fecha = v_hoy and p_hora <= v_ahora then
    return jsonb_build_object('ok', false, 'error', 'Ese horario ya pasó. Elegí otro.');
  end if;

  v_dow := extract(dow from p_fecha)::int;
  v_rangos := coalesce(v_shop.horario -> v_dow::text, '[]'::jsonb);
  for v_r in select (e->>0) as ini, (e->>1) as fin from jsonb_array_elements(v_rangos) e loop
    if p_hora >= (v_r.ini)::time
       and (p_hora + make_interval(mins => v_shop.duracion))::time <= (v_r.fin)::time then
      v_ok := true;
    end if;
  end loop;
  if not v_ok then
    return jsonb_build_object('ok', false, 'error', 'La barbería está cerrada a esa hora.');
  end if;

  select count(*) into v_pend from turnos_web
  where shop_id = v_shop.id and telefono = v_tel and estado = 'pendiente' and fecha >= v_hoy;
  if v_pend >= 2 then
    return jsonb_build_object('ok', false, 'error', 'Ya pediste turnos que la barbería todavía no confirmó. Esperá o elegí otro día.');
  end if;

  -- Barbero pedido: si no existe en la lista, se ignora.
  if v_barbero <> '' and not (v_shop.barberos ? v_barbero) then
    v_barbero := '';
  end if;

  -- "Cualquiera": se asigna el primero libre.
  if v_barbero = '' and jsonb_array_length(v_shop.barberos) > 0 then
    select b into v_barbero
    from jsonb_array_elements_text(v_shop.barberos) as b
    where not exists (
      select 1 from turnos_web t
      where t.shop_id = v_shop.id and t.fecha = p_fecha and t.hora = p_hora
        and t.barbero = b and t.estado <> 'cancelado'
    )
    limit 1;
    if v_barbero is null then
      return jsonb_build_object('ok', false, 'error', 'No hay lugar a esa hora. Elegí otra.');
    end if;
  end if;

  begin
    insert into turnos_web (shop_id, telefono, cliente_nombre, fecha, hora, barbero, servicio)
    values (v_shop.id, v_tel, v_nombre, p_fecha, p_hora, v_barbero, left(coalesce(p_servicio, ''), 40))
    returning id into v_id;
  exception when unique_violation then
    return jsonb_build_object('ok', false, 'error', 'Ese horario se acaba de ocupar. Elegí otro.');
  end;

  return jsonb_build_object('ok', true, 'turno', v_id, 'barbero', v_barbero);
end $$;

-- Turnos nuevos para que la app los importe.
create or replace function public.turnos_pendientes(p_slug text, p_secret text)
returns jsonb
language plpgsql security definer set search_path = public, extensions as $$
declare v_id uuid := _shop_por_secreto(p_slug, p_secret); v jsonb; v_hoy date;
begin
  if v_id is null then return jsonb_build_object('ok', false, 'error', 'Clave inválida'); end if;
  select (now() at time zone zona)::date into v_hoy from shops where id = v_id;
  select coalesce(jsonb_agg(jsonb_build_object(
      'id', id, 'code', code, 'telefono', telefono, 'cliente_nombre', cliente_nombre,
      'fecha', fecha, 'hora', to_char(hora, 'HH24:MI'),
      'barbero', barbero, 'servicio', servicio, 'creado', creado
    ) order by creado), '[]'::jsonb)
    into v
    from turnos_web
    where shop_id = v_id and estado = 'pendiente' and fecha >= v_hoy - 1;
  return jsonb_build_object('ok', true, 'turnos', v);
end $$;

-- Marcar turnos como ya importados.
create or replace function public.marcar_turnos(p_slug text, p_secret text, p_ids jsonb)
returns jsonb
language plpgsql security definer set search_path = public, extensions as $$
declare v_id uuid := _shop_por_secreto(p_slug, p_secret); v_n int;
begin
  if v_id is null then return jsonb_build_object('ok', false, 'error', 'Clave inválida'); end if;
  update turnos_web set estado = 'importado'
  where shop_id = v_id and estado = 'pendiente'
    and id in (select (x)::uuid from jsonb_array_elements_text(coalesce(p_ids, '[]'::jsonb)) x);
  get diagnostics v_n = row_count;
  -- Limpieza: los turnos ya importados o cancelados no se guardan para siempre.
  delete from turnos_web
  where shop_id = v_id and estado in ('importado', 'cancelado', 'confirmado')
    and creado < now() - interval '60 days';
  return jsonb_build_object('ok', true, 'marcados', v_n);
end $$;

-- Confirmar un turno desde la app (la barbería lo aprueba).
create or replace function public.confirmar_turno(p_slug text, p_secret text, p_id uuid)
returns jsonb
language plpgsql security definer set search_path = public, extensions as $$
declare v_id uuid := _shop_por_secreto(p_slug, p_secret); v_n int;
begin
  if v_id is null then return jsonb_build_object('ok', false, 'error', 'Clave inválida'); end if;
  update turnos_web set estado = 'confirmado'
  where id = p_id and shop_id = v_id and estado in ('pendiente', 'importado');
  get diagnostics v_n = row_count;
  if v_n = 0 then return jsonb_build_object('ok', false, 'error', 'El turno no existe o ya estaba confirmado.'); end if;
  return jsonb_build_object('ok', true);
end $$;

-- Rechazar un turno desde la app (libera el horario).
create or replace function public.cancelar_turno(p_slug text, p_secret text, p_id uuid)
returns jsonb
language plpgsql security definer set search_path = public, extensions as $$
declare v_id uuid := _shop_por_secreto(p_slug, p_secret); v_n int;
begin
  if v_id is null then return jsonb_build_object('ok', false, 'error', 'Clave inválida'); end if;
  update turnos_web set estado = 'cancelado'
  where id = p_id and shop_id = v_id and estado <> 'cancelado';
  get diagnostics v_n = row_count;
  if v_n = 0 then return jsonb_build_object('ok', false, 'error', 'El turno no existe o ya estaba cancelado.'); end if;
  return jsonb_build_object('ok', true);
end $$;

-- Mover un turno a otro día/hora desde la app.
create or replace function public.reagendar_turno(p_slug text, p_secret text, p_id uuid, p_fecha date, p_hora time)
returns jsonb
language plpgsql security definer set search_path = public, extensions as $$
declare
  v_id uuid := _shop_por_secreto(p_slug, p_secret);
  v_shop shops%rowtype;
  v_dow int;
  v_rangos jsonb;
  v_ok boolean := false;
  v_hoy date;
  v_ahora time;
  v_r record;
  v_n int;
begin
  if v_id is null then return jsonb_build_object('ok', false, 'error', 'Clave inválida'); end if;
  select * into v_shop from shops where id = v_id;
  v_hoy := (now() at time zone v_shop.zona)::date;
  v_ahora := (now() at time zone v_shop.zona)::time;

  if p_fecha is null or p_hora is null then
    return jsonb_build_object('ok', false, 'error', 'Elegí día y hora.');
  end if;
  if p_fecha < v_hoy or (p_fecha = v_hoy and p_hora <= v_ahora) then
    return jsonb_build_object('ok', false, 'error', 'Elegí un horario futuro.');
  end if;

  v_dow := extract(dow from p_fecha)::int;
  v_rangos := coalesce(v_shop.horario -> v_dow::text, '[]'::jsonb);
  for v_r in select (e->>0) as ini, (e->>1) as fin from jsonb_array_elements(v_rangos) e loop
    if p_hora >= (v_r.ini)::time
       and (p_hora + make_interval(mins => v_shop.duracion))::time <= (v_r.fin)::time then
      v_ok := true;
    end if;
  end loop;
  if not v_ok then
    return jsonb_build_object('ok', false, 'error', 'La barbería está cerrada a esa hora.');
  end if;

  begin
    update turnos_web set fecha = p_fecha, hora = p_hora, estado = 'importado'
    where id = p_id and shop_id = v_id and estado in ('pendiente', 'importado', 'confirmado');
    get diagnostics v_n = row_count;
  exception when unique_violation then
    return jsonb_build_object('ok', false, 'error', 'Ese horario ya está ocupado. Elegí otro.');
  end;
  if v_n = 0 then
    return jsonb_build_object('ok', false, 'error', 'El turno no existe.');
  end if;
  return jsonb_build_object('ok', true);
end $$;
