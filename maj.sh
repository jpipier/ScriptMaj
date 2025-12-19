#!/usr/bin/env bash
set -u -o pipefail

########################################
# CONFIG À ADAPTER
########################################

# Racine Bedrock (idéalement absolu)
PROJECT_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PROJECT_SPECIFIC_NAME="nom_du_projet"
# WP-CLI
WP_CLI="wp"

# Path WordPress dans Bedrock
WP_PATH="$PROJECT_ROOT/$PROJECT_SPECIFIC_NAME/web"

# URL (optionnel mais utile si multisite / home_url spécifique)
WP_URL="" # ex: "https://example.com"

# Email notifications
ADMIN_EMAIL="email@email.com"

# Log (optionnel)
LOG_FILE="$PROJECT_ROOT/storage/logs/maj-plugins.log"
mkdir -p "$(dirname "$LOG_FILE")" 2>/dev/null || true

########################################
# HELPERS
########################################

log() {
  # log dans stdout + fichier
  local msg="$1"
  echo "$(date '+%Y-%m-%d %H:%M:%S') - $msg" | tee -a "$LOG_FILE"
}

wp_cmd() {
  if [ -n "$WP_URL" ]; then
    "$WP_CLI" --path="$WP_PATH" --url="$WP_URL" "$@"
  else
    "$WP_CLI" --path="$WP_PATH" "$@"
  fi
}

normalize_version() {
  # Garde uniquement chiffres et points (ex: 6.7.0.2 => 6.7.0.2)
  echo "$1" | tr -cd '0-9.'
}

get_major_minor() {
  # Retourne "major.minor" (ex: 1.2.3 => 1.2 ; 2025.1.8 => 2025.1)
  local v major minor
  v=$(normalize_version "$1")
  IFS=. read -r major minor _ <<<"$v"
  [ -n "${major:-}" ] || return 1
  [ -n "${minor:-}" ] || minor="0"
  echo "$major.$minor"
}

send_mail() {
  local subject="$1"
  local body="$2"

  if command -v mail >/dev/null 2>&1 && [ -n "${ADMIN_EMAIL:-}" ]; then
    echo "$body" | mail -s "$subject" "$ADMIN_EMAIL"
    log "Mail envoyé: $subject -> $ADMIN_EMAIL"
  else
    log "Commande 'mail' non dispo ou ADMIN_EMAIL vide. Mail non envoyé."
    log "Subject: $subject"
    log "$body"
  fi
}

########################################
# SCRIPT
########################################

cd "$PROJECT_ROOT" || { echo "Impossible d'aller dans $PROJECT_ROOT"; exit 1; }

log "=== Début check plugins (Bedrock) ==="
log "PROJECT_ROOT=$PROJECT_ROOT/$PROJECT_SPECIFIC_NAME"
log "WP_PATH=$WP_PATH"
[ -n "$WP_URL" ] && log "WP_URL=$WP_URL"

# 1) Récupérer les updates dispo de façon robuste
log "1) Récupérer les updates dispo de façon robuste"
set +e
updates_csv="$(wp plugin list --update=available --fields=name,version,update_version --format=csv 2>&1)"
status=$?
set -e

if [ $status -ne 0 ]; then
  log "ERREUR: WP-CLI a échoué en listant les updates."
  log "Sortie: $updates_csv"
  exit 1
fi

# Pas d'updates : CSV contient juste l'entête
if [ "$(echo "$updates_csv" | wc -l)" -le 1 ]; then
  log "Aucune mise à jour de plugin disponible."
  log "=== Fin ==="
  exit 0
fi

log "Mises à jour de plugins détectées."

major_updates=""
minor_updates=""
failed_updates=""

# 2) Boucle portable via fichier temporaire
tmpfile="$(mktemp)"
printf '%s\n' "$updates_csv" | tail -n +2 > "$tmpfile"

while IFS=, read -r name current_version target_version; do
  # garde-fou
  [ -n "${name:-}" ] || continue

  cur_major_minor="$(get_major_minor "$current_version" 2>/dev/null || true)"
  tgt_major_minor="$(get_major_minor "$target_version" 2>/dev/null || true)"

  if [ -z "$cur_major_minor" ] || [ -z "$tgt_major_minor" ]; then
    log "[MANUEL] $name : $current_version -> $target_version (version non comparable)"
    major_updates+="$name : $current_version -> $target_version (non comparable)"$'\n'
    continue
  fi

  # Si major.minor change => pas d'auto update, mail
  if [ "$cur_major_minor" != "$tgt_major_minor" ]; then
    log "[MANUEL] $name : $current_version -> $target_version (changement major.minor: $cur_major_minor -> $tgt_major_minor)"
    major_updates+="$name : $current_version -> $target_version (major.minor $cur_major_minor -> $tgt_major_minor)"$'\n'
    continue
  fi

  # Sinon auto-update
  log "[AUTO] $name : $current_version -> $target_version"
  if wp_cmd plugin update "$name" >/dev/null 2>&1; then
    minor_updates+="$name : $current_version -> $target_version"$'\n'
    log "OK: $name mis à jour."
  else
    failed_updates+="$name : $current_version -> $target_version"$'\n'
    log "ECHEC: $name (probable licence/clé ou package inaccessible) -> on continue"
  fi

done < "$tmpfile"

rm -f "$tmpfile"

# 3) Emails récap
if [ -n "${major_updates:-}" ]; then
  send_mail "[WordPress] Mises à jour à valider (major.minor change)" \
"Les plugins suivants nécessitent une validation manuelle (changement major.minor) sur : $PROJECT_ROOT

$major_updates

Aucune mise à jour automatique n'a été faite pour eux."
fi

if [ -n "${failed_updates:-}" ]; then
  send_mail "[WordPress] Échecs de mises à jour plugins (licence/clé ?)" \
"Certaines mises à jour automatiques ont échoué sur : $PROJECT_ROOT

$failed_updates

Les autres mises à jour ont continué normalement.
À vérifier : licence/clé, accès au package de mise à jour, ou updater du plugin."
fi

log "=== Fin check plugins ==="