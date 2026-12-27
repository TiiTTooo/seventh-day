-- Liga a limpeza automática das conversas, todo dia às 3h30 de São Paulo. APAGAR NÃO TEM VOLTA.
-- Rodar só depois de: ok do dono do salão, 18_limpeza_conversas.sql aplicado e função "limpeza" publicada.
-- Para desligar: select cron.unschedule('seventhday-limpar-conversas');
select cron.schedule('seventhday-limpar-conversas', '30 6 * * *', $$
  select net.http_post(
    url := 'https://ljqyjffflnvzbkmcbvpy.supabase.co/functions/v1/limpeza',
    headers := jsonb_build_object('content-type', 'application/json',
                                  'x-lembrete-token', (select valor from public.segredos_internos where nome = 'lembretes')),
    body := '{"executar":true}'::jsonb
  );
$$);
