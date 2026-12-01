-- Lembra que o número já é cliente (o Seven não pergunta de novo se é a primeira vez)
alter table public.conversas add column if not exists ja_cliente boolean not null default false;
update public.conversas c set ja_cliente = true
 where c.canal = 'whatsapp' and exists (select 1 from public.agendamentos a where a.cliente_tel = c.telefone and not coalesce(a.teste, false) and a.status in ('confirmado','concluido'));
