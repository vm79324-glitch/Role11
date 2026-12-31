                      and conrelid = 'public.businesses'::regclass) then
      alter table public.businesses add constraint businesses_photo_url_check
        check (photo_url is null or photo_url ~ '^https://');
    end if;
  end if;
end $$;

-- 6. Conferência final (só contagens/flags, sem dado pessoal) ---------------
select
  (select count(*) from public.events where status = 'published') as roles_publicados,
  (select count(*) from public.businesses where status = 'approved') as empresas_aprovadas,
  (select count(*) from public.places
    where status::text in ('published', 'approved')) as lugares_publicados,
  has_table_privilege('anon', 'public.places', 'select') as anon_le_lugares,
  has_table_privilege('anon', 'public.event_interests', 'select') as anon_le_interesses,
  has_table_privilege('anon', 'public.place_interests', 'select') as anon_le_interesses_lugar,
  has_table_privilege('anon', 'public.event_interest_counts', 'select') as anon_le_contagem_roles,
  has_table_privilege('anon', 'public.place_interest_counts', 'select') as anon_le_contagem_lugares;

commit;

notify pgrst, 'reload schema';
