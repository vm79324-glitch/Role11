// Coleta diária de CANDIDATOS a evento em fontes oficiais/públicas.
// Nunca publica: grava pendente para aprovação do administrador.
// Só páginas de listagem permitidas; título + link + data quando explícita.
// Sem copiar texto longo nem foto. Resumo é próprio e curto.
import { createClient } from "npm:@supabase/supabase-js@2";

const FONTES = [
  { nome: "Prefeitura — Agenda Cultural", url: "https://www.uruguaiana.rs.gov.br/portal/noticias/3/1/9/0/0/0" },
  { nome: "Sesc Uruguaiana", url: "https://www.sesc-rs.com.br/uruguaiana/" },
  { nome: "Unipampa Campus Uruguaiana", url: "https://unipampa.edu.br/uruguaiana/noticias" },
];
const PALAVRAS = /(feira|festival|show|teatro|exposi|oficina|palestra|semin[aá]rio|encontro|corrida|caminhada|desfile|carnaval|calif[oó]rnia|agenda|programa[cç][aã]o|inscri[cç][oõ]es|evento|m[uú]sica|esporte|cultura)/i;
const MESES: Record<string, number> = { janeiro:0, fevereiro:1, "março":2, marco:2, abril:3, maio:4, junho:5, julho:6, agosto:7, setembro:8, outubro:9, novembro:10, dezembro:11 };

function limpar(t: string) {
  return t.replace(/<[^>]+>/g, " ").replace(/&nbsp;/g, " ").replace(/&amp;/g, "&")
    .replace(/&quot;/g, '"').replace(/&#39;/g, "'").replace(/\s+/g, " ").trim();
}
function dataFutura(texto: string): string | null {
  const agora = new Date();
  let m = texto.match(/(\d{1,2})\/(\d{1,2})\/(\d{4})/);
  let d: Date | null = null;
  if (m) d = new Date(Date.UTC(+m[3], +m[2] - 1, +m[1], 15, 0));
  if (!d) {
    m = texto.toLowerCase().match(/(\d{1,2})\s+de\s+(janeiro|fevereiro|março|marco|abril|maio|junho|julho|agosto|setembro|outubro|novembro|dezembro)(?:\s+de\s+(\d{4}))?/);
    if (m) {
      let ano = m[3] ? +m[3] : agora.getUTCFullYear();
      d = new Date(Date.UTC(ano, MESES[m[2]], +m[1], 15, 0));
      if (!m[3] && d < agora) d = new Date(Date.UTC(ano + 1, MESES[m[2]], +m[1], 15, 0));
    }
  }
  if (!d || isNaN(d.getTime()) || d < agora) return null;
  return d.toISOString();
}

Deno.serve(async (req) => {
  const supabase = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);
  const { data: segredoOk } = await supabase.rpc("cron_secret_ok", { p_secret: req.headers.get("x-cron-secret") ?? "" });
  if (!segredoOk) return Response.json({ erro: "não autorizado" }, { status: 401 });
  const itens: unknown[] = []; const erros: string[] = [];
  for (const fonte of FONTES) {
    try {
      const r = await fetch(fonte.url, { headers: { "user-agent": "ConectaUruguaiana/1.0 (+https://vm79324-glitch.github.io/Role11/)" }, signal: AbortSignal.timeout(15000) });
      if (!r.ok) { erros.push(fonte.nome + ":" + r.status); continue; }
      const html = (await r.text()).slice(0, 900000);
      const re = /<a\b[^>]*href=["']([^"']+)["'][^>]*>([\s\S]{4,400}?)<\/a>/gi;
      let m: RegExpExecArray | null; let vistos = 0;
      while ((m = re.exec(html)) && vistos < 60) {
        const titulo = limpar(m[2]);
        if (titulo.length < 12 || titulo.length > 160 || !PALAVRAS.test(titulo)) continue;
        let link: string;
        try { link = new URL(m[1], fonte.url).href; } catch { continue; }
        if (!link.startsWith("https://")) continue;
        const trecho = limpar(html.slice(m.index, m.index + 900));
        const starts = dataFutura(titulo + " " + trecho);
        if (!starts) continue; // sem data futura explícita, não vira candidato
        vistos++;
        itens.push({
          title: titulo,
          summary: "Evento divulgado por " + fonte.nome + ". Confira local, horário e classificação na fonte oficial.",
          starts_at: starts, location_text: "Uruguaiana/RS — confirmar na fonte",
          category: "cultura", age_rating: 0, has_alcohol: false,
          source_name: fonte.nome, source_url: link, dedupe_key: link,
        });
      }
    } catch (e) { erros.push(fonte.nome + ":" + String(e).slice(0, 80)); }
  }
  let inseridos = 0;
  if (itens.length) {
    const { data, error } = await supabase.rpc("coletar_candidatos_eventos", { p_itens: itens });
    if (error) return Response.json({ erro: error.message, encontrados: itens.length }, { status: 500 });
    inseridos = Number(data ?? 0);
  }
  return Response.json({ encontrados: itens.length, novos_pendentes: inseridos, erros });
});
