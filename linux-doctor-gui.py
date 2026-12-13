#!/usr/bin/env python3
"""Linux Doctor GUI – Tkinter-Oberfläche für linux-doctor.sh (Ubuntu/Debian)."""

import os
import queue
import shutil
import subprocess
import sys
import threading
import tkinter as tk
from pathlib import Path
from tkinter import messagebox, scrolledtext, ttk

SCRIPT = Path(__file__).resolve().parent / "linux-doctor.sh"

GROUPS = [
    ("Status", [
        ("System-Status anzeigen", "status", False),
    ]),
    ("Bereinigen", [
        ("Paket-Cache leeren", "apt-clean", True),
        ("Nicht benötigte Pakete entfernen", "autoremove", True),
        ("Restkonfigurationen entfernen", "purge-configs", True),
        ("Alte Kernel entfernen", "old-kernels", True),
        ("Systemd-Journal kürzen", "journal", True),
        ("Nutzer-Caches & Thumbnails leeren", "user-cache", True),
    ]),
    ("Tiefenreinigung", [
        ("Temporäre Dateien (/tmp, /var/tmp)", "tmp-clean", True),
        ("Papierkorb leeren", "trash", True),
        ("Browser-Daten (Cache & Cookies)", "browser-clean", True),
        ("Flatpak aufräumen", "flatpak-clean", True),
        ("Snap aufräumen", "snap-clean", True),
    ]),
    ("Reparieren & Aktualisieren", [
        ("Beschädigte Pakete reparieren", "fix-broken", True),
        ("Fehlgeschlagene Dienste neu starten", "services", True),
        ("Paketquellen aktualisieren", "apt-update", False),
        ("System aktualisieren", "upgrade", True),
    ]),
]


