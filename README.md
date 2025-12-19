# ScriptMaj

Script Bash pour automatiser la mise à jour des plugins WordPress d'un projet Bedrock via WP-CLI. Les mises à jour mineures sont appliquées automatiquement, tandis que les changements de version majeure sont signalés pour validation manuelle avec un récap par email.

## Prérequis
- WP-CLI installé et accessible (variable `WP_CLI`, par défaut `wp`).
- Accès en écriture aux plugins du projet Bedrock et exécution Bash.
- L'utilitaire `mail` pour les notifications (sinon le script loggue simplement l'info).

## Configuration
Édite le bloc **CONFIG À ADAPTER** en tête de `maj.sh` :
- `PROJECT_ROOT` : racine qui contient le projet Bedrock (par défaut le dossier parent du script).
- `PROJECT_SPECIFIC_NAME` : nom du dossier Bedrock ; sert à construire `WP_PATH` (`$PROJECT_ROOT/$PROJECT_SPECIFIC_NAME/web`).
- `WP_CLI` : chemin vers la commande WP-CLI si ce n'est pas `wp`.
- `WP_URL` : URL du site (utile si multisite ou `home_url` spécifique), sinon laisser vide.
- `ADMIN_EMAIL` : adresse qui reçoit les récap (versions majeures ou échecs d'update).
- `LOG_FILE` : chemin du fichier de log (créé au besoin), par défaut `storage/logs/maj-plugins.log` sous `PROJECT_ROOT`.

## Utilisation
- Rendre le script exécutable puis lancer :

```bash
chmod +x maj.sh
./maj.sh
```

Le script se place dans `PROJECT_ROOT` et utilise `WP_PATH` pour appeler WP-CLI, donc il peut être lancé depuis n'importe où.

- Exemple de cron hebdomadaire (lundi 3h) :

```cron
0 3 * * 1 /chemin/vers/maj.sh >> /chemin/vers/maj-cron.log 2>&1
```

## Fonctionnement
1) Récupère les mises à jour disponibles via `wp plugin list --update=available`.
2) Compare les versions `major.minor` :
   - identiques → mise à jour automatique du plugin ;
   - différentes → aucune mise à jour, marquage "MANUEL".
3) Log de toutes les actions dans `LOG_FILE`.
4) Envoi d'email si des mises à jour majeures sont à valider ou si des mises à jour auto échouent (licence/clé manquante, package indisponible, etc.).

## Dépannage
- Vérifie que `WP_CLI` pointe vers la bonne commande et que `wp` fonctionne avec `--path="$WP_PATH"`.
- Si aucun mail n'arrive, assure-toi que la commande `mail` est installée/configurée ; sinon les messages restent dans les logs.
