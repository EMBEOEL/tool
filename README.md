# Linux Doctor

Ein CLI-Tool zum **Bereinigen und Reparieren** von Ubuntu-/Debian-Systemen – mit interaktivem Menü, Trockenlauf-Modus und Protokollierung.

## Features

- **Status-Check:** Speicherplatz, RAM, beschädigte Pakete, fehlgeschlagene Dienste, aktualisierbare Pakete
- **Bereinigung:**
  - apt-Paket-Cache leeren
  - Nicht mehr benötigte Pakete entfernen (`autoremove --purge`)
  - Restkonfigurationen entferneter Pakete löschen
  - Alte Kernel sicher entfernen (laufender + letzter Kernel bleiben erhalten)
  - Systemd-Journal kürzen
  - Nutzer-Caches und Thumbnails leeren
- **Reparatur:**
  - Beschädigte Pakete reparieren (`dpkg --configure -a`, `apt install -f`)
  - Fehlgeschlagene Dienste neu starten
  - System-Upgrade
- **Sicherheit:** Jede Änderung wird vorab bestätigt, jeder Lauf wird in `/tmp` protokolliert

## Installation

```bash
git clone https://github.com/EMBEOEL/tool.git
cd tool
chmod +x linux-doctor.sh
sudo ./linux-doctor.sh
```

## Nutzung

```bash
sudo ./linux-doctor.sh            # interaktives Menü
sudo ./linux-doctor.sh --yes      # Rückfragen automatisch bestätigen
sudo ./linux-doctor.sh --dry-run  # nur anzeigen, was getan würde
./linux-doctor.sh --help          # Hilfe
```

Ohne `sudo` startet das Tool automatisch mit `sudo` neu.

## Voraussetzungen

- Ubuntu oder Debian (andere Debian-Derivate meist kompatibel)
- `bash`, `apt-get`, `dpkg`, `systemctl`

## Lizenz

MIT – siehe [LICENSE](LICENSE).
