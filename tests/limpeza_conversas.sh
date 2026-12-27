#!/usr/bin/env bash
# Sobe um Postgres descartável só com as tabelas usadas pela limpeza e roda os testes das limpezas, da trava contra exclusão manual e do histórico.
# Uso: PGBIN=/usr/lib/postgresql/16/bin tests/limpeza_conversas.sh
set -euo pipefail
cd "$(dirname "$0")/.."
BIN="${PGBIN:-$(pg_config --bindir)}"
DIR="$(mktemp -d)"
trap '"$BIN/pg_ctl" -D "$DIR/db" -m immediate stop >/dev/null 2>&1 || true; rm -rf "$DIR"' EXIT
"$BIN/initdb" -D "$DIR/db" -U postgres -A trust >/dev/null
"$BIN/pg_ctl" -D "$DIR/db" -o "-c listen_addresses='' -k $DIR" -w start >/dev/null
PSQL=("$BIN/psql" -h "$DIR" -U postgres -q -v ON_ERROR_STOP=1)
"${PSQL[@]}" <<'SQL'
create role anon; create role authenticated; create role service_role;
create schema storage;
grant usage on schema storage to authenticated;
create table storage.objects(bucket_id text, name text, created_at timestamptz);
create table conversas(id uuid primary key default gen_random_uuid(), canal text, telefone text, ultima_msg timestamptz not null default now());
create table mensagens(id bigserial primary key, conversa_id uuid not null references conversas(id) on delete cascade, papel text, texto text, dados jsonb, criado timestamptz not null default now());
create table agendamentos(id uuid primary key default gen_random_uuid(), cliente_nome text, created_at timestamptz not null default now(), fotos text[], data date default current_date, status text default 'concluido',
  inicio int, duracao int, profissional_id uuid, servicos jsonb, total numeric, cliente_tel text, observacao text, lembrete_em timestamptz, concluido_auto boolean not null default false, teste boolean not null default false, origem text not null default 'balcao');
create table equipe(id uuid primary key, user_id uuid, nome text);
create schema auth;
grant usage on schema auth to authenticated;
create function auth.uid() returns uuid language sql stable as $$ select nullif(current_setting('teste.uid', true), '')::uuid $$;
create table avaliacoes(agendamento_id uuid primary key references agendamentos(id) on delete cascade, nota int);
-- Imita e_dono() e e_equipe() reais: aqui quem manda é a variável de sessão teste.papel.
create function e_dono() returns boolean language sql stable as $$ select current_setting('teste.papel', true) = 'dono' $$;
create function e_equipe() returns boolean language sql stable as $$ select current_setting('teste.papel', true) in ('dono', 'profissional') $$;
alter table conversas enable row level security;
alter table mensagens enable row level security;
alter table storage.objects enable row level security;
grant select, update, delete on conversas, mensagens, agendamentos to authenticated;
alter table agendamentos enable row level security;
create policy agend_ler on agendamentos for select to authenticated using (e_dono());
create policy agend_editar on agendamentos for update to authenticated using (e_dono());
create policy agend_apagar on agendamentos for delete to authenticated using (e_dono());
create policy conversas_dono_apagar on conversas for delete to authenticated using (e_dono());
grant select on storage.objects to authenticated;
create policy conversas_dono_ler on conversas for select to authenticated using (e_dono());
create policy conversas_dono_editar on conversas for update to authenticated using (e_dono()) with check (e_dono());
create policy mensagens_dono_ler on mensagens for select to authenticated using (e_dono());
create policy referencias_equipe_ler on storage.objects for select to authenticated using (bucket_id = 'referencias' and e_equipe());
SQL
"${PSQL[@]}" -f supabase/18_limpeza_conversas.sql
"${PSQL[@]}" -f tests/limpeza_conversas.sql >/dev/null
echo "Limpeza das conversas: tudo certo."
"${PSQL[@]}" -f tests/guardar_conversas.sql >/dev/null
echo "Conversas guardadas: tudo certo."
"${PSQL[@]}" -f supabase/19_limpeza_agendamentos.sql
"${PSQL[@]}" -f tests/limpeza_agendamentos.sql >/dev/null
echo "Limpeza dos agendamentos: tudo certo."
"${PSQL[@]}" -f supabase/20_sem_apagar_agendamento.sql
"${PSQL[@]}" -f tests/sem_apagar_agendamento.sql >/dev/null
echo "Agendamento sem exclusão manual: tudo certo."
"${PSQL[@]}" -f supabase/21_historico_agendamentos.sql
"${PSQL[@]}" -f tests/historico_agendamentos.sql >/dev/null
echo "Histórico dos agendamentos: tudo certo."
