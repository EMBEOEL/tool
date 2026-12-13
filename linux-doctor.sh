#!/usr/bin/env bash
#
# linux-doctor.sh – Bereinigung und Reparatur für Ubuntu/Debian-Systeme
#
set -euo pipefail

VERSION="1.2.0"
DRY_RUN=false
ASSUME_YES=false
ACTION=""
BROWSERS=""
DATA=""
LOG_FILE=""

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[1;34m'
CYAN='\033[0;36m'
BOLD='\033[1m'
NC='\033[0m'

usage() {
  cat <<EOF
linux-doctor v${VERSION} – Linux bereinigen und reparieren (Ubuntu/Debian)

Usage: linux-doctor.sh [OPTIONEN]

Optionen:
  -y, --yes          Alle Rückfragen automatisch mit Ja beantworten
  -n, --dry-run      Nur anzeigen, was getan würde, ohne Änderungen
      --action NAME  Einzelne Aktion ausführen und beenden (für Skripte/GUI)
      --browsers L   Browser für browser-clean: firefox,chrome,chromium,edge,thunderbird
      --data L       Daten für browser-clean: cache,cookies (Standard: beide)
  -v, --version      Version anzeigen
  -h, --help         Diese Hilfe anzeigen

Aktionen für --action:
  status | apt-update | apt-clean | autoremove | purge-configs |
  old-kernels | journal | user-cache | tmp-clean | trash |
  browser-clean | flatpak-clean | snap-clean | fix-broken |
  services | upgrade | maintenance

Ohne Optionen startet das interaktive Menü.
EOF
}

ARGS=()
while (("$#")); do
  case "$1" in
    -y|--yes) ASSUME_YES=true; ARGS+=("$1"); shift ;;
    -n|--dry-run) DRY_RUN=true; ARGS+=("$1"); shift ;;
    -v|--version) echo "linux-doctor v${VERSION}"; exit 0 ;;
    -h|--help) usage; exit 0 ;;
    --action)
      if (( $# < 2 )); then echo "--action benötigt einen Namen" >&2; usage; exit 1; fi
      ACTION="$2"; ARGS+=("--action" "$2"); shift 2 ;;
    --action=*) ACTION="${1#*=}"; ARGS+=("$1"); shift ;;
    --browsers)
      if (( $# < 2 )); then echo "--browsers benötigt eine Liste" >&2; usage; exit 1; fi
      BROWSERS="$2"; ARGS+=("--browsers" "$2"); shift 2 ;;
    --browsers=*) BROWSERS="${1#*=}"; ARGS+=("$1"); shift ;;
    --data)
      if (( $# < 2 )); then echo "--data benötigt eine Liste" >&2; usage; exit 1; fi
      DATA="$2"; ARGS+=("--data" "$2"); shift 2 ;;
    --data=*) DATA="${1#*=}"; ARGS+=("$1"); shift ;;
    *) echo "Unbekannte Option: $1" >&2; usage; exit 1 ;;
  esac
done

# shellcheck disable=SC2120
require_root() {
  if [[ ${EUID} -ne 0 ]]; then
    echo -e "${YELLOW}Root-Rechte werden benötigt – starte mit sudo neu …${NC}"
    exec sudo bash "$0" "${ARGS[@]}"
  fi
}
init_log() {
  LOG_FILE="/tmp/linux-doctor-$(date +%Y%m%d-%H%M%S).log"
  touch "${LOG_FILE}"
  chmod 600 "${LOG_FILE}"
}

log() {
  echo -e "$1" | tee -a "${LOG_FILE}"
}

step() {
  log "\n${BOLD}${BLUE}==>${NC} ${BOLD}$1${NC}"
}

ok() {
  log "  ${GREEN}✔${NC} $1"
}

warn() {
  log "  ${YELLOW}!${NC} $1"
}

fail() {
  log "  ${RED}✘${NC} $1"
}

FAILED=0

run() {
  if ${DRY_RUN}; then
    log "  ${CYAN}[DRY-RUN]${NC} $*"
    return 0
  fi
  log "  \$ $*"
  set +e
  "$@" 2>&1 | tee -a "${LOG_FILE}"
  local rc=${PIPESTATUS[0]}
  set -e
  if (( rc != 0 )); then
    warn "Befehl fehlgeschlagen (Exit ${rc}): $*"
    FAILED=$((FAILED + 1))
  fi
  return 0
}

