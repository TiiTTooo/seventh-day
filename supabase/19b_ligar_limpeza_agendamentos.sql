-- Liga a limpeza dos agendamentos com mais de 5 anos, todo dia às 3h45 de São Paulo. APAGAR NÃO TEM VOLTA.
-- Rodar só depois do ok do dono do salão e de aplicar 19_limpeza_agendamentos.sql.
-- Para ver antes quantos seriam apagados: select public.limpar_agendamentos();
-- Para desligar: select cron.unschedule('seventhday-limpar-agendamentos');
select cron.schedule('seventhday-limpar-agendamentos', '45 6 * * *', $$select public.limpar_agendamentos(true);$$);
