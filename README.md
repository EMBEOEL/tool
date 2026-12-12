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

### GUI (Tkinter)

Zusätzlich gibt es eine grafische Oberfläche mit Buttons für jede Aktion, Protokoll-Fenster und Dry-Run-Schalter:

```bash
python3 linux-doctor-gui.py
```

Die GUI startet einzelne Aktionen über `pkexec` (grafischer Passwort-Dialog) bzw. `sudo`. Voraussetzung: `python3-tk` (auf Ubuntu meist vorinstalliert, sonst: `sudo apt install python3-tk`).

### Einzelne Aktion per Kommandozeile

```bash
sudo ./linux-doctor.sh --action status
sudo ./linux-doctor.sh --action apt-clean --yes
```

Verfügbare Aktionen: `status`, `apt-update`, `apt-clean`, `autoremove`, `purge-configs`, `old-kernels`, `journal`, `user-cache`, `fix-broken`, `services`, `upgrade`, `maintenance`.

## Voraussetzungen

- Ubuntu oder Debian (andere Debian-Derivate meist kompatibel)
- `bash`, `apt-get`, `dpkg`, `systemctl`

## Lizenz

MIT – siehe [LICENSE](LICENSE).
