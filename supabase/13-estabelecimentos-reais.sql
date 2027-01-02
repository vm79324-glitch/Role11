-- 13: estabelecimentos reais no servidor (fonte oficial Turismo/Prefeitura,
-- reconferido em 2027-01-01 nas paginas de cafeterias, restaurantes e bares).
-- Idempotente: id deterministico por nome+endereco, ON CONFLICT DO UPDATE.
-- Sem foto (autorizacao do dono pendente). Mensalidade segue demonstracao:
-- nenhum valor e cobrado por este script. owner_id = administrador unico
-- (cadastro editorial da fonte oficial, nao e a conta da empresa).
alter table public.businesses add column if not exists periodo text;
alter table public.businesses add column if not exists horarios jsonb;
alter table public.businesses add column if not exists categoria_rotulo text;
do $$ begin
  if not exists (select 1 from pg_constraint where conname='businesses_periodo_check') then
    alter table public.businesses add constraint businesses_periodo_check
      check (periodo is null or periodo in ('dia','noite','madrugada'));
  end if;
end $$;
insert into public.businesses
  (id, owner_id, name, category, categoria_rotulo, description, address, address_text,
   neighborhood, phone, opening_hours, hours_text, periodo, horarios, status,
   age_rating, has_alcohol, photo_url, photo_status, source_url, verified_at)
select md5(v.name||'|'||v.address_text)::uuid,
  (select user_id from public.admin_users order by created_at limit 1),
  v.name, v.category, v.categoria_rotulo, v.description, v.address_text, v.address_text,
  v.neighborhood, v.phone, v.hours_text, v.hours_text, v.periodo, v.horarios::jsonb,
  'approved', v.age_rating, v.has_alcohol, null, 'none', v.source_url, date '2027-01-01'
