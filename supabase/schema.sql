-- STICK LIFE v5.0 — tablas en el proyecto STICK SUITE (kteqbqdbgopdqjpmoqte), schema propio `life`.
-- Se corre UNA vez en el editor SQL de Supabase. Es idempotente: correrlo de nuevo no rompe nada
-- ni borra datos. Después hay que exponer el schema: Project Settings → Data API → Exposed schemas → `life`.
--
-- Seguridad: cada fila lleva `user_id` (lo pone la base con auth.uid(); la app nunca lo envía) y
-- cada tabla tiene RLS con una política por operación, solo para usuarios con sesión.
-- Sin sesión (rol `anon`) no hay ningún permiso sobre estas tablas.

create schema if not exists life;
grant usage on schema life to authenticated, service_role;

-- ── Hábitos ──────────────────────────────────────────────────────────────────
create table if not exists life.habitos (
  id          uuid primary key default gen_random_uuid(),
  user_id     uuid not null default auth.uid() references auth.users(id) on delete cascade,
  nombre      text not null check (char_length(nombre) between 1 and 80),
  icono       text not null default 'check' check (icono ~ '^[a-z]{1,20}$'),
  color       text not null default 'emerald'
              check (color in ('emerald','sky','violet','amber','orange','rose','teal','slate')),
  tipo        text not null default 'check' check (tipo in ('check','count')),
  meta        numeric not null default 1 check (meta >= 1),
  unidad      text not null default '' check (char_length(unidad) <= 20),
  frecuencia  jsonb not null default '{"type":"daily"}'::jsonb,
  orden       integer not null default 0,
  creado      date not null default current_date,
  archivado   boolean not null default false,
  actualizado timestamptz not null default now()
);
create index if not exists habitos_user_idx on life.habitos (user_id);

-- ── Marcas: lo hecho de cada hábito en cada día (sí/no guarda 1; cantidad, lo acumulado) ──
create table if not exists life.marcas (
  habito_id   uuid not null references life.habitos(id) on delete cascade,
  fecha       date not null,
  user_id     uuid not null default auth.uid() references auth.users(id) on delete cascade,
  valor       numeric not null check (valor > 0),
  actualizado timestamptz not null default now(),
  primary key (habito_id, fecha)
);
create index if not exists marcas_user_fecha_idx on life.marcas (user_id, fecha);

-- ── Tanqueos de gasolina ─────────────────────────────────────────────────────
create table if not exists life.tanqueos (
  id          uuid primary key default gen_random_uuid(),
  user_id     uuid not null default auth.uid() references auth.users(id) on delete cascade,
  fecha       date not null,
  valor       numeric not null check (valor > 0),   -- pesos pagados
  trip        numeric not null default 0 check (trip >= 0),  -- km desde el tanqueo anterior
  km          numeric not null default 0 check (km >= 0),    -- odómetro
  actualizado timestamptz not null default now()
);
create index if not exists tanqueos_user_fecha_idx on life.tanqueos (user_id, fecha);

-- ── Permisos de tabla (sin esto la base responde "permission denied" antes de mirar RLS) ──
grant select, insert, update, delete on life.habitos, life.marcas, life.tanqueos to authenticated;
grant all on life.habitos, life.marcas, life.tanqueos to service_role;

-- ── RLS: una política por operación; la columna va calificada con su tabla ──────
alter table life.habitos  enable row level security;
alter table life.marcas   enable row level security;
alter table life.tanqueos enable row level security;

drop policy if exists habitos_select on life.habitos;
drop policy if exists habitos_insert on life.habitos;
drop policy if exists habitos_update on life.habitos;
drop policy if exists habitos_delete on life.habitos;
create policy habitos_select on life.habitos for select to authenticated using (habitos.user_id = auth.uid());
create policy habitos_insert on life.habitos for insert to authenticated with check (habitos.user_id = auth.uid());
create policy habitos_update on life.habitos for update to authenticated
  using (habitos.user_id = auth.uid()) with check (habitos.user_id = auth.uid());
create policy habitos_delete on life.habitos for delete to authenticated using (habitos.user_id = auth.uid());

-- Una marca solo entra si es del usuario Y el hábito al que apunta también es suyo.
drop policy if exists marcas_select on life.marcas;
drop policy if exists marcas_insert on life.marcas;
drop policy if exists marcas_update on life.marcas;
drop policy if exists marcas_delete on life.marcas;
create policy marcas_select on life.marcas for select to authenticated using (marcas.user_id = auth.uid());
create policy marcas_insert on life.marcas for insert to authenticated
  with check (marcas.user_id = auth.uid()
    and exists (select 1 from life.habitos h where h.id = marcas.habito_id and h.user_id = auth.uid()));
create policy marcas_update on life.marcas for update to authenticated
  using (marcas.user_id = auth.uid())
  with check (marcas.user_id = auth.uid()
    and exists (select 1 from life.habitos h where h.id = marcas.habito_id and h.user_id = auth.uid()));
create policy marcas_delete on life.marcas for delete to authenticated using (marcas.user_id = auth.uid());

