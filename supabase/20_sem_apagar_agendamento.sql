-- 20: ninguém apaga agendamento nem conversa pelo painel ou pela API, nem o dono. Para desmarcar, use "Cancelado".
-- O histórico serve de defesa por 5 anos (art. 27 do Código de Defesa do Consumidor).
-- Continuam funcionando: limpar_testes_agente() (só testes) e as limpezas automáticas dos arquivos 18 e 19.
begin;
drop policy if exists agend_apagar on public.agendamentos;
drop policy if exists conversas_dono_apagar on public.conversas;
revoke delete on public.agendamentos, public.conversas from authenticated;
commit;
