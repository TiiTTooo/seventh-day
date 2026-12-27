-- 18: apaga conversas do WhatsApp (mensagens e fotos de referência) 6 meses depois de cada mensagem.
-- NÃO LIGADA: este arquivo só cria as funções. Nada é apagado até rodar 18b_ligar_limpeza.sql,
-- o que depende do ok do dono do salão. Os agendamentos continuam; só perdem o link da foto apagada.
begin;

create or replace function public.limpeza_corte() returns timestamptz
language sql stable set search_path = '' as $$ select now() - interval '6 months' $$;

-- Fotos vencidas. O arquivo em si só pode ser apagado pela API de Storage (função "limpeza").
create or replace function public.limpeza_fotos_vencidas(p_limite int default 100) returns setof text
language sql stable security definer set search_path = '' as $$
  select name from storage.objects
   where bucket_id = 'referencias' and created_at < public.limpeza_corte()
   order by created_at limit p_limite
$$;

-- p_executar = false só conta o que seria apagado.
create or replace function public.limpar_conversas(p_executar boolean default false) returns json
language plpgsql security definer set search_path = '' as $$
declare
  v_corte timestamptz := public.limpeza_corte();
  v_msgs int; v_convs int; v_fotos int;
begin
  select count(*) into v_msgs from public.mensagens where criado < v_corte;
  select count(*) into v_convs from public.conversas c
   where c.ultima_msg < v_corte
     and not exists (select 1 from public.mensagens m where m.conversa_id = c.id and m.criado >= v_corte);
  select count(*) into v_fotos from storage.objects where bucket_id = 'referencias' and created_at < v_corte;

  if p_executar then
    -- Tira do agendamento o link das fotos que já não existem mais.
    update public.agendamentos a
       set fotos = (select array_agg(f) from unnest(a.fotos) f
                     where exists (select 1 from storage.objects o where o.bucket_id = 'referencias' and o.name = f))
     where a.created_at < v_corte and cardinality(a.fotos) > 0;
    delete from public.mensagens where criado < v_corte;
    delete from public.conversas c
     where c.ultima_msg < v_corte
       and not exists (select 1 from public.mensagens m where m.conversa_id = c.id);
  end if;
  return json_build_object('executou', p_executar, 'corte', v_corte, 'mensagens', v_msgs, 'conversas', v_convs, 'fotos_restantes', v_fotos);
end $$;

revoke all on function public.limpeza_corte() from public, anon, authenticated;
revoke all on function public.limpeza_fotos_vencidas(int) from public, anon, authenticated;
revoke all on function public.limpar_conversas(boolean) from public, anon, authenticated;
grant execute on function public.limpeza_corte() to service_role;
grant execute on function public.limpeza_fotos_vencidas(int) to service_role;
grant execute on function public.limpar_conversas(boolean) to service_role;

commit;