class LinuxDoctorApp:
    def __init__(self, root: tk.Tk):
        self.root = root
        self.queue: queue.Queue = queue.Queue()
        self.proc = None
        self.restart_after = False
        self.buttons = []

        root.title("Linux Doctor – Ubuntu/Debian bereinigen & reparieren")
        root.geometry("1000x720")
        root.minsize(760, 480)
        root.protocol("WM_DELETE_WINDOW", self.on_close)

        self.build_ui()
        self.log(f"Linux Doctor bereit.\nSkript: {SCRIPT}\n")
        root.after(100, self.poll)

    def build_ui(self):
        header = ttk.Frame(self.root, padding=10)
        header.pack(fill="x")
        ttk.Label(header, text="Linux Doctor", font=("Segoe UI", 16, "bold")).pack(side="left")
        self.dry_run_var = tk.BooleanVar(value=False)
        ttk.Checkbutton(
            header, text="Nur anzeigen (Dry-Run)", variable=self.dry_run_var
        ).pack(side="right")
        self.update_button = ttk.Button(
            header, text="⟳ Aktualisieren", command=self.update_app
        )
        self.update_button.pack(side="right", padx=(0, 12))

        body = ttk.Frame(self.root, padding=(10, 0, 10, 5))
        body.pack(fill="both", expand=True)

        panel_canvas = tk.Canvas(body, highlightthickness=0)
        panel_scroll = ttk.Scrollbar(body, orient="vertical", command=panel_canvas.yview)
        panel = ttk.Frame(panel_canvas)
        panel_window = panel_canvas.create_window((0, 0), window=panel, anchor="nw")
        panel.bind(
            "<Configure>",
            lambda _event: panel_canvas.configure(scrollregion=panel_canvas.bbox("all")),
        )
        panel_canvas.bind(
            "<Configure>",
            lambda event: panel_canvas.itemconfigure(panel_window, width=event.width),
        )

        def on_mousewheel(event):
            if event.num == 4 or event.delta > 0:
                panel_canvas.yview_scroll(-1, "units")
            elif event.num == 5 or event.delta < 0:
                panel_canvas.yview_scroll(1, "units")

        panel_canvas.bind("<Enter>", lambda _e: panel_canvas.bind_all("<MouseWheel>", on_mousewheel))
        panel_canvas.bind("<Leave>", lambda _e: panel_canvas.unbind_all("<MouseWheel>"))
        panel_canvas.bind("<Button-4>", on_mousewheel)
        panel_canvas.bind("<Button-5>", on_mousewheel)

        panel_canvas.pack(side="left", fill="y", padx=(0, 5))
        panel_scroll.pack(side="left", fill="y")
        panel_canvas.configure(yscrollcommand=panel_scroll.set)
        for title, actions in GROUPS:
            ttk.Label(panel, text=title, font=("Segoe UI", 10, "bold")).pack(
                anchor="w", pady=(10, 2)
            )
            for label, action, needs_confirm in actions:
                button = ttk.Button(
                    panel,
                    text=label,
                    width=34,
                    command=lambda a=action, l=label, c=needs_confirm: self.run_action(a, l, c),
                )
                button.pack(fill="x", pady=2)
                self.buttons.append(button)
        ttk.Separator(panel).pack(fill="x", pady=10)
        maintenance = ttk.Button(
            panel,
            text="⭮ Wartungslauf (alles der Reihe nach)",
            width=34,
            command=lambda: self.run_action("maintenance", "Wartungslauf", True),
        )
        maintenance.pack(fill="x", pady=2)
        self.buttons.append(maintenance)
        self.buttons.append(self.update_button)

        log_frame = ttk.LabelFrame(body, text="Protokoll", padding=5)
        log_frame.pack(side="right", fill="both", expand=True)
        self.log_text = scrolledtext.ScrolledText(
            log_frame,
            wrap="word",
            font=("DejaVu Sans Mono", 9),
            state="disabled",
            bg="#1e1e1e",
            fg="#d4d4d4",
        )
        self.log_text.pack(fill="both", expand=True)

        self.status_var = tk.StringVar(value="Bereit")
        bottom = ttk.Frame(self.root)
        bottom.pack(fill="x", side="bottom")
        ttk.Label(
            bottom, textvariable=self.status_var, relief="sunken", anchor="w", padding=(6, 3)
        ).pack(side="left", fill="x", expand=True, padx=(0, 8))
        ttk.Button(bottom, text="✕ Beenden", command=self.on_close).pack(
            side="right", padx=6, pady=4
        )

    def log(self, text):
        self.log_text.configure(state="normal")
        self.log_text.insert("end", text)
        self.log_text.see("end")
        self.log_text.configure(state="disabled")

    def set_buttons(self, enabled):
        state = "normal" if enabled else "disabled"
        for button in self.buttons:
            button.configure(state=state)

    def root_command(self):
        if os.geteuid() == 0:
            return ["bash"]
        if shutil.which("pkexec"):
            return ["pkexec", "bash"]
        return ["sudo", "bash"]

    def browser_dialog(self):
        dialog = tk.Toplevel(self.root)
        dialog.title("Browser-Daten bereinigen – Auswahl")
        dialog.transient(self.root)
        dialog.grab_set()
        dialog.resizable(False, False)
        frame = ttk.Frame(dialog, padding=12)
        frame.pack(fill="both", expand=True)

        ttk.Label(frame, text="Browser:", font=("Segoe UI", 10, "bold")).pack(anchor="w")
        browser_choices = [
            ("Firefox", "firefox"),
            ("Chrome", "chrome"),
            ("Chromium", "chromium"),
            ("Edge", "edge"),
            ("Thunderbird", "thunderbird"),
        ]
        browser_vars = []
        for label, key in browser_choices:
            var = tk.BooleanVar(value=True)
            browser_vars.append((key, var))
            ttk.Checkbutton(frame, text=label, variable=var).pack(anchor="w", padx=(16, 0))

        ttk.Label(frame, text="Daten:", font=("Segoe UI", 10, "bold")).pack(
            anchor="w", pady=(10, 0)
        )
        cache_var = tk.BooleanVar(value=True)
        cookies_var = tk.BooleanVar(value=True)
        ttk.Checkbutton(frame, text="Cache leeren", variable=cache_var).pack(
            anchor="w", padx=(16, 0)
        )
        ttk.Checkbutton(
            frame,
            text="Cookies löschen (alle Logins gehen verloren)",
            variable=cookies_var,
        ).pack(anchor="w", padx=(16, 0))
        ttk.Label(
            frame,
            foreground="#a05a00",
            text="Hinweis: Cookies werden nur entfernt, wenn der jeweilige Browser geschlossen ist.",
            wraplength=360,
        ).pack(anchor="w", pady=(8, 0))

        result = {"browsers": None, "data": None}
        buttons = ttk.Frame(frame)
        buttons.pack(fill="x", pady=(12, 0))

        def confirm():
            selected = [key for key, var in browser_vars if var.get()]
            if not selected:
                messagebox.showinfo(
                    "Keine Auswahl",
                    "Bitte mindestens einen Browser auswählen.",
                    parent=dialog,
                )
                return
            data = []
            if cache_var.get():
                data.append("cache")
            if cookies_var.get():
                data.append("cookies")
            result["browsers"] = selected
            result["data"] = data or ["cache"]
            dialog.destroy()

        ttk.Button(buttons, text="Abbrechen", command=dialog.destroy).pack(
            side="right", padx=4
        )
        ttk.Button(buttons, text="OK", command=confirm).pack(side="right")
        dialog.protocol("WM_DELETE_WINDOW", dialog.destroy)
        dialog.wait_window()
        return result["browsers"], result["data"]

    def run_action(self, action, label, needs_confirm):
        if self.proc and self.proc.poll() is None:
            messagebox.showwarning("Läuft bereits", "Es läuft bereits eine Aktion.")
            return
        if not SCRIPT.exists():
            messagebox.showerror(
                "Skript fehlt", f"linux-doctor.sh wurde nicht gefunden:\n{SCRIPT}"
            )
            return
        dry_run = self.dry_run_var.get()
        extra = []
        if action == "browser-clean":
            browsers, data_types = self.browser_dialog()
            if browsers is None:
                return
            extra = ["--browsers", ",".join(browsers), "--data", ",".join(data_types)]
        elif needs_confirm and not dry_run and not messagebox.askyesno(
            "Bestätigen",
            f"'{label}' jetzt ausführen?\n\n"
            "Es werden Änderungen am System vorgenommen. "
            "Alle Schritte werden im Protokoll festgehalten.",
        ):
            return

        command = self.root_command() + [str(SCRIPT), "--action", action, "--yes"] + extra
        if dry_run:
            command.append("--dry-run")

        self.set_buttons(False)
        self.status_var.set(f"Läuft: {label} …")
        self.log("\n" + "─" * 60 + f"\n$ {' '.join(command)}\n")
        try:
            self.proc = subprocess.Popen(
                command,
                stdout=subprocess.PIPE,
                stderr=subprocess.STDOUT,
                text=True,
                bufsize=1,
            )
        except OSError as error:
            self.set_buttons(True)
            self.status_var.set("Fehler beim Start")
            messagebox.showerror("Fehler", f"Aktion konnte nicht gestartet werden:\n{error}")
            return
        self.restart_after = False
        threading.Thread(target=self.drain, args=(self.proc,), daemon=True).start()

    def update_app(self):
        if self.proc and self.proc.poll() is None:
            messagebox.showwarning("Läuft bereits", "Es läuft bereits eine Aktion.")
            return
        repo = SCRIPT.parent
        if not (repo / ".git").exists():
            messagebox.showinfo(
                "Update nicht verfügbar",
                "Diese Installation wurde ohne Git-Repository eingerichtet.\n"
                "Bitte neu installieren:\n\n./install.sh",
            )
            return
        git = shutil.which("git")
        if not git:
            messagebox.showerror("Git fehlt", "git wurde nicht gefunden – Update nicht möglich.")
            return
        command = [git, "-C", str(repo), "pull", "--ff-only"]
        if os.geteuid() != 0 and not os.access(repo, os.W_OK) and shutil.which("pkexec"):
            command = ["pkexec"] + command
        self.restart_after = True
        self.set_buttons(False)
        self.status_var.set("Suche nach Updates …")
        self.log("\n" + "─" * 60 + f"\n$ {' '.join(command)}\n")
        try:
            self.proc = subprocess.Popen(
                command,
                stdout=subprocess.PIPE,
                stderr=subprocess.STDOUT,
                text=True,
                bufsize=1,
            )
        except OSError as error:
            self.set_buttons(True)
            self.status_var.set("Fehler beim Start")
            messagebox.showerror("Fehler", f"Update konnte nicht gestartet werden:\n{error}")
            return
        threading.Thread(target=self.drain, args=(self.proc,), daemon=True).start()

    def drain(self, proc):
        for line in proc.stdout:
            self.queue.put(line)
        self.queue.put(None)

    def poll(self):
        try:
            while True:
                item = self.queue.get_nowait()
                if item is None:
                    exit_code = self.proc.wait() if self.proc else 0
                    was_update = self.restart_after
                    self.restart_after = False
                    if was_update and exit_code == 0 and self.ask_restart():
                        return
                    self.status_var.set(
                        f"Fertig (Exit-Code {exit_code})"
                        if exit_code == 0
                        else f"Beendet mit Fehlern (Exit-Code {exit_code})"
                    )
                    self.set_buttons(True)
                else:
                    self.log(item)
        except queue.Empty:
            pass
        self.root.after(100, self.poll)

    def ask_restart(self):
        self.status_var.set("Update abgeschlossen")
        self.set_buttons(True)
        if not messagebox.askyesno(
            "Update abgeschlossen",
            "Linux Doctor wurde aktualisiert.\n\nAnwendung jetzt neu starten?",
        ):
            return False
        self.root.destroy()
        os.execv(sys.executable, [sys.executable, str(Path(__file__).resolve())])
        return True

    def on_close(self):
        if self.proc and self.proc.poll() is None:
            if not messagebox.askyesno(
                "Läuft noch", "Eine Aktion läuft noch. Trotzdem beenden?"
            ):
                return
            self.proc.terminate()
        self.root.destroy()


def main():
    root = tk.Tk()
    LinuxDoctorApp(root)
    root.mainloop()
    return 0


if __name__ == "__main__":
    sys.exit(main())
