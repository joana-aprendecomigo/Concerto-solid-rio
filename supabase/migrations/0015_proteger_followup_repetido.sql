-- ============================================================================
-- Proteção na base de dados contra eventos de follow-up repetidos
-- ============================================================================
-- Contexto: um erro no scan automático chegou a criar ~28 mil eventos iguais
-- (cerca de 140 por contacto) e a plataforma deixou de conseguir carregar.
-- O código já foi corrigido; esta migration é a segunda barreira, na própria
-- base de dados, para que um erro futuro no interface não possa voltar a
-- encher a tabela.
--
-- Regra: não entra um evento de follow-up se o mesmo contacto já tem um do
-- mesmo tipo e da mesma fase nas últimas 24 horas. O evento repetido é
-- ignorado em silêncio (não dá erro), por isso ninguém vê avisos e o ciclo,
-- se voltar a existir, deixa de crescer.
--
-- Ao contrário de um índice único, não impede um segundo ciclo de follow-up
-- legítimo meses depois, nem a mesma fase depois de um novo envio.
--
-- Para remover:
--   drop trigger if exists trg_evitar_followup_repetido on contact_events;
--   drop function if exists evitar_followup_repetido();
-- ============================================================================

create or replace function evitar_followup_repetido()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.tipo in ('followup_auto', 'followup_criado')
     and new.fase is not null
     and exists (
       select 1
         from contact_events e
        where e.contact_id = new.contact_id
          and e.tipo       = new.tipo
          and e.fase       = new.fase
          and e.id        <> new.id
          and e.data       > new.data - interval '24 hours'
     )
  then
    return null; -- ignora a linha repetida, sem erro
  end if;
  return new;
end;
$$;

drop trigger if exists trg_evitar_followup_repetido on contact_events;

create trigger trg_evitar_followup_repetido
  before insert on contact_events
  for each row
  execute function evitar_followup_repetido();
