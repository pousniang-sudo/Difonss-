-- Étape 1, à exécuter EN PREMIER : donner au serveur (clé secrète) l'accès aux tables.
--
-- Sans ces droits, /api/supabase/health affiche "database": "droits_insuffisants"
-- et l'API ne peut ni lire ni enregistrer.
--
-- Aucune donnée n'est modifiée. Les droits de la clé publique ne changent pas.

begin;

grant usage on schema public to service_role;
grant select, insert, update, delete on all tables in schema public to service_role;
grant usage, select on all sequences in schema public to service_role;

commit;

-- Contrôle : doit renvoyer "true".
select has_table_privilege('service_role', 'public.products', 'select') as serveur_autorise;