from (values
('Café Havanna','gastronomia','Cafeteria','Cafeteria no anexo ao Bah Free Shop, 2º andar.','Rua João Manoel, nº 2679','Centro','(55) 99976-4600','9h às 19h30, segunda a domingo','dia','[[0,540,1170],[1,540,1170],[2,540,1170],[3,540,1170],[4,540,1170],[5,540,1170],[6,540,1170]]',0,false,'https://turismo.uruguaiana.rs.gov.br/-cafeterias/'),
('Cicci Delicatéssen, Café e Bistrô','gastronomia','Café e bistrô','Delicatéssen, café e bistrô no Centro.','Rua Tiradentes, nº 2582','Centro','(55) 3402-7779','8h às 19h30, segunda a sábado','dia','[[1,480,1170],[2,480,1170],[3,480,1170],[4,480,1170],[5,480,1170],[6,480,1170]]',0,false,'https://turismo.uruguaiana.rs.gov.br/-cafeterias/'),
('Colonial Padaria','gastronomia','Padaria','Padaria e café no Centro.','Rua Santana, nº 2935','Centro','(55) 99942-6556','7h30 às 19h30, segunda a sábado','dia','[[1,450,1170],[2,450,1170],[3,450,1170],[4,450,1170],[5,450,1170],[6,450,1170]]',0,false,'https://turismo.uruguaiana.rs.gov.br/-cafeterias/'),
('Quiero Café','gastronomia','Cafeteria','Cafeteria no Centro, aberta até a noite.','Rua Santana, nº 2507','Centro','(55) 99920-2811','8h às 22h, segunda a sábado · domingo 12h às 20h','dia','[[1,480,1320],[2,480,1320],[3,480,1320],[4,480,1320],[5,480,1320],[6,480,1320],[0,720,1200]]',0,false,'https://turismo.uruguaiana.rs.gov.br/-cafeterias/'),
('Bodegón da Esquina — Av. Presidente Vargas','gastronomia','Restaurante','Restaurante aberto do almoço ao jantar, todos os dias.','Av. Presidente Vargas, nº 3045','Centro','(55) 99107-7676','11h às 23h, segunda a domingo','dia','[[0,660,1380],[1,660,1380],[2,660,1380],[3,660,1380],[4,660,1380],[5,660,1380],[6,660,1380]]',14,false,'https://turismo.uruguaiana.rs.gov.br/-restaurantes-/-churrascarias/'),
('Bodegón da Esquina — Domingos de Almeida','gastronomia','Restaurante','Segunda casa do Bodegón, no Centro.','Rua Domingos de Almeida, nº 1394','Centro','(55) 99107-7676','11h às 23h, segunda a domingo','dia','[[0,660,1380],[1,660,1380],[2,660,1380],[3,660,1380],[4,660,1380],[5,660,1380],[6,660,1380]]',14,false,'https://turismo.uruguaiana.rs.gov.br/-restaurantes-/-churrascarias/'),
('Café da Praça Gastro Pub','gastronomia','Gastro pub','Na Praça Barão do Rio Branco, do almoço à noite.','Rua XV de Novembro, nº 1781–1945, Praça do Barão','Centro','(55) 3402-2366','10h às 0h, segunda a sábado · domingo 11h às 15h e 17h às 23h45','noite','[[1,600,1440],[2,600,1440],[3,600,1440],[4,600,1440],[5,600,1440],[6,600,1440],[0,660,900],[0,1020,1425]]',14,false,'https://turismo.uruguaiana.rs.gov.br/-restaurantes-/-churrascarias/'),
('Casa Modelo','gastronomia','Restaurante','Almoço e jantar no Centro.','Rua Treze de Maio, nº 1507','Centro','(55) 99988-6676','Terça a sábado 11h30 às 14h e 19h às 23h30 · domingo e segunda 11h30 às 14h','noite','[[2,690,840],[3,690,840],[4,690,840],[5,690,840],[6,690,840],[2,1140,1410],[3,1140,1410],[4,1140,1410],[5,1140,1410],[6,1140,1410],[0,690,840],[1,690,840]]',14,false,'https://turismo.uruguaiana.rs.gov.br/-restaurantes-/-churrascarias/'),
('Casarão Restaurante e Pizzaria','gastronomia','Restaurante e pizzaria','Almoço e noite no Centro (terça à noite fechado; domingo só à noite).','Rua XV de Novembro, nº 1709','Centro','(55) 3402-3415','Segunda a sábado 11h30 às 14h · noite 19h às 0h, exceto terça · domingo só à noite','noite','[[1,690,840],[2,690,840],[3,690,840],[4,690,840],[5,690,840],[6,690,840],[0,1140,1440],[1,1140,1440],[3,1140,1440],[4,1140,1440],[5,1140,1440],[6,1140,1440]]',14,false,'https://turismo.uruguaiana.rs.gov.br/-restaurantes-/-churrascarias/'),
('De La Deni','gastronomia','Restaurante','Jantar de terça a sábado.','Rua Monte Caseros, nº 2347','Centro','(55) 99663-1292','19h30 às 23h, terça a sábado','noite','[[2,1170,1380],[3,1170,1380],[4,1170,1380],[5,1170,1380],[6,1170,1380]]',14,false,'https://turismo.uruguaiana.rs.gov.br/-restaurantes-/-churrascarias/'),
('Bar do Reci','lazer','Bar','Bar na Bela Vista; a fonte oficial informa a abertura, sem horário de fechamento.','Av. Presidente Vargas, nº 1960','Bela Vista','(55) 99607-3533','A partir das 19h, quarta a segunda','noite','[[0,1140,null],[1,1140,null],[3,1140,null],[4,1140,null],[5,1140,null],[6,1140,null]]',18,true,'https://turismo.uruguaiana.rs.gov.br/-bares--pubs/'),
('Ferrovia Bar','lazer','Bar','Bar no Centro; a fonte oficial informa a abertura, sem horário de fechamento.','Rua General Câmara, nº 1189','Centro','(55) 99197-5667','A partir das 19h, terça a domingo','noite','[[0,1140,null],[2,1140,null],[3,1140,null],[4,1140,null],[5,1140,null],[6,1140,null]]',18,true,'https://turismo.uruguaiana.rs.gov.br/-bares--pubs/'),
('A Biroska Bar e Pub LGBT','lazer','Bar e pub','Pub no Centro; sábado vai até a madrugada.','Rua General Canabarro, nº 3081','Centro','(55) 98443-9042','Terça a sexta a partir das 21h · sábado 23h às 5h','madrugada','[[2,1260,null],[3,1260,null],[4,1260,null],[5,1260,null],[6,1380,1740]]',18,true,'https://turismo.uruguaiana.rs.gov.br/-bares--pubs/')
) as v(name,category,categoria_rotulo,description,address_text,neighborhood,phone,hours_text,periodo,horarios,age_rating,has_alcohol,source_url)
on conflict (id) do update set
  name=excluded.name, category=excluded.category,
  categoria_rotulo=excluded.categoria_rotulo, description=excluded.description,
  address=excluded.address, address_text=excluded.address_text,
  neighborhood=excluded.neighborhood, phone=excluded.phone,
  opening_hours=excluded.opening_hours, hours_text=excluded.hours_text,
  periodo=excluded.periodo, horarios=excluded.horarios, status=excluded.status,
  age_rating=excluded.age_rating, has_alcohol=excluded.has_alcohol,
  source_url=excluded.source_url, verified_at=excluded.verified_at,
  updated_at=now();
select count(*) as aprovados,
  count(*) filter (where periodo='dia') as dia,
  count(*) filter (where periodo='noite') as noite,
  count(*) filter (where periodo='madrugada') as madrugada,
  count(*) filter (where age_rating=18) as idade18
from public.businesses where status='approved';
