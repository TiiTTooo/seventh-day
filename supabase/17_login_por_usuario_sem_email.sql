-- Auditoria 14/12/2026: email_do_usuario podia ser chamada sem login e devolvia o
-- e-mail de quem é da equipe a partir do usuário. O login por usuário agora passa
-- pela Edge Function "entrar" (service role). Rodar DEPOIS de publicar a função e o site.
revoke execute on function public.email_do_usuario(text) from public, anon, authenticated;
