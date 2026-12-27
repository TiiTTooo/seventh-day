-- Teste da limpeza de agendamentos em Postgres descartável, nunca no banco real. Uso: tests/limpeza_conversas.sh
\set ON_ERROR_STOP on
delete from agendamentos;
insert into agendamentos(cliente_nome, data, status, created_at)
select x.n, x.d::date, x.s, least(x.d, now()) from (select (now() at time zone 'America/Sao_Paulo')::date as hoje) h, lateral (values
  ('vencido', hoje - interval '5 years' - interval '1 day', 'concluido'),
  ('no limite', hoje - interval '5 years', 'concluido'),
  ('recente', hoje - interval '1 year', 'cancelado'),
  ('futuro', hoje + interval '10 days', 'confirmado')) x(n, d, s);
insert into avaliacoes select id, 5 from agendamentos where cliente_nome in ('vencido', 'no limite');
do $$
declare r json;
begin
  r := limpar_agendamentos();
  if (r->>'agendamentos')::int <> 1 or (select count(*) from agendamentos) <> 4 then raise exception 'FALHOU: contagem %', r; end if;
  perform limpar_agendamentos(true);
  if (select string_agg(cliente_nome, ',' order by data) from agendamentos) <> 'no limite,recente,futuro' then raise exception 'FALHOU: limpeza'; end if;
  if (select count(*) from avaliacoes) <> 1 then raise exception 'FALHOU: avaliação'; end if;
  if has_function_privilege('authenticated', 'limpar_agendamentos(boolean)', 'execute') or has_function_privilege('anon', 'limpar_agendamentos(boolean)', 'execute') then raise exception 'FALHOU: permissão'; end if;
end $$;
