-- 18: limpeza das conversas do WhatsApp (mensagens e fotos de referência) 6 meses depois de cada mensagem.
-- Exceção: conversa que o dono marcou como "guardar" (alergia, reclamação). Nela, tudo até 30 dias depois da
-- marcação fica 5 anos, como os agendamentos. Mensagens posteriores voltam à regra dos 6 meses.
-- NÃO LIGADA: nada é apagado até rodar 18b_ligar_limpeza.sql, o que depende do ok do dono do salão.
-- Aplicar ANTES de publicar o painel. Os agendamentos continuam; só perdem o link da foto apagada.
begin;

alter table public.conversas
  add column if not exists guardar_em timestamptz,      -- quando foi marcada; nulo = não guardada
  add column if not exists alerta_visto_em timestamptz; -- última vez que o dono decidiu sobre o lembrete

-- Marca ou desmarca. Roda com a permissão de quem chama: a regra da tabela só deixa o dono (ou Master).
create or replace function public.guardar_conversa(p_id uuid, p_guardar boolean) returns void
language plpgsql set search_path = '' as $$
begin
  update public.conversas set guardar_em = case when p_guardar then now() end, alerta_visto_em = now()
   where id = p_id and canal = 'whatsapp';
  if not found then raise exception 'Conversa não encontrada.'; end if;
end $$;

create or replace function public.mensagem_guardada(p_criado timestamptz, p_guardar_em timestamptz) returns boolean
language sql stable set search_path = '' as $$
  select p_guardar_em is not null and p_criado <= p_guardar_em + interval '30 days' and p_criado >= now() - interval '5 years'
$$;

-- Lembrete: conversas com palavras de alergia ou reclamação ainda sem decisão do dono. Não marca nada sozinho.
create or replace function public.conversas_para_guardar() returns setof uuid
language sql stable set search_path = '' as $$
  select distinct c.id from public.conversas c join public.mensagens m on m.conversa_id = c.id
   where c.canal = 'whatsapp' and m.papel = 'cliente'
     and m.criado > coalesce(greatest(c.alerta_visto_em, c.guardar_em + interval '30 days'), '-infinity')
     and m.texto ~* '(al[eé]rgi|coceira|co[cç]ando|irrita[cçd]|queimou|queimad|queimadura|incha[cçdn]|inchou|ard[eê]ncia|ardendo|ferida|machuc|reclama|procon|advogad|processar|indeniza|reembols|dinheiro de volta)'
$$;

create or replace function public.limpeza_corte() returns timestamptz
language sql stable set search_path = '' as $$ select now() - interval '6 months' $$;

create or replace function public.foto_guardada(p_nome text) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.mensagens m join public.conversas c on c.id = m.conversa_id
                  where m.dados->>'foto' = p_nome and public.mensagem_guardada(m.criado, c.guardar_em))
$$;

-- Foto de conversa guardada pode mostrar uma reação na pele (dado de saúde): só o dono vê. As outras seguem com a equipe.
alter policy referencias_equipe_ler on storage.objects
  using (bucket_id = 'referencias' and (select public.e_equipe())
         and ((select public.e_dono()) or not public.foto_guardada(name)));

-- Fotos vencidas. O arquivo em si só pode ser apagado pela API de Storage (função "limpeza").
create or replace function public.limpeza_fotos_vencidas(p_limite int default 100) returns setof text
language sql stable security definer set search_path = '' as $$
  select name from storage.objects
   where bucket_id = 'referencias' and created_at < public.limpeza_corte() and not public.foto_guardada(name)
   order by created_at limit p_limite
$$;

-- p_executar = false só conta o que seria apagado.
create or replace function public.limpar_conversas(p_executar boolean default false) returns json
language plpgsql security definer set search_path = '' as $$
declare
  v_corte timestamptz := public.limpeza_corte();
  v_msgs int; v_convs int; v_fotos int;
begin
  select count(*) into v_msgs from public.mensagens m join public.conversas c on c.id = m.conversa_id
   where m.criado < v_corte and not public.mensagem_guardada(m.criado, c.guardar_em);
  select count(*) into v_convs from public.conversas c
   where c.ultima_msg < v_corte
     and not exists (select 1 from public.mensagens m where m.conversa_id = c.id
                      and (m.criado >= v_corte or public.mensagem_guardada(m.criado, c.guardar_em)));
  select count(*) into v_fotos from storage.objects
   where bucket_id = 'referencias' and created_at < v_corte and not public.foto_guardada(name);

  if p_executar then
    -- Tira do agendamento o link das fotos que já não existem mais.
    update public.agendamentos a
       set fotos = (select array_agg(f) from unnest(a.fotos) f
                     where exists (select 1 from storage.objects o where o.bucket_id = 'referencias' and o.name = f))
     where a.created_at < v_corte and cardinality(a.fotos) > 0;
    delete from public.mensagens m using public.conversas c
     where c.id = m.conversa_id and m.criado < v_corte and not public.mensagem_guardada(m.criado, c.guardar_em);
    delete from public.conversas c
     where c.ultima_msg < v_corte
       and not exists (select 1 from public.mensagens m where m.conversa_id = c.id);
  end if;
  return json_build_object('executou', p_executar, 'corte', v_corte, 'mensagens', v_msgs, 'conversas', v_convs, 'fotos_restantes', v_fotos);
end $$;

revoke all on function public.guardar_conversa(uuid, boolean) from public, anon;
revoke all on function public.conversas_para_guardar() from public, anon;
revoke all on function public.mensagem_guardada(timestamptz, timestamptz) from public, anon, authenticated;
revoke all on function public.foto_guardada(text) from public, anon;
revoke all on function public.limpeza_corte() from public, anon, authenticated;
revoke all on function public.limpeza_fotos_vencidas(int) from public, anon, authenticated;
revoke all on function public.limpar_conversas(boolean) from public, anon, authenticated;
grant execute on function public.guardar_conversa(uuid, boolean) to authenticated;
grant execute on function public.conversas_para_guardar() to authenticated;
grant execute on function public.foto_guardada(text) to authenticated; -- usada na regra de acesso das fotos
grant execute on function public.limpeza_fotos_vencidas(int) to service_role;
grant execute on function public.limpar_conversas(boolean) to service_role;

commit;
