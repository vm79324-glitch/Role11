-- 12: rolês/eventos reais de Uruguaiana (fonte oficial Prefeitura, conferido 2027-01-01)
-- Idempotente: ON CONFLICT (id) DO UPDATE. Sem foto.
-- Feira da Comunidade: abertura 2027, 03/01/2027 a partir das 10h, Praça Barão do Rio Branco,
-- música nativista com Édison Machado e Rodrigo. Livre, sem álcool confirmado.
-- Carnaval Fora de Época 2027: 25 a 27/02/2027, Av. Presidente Vargas, ingressos a partir de
-- R$ 200 (passaporte arquibancada). Horário dos desfiles ainda não anunciado: starts_at nulo
-- e texto em time, sem inventar hora. Classificação 14+ (álcool não confirmado na fonte).
insert into public.events
  (id, title, place, date, time, cat, note, data, description, starts_at, venue_name,
   category, status, source, price_cents, is_free, period, location_text, address_text,
   age_rating, has_alcohol)
values
('feira-comunidade-abertura-2027',
 'Feira da Comunidade — abertura de 2027',
 'Praça Barão do Rio Branco', '2027-01-03', 'a partir das 10h', 'cultura',
 'Música nativista com Édison Machado e Rodrigo, bancas de produtos locais.',
 '{"fonte":"https://www.uruguaiana.rs.gov.br/portal/noticias/0/3/8458/feira-da-comunidade-abre-2027-com-musica-cultura-e-valorizacao-dos-produtores-locais","conferido_em":"2027-01-01"}',
 'Evento de abertura do ano da Feira da Comunidade, com programação especial junto às atividades tradicionais da feira: produtos locais e música nativista.',
 '2027-01-03T10:00:00-03:00', 'Praça Barão do Rio Branco',
 'lazer', 'published', 'admin', null, true, 'dia',
 'Praça Barão do Rio Branco', 'Praça Barão do Rio Branco, Centro', 0, false),
('carnaval-fora-de-epoca-2027',
 'Carnaval Fora de Época 2027',
 'Avenida Presidente Vargas', null, '25 a 27/02, horário a confirmar', 'cultura',
 'Desfiles das escolas de samba. Ingressos a partir de R$ 200 (passaporte arquibancada).',
 '{"fonte":"https://www.uruguaiana.rs.gov.br/portal/noticias/0/3/8299/carnaval-fora-de-epoca-de-uruguaiana-inicia-a-pre-venda-de-ingressos-para-a-edicao-de-2027","conferido_em":"2027-01-01"}',
 'Três noites de desfiles das escolas de samba na Avenida Presidente Vargas. Realização Asesgru, apoio da Prefeitura. Horário dos desfiles ainda não anunciado.',
 null, 'Avenida Presidente Vargas',
 'lazer', 'published', 'admin', 20000, false, 'noite',
 'Avenida Presidente Vargas', 'Avenida Presidente Vargas', 14, false)
on conflict (id) do update set
  title=excluded.title, place=excluded.place, date=excluded.date, time=excluded.time,
  cat=excluded.cat, note=excluded.note, data=excluded.data,
  description=excluded.description, starts_at=excluded.starts_at,
  venue_name=excluded.venue_name, category=excluded.category, status=excluded.status,
  source=excluded.source, price_cents=excluded.price_cents, is_free=excluded.is_free,
  period=excluded.period, location_text=excluded.location_text,
  address_text=excluded.address_text, age_rating=excluded.age_rating,
  has_alcohol=excluded.has_alcohol, updated_at=now();

select id, title, starts_at, time, status, age_rating
from public.events where status='published' order by starts_at asc nulls last;
