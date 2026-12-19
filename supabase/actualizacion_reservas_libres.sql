-- ============================================================
-- Actualización: reservas libres (sin código de cliente)
-- Para un proyecto que YA tiene el esquema anterior.
-- 1) Ejecutá este archivo en el SQL Editor.
-- 2) Después volvé a ejecutar supabase/esquema.sql completo
--    (recrea la función de reservar y el resto sin duplicar nada).
-- ============================================================

alter table public.turnos_web add column if not exists telefono text not null default '';
alter table public.turnos_web alter column code set default '';
alter table public.shops add column if not exists logo text not null default '';

-- La firma vieja pedía código de cliente.
drop function if exists public.reservar(text, text, date, time, text, text);
