// Login da equipe por NOME DE USUÁRIO sem expor o e-mail (auditoria 14/12/2026).
// Antes o navegador chamava a RPC email_do_usuario sem login, e qualquer pessoa
// descobria o e-mail de quem é da equipe a partir do usuário. Agora o e-mail é
// resolvido aqui no servidor e só uma sessão volta, e só com a senha certa.
//   POST { acao: "entrar", usuario, senha }      -> { access_token, refresh_token }
//   POST { acao: "recuperar", usuario, redirect } -> { ok: true } (sempre igual)
// Publicar com verify_jwt = false (é chamada antes do login).
import { createClient } from "jsr:@supabase/supabase-js@2";

const URL = Deno.env.get("SUPABASE_URL")!;
const ANON = Deno.env.get("SUPABASE_ANON_KEY")!;
const SERVICE = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const CORS = {
  "access-control-allow-origin": "*",
  "access-control-allow-headers": "authorization, apikey, content-type, x-client-info",
  "access-control-allow-methods": "POST, OPTIONS",
};
const resp = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { ...CORS, "content-type": "application/json", "cache-control": "no-store" } });
const INCORRETO = "Usuário ou senha incorretos.";

// Mesmo limite da RPC antiga (10 em 10 min, 60 por dia por IP), na tabela tentativas.
async function limiteOk(admin: ReturnType<typeof createClient>, ip: string, tipo: string, max10: number, maxDia: number) {
  const agora = Date.now();
  const desde = (ms: number) => new Date(agora - ms).toISOString();
  const [a, b] = await Promise.all([
    admin.from("tentativas").select("ip", { count: "exact", head: true }).eq("ip", ip).eq("tipo", tipo).gt("criado", desde(10 * 60e3)),
    admin.from("tentativas").select("ip", { count: "exact", head: true }).eq("ip", ip).eq("tipo", tipo).gt("criado", desde(24 * 3600e3)),
  ]);
  if (a.error || b.error) return false;
  if ((a.count ?? 0) >= max10 || (b.count ?? 0) >= maxDia) return false;
  await admin.from("tentativas").insert({ ip, tipo });
  return true;
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response(null, { headers: CORS });
  if (req.method !== "POST") return resp({ error: "Método não permitido." }, 405);
  let corpo: { acao?: string; usuario?: string; senha?: string; redirect?: string };
  try { corpo = await req.json(); } catch { return resp({ error: "Pedido inválido." }, 400); }
  const usuario = String(corpo.usuario ?? "").trim().toLowerCase().slice(0, 80);
  if (!usuario) return resp({ error: INCORRETO }, 400);

  const ip = (req.headers.get("cf-connecting-ip") || (req.headers.get("x-forwarded-for") ?? "").split(",")[0] || "desconhecido").trim().slice(0, 64);
  const admin = createClient(URL, SERVICE, { auth: { persistSession: false } });
  const tipo = corpo.acao === "recuperar" ? "recuperar" : "login";
  if (!(await limiteOk(admin, ip, tipo, 10, 60))) return resp({ error: "Muitas tentativas seguidas. Espere alguns minutos e tente de novo." }, 429);

  const { data: membro } = await admin.from("equipe").select("email").eq("usuario", usuario).eq("ativo", true).not("user_id", "is", null).maybeSingle();
  const email = (membro as { email?: string } | null)?.email ?? null;
  const publico = createClient(URL, ANON, { auth: { persistSession: false, autoRefreshToken: false } });

  if (corpo.acao === "recuperar") {
    if (email) {
      const redirect = typeof corpo.redirect === "string" && corpo.redirect.startsWith("https://") ? corpo.redirect : undefined;
      await publico.auth.resetPasswordForEmail(email, redirect ? { redirectTo: redirect } : undefined);
    }
    return resp({ ok: true });
  }

  const senha = String(corpo.senha ?? "");
  if (!email || senha.length < 8) return resp({ error: INCORRETO }, 401);
  const { data, error } = await publico.auth.signInWithPassword({ email, password: senha });
  if (error || !data.session) {
    const naoConfirmado = /confirm/i.test(error?.message ?? "");
    return resp({ error: naoConfirmado ? "Confirme o e-mail pelo link que enviamos antes de entrar." : INCORRETO }, 401);
  }
  return resp({ access_token: data.session.access_token, refresh_token: data.session.refresh_token });
});
