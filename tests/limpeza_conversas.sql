-- Teste da limpeza de conversas em Postgres descartável, nunca no banco real. Uso: tests/limpeza_conversas.sh
\set ON_ERROR_STOP on
insert into conversas(id,canal,telefone,ultima_msg) values
 ('00000000-0000-0000-0000-000000000001','whatsapp','11900000001', now() - interval '7 months'),
 ('00000000-0000-0000-0000-000000000002','whatsapp','11900000002', now() - interval '1 day');
insert into mensagens(conversa_id,papel,texto,criado) values
 ('00000000-0000-0000-0000-000000000001','cliente','antiga', now() - interval '7 months'),
 ('00000000-0000-0000-0000-000000000002','cliente','antiga de cliente frequente', now() - interval '8 months'),
 ('00000000-0000-0000-0000-000000000002','cliente','recente', now() - interval '1 day');
insert into storage.objects(bucket_id,name,created_at) values
 ('referencias','a/velha.jpg', now() - interval '7 months'), ('referencias','a/nova.jpg', now()), ('clientes','perfil.jpg', now() - interval '2 years');
insert into agendamentos(cliente_nome,created_at,fotos) values ('Antigo', now() - interval '7 months', array['a/velha.jpg']), ('Novo', now(), array['a/nova.jpg']);
do $$
declare r json;
begin
  if (select array_agg(x) from limpeza_fotos_vencidas() x) <> array['a/velha.jpg'] then raise exception 'FALHOU: lista de fotos'; end if;
  r := limpar_conversas();
  if (r->>'mensagens')::int <> 2 or (r->>'conversas')::int <> 1 or (r->>'fotos_restantes')::int <> 1 then raise exception 'FALHOU: contagem %', r; end if;
  if (select count(*) from mensagens) <> 3 then raise exception 'FALHOU: a contagem apagou dados'; end if;
  delete from storage.objects where name = 'a/velha.jpg'; -- papel da função "limpeza"
  perform limpar_conversas(true);
  if (select string_agg(texto, ',') from mensagens) <> 'recente' then raise exception 'FALHOU: mensagens'; end if;
  if (select count(*) from conversas) <> 1 then raise exception 'FALHOU: conversas'; end if;
  if (select count(*) from agendamentos) <> 2 then raise exception 'FALHOU: agendamento apagado'; end if;
  if (select fotos from agendamentos where cliente_nome = 'Antigo') is not null then raise exception 'FALHOU: link da foto antiga'; end if;
  if (select fotos from agendamentos where cliente_nome = 'Novo') <> array['a/nova.jpg'] then raise exception 'FALHOU: foto nova'; end if;
  if has_function_privilege('authenticated','limpar_conversas(boolean)','execute') or has_function_privilege('anon','limpeza_fotos_vencidas(int)','execute') then raise exception 'FALHOU: permissão'; end if;
end $$;
