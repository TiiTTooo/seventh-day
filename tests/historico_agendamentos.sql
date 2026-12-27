-- Teste do histórico em Postgres descartável, nunca no banco real. Uso: tests/limpeza_conversas.sh
\set ON_ERROR_STOP on
delete from agendamentos;
insert into equipe(id, user_id, nome) values ('00000000-0000-0000-0000-0000000000e1', '00000000-0000-0000-0000-0000000000d1', 'Dono');
insert into agendamentos(id, cliente_nome, data, inicio) values ('00000000-0000-0000-0000-0000000000a1', 'Ana', current_date, 600);
set teste.papel = 'dono'; set teste.uid = '00000000-0000-0000-0000-0000000000d1'; set role authenticated;
do $$ declare h record; ok boolean; c text; begin
  update agendamentos set data = data + 1, inicio = 660, cliente_nome = 'Ana';
  update agendamentos set lembrete_em = now(); -- não é alteração do agendamento
  if (select count(*) from agendamentos_historico) <> 1 then raise exception 'FALHOU: quantidade'; end if;
  select * into h from agendamentos_historico;
  if h.quem <> 'Dono' or h.equipe_id is null or h.antes->>'inicio' <> '600' or h.depois->>'inicio' <> '660'
     or (h.antes->>'data')::date <> current_date or h.antes ? 'cliente_nome' then raise exception 'FALHOU: conteúdo %', h; end if;
  foreach c in array array['update agendamentos_historico set quem = ''x''', 'delete from agendamentos_historico', 'truncate agendamentos_historico',
    'insert into agendamentos_historico(agendamento_id, quem, antes, depois) select id, ''x'', ''{}'', ''{}'' from agendamentos'] loop
    ok := false; begin execute c; exception when insufficient_privilege then ok := true; end;
    if not ok then raise exception 'FALHOU: dono conseguiu: %', c; end if;
  end loop;
  foreach c in array array['teste = true', 'created_at = now() - interval ''6 years''', 'origem = ''site'''] loop
    ok := false; begin execute 'update agendamentos set ' || c; exception when raise_exception then ok := true; end;
    if not ok then raise exception 'FALHOU: dono mudou %', c; end if;
  end loop;
  update agendamentos set data = current_date - interval '6 years'; -- remarcar para o passado não pode virar exclusão
end $$;
reset role;
do $$ begin perform limpar_agendamentos(true);
  if (select count(*) from agendamentos) <> 1 then raise exception 'FALHOU: remarcar para o passado apagou'; end if; end $$;
set teste.papel = 'profissional'; set role authenticated;
do $$ begin if exists (select 1 from agendamentos_historico) then raise exception 'FALHOU: profissional lê o histórico'; end if; end $$;
reset role;
set teste.uid = '00000000-0000-0000-0000-0000000000c1'; update agendamentos set status = 'cancelado';
set teste.uid = ''; update agendamentos set status = 'confirmado';
update agendamentos set status = 'concluido', concluido_auto = true;
set request.jwt.claims = '{"role":"service_role"}'; update agendamentos set status = 'cancelado';
do $$ begin
  if (select string_agg(quem, ',' order by id) from agendamentos_historico) <> 'Dono,Dono,Cliente,Direto no banco,Automático,Agente do WhatsApp' then raise exception 'FALHOU: autores'; end if;
  if has_table_privilege('anon', 'agendamentos_historico', 'select') or has_table_privilege('service_role', 'agendamentos_historico', 'delete') then raise exception 'FALHOU: permissão'; end if;
  update agendamentos set data = current_date - interval '6 years', created_at = now() - interval '6 years';
  perform limpar_agendamentos(true);
  if exists (select 1 from agendamentos_historico) then raise exception 'FALHOU: histórico ficou depois da limpeza'; end if;
end $$;
