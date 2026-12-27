-- 21: histórico de alterações dos agendamentos: o que mudou (antes e depois), quem e quando.
-- Pelo sistema ninguém edita nem apaga o histórico, nem o dono. Ele some junto com o agendamento, aos 5 anos.
-- Só registra o que mudar depois de aplicado: não recupera alterações antigas.
begin;

create table if not exists public.agendamentos_historico (
  id bigint generated always as identity primary key,
  agendamento_id uuid not null references public.agendamentos(id) on delete cascade,
  quando timestamptz not null default now(),
  quem text not null,                 -- nome da pessoa da equipe na hora, ou Cliente, Agente do WhatsApp, Automático, Direto no banco
  equipe_id uuid,                     -- só quando foi alguém da equipe; sem vínculo, para não travar a exclusão da pessoa
  antes jsonb not null,               -- só os campos que mudaram
  depois jsonb not null
);
create index if not exists agendamentos_historico_idx on public.agendamentos_historico (agendamento_id, quando);
alter table public.agendamentos_historico enable row level security;
drop policy if exists historico_dono_ler on public.agendamentos_historico;
create policy historico_dono_ler on public.agendamentos_historico for select to authenticated using ((select public.e_dono()));
revoke all on public.agendamentos_historico from public, anon, authenticated, service_role;
grant select on public.agendamentos_historico to authenticated, service_role;

-- Se o histórico não puder ser gravado, a alteração também não acontece.
create or replace function public.registrar_historico_agendamento() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  campos constant text[] := array['data','inicio','duracao','profissional_id','servicos','total','cliente_nome','cliente_tel','status','observacao'];
  v_antes jsonb; v_depois jsonb; v_quem text; v_equipe uuid;
begin
  select jsonb_object_agg(c, to_jsonb(old) -> c), jsonb_object_agg(c, to_jsonb(new) -> c) into v_antes, v_depois
    from unnest(campos) c where (to_jsonb(old) -> c) is distinct from (to_jsonb(new) -> c);
  if v_antes is null then return null; end if; -- lembrete, foto etc. não entram

  if auth.uid() is not null then
    select id, nome into v_equipe, v_quem from public.equipe where user_id = auth.uid();
    v_quem := coalesce(v_quem, 'Cliente');
  elsif new.concluido_auto and not old.concluido_auto then v_quem := 'Automático';
  elsif nullif(current_setting('request.jwt.claims', true), '')::jsonb ->> 'role' = 'service_role' then v_quem := 'Agente do WhatsApp';
  else v_quem := 'Direto no banco';
  end if;
  insert into public.agendamentos_historico (agendamento_id, quem, equipe_id, antes, depois)
  values (new.id, v_quem, v_equipe, v_antes, v_depois);
  return null;
end $$;
drop trigger if exists agend_historico on public.agendamentos;
create trigger agend_historico after update on public.agendamentos
  for each row execute function public.registrar_historico_agendamento();

-- Fecha os atalhos para sumir com o registro: virar "teste" (e usar "Apagar testes") ou mudar a data de criação.
create or replace function public.proteger_agendamento() returns trigger
language plpgsql set search_path = '' as $$
begin
  if auth.uid() is not null
     and (new.id, new.teste, new.origem, new.created_at) is distinct from (old.id, old.teste, old.origem, old.created_at) then
    raise exception 'Esses dados do agendamento não podem ser alterados.';
  end if;
  return new;
end $$;
drop trigger if exists agend_proteger on public.agendamentos;
create trigger agend_proteger before update on public.agendamentos
  for each row execute function public.proteger_agendamento();

revoke all on function public.registrar_historico_agendamento() from public, anon, authenticated;
revoke all on function public.proteger_agendamento() from public, anon, authenticated;
commit;
