-- Teste das conversas marcadas "guardar" em Postgres descartável, nunca no banco real. Uso: tests/limpeza_conversas.sh
\set ON_ERROR_STOP on
delete from conversas; delete from storage.objects; delete from agendamentos;
insert into conversas(id, canal, telefone, ultima_msg) values
 ('00000000-0000-0000-0000-00000000000a','whatsapp','11900000001', now()),
 ('00000000-0000-0000-0000-00000000000b','whatsapp','11900000002', now()),
 ('00000000-0000-0000-0000-00000000000c','simulador','11900000003', now());
insert into mensagens(conversa_id, papel, texto, dados, criado) values
 ('00000000-0000-0000-0000-00000000000a','cliente','Tive ALERGIA à tinta','{"foto":"a/pele.jpg"}', now() - interval '1 hour'),
 ('00000000-0000-0000-0000-00000000000b','cliente','quero cortar','{"foto":"b/corte.jpg"}', now() - interval '1 hour'),
 ('00000000-0000-0000-0000-00000000000b','agente','você tem alergia?', null, now()),
 ('00000000-0000-0000-0000-00000000000c','cliente','alergia', null, now());
insert into storage.objects values ('referencias','a/pele.jpg', now()), ('referencias','b/corte.jpg', now());

-- Profissional não vê conversas, não marca e não recebe lembrete
set teste.papel = 'profissional'; set role authenticated;
do $$ declare ok boolean := false; begin
  if exists (select 1 from conversas_para_guardar()) then raise exception 'FALHOU: lembrete para profissional'; end if;
  begin perform guardar_conversa('00000000-0000-0000-0000-00000000000a', true); exception when others then ok := true; end;
  if not ok then raise exception 'FALHOU: profissional marcou'; end if;
  if (select count(*) from storage.objects) <> 2 then raise exception 'FALHOU: fotos comuns da equipe'; end if;
end $$;
-- Dono: o lembrete só aponta a conversa certa e some depois da decisão
set teste.papel = 'dono';
do $$ begin
  if (select array_agg(x) from conversas_para_guardar() x) <> array['00000000-0000-0000-0000-00000000000a'::uuid] then raise exception 'FALHOU: lembrete'; end if;
  perform guardar_conversa('00000000-0000-0000-0000-00000000000a', false);
  if exists (select 1 from conversas_para_guardar()) or (select guardar_em from conversas where telefone = '11900000001') is not null then raise exception 'FALHOU: dispensar'; end if;
  perform guardar_conversa('00000000-0000-0000-0000-00000000000a', true);
  if (select guardar_em from conversas where telefone = '11900000001') is null then raise exception 'FALHOU: marcar'; end if;
  if (select count(*) from storage.objects) <> 2 then raise exception 'FALHOU: dono sem foto'; end if;
end $$;
set teste.papel = 'profissional';
do $$ begin
  if (select string_agg(name, ',') from storage.objects) <> 'b/corte.jpg' then raise exception 'FALHOU: profissional vê foto guardada'; end if;
end $$;
reset role;

-- Limpeza: 1 ano depois da marcação, ficam só as mensagens até 30 dias após ela; com 5 anos, saem também
update conversas set guardar_em = now() - interval '1 year', alerta_visto_em = now() - interval '1 year' where telefone = '11900000001';
delete from mensagens; 
insert into mensagens(conversa_id, papel, texto, dados, criado) values
 ('00000000-0000-0000-0000-00000000000a','cliente','mais de 5 anos', null, now() - interval '5 years 1 day'),
 ('00000000-0000-0000-0000-00000000000a','cliente','alergia','{"foto":"a/pele.jpg"}', now() - interval '1 year 2 days'),
 ('00000000-0000-0000-0000-00000000000a','cliente','seguimento', null, now() - interval '1 year' + interval '20 days'),
 ('00000000-0000-0000-0000-00000000000a','cliente','fora da marca', null, now() - interval '1 year' + interval '40 days'),
 ('00000000-0000-0000-0000-00000000000b','cliente','comum antiga','{"foto":"b/corte.jpg"}', now() - interval '1 year');
update conversas set ultima_msg = now() - interval '10 months';
update storage.objects set created_at = now() - interval '1 year';
do $$ declare r json; begin
  if (select array_agg(x) from limpeza_fotos_vencidas() x) <> array['b/corte.jpg'] then raise exception 'FALHOU: fotos vencidas'; end if;
  r := limpar_conversas();
  if (r->>'mensagens')::int <> 3 or (r->>'fotos_restantes')::int <> 1 or (r->>'conversas')::int <> 2 then raise exception 'FALHOU: contagem %', r; end if;
  perform limpar_conversas(true);
  if (select string_agg(texto, ',' order by criado) from mensagens) <> 'alergia,seguimento' then raise exception 'FALHOU: mensagens guardadas'; end if;
  if (select string_agg(telefone, ',') from conversas) <> '11900000001' then raise exception 'FALHOU: conversa guardada'; end if;
  update conversas set guardar_em = null; -- desmarcada: volta à regra comum
  perform limpar_conversas(true);
  if exists (select 1 from conversas) then raise exception 'FALHOU: desmarcada não saiu'; end if;
end $$;