confirm() {
  ${ASSUME_YES} && return 0
  local answer
  read -r -p "  Fortfahren? [j/N] " answer
  [[ "${answer}" =~ ^[JjYy]$ ]]
}

# ---------------------------------------------------------------- Aktionen --

action_status() {
  step "System-Status"
  log "  Kernel : $(uname -r)"
  log "  Uptime : $(uptime -p 2>/dev/null || echo 'unbekannt')"
  log "  Speicher: $(free -h | awk '/^Mem:/ {print $3 " / " $2 " belegt"}')"

  local disk
  disk=$(df -h / | awk 'NR==2 {print $5}')
  log "  Root-Dateisystem: ${disk} belegt"
  if [[ "$(df / | awk 'NR==2 {print int($5)}')" -ge 90 ]]; then
    warn "Wenig Speicherplatz auf / – Bereinigung empfohlen!"
  fi

  local broken
  broken=$(dpkg --audit 2>/dev/null | wc -l)
  if [[ "${broken}" -gt 0 ]]; then
    fail "${broken} Zeilen Paketprobleme gefunden (Punkt 4: Reparatur)"
  else
    ok "Keine beschädigten Pakete"
  fi

  local failed
  failed=$(systemctl list-units --state=failed --no-legend --no-pager 2>/dev/null | wc -l || true)
  if [[ "${failed}" -gt 0 ]]; then
    fail "${failed} fehlgeschlagene Dienste (Punkt 10)"
  else
    ok "Keine fehlgeschlagenen Dienste"
  fi

  local upgradable
  upgradable=$(apt list --upgradable 2>/dev/null | tail -n +2 | wc -l || true)
  log "  Aktualisierbare Pakete: ${upgradable}"
}

action_apt_update() {
  step "Paketquellen aktualisieren"
  run apt-get update
  ok "Paketquellen aktualisiert"
}

action_apt_clean() {
  step "Paket-Cache leeren (apt clean)"
  local size
  size=$(du -sh /var/cache/apt/archives 2>/dev/null | cut -f1)
  log "  Belegter Cache: ${size}"
  if confirm; then
    run apt-get clean
    ok "Paket-Cache geleert"
  fi
}

action_autoremove() {
  step "Nicht mehr benötigte Pakete entfernen"
  local count
  count=$(apt-get -s autoremove 2>/dev/null | grep -c '^Remv ' || true)
  if [[ "${count}" -eq 0 ]]; then
    ok "Keine Pakete zum Entfernen"
    return 0
  fi
  log "  ${count} Pakete können entfernt werden:"
  apt-get -s autoremove 2>/dev/null | grep '^Remv ' | awk '{print "    - " $2}' | tee -a "${LOG_FILE}"
  if confirm; then
    run apt-get autoremove --purge -y
    ok "Nicht benötigte Pakete entfernt"
  fi
}

action_fix_broken() {
  step "Beschädigte Pakete reparieren"
  if dpkg --audit 2>/dev/null | grep -q .; then
    warn "Offene Paketprobleme:"
    dpkg --audit 2>/dev/null | head -n 20 | sed 's/^/    /' | tee -a "${LOG_FILE}"
  else
    ok "dpkg meldet keine unvollständigen Pakete"
  fi
  if confirm; then
    run dpkg --configure -a
    run apt-get install -f -y
    run apt-get check
    ok "Reparatur abgeschlossen"
  fi
}

action_purge_configs() {
  step "Restkonfigurationen entferneter Pakete bereinigen"
  local residuals
  residuals=$(dpkg -l | awk '/^rc/ {print $2}')
  if [[ -z "${residuals}" ]]; then
    ok "Keine Restkonfigurationen vorhanden"
    return 0
  fi
  local count
  count=$(echo "${residuals}" | wc -l)
  log "  ${count} Pakete mit Restkonfiguration:"
  echo "${residuals}" | head -n 15 | sed 's/^/    - /' | tee -a "${LOG_FILE}"
  if (( count > 15 )); then log "    … und $((count - 15)) weitere"; fi
  if confirm; then
    if ${DRY_RUN}; then
      log "  ${CYAN}[DRY-RUN]${NC} \$ xargs apt-get purge -y"
    else
      echo "${residuals}" | xargs apt-get purge -y
    fi
    ok "Restkonfigurationen entfernt"
  fi
}

