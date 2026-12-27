// Apaga conversas do WhatsApp e fotos de referência com mais de 6 meses, menos as marcadas "guardar" (regras em 18_limpeza_conversas.sql).
// Publicar com verify_jwt desligado: quem autoriza é o token interno do banco.
// Sem {"executar": true}, só conta o que seria apagado.
import { createClient } from "jsr:@supabase/supabase-js@2";

const LOTE = 100;
const MAX_LOTES = 50;

Deno.serve(async (req) => {
  const token = req.headers.get("x-lembrete-token");
  if (req.method !== "POST" || !token) return new Response("Forbidden", { status: 403 });
  const admin = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, { auth: { persistSession: false } });
  const { data: seg } = await admin.from("segredos_internos").select("valor").eq("nome", "lembretes").maybeSingle();
  if (!seg?.valor || seg.valor !== token) return new Response("Forbidden", { status: 403 });

  const corpo = await req.json().catch(() => ({}));
  const executar = corpo?.executar === true;
  try {
    let fotos = 0;
    for (let i = 0; executar && i < MAX_LOTES; i++) {
      const { data, error } = await admin.rpc("limpeza_fotos_vencidas", { p_limite: LOTE });
      if (error) throw error;
      const caminhos = (data ?? []) as string[];
      if (!caminhos.length) break;
      const { data: apagadas, error: erroFotos } = await admin.storage.from("referencias").remove(caminhos);
      if (erroFotos) throw erroFotos;
      if (!apagadas?.length) throw new Error("O Storage não apagou nenhuma foto do lote.");
      fotos += apagadas.length;
    }
    // Mensagens só depois das fotos: se uma foto falhar, a rotina para e tenta de novo no dia seguinte.
    const { data, error } = await admin.rpc("limpar_conversas", { p_executar: executar });
    if (error) throw error;
    return Response.json({ ...data, fotos_apagadas: fotos });
  } catch (e) {
    console.error("Erro na limpeza das conversas", e);
    return new Response("erro", { status: 500 });
  }
});
