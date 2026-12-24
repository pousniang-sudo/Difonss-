# Difonsé — Marketplace de Pièces Détachées Automobiles avec Paiement Direct, Retainer & Garantie 2 Jours

[![Deploy with Vercel](https://vercel.com/button)](https://vercel.com/new/clone?repository-url=https%3A%2F%2Fgithub.com%2Fpousniang-sudo%2FDifonss-)

Plateforme sénégalaise innovante dédiée au commerce de pièces détachées automobiles neuves et d'occasion (Pikine, Dakar). **Difonsé** connecte les acheteurs (propriétaires de véhicules, mécaniciens, flottes) et les boutiques marchandes de Dakar.

Dans le **Business Model**, l'acheteur paye via la plateforme (Wave ou Orange Money). La plateforme **prélève son retainer de service (5%) et rémunère directement le vendeur**. Le coursier Tiak-Tiak récupère la pièce payée chez le vendeur grâce à un code de retrait pour livraison au garage. Chaque pièce bénéficie d'une **garantie de conformité de 2 jours maximum** : si la pièce s'avère non conforme lors du montage au garage, le client peut demander son retour et obtenir un **remboursement intégral**.

> **État actuel :** l'application enregistre les paiements, les retraits et les remboursements, mais n'est pas encore reliée aux API Wave et Orange Money. Aucun mouvement d'argent n'est exécuté automatiquement.

---

## 🚀 Déploiement sur Vercel (Production)

Le projet est déployé en continu sur **Vercel** :

* **URL de Production :** [https://difonss.vercel.app](https://difonss.vercel.app)
* **Dépôt GitHub :** [https://github.com/pousniang-sudo/Difonss-](https://github.com/pousniang-sudo/Difonss-)

> **Note :** Chaque nouveau commit poussé sur la branche `main` déclenche un redéploiement automatique sur Vercel.

### Variables d'environnement

À définir dans les réglages du projet Vercel. Le fichier `.env.example` contient les variables Supabase.

| Variable | Rôle |
|---|---|
| `SUPABASE_URL`, `SUPABASE_ANON_KEY`, `SUPABASE_PUBLISHABLE_KEY`, `SUPABASE_JWKS_URL` | Connexion à Supabase |
| `SUPABASE_SECRET_KEY` | Clé secrète côté serveur (ne jamais la committer) |
| `ADMIN_USERNAME`, `ADMIN_PASSWORD` | Identifiants du Super Admin (à définir impérativement en production) |
| `RESEND_API_KEY`, `RESEND_FROM` | Envoi des notifications par e-mail (facultatif) |
| `ASR_MODE`, `ASR_ENDPOINT`, `ASR_API_KEY`, `ASR_MODEL` | Service de transcription vocale (facultatif ; mode `simulated` par défaut) |

---

## 🏛️ Architecture & Business Model

Le projet sépare les interfaces clients (acheteurs/vendeurs), l'administration DG et l'API. **Supabase** est la base de données de référence :

```
Difonsé/
├── index.html        # Front-End Mobile-First (Acheteurs & Vendeurs différenciés)
├── admin.html        # Interface Super Admin & Cockpit DG
├── vercel.json       # Configuration de routage Vercel
├── package.json      # Manifeste Node.js pour Vercel
├── .env.example      # Modèle des variables Supabase
├── api/
│   └── index.js      # API REST Serverless Node.js (Vercel & cloud)
├── server.ps1        # Serveur Web & API REST PowerShell natif (local port 8080)
├── assets/
│   ├── voice-engine.js # Moteur de recherche vocale (Wolof / Français)
│   └── logo…           # Déclinaisons du logo
├── data/             # Fichiers JSON de secours & lexique initial
│   ├── lexicon.json    # Lexique : 100 pièces, variantes & 49 modèles de véhicules
│   ├── difonse-lexique-pieces-v1.csv # Lexique au format CSV
│   └── *.json          # Commandes, pièces, profils… (vides dans le dépôt)
├── stitch_difonss_*/ # Maquettes des écrans & chartes graphiques
├── cahier_des_charges.pdf
└── README.md
```

### 💼 Flux Financier & Garantie Conformité 2 Jours
1. **Sélection de la pièce :** L'acheteur choisit sa pièce compatible (achat unitaire ou via le panier multi-achats).
2. **Paiement via Difonsé :** L'acheteur règle le montant total (Prix Vendeur Net + Retainer Plateforme 5%) via Wave ou Orange Money.
3. **Prélèvement du Retainer :** Difonsé conserve son retainer (5% du prix vendeur net) pour la mise en relation, la logistique et l'assurance conformité.
4. **Paiement Direct du Vendeur :** Le montant net est crédité sur le solde disponible du vendeur.
5. **Livraison Tiak-Tiak :** Le coursier récupère la pièce chez le vendeur avec le code de retrait (`PK-XXX`) et la remet au garage.
6. **Garantie de Conformité 2 Jours (48h max) :**
   * **Pièce conforme :** La conformité est validée et la commande est clôturée.
   * **Pièce non conforme :** La pièce est restituée au vendeur et l'acheteur est remboursé intégralement.

**Exemple :** pour un prix vendeur net de 100 000 FCFA, le retainer est de 5 000 FCFA et l'acheteur paye 105 000 FCFA.

---

## 📱 1. Front-End Mobile (`index.html`)

Accessible sur mobile via l'URL Vercel de production, ou en local à l'adresse `http://localhost:8080/` :

* **Accès & Identification :**
  * **Acheteurs :** catalogue en libre accès, sans connexion. Les coordonnées (nom, prénom, téléphone, adresse) sont demandées au moment du paiement.
  * **Vendeurs :** identification de la boutique obligatoire.
* **Parcours Acheteur & Panier Multi-Achats :**
  * Recherche au clavier, **par photo** ou **par la voix, en Wolof et en Français**.
  * Catalogue interactif avec double option : ajout au **panier** pour regrouper ses pièces ou **achat direct**.
  * Navigation du bas réduite à deux onglets : **Catalogue** et **Panier**, avec compteur dynamique.
  * Gestion complète du panier : sélection/désélection individuelle par case à cocher, « Tout sélectionner », suppression ou paiement d'une pièce seule.
  * **Achat groupé multi-pièces :** Règlement en une seule opération de plusieurs pièces, avec ventilation automatique des retainers Difonsé et du net de chaque vendeur.
* **Parcours Vendeur :**
  * Mise en vente par photo, par dictée vocale ou par formulaire, avec calculateur en direct : *Prix Vendeur Net* + *Retainer Plateforme* = *Prix Affiché Client*.
  * Page **« Mes pièces »** : stock, ajout et retrait de pièces synchronisés avec Supabase.
  * Vue unique **historique et solde** : **Solde Net (95%)** et **Retenu Difonsé (5%)**, avec le code de retrait et les coordonnées de livraison de chaque commande.
  * Demandes de retrait vers Wave ou Orange Money.
* **Confidentialité :** Aucun lien vers l'interface d'administration n'apparaît sur le front-end client.

---

## 🛡️ 2. Super Admin & Cockpit de Supervision (`admin.html`)

Interface protégée par identifiant et mot de passe, réservée à la direction générale et aux superviseurs (`/admin` ou `/admin.html`) :

* **Cockpit & Activités :** Indicateurs consolidés, dont les **Retainers Difonsé (5%)**, et registre détaillé de chaque commande.
* **Garantie 48H & Retours :** Suivi des commandes en période d'essai, validation de la conformité, retours et annulations.
* **Payouts & Remboursements :** Suivi des retraits vendeurs et des remboursements.
* **Personnes & Profils :** Acheteurs et vendeurs inscrits, avec indice de solvabilité.
* **Tracking Supabase :** Suivi des connexions et des profils enregistrés.
* **Lexique Pièces :** Gestion des noms de pièces et de leurs variantes Wolof / Français, avec import et export CSV. Le lexique alimente la recherche vocale, le catalogue et les pièces des vendeurs.
* **Recherche Vocale :** Historique des recherches, statistiques et mots non reconnus.

---

## ⚙️ Démarrage Local Rapide

Pour lancer le serveur localement (Windows) :

1. Ouvrez PowerShell dans le dossier du projet.
2. Exécutez :
   ```powershell
   powershell -ExecutionPolicy Bypass -File .\server.ps1
   ```
3. Accédez aux interfaces :
   * **Application Mobile :** [http://localhost:8080/](http://localhost:8080/)
   * **Console Admin :** [http://localhost:8080/admin.html](http://localhost:8080/admin.html)

> **Attention :** le serveur local utilise la même base Supabase que celle configurée par défaut pour l'API en ligne. Les commandes et pièces créées pendant vos tests y sont donc enregistrées.

> **Astuce Windows :** si `git clone` échoue avec « Filename too long », utilisez `git clone -c core.longpaths=true https://github.com/pousniang-sudo/Difonss-.git`.

---

## 🔒 Règles de Gestion & Engagements

1. **Nom de la marque :** Strictement **Difonsé**.
2. **Vocabulaire standardisé :** Terminologie automobile et marchande, sans terme ambigu.
3. **Paiement Direct & Retainer :** Le vendeur perçoit son montant net dès le règlement acheteur, la plateforme conservant son retainer de 5%.
4. **Garantie de Conformité 2 Jours :** Essai garanti de 48h en atelier avec retour de pièce et remboursement intégral si non conforme.
5. **Déploiement Continu :** Chaque évolution poussée sur `main` est déployée automatiquement par Vercel.
