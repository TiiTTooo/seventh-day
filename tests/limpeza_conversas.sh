#!/usr/bin/env bash
# Sobe um Postgres descartável só com as tabelas usadas pela limpeza e roda os testes da limpeza de conversas e de agendamentos.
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
create table storage.objects(bucket_id text, name text, created_at timestamptz);
create table conversas(id uuid primary key, canal text, telefone text, ultima_msg timestamptz not null default now());
create table mensagens(id bigserial primary key, conversa_id uuid not null references conversas(id) on delete cascade, papel text, texto text, criado timestamptz not null default now());
create table agendamentos(id bigserial primary key, cliente_nome text, created_at timestamptz, fotos text[], data date default current_date, status text default 'concluido');
create table avaliacoes(agendamento_id bigint primary key references agendamentos(id) on delete cascade, nota int);
SQL
"${PSQL[@]}" -f supabase/18_limpeza_conversas.sql
"${PSQL[@]}" -f tests/limpeza_conversas.sql >/dev/null
echo "Limpeza das conversas: tudo certo."
"${PSQL[@]}" -f supabase/19_limpeza_agendamentos.sql
"${PSQL[@]}" -f tests/limpeza_agendamentos.sql >/dev/null
echo "Limpeza dos agendamentos: tudo certo."
