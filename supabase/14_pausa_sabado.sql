-- Pausa do sábado (pôr do sol de sexta ao pôr do sol de sábado) e nova tentativa de lembrete que falhou
alter table public.agente_config add column if not exists pausa_sabado boolean not null default true;
alter table public.agendamentos add column if not exists lembrete_tentativas int not null default 0;

create or replace function public.lembretes_reservar(p_modo text, p_tels text[] default '{}'::text[])
 returns table(id uuid, data date, inicio integer, cliente_nome text, cliente_tel text, servicos text, profissional text)
 language plpgsql security definer set search_path to ''
as $function$
declare amanha date := ((now() at time zone 'America/Sao_Paulo')::date + 1);
begin
  if p_modo not in ('auto','manual') then raise exception 'Modo inválido.'; end if;
  return query
  with alvo as (
    select a.id from public.agendamentos a
     where a.status = 'confirmado' and not coalesce(a.teste, false)
       and a.cliente_tel ~ '^[0-9]{10,11}$'
       and (coalesce(array_length(p_tels, 1), 0) = 0 or a.cliente_tel = any(p_tels))
       and not exists (select 1 from public.clientes c where c.whatsapp = a.cliente_tel and c.aceite_lembretes = false)
       and ((a.data + make_interval(mins => a.inicio)) at time zone 'America/Sao_Paulo') > now()
       and (
         (p_modo = 'auto'
           and ((a.data + make_interval(mins => a.inicio)) at time zone 'America/Sao_Paulo') <= now() + interval '24 hours'
           and ((a.data + make_interval(mins => a.inicio)) at time zone 'America/Sao_Paulo') > now() + interval '2 hours'
           and a.created_at <= ((a.data + make_interval(mins => a.inicio)) at time zone 'America/Sao_Paulo') - interval '24 hours'
           and (a.lembrete_em is null
                -- falhou: tenta de novo a cada 1 hora, no máximo 3 vezes
                or (a.lembrete_status = 'falhou' and a.lembrete_tentativas < 3 and a.lembrete_em < now() - interval '1 hour')))
         or
         (p_modo = 'manual' and a.data = amanha and (a.lembrete_em is null or a.lembrete_status = 'falhou'))
       )
     for update skip locked
  ), marcados as (
    update public.agendamentos a set lembrete_em = now(), lembrete_status = 'enviando', lembrete_tentativas = a.lembrete_tentativas + 1
      from alvo where a.id = alvo.id
    returning a.id, a.data, a.inicio, a.cliente_nome, a.cliente_tel, a.servicos, a.profissional_id
  )
  select m.id, m.data, m.inicio, m.cliente_nome, m.cliente_tel,
         (select string_agg(s->>'nome', ' + ') from jsonb_array_elements(m.servicos) s),
         e.nome
    from marcados m left join public.equipe e on e.id = m.profissional_id;
end $function$;
