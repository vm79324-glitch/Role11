-- 16: datas estruturadas do Carnaval Fora de Época 2027 (25 a 27/02/2027,
-- fonte oficial da Prefeitura, conferido em 2027-01-01 no script 12).
-- O horário dos desfiles continua sem anúncio: starts_at segue nulo e o
-- texto em time não muda. date/ends_at permitem ao aplicativo manter o
-- encontro visível até o fim do último dia e retirá-lo depois, sem apagar
-- o registro (histórico do administrador preservado). Idempotente.
update public.events
set date = '2027-02-25',
    ends_at = '2027-02-27T23:59:59-03:00',
    updated_at = now()
where id = 'carnaval-fora-de-epoca-2027'
  and (date is distinct from '2027-02-25'
       or ends_at is distinct from '2027-02-27T23:59:59-03:00'::timestamptz);

select id, title, starts_at, ends_at, date, time, status
from public.events
where status = 'published'
order by coalesce(starts_at, date::timestamptz) asc nulls last;
