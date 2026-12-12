#!/usr/bin/env bash
#
# install.sh – Linux Doctor installieren, mit Anwendungsmenü-Eintrag
#
set -euo pipefail

REPO_URL="${LINUX_DOCTOR_REPO_URL:-https://github.com/EMBEOEL/tool.git}"
NAME="linux-doctor"

if [[ ${EUID} -eq 0 ]]; then
  DEST="/usr/local/lib/${NAME}"
  BIN_DIR="/usr/local/bin"
  APP_DIR="/usr/local/share/applications"
  ICON_DIR="/usr/local/share/icons/hicolor/scalable/apps"
  MODE="systemweit"
else
  DEST="${HOME}/.local/share/${NAME}"
  BIN_DIR="${HOME}/.local/bin"
  APP_DIR="${HOME}/.local/share/applications"
  ICON_DIR="${HOME}/.local/share/icons/hicolor/scalable/apps"
  MODE="benutzerweit (ohne Root)"
fi

SRC="$(cd "$(dirname "$0")" && pwd)"

uninstall() {
  rm -f "${BIN_DIR}/${NAME}" "${BIN_DIR}/${NAME}-gui" \
        "${APP_DIR}/${NAME}.desktop" "${ICON_DIR}/linux-doctor.svg"
  rm -rf "${DEST}"
  update-desktop-database "${APP_DIR}" 2>/dev/null || true
  echo "Linux Doctor wurde entfernt."
}

if [[ "${1:-}" == "--uninstall" || "${1:-}" == "-u" ]]; then
  uninstall
  exit 0
fi

if [[ "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
  cat <<EOF
install.sh – Linux Doctor installieren

  ./install.sh              Installation (systemweit mit sudo, sonst benutzerweit)
  ./install.sh --uninstall  Deinstallation
EOF
  exit 0
fi

echo "==> Installation (${MODE})"
mkdir -p "${DEST}" "${BIN_DIR}" "${APP_DIR}" "${ICON_DIR}"

if command -v git >/dev/null 2>&1 && git -C "${SRC}" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  if [[ -d "${DEST}/.git" ]]; then
    git -C "${DEST}" pull --ff-only
  else
    git clone --depth 1 "${REPO_URL}" "${DEST}" 2>/dev/null || git clone "${SRC}" "${DEST}"
    git -C "${DEST}" remote set-url origin "${REPO_URL}"
  fi
else
  echo "    Kein Git-Repository gefunden – kopiere Dateien (Updates dann über Neuinstallation)"
  cp -f "${SRC}/linux-doctor.sh" "${SRC}/linux-doctor-gui.py" "${SRC}/README.md" "${SRC}/LICENSE" "${DEST}/"
fi

chmod +x "${DEST}/linux-doctor.sh"

cat > "${BIN_DIR}/${NAME}" <<LAUNCHER
#!/bin/bash
exec bash "${DEST}/linux-doctor.sh" "\$@"
LAUNCHER
cat > "${BIN_DIR}/${NAME}-gui" <<LAUNCHER
#!/bin/bash
exec python3 "${DEST}/linux-doctor-gui.py" "\$@"
LAUNCHER
chmod +x "${BIN_DIR}/${NAME}" "${BIN_DIR}/${NAME}-gui"

cp -f "${SRC}/assets/linux-doctor.svg" "${ICON_DIR}/linux-doctor.svg"

cat > "${APP_DIR}/${NAME}.desktop" <<DESKTOP
[Desktop Entry]
Type=Application
Name=Linux Doctor
GenericName=System-Wartung
Comment=Ubuntu/Debian bereinigen und reparieren
Exec=${BIN_DIR}/${NAME}-gui
Icon=linux-doctor
Terminal=false
Categories=System;Utility;
Keywords=clean;repair;wartung;system;pakete;
DESKTOP

chmod 644 "${APP_DIR}/${NAME}.desktop" "${ICON_DIR}/linux-doctor.svg"
update-desktop-database "${APP_DIR}" 2>/dev/null || true
gtk-update-icon-cache -f -t "$(dirname "$(dirname "${ICON_DIR}")")" 2>/dev/null || true

cat <<EOF

✔ Fertig. Linux Doctor wurde installiert:
  - Anwendungsmenü: „Linux Doctor" (unter System/ Zubehör)
  - Kommandozeile:  ${BIN_DIR}/${NAME} bzw. ${BIN_DIR}/${NAME}-gui
EOF
if [[ "${MODE}" == "benutzerweit (ohne Root)" ]] && ! echo "${PATH}" | grep -q "${BIN_DIR}"; then
  echo "  Hinweis: ${BIN_DIR} ist nicht im PATH – Menüeintrag funktioniert trotzdem."
fi
echo "  Deinstallieren:  $(cd "${SRC}" && pwd)/install.sh --uninstall"
