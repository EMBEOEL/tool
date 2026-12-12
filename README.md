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

Mit dem Installationsprogramm – es legt einen Eintrag im Anwendungsmenü an („Linux Doctor"):

```bash
git clone https://github.com/EMBEOEL/tool.git
cd tool
./install.sh
```

- Ohne `sudo` wird benutzerweit nach `~/.local` installiert (Menüeintrag inklusive)
- Mit `sudo ./install.sh` systemweit nach `/usr/local`
- Deinstallation: `./install.sh --uninstall`

## Nutzung

Anwendungsmenü → **Linux Doctor**, oder in der Kommandozeile:

```bash
linux-doctor            # interaktives Menü
linux-doctor-gui        # GUI
sudo ./linux-doctor.sh  # direkt aus dem Repository-Ordner
```

Nützliche Optionen: `--yes` (Rückfragen automatisch bestätigen), `--dry-run` (nur anzeigen, was getan würde), `--help`.

### Aktualisieren

Über den Button **„⟳ Aktualisieren"** oben rechts in der GUI – er zieht die neueste Version per `git pull` und bietet einen Neustart an. Das funktioniert, weil die Installation als Git-Repository geklont wird.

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
