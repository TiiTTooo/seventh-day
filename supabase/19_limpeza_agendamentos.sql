-- 19: apaga agendamentos 5 anos depois da data do atendimento (prazo do art. 27 do Código de Defesa do Consumidor).
-- O prazo é fixo de propósito: não há opção no painel. Se mudar aqui, mude também o item 4 de privacidade.html.
-- NÃO LIGADA: nada é apagado até rodar 19b_ligar_limpeza_agendamentos.sql, depois do ok do dono do salão.
begin;

-- A data de criação também conta: remarcar um horário para um dia muito antigo não faz o registro sumir.
-- As avaliações dos agendamentos apagados vão junto (on delete cascade). p_executar = false só conta.
create or replace function public.limpar_agendamentos(p_executar boolean default false) returns json
language plpgsql security definer set search_path = '' as $$
declare
  v_corte date := ((now() at time zone 'America/Sao_Paulo')::date - interval '5 years')::date;
  v_qtd int;
begin
  if p_executar then
    delete from public.agendamentos where data < v_corte and created_at < v_corte;
    get diagnostics v_qtd = row_count;
  else
    select count(*) into v_qtd from public.agendamentos where data < v_corte and created_at < v_corte;
  end if;
  return json_build_object('executou', p_executar, 'corte', v_corte, 'agendamentos', v_qtd);
end $$;

revoke all on function public.limpar_agendamentos(boolean) from public, anon, authenticated;
grant execute on function public.limpar_agendamentos(boolean) to service_role;

commit;