action_old_kernels() {
  step "Alte Kernel entfernen"
  local running
  running="$(uname -r)"
  log "  Laufender Kernel: ${running} (bleibt erhalten)"

  local installed current_version newest others
  installed=$(dpkg-query -W -f='${db:Status-Abbrev} ${Package}\n' 'linux-image-[0-9]*' 2>/dev/null | awk '$1 ~ /^ii/ {print $2}' | sed 's/^linux-image-//' | sort -uV || true)
  if [[ -z "${installed}" ]]; then
    ok "Keine zusätzlichen Kernel installiert"
    return 0
  fi
  current_version="${running%-*}"
  newest=$(echo "${installed}" | grep -v "^${current_version}" | sort -uV | tail -n 1 || true)
  others=$(echo "${installed}" | grep -v "^${current_version}" | grep -v "^${newest}" || true)

  if [[ -z "${others}" ]]; then
    ok "Keine alten Kernel zum Entfernen"
    return 0
  fi
  warn "Folgende installierte Kernel-Versionen werden entfernt (zuletzt installierter bleibt als Fallback):"
  echo "${others}" | sed 's/^/    - linux-image-/' | tee -a "${LOG_FILE}"
  if confirm; then
    local version base before=${FAILED}
    local -a pkgs
    local removed=false
    for version in ${others}; do
      pkgs=()
      for base in "linux-image-${version}" "linux-headers-${version}" "linux-headers-${version%-*}" "linux-modules-${version}" "linux-modules-extra-${version}"; do
        if dpkg-query -W -f='${db:Status-Abbrev}' "${base}" 2>/dev/null | grep -q '^ii'; then
          pkgs+=("${base}")
        fi
      done
      if (( ${#pkgs[@]} > 0 )); then
        run apt-get purge -y "${pkgs[@]}"
        removed=true
      else
        log "  nichts installiert für ${version} – übersprungen"
      fi
    done
    if ${removed}; then
      run update-grub
    fi
    if (( FAILED == before )); then
      ok "Alte Kernel entfernt, GRUB aktualisiert"
    else
      warn "Einige Kernel konnten nicht entfernt werden – Details oben"
    fi
  fi
}

action_journal() {
  step "Systemd-Journal kürzen"
  local size
  size=$(journalctl --disk-usage 2>/dev/null | grep -o '[0-9.]*[GMKT]iB' | head -n 1 || echo '?')
  log "  Aktuelle Journal-Größe: ${size}"
  if confirm; then
    run journalctl --vacuum-size=100M
    run journalctl --vacuum-time=14d
    ok "Journal gekürzt"
  fi
}

resolve_user_home() {
  local user
  user="${SUDO_USER:-}"
  if [[ -z "${user}" && -n "${PKEXEC_UID:-}" ]]; then
    user=$(getent passwd "${PKEXEC_UID}" | cut -d: -f1)
  fi
  user="${user:-$(id -un)}"
  local home
  home=$(getent passwd "${user}" | cut -d: -f6)
  if [[ ! -d "${home}" ]]; then home="${HOME}"; fi
  printf '%s\n%s\n' "${user}" "${home}"
}

action_user_cache() {
  step "Nutzer-Caches und Thumbnails leeren"
  local user home
  {
    read -r user
    read -r home
  } < <(resolve_user_home)
  log "  Nutzer: ${user} (${home})"
  du -sh "${home}/.thumbnails" "${home}/.cache/thumbnails" 2>/dev/null | sed 's/^/  /' | tee -a "${LOG_FILE}" || true
  log "  ~/.cache gesamt: $(du -sh "${home}/.cache" 2>/dev/null | cut -f1)"

  if confirm; then
    if ${DRY_RUN}; then
      log "  ${CYAN}[DRY-RUN]${NC} Thumbnails und ~/.cache-Inhalte von ${user} leeren"
    else
      rm -rf "${home}/.thumbnails" "${home}/.cache/thumbnails"/* 2>/dev/null || true
      find "${home}/.cache" -mindepth 1 -maxdepth 1 -exec rm -rf {} + 2>/dev/null || true
    fi
    ok "Nutzer-Caches geleert"
  fi
}

action_tmp() {
  step "Temporäre Dateien bereinigen (/tmp, /var/tmp)"
  du -sh /tmp /var/tmp 2>/dev/null | sed 's/^/  /' | tee -a "${LOG_FILE}" || true
  if confirm; then
    if ${DRY_RUN}; then
      log "  ${CYAN}[DRY-RUN]${NC} Dateien in /tmp und /var/tmp löschen, die älter als 3 Tage sind"
    else
      find /tmp -mindepth 1 -maxdepth 1 ! -name 'linux-doctor-*' -mtime +3 -exec rm -rf {} + 2>/dev/null || true
      find /var/tmp -mindepth 1 -maxdepth 1 -mtime +3 -exec rm -rf {} + 2>/dev/null || true
    fi
    ok "Temporäre Dateien gelöscht (älter als 3 Tage; laufende Prozesse bleiben unberührt)"
  fi
}

action_trash() {
  step "Papierkorb leeren"
  local user home trash
  {
    read -r user
    read -r home
  } < <(resolve_user_home)
  trash="${home}/.local/share/Trash"
  if [[ ! -d "${trash}/files" ]] || [[ -z "$(ls -A "${trash}/files" 2>/dev/null)" ]]; then
    ok "Papierkorb ist leer"
    return 0
  fi
  log "  Papierkorb-Größe: $(du -sh "${trash}" 2>/dev/null | cut -f1)"
  if confirm; then
    if ${DRY_RUN}; then
      log "  ${CYAN}[DRY-RUN]${NC} Papierkorb von ${user} leeren"
    else
      find "${trash}/files" -mindepth 1 -maxdepth 1 -exec rm -rf {} + 2>/dev/null || true
      find "${trash}/info" -mindepth 1 -maxdepth 1 -exec rm -rf {} + 2>/dev/null || true
    fi
    ok "Papierkorb geleert"
  fi
}

action_browser() {
  step "Browser-Daten bereinigen"
  local user home
  {
    read -r user
    read -r home
  } < <(resolve_user_home)

  local -a selected=()
  IFS=',' read -r -a selected <<< "${BROWSERS:-firefox,chrome,chromium,edge,thunderbird}"
  local -a data_types=()
  IFS=',' read -r -a data_types <<< "${DATA:-cache,cookies}"

  has() {
    local needle="$1"
    shift
    local item
    for item in "$@"; do
      [[ "${item}" == "${needle}" ]] && return 0
    done
    return 1
  }

  local want_cache=false want_cookies=false item
  for item in "${data_types[@]}"; do
    case "${item}" in
      cache) want_cache=true ;;
      cookies) want_cookies=true ;;
    esac
  done
  if ! ${want_cache} && ! ${want_cookies}; then
    want_cache=true
  fi

  if ${want_cache}; then
    local -a cache_dirs=()
    local dir
    for dir in "${home}/.cache/mozilla" "${home}/.cache/google-chrome" "${home}/.cache/chromium" "${home}/.cache/microsoft-edge" "${home}/.cache/thunderbird"; do
      case "$(basename "${dir}")" in
        mozilla) if [[ -d "${dir}" ]] && has firefox "${selected[@]}"; then cache_dirs+=("${dir}"); fi ;;
        google-chrome) if [[ -d "${dir}" ]] && has chrome "${selected[@]}"; then cache_dirs+=("${dir}"); fi ;;
        chromium) if [[ -d "${dir}" ]] && has chromium "${selected[@]}"; then cache_dirs+=("${dir}"); fi ;;
        microsoft-edge) if [[ -d "${dir}" ]] && has edge "${selected[@]}"; then cache_dirs+=("${dir}"); fi ;;
        thunderbird) if [[ -d "${dir}" ]] && has thunderbird "${selected[@]}"; then cache_dirs+=("${dir}"); fi ;;
      esac
    done
    if (( ${#cache_dirs[@]} > 0 )); then
      du -sh "${cache_dirs[@]}" 2>/dev/null | sed 's/^/    /' | tee -a "${LOG_FILE}" || true
      if confirm; then
        if ${DRY_RUN}; then
          log "  ${CYAN}[DRY-RUN]${NC} Browser-Caches von ${user} leeren"
        else
          for dir in "${cache_dirs[@]}"; do
            find "${dir}" -mindepth 1 -maxdepth 1 -exec rm -rf {} + 2>/dev/null || true
          done
        fi
        ok "Browser-Caches geleert"
      fi
    else
      ok "Keine Caches der gewählten Browser gefunden"
    fi
  fi

  if ! ${want_cookies}; then
    return 0
  fi
  warn "Cookies löschen bedeutet: alle Logins im jeweiligen Browser gehen verloren."
  if ! confirm; then
    log "  Cookies behalten"
    return 0
  fi
  local running_pattern base cookie_name
  for item in "${selected[@]}"; do
    case "${item}" in
      firefox) running_pattern='firefox'; base="${home}/.mozilla/firefox"; cookie_name='cookies.sqlite*' ;;
      chrome) running_pattern='google-chrome|chrome'; base="${home}/.config/google-chrome"; cookie_name='Cookies*' ;;
      chromium) running_pattern='chromium'; base="${home}/.config/chromium"; cookie_name='Cookies*' ;;
      edge) running_pattern='microsoft-edge|msedge'; base="${home}/.config/microsoft-edge"; cookie_name='Cookies*' ;;
      *) continue ;;
    esac
    if [[ ! -d "${base}" ]]; then
      continue
    fi
    if pgrep -u "${user}" -f "${running_pattern}" >/dev/null 2>&1; then
      warn "${item} läuft gerade – Cookies bleiben erhalten (erst schließen)"
      continue
    fi
    if ${DRY_RUN}; then
      find "${base}" -maxdepth 3 -name "${cookie_name}" 2>/dev/null | sed 's/^/    [würde löschen] /' | tee -a "${LOG_FILE}" || true
    else
      find "${base}" -maxdepth 3 -name "${cookie_name}" -delete 2>/dev/null || true
    fi
  done
  ok "Cookie-Bereinigung abgeschlossen – Logins in verarbeiteten Browsern sind abgemeldet"
}

action_flatpak() {
  step "Flatpak aufräumen"
  if ! command -v flatpak >/dev/null 2>&1; then
    ok "Flatpak ist nicht installiert"
    return 0
  fi
  local unused
  unused=$(flatpak list --unused 2>/dev/null | wc -l || true)
  log "  Ungenutzte Runtimes/Erweiterungen: ${unused}"
  if confirm; then
    run flatpak uninstall --unused -y
    ok "Flatpak aufgeräumt"
  fi
}

action_snap() {
  step "Snap aufräumen"
  if ! command -v snap >/dev/null 2>&1; then
    ok "Snap ist nicht installiert"
    return 0
  fi
  local old
  old=$(snap list --all 2>/dev/null | awk '/deaktiviert|disabled/ {print $1, $3}' || true)
  if [[ -z "${old}" ]]; then
    ok "Keine alten Snap-Revisionen vorhanden"
    return 0
  fi
  warn "Alte, deaktivierte Snap-Revisionen:"
  echo "${old}" | sed 's/^/    - /' | tee -a "${LOG_FILE}"
  if confirm; then
    run snap set system refresh.retain=2
    echo "${old}" | while read -r name revision; do
      [[ -n "${name}" ]] && run snap remove "${name}" --revision="${revision}"
    done
    ok "Alte Snap-Revisionen entfernt"
  fi
}

action_services() {
  step "Fehlgeschlagene Dienste"
  local failed
  failed=$(systemctl list-units --state=failed --no-legend --no-pager 2>/dev/null)
  if [[ -z "${failed}" ]]; then
    ok "Keine fehlgeschlagenen Dienste"
    return 0
  fi
  warn "Fehlgeschlagene Dienste:"
  echo "${failed}" | sed 's/^/    /' | tee -a "${LOG_FILE}"
  if confirm; then
    echo "${failed}" | awk '{print $1}' | while read -r unit; do
      run systemctl restart "${unit}"
    done
    ok "Neustartversuch abgeschlossen"
  fi
}

action_upgrade() {
  step "System aktualisieren (apt upgrade)"
  run apt-get update
  run apt-get upgrade -y
  run apt-get autoremove -y
  ok "System aktualisiert"
}

maintenance_run() {
  log "\n${BOLD}===== Wartungslauf gestartet =====${NC}"
  action_apt_update
  action_fix_broken
  action_apt_clean
  action_autoremove
  action_purge_configs
  action_journal
  action_user_cache
  action_tmp
  action_trash
  action_status
  log "\n${BOLD}===== Wartungslauf beendet =====${NC}"
  if (( FAILED > 0 )); then
    warn "${FAILED} Befehle schlugen fehl – Details im Protokoll"
  else
    ok "Alle Schritte erfolgreich"
  fi
}

menu() {
  while true; do
    clear 2>/dev/null || true
    log "${BOLD}${BLUE}╔══════════════════════════════════════════╗${NC}"
    log "${BOLD}${BLUE}║   Linux Doctor v${VERSION} – Ubuntu/Debian   ║${NC}"
    log "${BOLD}${BLUE}╚══════════════════════════════════════════╝${NC}"
    if ${DRY_RUN}; then warn "DRY-RUN-Modus: Es werden keine Änderungen ausgeführt"; fi
    log ""
    log "  ${BOLD}Status${NC}"
    log "   1) System-Status anzeigen"
    log ""
    log "  ${BOLD}Bereinigen${NC}"
    log "   2) Paket-Cache leeren (apt clean)"
    log "   3) Nicht benötigte Pakete entfernen (autoremove)"
    log "   4) Restkonfigurationen entfernen"
    log "   5) Alte Kernel entfernen"
    log "   6) Systemd-Journal kürzen"
    log "   7) Nutzer-Caches & Thumbnails leeren"
    log ""
    log "  ${BOLD}Tiefenreinigung${NC}"
    log "   8) Temporäre Dateien (/tmp, /var/tmp)"
    log "   9) Papierkorb leeren"
    log "  10) Browser-Daten (Cache & Cookies)"
    log "  11) Flatpak aufräumen"
    log "  12) Snap aufräumen"
    log ""
    log "  ${BOLD}Reparieren & Aktualisieren${NC}"
    log "  13) Beschädigte Pakete reparieren"
    log "  14) Fehlgeschlagene Dienste neu starten"
    log "  15) Paketquellen aktualisieren (apt update)"
    log "  16) System aktualisieren (apt upgrade)"
    log ""
    log "  17) ${BOLD}Wartungslauf: alles der Reihe nach${NC}"
    log "   0) Beenden"
    log ""
    read -r -p "  Auswahl: " choice
    case "${choice}" in
      1) action_status ;;
      2) action_apt_clean ;;
      3) action_autoremove ;;
      4) action_purge_configs ;;
      5) action_old_kernels ;;
      6) action_journal ;;
      7) action_user_cache ;;
      8) action_tmp ;;
      9) action_trash ;;
      10) action_browser ;;
      11) action_flatpak ;;
      12) action_snap ;;
      13) action_fix_broken ;;
      14) action_services ;;
      15) action_apt_update ;;
      16) action_upgrade ;;
      17) maintenance_run ;;
      0) log "Protokoll: ${LOG_FILE}"; exit 0 ;;
      *) warn "Ungültige Auswahl" ;;
    esac
    log ""
    read -r -p "  <Enter> für das Menü …"
  done
}

run_action() {
  case "$1" in
    status) action_status ;;
    apt-update) action_apt_update ;;
    apt-clean) action_apt_clean ;;
    autoremove) action_autoremove ;;
    purge-configs) action_purge_configs ;;
    old-kernels) action_old_kernels ;;
    journal) action_journal ;;
    user-cache) action_user_cache ;;
    tmp-clean) action_tmp ;;
    trash) action_trash ;;
    browser-clean) action_browser ;;
    flatpak-clean) action_flatpak ;;
    snap-clean) action_snap ;;
    fix-broken) action_fix_broken ;;
    services) action_services ;;
    upgrade) action_upgrade ;;
    maintenance) maintenance_run ;;
    *) echo "Unbekannte Aktion: $1 – siehe --help" >&2; return 1 ;;
  esac
}

main() {
  require_root
  init_log
  log "linux-doctor v${VERSION} – $(date)"
  if ${DRY_RUN}; then warn "DRY-RUN-Modus aktiv"; fi
  if [[ -n "${ACTION}" ]]; then
    run_action "${ACTION}"
    local rc=$?
    log "Protokoll: ${LOG_FILE}"
    exit "${rc}"
  fi
  menu
}

main
