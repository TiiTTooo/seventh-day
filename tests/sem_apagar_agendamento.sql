-- Teste da trava contra exclusão manual em Postgres descartável, nunca no banco real. Uso: tests/limpeza_conversas.sh
\set ON_ERROR_STOP on
delete from agendamentos;
insert into agendamentos(cliente_nome, data, created_at) values ('vencido', current_date - interval '6 years', now() - interval '6 years'), ('atual', current_date, now());
insert into conversas(canal, telefone) values ('whatsapp', '11900000009');
set teste.papel = 'dono'; set role authenticated;
do $$ declare ok boolean := false; begin
  if (select count(*) from agendamentos) <> 2 then raise exception 'FALHOU: dono não lê a agenda'; end if;
  begin delete from agendamentos; exception when insufficient_privilege then ok := true; end;
  if not ok then raise exception 'FALHOU: dono apagou agendamento'; end if;
  ok := false; begin delete from conversas; exception when insufficient_privilege then ok := true; end;
  if not ok then raise exception 'FALHOU: dono apagou conversa'; end if;
end $$;
reset role;
do $$ begin
  perform limpar_agendamentos(true); -- a limpeza automática continua valendo
  if (select string_agg(cliente_nome, ',') from agendamentos) <> 'atual' then raise exception 'FALHOU: limpeza automática'; end if;
end $$;
