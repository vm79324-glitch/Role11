-- 5. Estabelecimentos reais: contato, horário, foto autorizada e fonte ----
-- Foto da fachada só aparece com photo_status='approved' (moderação do
-- ADM) e crédito/licença registrados. Nunca copiar foto do Google
-- Maps/Street View ou de terceiros sem licença/autorização.
do $$
begin
  if to_regclass('public.businesses') is not null then
    alter table public.businesses
      add column if not exists phone text,
      add column if not exists hours_text text,
      add column if not exists photo_url text,
      add column if not exists photo_credit text,
      add column if not exists photo_license text,
      add column if not exists photo_status text not null default 'none',
      add column if not exists source_url text,
      add column if not exists verified_at date,
      add column if not exists age_rating smallint not null default 0,
      add column if not exists has_alcohol boolean not null default false;
    if exists (select 1 from public.businesses
                where photo_status is null
                   or photo_status not in
                      ('none', 'pending', 'approved', 'rejected')) then
      update public.businesses
         set photo_status = 'none'
       where photo_status is null
          or photo_status not in ('none', 'pending', 'approved', 'rejected');
    end if;
    alter table public.businesses
      alter column photo_status set default 'none',
      alter column photo_status set not null;
    if not exists (select 1 from pg_constraint
                    where conname = 'businesses_photo_status_check'
                      and conrelid = 'public.businesses'::regclass) then
      alter table public.businesses add constraint businesses_photo_status_check
        check (photo_status in ('none', 'pending', 'approved', 'rejected'));
    end if;
    if not exists (select 1 from pg_constraint
                    where conname = 'businesses_photo_url_check'
                      and conrelid = 'public.businesses'::regclass) then
      alter table public.businesses add constraint businesses_photo_url_check
        check (photo_url is null or photo_url ~ '^https://');
    end if;
  end if;
  if to_regclass('public.events') is not null then
    alter table public.events
      add column if not exists age_rating smallint not null default 14,
      add column if not exists has_alcohol boolean not null default false;
  end if;
end $$;

-- 6. Conferência final (só contagens/flags, sem dado pessoal) ---------------
-- Guardada: tabela/coluna ausente vira null/false, nunca 42P01/42703
-- (has_table_privilege e count direto abortariam sem a tabela).
-- bora_conta executa a contagem numa subtransação: se a tabela/coluna
-- não existir, devolve null em vez de abortar a transação inteira.
create or replace function pg_temp.bora_conta(p_sql text)
returns bigint
language plpgsql
as $q$
declare
  v bigint;
begin
  execute p_sql into v;
  return v;
exception when others then
  return null;
end
$q$;

select
  pg_temp.bora_conta(
    'select count(*) from public.events '
    'where status::text = ''published''') as roles_publicados,
  pg_temp.bora_conta(
    'select count(*) from public.businesses '
    'where status::text = ''approved''') as empresas_aprovadas,
  pg_temp.bora_conta(
    'select count(*) from public.places '
    'where status::text in (''published'', ''approved'')')
    as lugares_publicados,
  to_regclass('public.place_interests') is not null as place_interests_existe,
  exists (select 1 from information_schema.columns
           where table_schema = 'public' and table_name = 'event_interests'
             and column_name = 'kind') as event_interests_tem_kind,
  case when to_regclass('public.places') is null then false
       else has_table_privilege('anon', 'public.places', 'select')
  end as anon_le_lugares,
  case when to_regclass('public.event_interests') is null then false
       else has_table_privilege('anon', 'public.event_interests', 'select')
  end as anon_le_interesses,
  case when to_regclass('public.event_interest_counts') is null then false
       else has_table_privilege('anon', 'public.event_interest_counts',
                                'select')
  end as anon_le_contagem_roles,
  (select count(*) from pg_trigger t
     join pg_class c on c.oid = t.tgrelid
     join pg_namespace n on n.oid = c.relnamespace
     join pg_proc p on p.oid = t.tgfoid
    where not t.tgisinternal and n.nspname in ('public', 'auth')
      and pg_temp.bora_legado_quebrado(p.prosrc))
    as gatilhos_legados_quebrados;

drop function if exists pg_temp.bora_conta(text);
drop function if exists pg_temp.bora_quarentena(boolean);
drop function if exists pg_temp.bora_legado_quebrado(text);

commit;

notify pgrst, 'reload schema';
