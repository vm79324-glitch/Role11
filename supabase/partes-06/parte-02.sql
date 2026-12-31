    revoke all on table public.event_interests from public, anon, authenticated;
    grant select, insert, update, delete on public.event_interests to authenticated;
    drop policy if exists event_interests_read_own on public.event_interests;
    create policy event_interests_read_own on public.event_interests
      for select to authenticated
      using (user_id = auth.uid() or public.is_admin());
    drop policy if exists event_interests_insert_own on public.event_interests;
    create policy event_interests_insert_own on public.event_interests
      for insert to authenticated
      with check (user_id = auth.uid() and public.is_active_user()
                  and exists (select 1 from public.events e
                               where e.id::text = event_interests.event_id::text
                                 and e.status = 'published'));
    drop policy if exists event_interests_update_own on public.event_interests;
    create policy event_interests_update_own on public.event_interests
      for update to authenticated
      using (user_id = auth.uid() or public.is_admin())
      with check (user_id = auth.uid() and public.is_active_user());
    drop policy if exists event_interests_delete_own on public.event_interests;
    create policy event_interests_delete_own on public.event_interests
      for delete to authenticated
      using (user_id = auth.uid() or public.is_admin());
  end if;
end $$;

-- 3. Interesse em lugar (ponto turístico/arredores) -------------------------
create table if not exists public.place_interests (
  user_id uuid not null references public.profiles (id) on delete cascade,
  place_id text not null references public.places (id) on delete cascade,
  kind text not null default 'interesse' check (kind in ('vou', 'interesse')),
  created_at timestamptz not null default now(),
  primary key (user_id, place_id)
);
alter table public.place_interests enable row level security;
revoke all on table public.place_interests from public, anon, authenticated;
grant select, insert, update, delete on public.place_interests to authenticated;
drop policy if exists place_interests_read_own on public.place_interests;
create policy place_interests_read_own on public.place_interests
  for select to authenticated
  using (user_id = auth.uid() or public.is_admin());
drop policy if exists place_interests_insert_own on public.place_interests;
create policy place_interests_insert_own on public.place_interests
  for insert to authenticated
  with check (user_id = auth.uid() and public.is_active_user()
              and exists (select 1 from public.places p
                           where p.id::text = place_interests.place_id::text
                             and p.status::text in ('published', 'approved')));
drop policy if exists place_interests_update_own on public.place_interests;
create policy place_interests_update_own on public.place_interests
  for update to authenticated
  using (user_id = auth.uid() or public.is_admin())
  with check (user_id = auth.uid() and public.is_active_user());
drop policy if exists place_interests_delete_own on public.place_interests;
create policy place_interests_delete_own on public.place_interests
  for delete to authenticated
  using (user_id = auth.uid() or public.is_admin());

-- 4. Contagens públicas (só números, sem quem marcou) -----------------------
-- Views de contagem agregada: nenhum dado pessoal sai daqui. Escrita de
-- cliente revogada explicitamente, como no 04.
drop view if exists public.event_interest_counts;
create view public.event_interest_counts as
  select event_id::text as event_id,
         count(*) filter (where kind = 'vou')::int as vou,
         count(*) filter (where kind = 'interesse')::int as interesse,
         count(*)::int as total
    from public.event_interests
   group by event_id;
drop view if exists public.place_interest_counts;
create view public.place_interest_counts as
  select place_id::text as place_id,
         count(*) filter (where kind = 'vou')::int as vou,
         count(*) filter (where kind = 'interesse')::int as interesse,
         count(*)::int as total
    from public.place_interests
   group by place_id;
revoke all on table public.event_interest_counts, public.place_interest_counts
  from public, anon, authenticated;
revoke insert, update, delete, truncate, references, trigger
  on table public.event_interest_counts, public.place_interest_counts
  from public, anon, authenticated;
grant select on public.event_interest_counts, public.place_interest_counts
  to anon, authenticated;

-- 5. Estabelecimentos reais: contato, horário, foto autorizada e fonte ----
-- Foto da fachada só aparece com photo_status='approved' (moderação do ADM)
-- e crédito/licença registrados. Nunca copiar foto do Google Maps/Street
-- View ou de terceiros sem licença/autorização.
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
      add column if not exists verified_at date;
    update public.businesses
       set photo_status = 'none'
     where photo_status not in ('none', 'pending', 'approved', 'rejected');
    if not exists (select 1 from pg_constraint
                    where conname = 'businesses_photo_status_check'
                      and conrelid = 'public.businesses'::regclass) then
      alter table public.businesses add constraint businesses_photo_status_check
        check (photo_status in ('none', 'pending', 'approved', 'rejected'));
    end if;
    if not exists (select 1 from pg_constraint
                    where conname = 'businesses_photo_url_check'
