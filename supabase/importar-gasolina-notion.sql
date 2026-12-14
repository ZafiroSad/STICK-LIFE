-- STICK LIFE — historial de gasolina traído de Notion (base GASOLINA, leída el 2026-12-14).
-- 34 tanqueos, del 2025-12-07 al 2026-12-03, tal cual están en Notion (incluidos los 3 con datos
-- dudosos, que la app marca «revisar»). Se corre en el editor SQL de Supabase DESPUÉS de schema.sql.
--
-- A qué cuenta entran: a la del dueño de STICK BUDGETS (hay un solo dueño en esa tabla; si hubiera
-- más de uno, el script se detiene sin insertar nada).
-- No duplica: un tanqueo con la misma fecha, monto y kilometraje que uno existente se salta, así
-- que se puede correr dos veces sin problema.

do $$
declare dueno uuid; n int;
begin
  select count(distinct user_id) into n from public.budgets_cuentas;
  if n <> 1 then raise exception 'Se esperaba un solo dueño en budgets_cuentas y hay %', n; end if;
  select distinct user_id into dueno from public.budgets_cuentas;

  insert into life.tanqueos (user_id, fecha, valor, trip, km)
  select dueno, v.fecha, v.valor, v.trip, v.km
  from (values
    ('2025-12-07'::date, 150000, 349,   110227),
    ('2025-12-27',       150000, 337,   110564),
    ('2026-01-01',       150000, 330,   111582),
    ('2026-01-15',       150000, 343,   110906),
    ('2026-01-26',       150000, 347,   111253),
    ('2026-02-25',       150000, 371.9, 111954),
    ('2026-03-16',       150000, 112,   375),
    ('2026-04-06',        75000, 375,   112695),
    ('2026-04-14',        75000, 130,   112824),
    ('2026-04-18',       150000, 142,   112967),
    ('2026-05-01',        75000, 327,   113294),
    ('2026-05-05',        75000, 133,   113427),
    ('2026-05-16',       150000, 362,   113656),
    ('2026-06-12',       150000, 327,   113983),
    ('2026-07-01',       150000, 302,   114285),
    ('2026-07-10',       150000, 445,   114730),
    ('2026-07-23',        75000, 393,   115123),
    ('2026-07-29',        50000, 256,   115379),
    ('2026-08-01',       150000, 110,   115488),
    ('2026-08-12',       150000, 415,   115902),
    ('2026-08-25',        70000, 365,   116267),
    ('2026-08-31',       150000, 175,   116441),
    ('2026-09-08',       140000, 412,   116854),
    ('2026-09-21',        75000, 400,   117253),
    ('2026-09-26',        50000, 190,   117442),
    ('2026-10-02',       150000, 158,   117599),
    ('2026-10-12',       150000, 382,   117981),
    ('2026-10-22',        50000, 425,   118406),
    ('2026-10-26',        50000, 102,   118515),
    ('2026-10-29',        50000, 160,   118672),
    ('2026-11-03',       150000, 105,   118779),
    ('2026-11-11',       150000, 390,   119169),
    ('2026-11-23',       150000, 380,   119547),
    ('2026-12-03',       150000, 391,   119938)
  ) as v(fecha, valor, trip, km)
  where not exists (
    select 1 from life.tanqueos t
    where t.user_id = dueno and t.fecha = v.fecha and t.valor = v.valor and t.km = v.km);
end $$;

-- Verificación: debe decir 34 tanqueos y $4.060.000 en total.
select count(*) as tanqueos, sum(valor) as total_pesos, min(fecha) as primero, max(fecha) as ultimo
from life.tanqueos;