drop policy if exists tanqueos_select on life.tanqueos;
drop policy if exists tanqueos_insert on life.tanqueos;
drop policy if exists tanqueos_update on life.tanqueos;
drop policy if exists tanqueos_delete on life.tanqueos;
create policy tanqueos_select on life.tanqueos for select to authenticated using (tanqueos.user_id = auth.uid());
create policy tanqueos_insert on life.tanqueos for insert to authenticated with check (tanqueos.user_id = auth.uid());
create policy tanqueos_update on life.tanqueos for update to authenticated
  using (tanqueos.user_id = auth.uid()) with check (tanqueos.user_id = auth.uid());
create policy tanqueos_delete on life.tanqueos for delete to authenticated using (tanqueos.user_id = auth.uid());

-- ── `actualizado` lo pone la base en cada cambio (no es SECURITY DEFINER) ─────────
create or replace function life.tocar_actualizado() returns trigger
language plpgsql set search_path = '' as $$
begin new.actualizado := now(); return new; end $$;

drop trigger if exists habitos_actualizado on life.habitos;
create trigger habitos_actualizado before update on life.habitos
  for each row execute function life.tocar_actualizado();
drop trigger if exists marcas_actualizado on life.marcas;
create trigger marcas_actualizado before update on life.marcas
  for each row execute function life.tocar_actualizado();
drop trigger if exists tanqueos_actualizado on life.tanqueos;
create trigger tanqueos_actualizado before update on life.tanqueos
  for each row execute function life.tocar_actualizado();

-- ── Puente (VIERNES y Claude leen sin iniciar sesión): solo lectura para `claude_lector` ──
-- Mismo patrón que BUDGETS y ASSETS: permiso SELECT + una política de lectura por tabla.
grant usage on schema life to claude_lector;
grant select on life.habitos, life.marcas, life.tanqueos to claude_lector;
drop policy if exists claude_lector_select on life.habitos;
drop policy if exists claude_lector_select on life.marcas;
drop policy if exists claude_lector_select on life.tanqueos;
create policy claude_lector_select on life.habitos  for select to claude_lector using (true);
create policy claude_lector_select on life.marcas   for select to claude_lector using (true);
create policy claude_lector_select on life.tanqueos for select to claude_lector using (true);

-- ── Cuentas (v5.2): bóveda de contraseñas ────────────────────────────────────────
-- La app cifra cada cuenta en el dispositivo con una llave que sale del PIN del usuario; aquí
-- solo llega texto cifrado. `boveda` guarda la sal y una prueba cifrada (para saber si el PIN es
-- el correcto); el PIN no se guarda. Estas dos tablas NO se abren a `claude_lector`.
create table if not exists life.boveda (
  user_id uuid primary key default auth.uid() references auth.users(id) on delete cascade,
  sal     text not null check (char_length(sal) between 16 and 64),
  vueltas integer not null check (vueltas >= 100000),
  prueba  text not null check (char_length(prueba) between 20 and 200),
  creado  timestamptz not null default now()
);
create table if not exists life.cuentas (
  id          uuid primary key default gen_random_uuid(),
  user_id     uuid not null default auth.uid() references auth.users(id) on delete cascade,
  cifrado     text not null check (char_length(cifrado) between 20 and 8000),
  actualizado timestamptz not null default now()
);
create index if not exists cuentas_user_idx on life.cuentas (user_id);

grant select, insert, update, delete on life.boveda, life.cuentas to authenticated;
grant all on life.boveda, life.cuentas to service_role;
alter table life.boveda  enable row level security;
alter table life.cuentas enable row level security;

drop policy if exists boveda_select on life.boveda;
drop policy if exists boveda_insert on life.boveda;
drop policy if exists boveda_update on life.boveda;
drop policy if exists boveda_delete on life.boveda;
create policy boveda_select on life.boveda for select to authenticated using (boveda.user_id = auth.uid());
create policy boveda_insert on life.boveda for insert to authenticated with check (boveda.user_id = auth.uid());
create policy boveda_update on life.boveda for update to authenticated
  using (boveda.user_id = auth.uid()) with check (boveda.user_id = auth.uid());
create policy boveda_delete on life.boveda for delete to authenticated using (boveda.user_id = auth.uid());

drop policy if exists cuentas_select on life.cuentas;
drop policy if exists cuentas_insert on life.cuentas;
drop policy if exists cuentas_update on life.cuentas;
drop policy if exists cuentas_delete on life.cuentas;
create policy cuentas_select on life.cuentas for select to authenticated using (cuentas.user_id = auth.uid());
create policy cuentas_insert on life.cuentas for insert to authenticated with check (cuentas.user_id = auth.uid());
create policy cuentas_update on life.cuentas for update to authenticated
  using (cuentas.user_id = auth.uid()) with check (cuentas.user_id = auth.uid());
create policy cuentas_delete on life.cuentas for delete to authenticated using (cuentas.user_id = auth.uid());

drop trigger if exists cuentas_actualizado on life.cuentas;
create trigger cuentas_actualizado before update on life.cuentas
  for each row execute function life.tocar_actualizado();

-- ── Verificación: 5 tablas con RLS activo; 5 políticas en las tres primeras y 4 en boveda y cuentas ──
select c.relname as tabla, c.relrowsecurity as rls,
       (select count(*) from pg_policies p where p.schemaname = 'life' and p.tablename = c.relname) as politicas
from pg_class c join pg_namespace n on n.oid = c.relnamespace
where n.nspname = 'life' and c.relkind = 'r' order by 1;
