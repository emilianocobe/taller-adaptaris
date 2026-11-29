-- Nube colectiva del taller «Marketing Digital 2027» · Adaptaris y OSDEPYM · 2/12/2026
-- Pegar UNA vez en Supabase → SQL Editor → Run. Se puede volver a correr sin romper nada.
--
-- Qué hace:
--   · Guarda palabras clave anónimas por zona del IKIGAI (4 círculos, 4 cruces y el centro), extraídas en el
--     navegador de lo que cada persona escribe en su IKIGAI (hasta 6 por zona; las frases nunca se envían).
--   · Nadie puede leer ni escribir las tablas directamente: solo dos funciones públicas.
--       nube_aportar  → reemplaza el aporte de una persona (identificador aleatorio, sin nombre ni email).
--       nube_totales  → devuelve cuántas personas eligieron cada palabra en cada zona.
--   · Filtro automático: descarta groserías, links, mails y números largos (teléfonos, documentos).
--   · Emergencia: para ocultar una palabra que se haya colado, Table Editor → nube_ocultas → Insert row
--     con la sala y la palabra tal como aparece en la nube (en minúsculas).

create table if not exists public.nube_salas (
  sala text primary key,
  abierta boolean not null default true,
  creada timestamptz not null default now()
);

create table if not exists public.nube_aportes (
  id bigint generated always as identity primary key,
  sala text not null references public.nube_salas(sala) on delete cascade,
  token text not null,
  zona text not null check (zona in ('love','skill','need','sustain','passion','mission','profession','vocation','direction')),
  palabra text not null check (char_length(palabra) between 2 and 40),
  creado timestamptz not null default now()
);
create index if not exists nube_aportes_sala_token on public.nube_aportes (sala, token);
create index if not exists nube_aportes_sala_zona on public.nube_aportes (sala, zona);

create table if not exists public.nube_ocultas (
  sala text not null references public.nube_salas(sala) on delete cascade,
  palabra text not null,
  primary key (sala, palabra)
);

alter table public.nube_salas enable row level security;
alter table public.nube_aportes enable row level security;
alter table public.nube_ocultas enable row level security;
revoke all on public.nube_salas, public.nube_aportes, public.nube_ocultas from anon, authenticated;

create or replace function public.nube_normalizar(p text)
returns text language sql immutable set search_path = public as $$
  select nullif(btrim(regexp_replace(regexp_replace(lower(coalesce(p, '')), '[^a-z0-9áéíóúüñ ]+', ' ', 'g'), '\s+', ' ', 'g')), '')
$$;

create or replace function public.nube_permitida(p text)
returns boolean language sql immutable set search_path = public as $$
  select p is not null
    and char_length(p) between 2 and 40
    and array_length(string_to_array(p, ' '), 1) <= 4
    and p !~ '[0-9]{5,}'
    and not exists (
      select 1 from unnest(string_to_array(translate(p, 'áéíóúü', 'aeiouu'), ' ')) as t(w)
      where w = any (array[
        'puta','putas','puto','putos','putita','putito','mierda','mierdas','carajo','concha','conchas',
        'pija','pijas','pijudo','verga','vergas','garcha','garchar','chota','chotas','choto','culo','culos',
        'orto','forro','forra','forros','forras','idiota','idiotas','imbecil','imbeciles','estupido',
        'estupida','tarado','tarada','mogolico','mogolica','trolo','trola','trolos','hdp','hijoputa',
        'cagar','cagada','cagon','coger','cojer','cogida','porno','nazi','nazis','hitler','sorete','soretes',
        'pajero','pajera','paja','pete','petero','petera','gil','gila','giles'
      ])
      or w ~ '^(mierd|pelotud|bolud|conchud|maric|hijodeput|reputisim|garcha)'
    )
$$;

create or replace function public.nube_aportar(p_sala text, p_token text, p_items jsonb)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  v_abierta boolean;
  v_item jsonb;
  v_zona text;
  v_raw text;
  v_norm text;
  v_cuenta jsonb := '{}'::jsonb;
  v_n int := 0;
  v_z int;
begin
  select abierta into v_abierta from nube_salas where sala = p_sala;
  if v_abierta is distinct from true then
    raise exception 'La nube de esta sala está cerrada.' using errcode = 'P0001';
  end if;
  if p_token is null or p_token !~ '^[a-f0-9]{32,64}$' then
    raise exception 'Identificador inválido.' using errcode = 'P0001';
  end if;
  if p_items is null or jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) > 60 then
    raise exception 'Aporte inválido.' using errcode = 'P0001';
  end if;
  if (select count(*) from nube_aportes where sala = p_sala) > 60000 then
    raise exception 'La nube alcanzó su capacidad.' using errcode = 'P0001';
  end if;

  delete from nube_aportes where sala = p_sala and token = p_token;

  for v_item in select value from jsonb_array_elements(p_items) loop
    v_zona := v_item ->> 'zona';
    v_raw := left(coalesce(v_item ->> 'palabra', ''), 80);
    continue when v_zona is null or v_zona not in ('love','skill','need','sustain','passion','mission','profession','vocation','direction');
    continue when v_raw ~* '(https?://|www\.|@|\.(com|ar|net|org|io|app)(\s|$))';
    v_norm := nube_normalizar(v_raw);
    continue when not coalesce(nube_permitida(v_norm), false);
    v_z := coalesce((v_cuenta ->> v_zona)::int, 0);
    continue when v_z >= 6;
    continue when exists (select 1 from nube_aportes where sala = p_sala and token = p_token and zona = v_zona and palabra = v_norm);
    insert into nube_aportes (sala, token, zona, palabra) values (p_sala, p_token, v_zona, v_norm);
    v_cuenta := jsonb_set(v_cuenta, array[v_zona], to_jsonb(v_z + 1), true);
    v_n := v_n + 1;
  end loop;

  return jsonb_build_object('guardadas', v_n);
end
$$;

create or replace function public.nube_totales(p_sala text)
returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'participantes', (select count(distinct token) from nube_aportes where sala = p_sala),
    'palabras', coalesce((
      select jsonb_agg(jsonb_build_object('zona', zona, 'palabra', palabra, 'personas', personas) order by personas desc, palabra)
      from (
        select a.zona, a.palabra, count(distinct a.token)::int as personas
        from nube_aportes a
        where a.sala = p_sala
          and not exists (select 1 from nube_ocultas o where o.sala = a.sala and o.palabra = a.palabra)
        group by a.zona, a.palabra
        order by personas desc, a.palabra
        limit 2500
      ) t
    ), '[]'::jsonb)
  )
$$;

revoke all on function public.nube_normalizar(text) from public;
revoke all on function public.nube_permitida(text) from public;
revoke all on function public.nube_aportar(text, text, jsonb) from public;
revoke all on function public.nube_totales(text) from public;
grant execute on function public.nube_aportar(text, text, jsonb) to anon, authenticated;
grant execute on function public.nube_totales(text) to anon, authenticated;

insert into public.nube_salas (sala) values ('osdepym-2026-12-02') on conflict (sala) do nothing;
insert into public.nube_salas (sala) values ('ensayo') on conflict (sala) do nothing;

-- Comprobación: tiene que devolver {"participantes": 0, "palabras": []} la primera vez.
select public.nube_totales('osdepym-2026-12-02');
