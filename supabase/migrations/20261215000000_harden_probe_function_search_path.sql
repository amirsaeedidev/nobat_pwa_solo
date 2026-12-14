-- Harden the leftover diagnostic probe so it cannot resolve objects through a mutable search_path.
alter function public._probe_fn() set search_path = '';
