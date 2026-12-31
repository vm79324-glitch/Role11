-- 4. Contagens públicas (só números, sem quem marcou) -----------------------
-- Views de contagem agregada: nenhum dado pessoal sai daqui. Escrita de
-- cliente revogada explicitamente, como no 04.
do $$
begin
  if to_regclass('public.event_interests') is not null
     and exists (select 1 from information_schema.columns
                  where table_schema = 'public'
                    and table_name = 'event_interests'
                    and column_name = 'kind') then
    drop view if exists public.event_interest_counts;
    create view public.event_interest_counts as
      select event_id::text as event_id,
             count(*) filter (where kind = 'vou')::int as vou,
             count(*) filter (where kind = 'interesse')::int as interesse,
             count(*)::int as total
        from public.event_interests
       group by event_id;
    revoke all on table public.event_interest_counts
      from public, anon, authenticated;
    grant select on public.event_interest_counts to anon, authenticated;
  end if;
  if to_regclass('public.place_interests') is not null then
    drop view if exists public.place_interest_counts;
    create view public.place_interest_counts as
      select place_id::text as place_id,
             count(*) filter (where kind = 'vou')::int as vou,
             count(*) filter (where kind = 'interesse')::int as interesse,
             count(*)::int as total
        from public.place_interests
       group by place_id;
    revoke all on table public.place_interest_counts
      from public, anon, authenticated;
    grant select on public.place_interest_counts to anon, authenticated;
  end if;
end $$;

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
    update public.businesses
       set photo_status = 'none'
     where photo_status is null
        or photo_status not in ('none', 'pending', 'approved', 'rejected');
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
select
  (select count(*) from public.events where status::text = 'published')
    as roles_publicados,
  (select count(*) from public.businesses where status::text = 'approved')
    as empresas_aprovadas,
  (select count(*) from public.places
    where status::text in ('published', 'approved')) as lugares_publicados,
  to_regclass('public.place_interests') is not null as place_interests_existe,
  exists (select 1 from information_schema.columns
           where table_schema = 'public' and table_name = 'event_interests'
             and column_name = 'kind') as event_interests_tem_kind,
  has_table_privilege('anon', 'public.places', 'select') as anon_le_lugares,
  has_table_privilege('anon', 'public.event_interests', 'select')
    as anon_le_interesses,
  has_table_privilege('anon', 'public.event_interest_counts', 'select')
    as anon_le_contagem_roles;

commit;

notify pgrst, 'reload schema';
