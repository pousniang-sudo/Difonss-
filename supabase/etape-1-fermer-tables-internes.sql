-- Étape 1 : fermer l'accès public aux tables internes.
--
-- NE PAS EXÉCUTER AVANT que ces trois points soient vrais :
--   1. SUPABASE_SECRET_KEY est définie dans Vercel (Production) ;
--   2. le nouveau code est en ligne ;
--   3. https://difonss.vercel.app/api/supabase/health affiche "usesServerKey": true et "database": "ok".
-- Sinon le journal, les notifications et la recherche vocale cesseront d'être enregistrés.
--
-- Aucune donnée n'est modifiée ni supprimée : seuls les droits de la clé publique changent.
-- Commandes, profils et catalogue ne sont pas concernés (étapes suivantes).

begin;

revoke all on table
  public.user_connections,
  public.activities,
  public.notifications,
  public.voice_searches,
  public.voice_demands,
  public.voice_settings
from public, anon, authenticated;

-- L'API utilise ce rôle.
grant select, insert, update, delete on table
  public.user_connections,
  public.activities,
  public.notifications,
  public.voice_searches,
  public.voice_demands,
  public.voice_settings
to service_role;

commit;

-- Contrôle : cette requête ne doit renvoyer aucune ligne.
select table_name, grantee, privilege_type
from information_schema.role_table_grants
where table_schema = 'public'
  and grantee in ('PUBLIC', 'anon', 'authenticated')
  and table_name in ('user_connections', 'activities', 'notifications',
                     'voice_searches', 'voice_demands', 'voice_settings');

-- Retour arrière, seulement en cas de problème (rouvre l'accès public) :
-- grant select, insert, update, delete on table
--   public.user_connections, public.activities, public.notifications,
--   public.voice_searches, public.voice_demands, public.voice_settings
-- to anon, authenticated;
