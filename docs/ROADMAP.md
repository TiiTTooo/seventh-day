# Roadmap do Seventh Day

## Painel de status — fonte única (criado em 15/12/2026)
Regras (aprovadas pelo Tito em 14/12/2026):
- Este arquivo na `main` é o único roadmap do Seventh Day. ChatGPT e Claude leem esta tabela antes de começar qualquer tarefa.
- O roadmap só muda dentro de um PR, junto com o código que o justifica. Quem termina a tarefa atualiza a tabela.
- Tito constrói pelo ChatGPT, que pode subir direto na `main`; o Claude revisa depois (commits, código, banco e segurança).
- Cada item tem **um** status, uma **prova** e a **origem**.
  - Status: `planejado`, `em construção`, `em produção`, `bloqueado` (espera decisão do Tito).
  - Prova: PR, migration, SHA ou teste executado. Sem prova, o item não é `em produção`.
  - Origem: `Tito` (decisão dele, com data) ou `sugestão` (de ChatGPT ou Claude; não construir sem o Tito confirmar).

### Em produção
Base levantada pelo histórico da `main` em 15/12/2026.
| Item | Prova | Origem | Falta |
| --- | --- | --- | --- |
| Site com agendamento online (calendário, busca de serviços) e painel da equipe | commits de 10/11/2026; `criar_agendamento` confere tudo no servidor | Tito | — |
| Convite obrigatório para a equipe, papéis Master/dono/profissional, faturamento só para dono e Master | commits de 10–11/11 | Tito | — |
| Conta de cliente com Google, Minha conta, política de privacidade, avaliações | commits de 11/11 | Tito | — |
| Agente "Seven" no WhatsApp (YCloud, coexistência): marca, remarca e cancela, regras editáveis, chama a equipe | commits de 12–30/11 | Tito | — |
| Lembretes 24h antes, agenda da equipe às 21h, pausa do sábado (pôr do sol a pôr do sol) | commits de 13 e 16/11 | Tito | — |
| Painel como app (PWA) com avisos por push e aviso no WhatsApp do dono | SHA 8d0b1ab (01/12) | Tito | — |
| Login por usuário sem expor o e-mail da equipe (função `entrar` no servidor) | PR #1 (SHA e393322) | Tito 14/12 (auditoria) | ninguém da equipe tem usuário cadastrado ainda, então o login por usuário nunca foi testado de ponta a ponta |
| Agendamento não pode mais ser apagado à mão, só cancelado (botão removido e exclusão bloqueada no banco) | `supabase/20_sem_apagar_agendamento.sql` (aplicado e conferido no banco em 27/12), PR #4; `tests/limpeza_conversas.sh` passou em Postgres descartável | Tito 27/12 | — |
| Histórico de alterações dos agendamentos (antes, depois, quem e quando), visível só para o dono e sem edição | `supabase/21_historico_agendamentos.sql` (aplicado e conferido no banco em 27/12), PR #4; `tests/limpeza_conversas.sh` passou em Postgres descartável; tela testada no navegador com banco simulado | Tito 27/12 | o dono precisa ter login próprio, senão tudo aparece no nome do Master |
| Faixa de fotos do topo anda sozinha mesmo com "Reduzir movimento" ligado no aparelho, mais devagar e com botão de pausar | PR #5; testada no Chromium em computador e celular, com e sem "Reduzir movimento" | Tito 01/01/2027 | — |

### Em construção
| Item | Prova | Origem | Falta |
| --- | --- | --- | --- |
| Limpeza automática das conversas do WhatsApp e fotos de referência com mais de 6 meses; conversa com alergia ou reclamação, marcada pelo dono, fica 5 anos | `supabase/18_limpeza_conversas.sql` (aplicado em 27/12) e função `limpeza` (não publicada); `tests/limpeza_conversas.sh` passou em Postgres descartável; painel testado no navegador com banco simulado | Tito 27/12 (até 6 meses ou 1 ano; adotado 6 meses; guardar casos de alergia e reclamação) | a marcação "guardar" e a política já estão no ar (PR #4); para ligar a limpeza: ok do dono do salão; publicar a função e só então rodar `18b_ligar_limpeza.sql` |
| Limpeza automática dos agendamentos com mais de 5 anos (prazo fixo, sem opção no painel) e política ajustada | `supabase/19_limpeza_agendamentos.sql` (aplicado em 27/12, desligado); `tests/limpeza_conversas.sh` passou em Postgres descartável | Tito 27/12 (seguir o Código de Defesa do Consumidor) | ok do dono do salão e só então rodar `19b_ligar_limpeza_agendamentos.sql` (primeira exclusão só em 11/2031) |

### Planejado (sugestão — Tito confirmar antes de construir)
| Item | Origem | Motivo |
| --- | --- | --- |
| Ligar a proteção contra senha vazada no Supabase | sugestão (Claude 14/12) | passo manual no painel do Supabase (Authentication) |

### Bloqueado (espera o Tito)
| Item | Pergunta |
| --- | --- |
| Próximas funções do Seventh Day | Tito 21/12: aguardando o retorno do dono da loja. Nada a construir até lá. |
