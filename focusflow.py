import tkinter as tk
from tkinter import ttk, messagebox
import time
import json
import os
import math
from datetime import datetime

APP_NAME = "FOCUS FLOW"
SAVE_FILE = os.path.join(os.path.expanduser("~"), ".focus_flow_data.json")

BG = "#10131F"
PANEL = "#191E2E"
PANEL_2 = "#20273A"
TEXT = "#F3F5FF"
MUTED = "#929BB5"
ACCENT = "#A78BFA"
MINT = "#72E6C1"
PINK = "#FF8FAB"
YELLOW = "#FFD580"

class FocusFlow:
    def __init__(self, root):
        self.root = root
        self.root.title("Focus Flow — Find your zone")
        self.root.geometry("1120x760")
        self.root.minsize(920, 650)
        self.root.configure(bg=BG)

        self.focus_minutes = tk.IntVar(value=25)
        self.break_minutes = tk.IntVar(value=5)
        self.long_break_minutes = tk.IntVar(value=15)
        self.task_var = tk.StringVar()
        self.mode = "Focus"
        self.remaining = 25 * 60
        self.running = False
        self.deadline = None
        self.after_id = None
        self.sessions_today = 0
        self.total_focus_minutes = 0
        self.streak = 0
        self.tasks = []
        self.session_log = []
        self.ambient_on = False
        self.sound_enabled = False
        self._load_data()

        self._configure_styles()
        self._build_ui()
        self._refresh_timer()
        self._refresh_stats()
        self._refresh_tasks()
        self.root.protocol("WM_DELETE_WINDOW", self._on_close)

    def _configure_styles(self):
        style = ttk.Style()
        style.theme_use("clam")
        style.configure("Treeview", background=PANEL, fieldbackground=PANEL,
                        foreground=TEXT, rowheight=32, borderwidth=0,
                        font=("Segoe UI", 10))
        style.configure("Treeview.Heading", background=PANEL_2, foreground=MUTED,
                        relief="flat", font=("Segoe UI Semibold", 9))
        style.map("Treeview", background=[("selected", "#35304F")],
                  foreground=[("selected", TEXT)])

    def _load_data(self):
        try:
            with open(SAVE_FILE, "r", encoding="utf-8") as f:
                data = json.load(f)
            today = datetime.now().strftime("%Y-%m-%d")
            self.sessions_today = data.get("sessions_today", 0) if data.get("date") == today else 0
            self.total_focus_minutes = data.get("total_focus_minutes", 0)
            self.streak = data.get("streak", 0)
            self.tasks = data.get("tasks", [])
            self.session_log = data.get("session_log", [])[-30:]
        except (OSError, ValueError, TypeError):
            pass

    def _save_data(self):
        data = {
            "date": datetime.now().strftime("%Y-%m-%d"),
            "sessions_today": self.sessions_today,
            "total_focus_minutes": self.total_focus_minutes,
            "streak": self.streak,
            "tasks": self.tasks,
            "session_log": self.session_log[-30:]
        }
        try:
            with open(SAVE_FILE, "w", encoding="utf-8") as f:
                json.dump(data, f, indent=2)
        except OSError:
            pass

    def _build_ui(self):
        # Header
        header = tk.Frame(self.root, bg=BG)
        header.pack(fill="x", padx=30, pady=(22, 16))
        brand = tk.Frame(header, bg=BG)
        brand.pack(side="left")
        logo = tk.Canvas(brand, width=42, height=42, bg=BG, highlightthickness=0)
        logo.pack(side="left", padx=(0, 12))
        logo.create_oval(3, 3, 39, 39, fill="#292342", outline=ACCENT, width=2)
        logo.create_arc(10, 10, 32, 32, start=45, extent=285, style="arc", outline=MINT, width=3)
        logo.create_oval(19, 19, 23, 23, fill=TEXT, outline="")
        tk.Label(brand, text="focusflow", bg=BG, fg=TEXT,
                 font=("Segoe UI Semibold", 20)).pack(anchor="w")
        tk.Label(brand, text="MAKE TIME WORK FOR YOU", bg=BG, fg=MUTED,
                 font=("Segoe UI", 8, "bold")).pack(anchor="w")
        right = tk.Frame(header, bg=BG)
        right.pack(side="right")
        self.date_label = tk.Label(right, text=datetime.now().strftime("%A  ·  %d %b"),
                                   bg=BG, fg=MUTED, font=("Segoe UI", 10))
        self.date_label.pack(side="right", padx=(12, 0))
        self.status_dot = tk.Label(right, text="●  READY TO LOCK IN", bg=BG, fg=MINT,
                                   font=("Segoe UI", 9, "bold"))
        self.status_dot.pack(side="right")

        # Main content columns
        body = tk.Frame(self.root, bg=BG)
        body.pack(fill="both", expand=True, padx=30, pady=(0, 18))
        body.grid_columnconfigure(0, weight=7, uniform="col")
        body.grid_columnconfigure(1, weight=5, uniform="col")
        body.grid_rowconfigure(0, weight=1)

        left = tk.Frame(body, bg=BG)
        left.grid(row=0, column=0, sticky="nsew", padx=(0, 12))
        right_col = tk.Frame(body, bg=BG)
        right_col.grid(row=0, column=1, sticky="nsew", padx=(12, 0))

        # Timer card
        timer_card = tk.Frame(left, bg=PANEL, highlightbackground="#2B3147",
                              highlightthickness=1)
        timer_card.pack(fill="both", expand=True)
        timer_top = tk.Frame(timer_card, bg=PANEL)
        timer_top.pack(fill="x", padx=24, pady=(22, 0))
        tk.Label(timer_top, text="YOUR FOCUS SPACE", bg=PANEL, fg=MUTED,
                 font=("Segoe UI", 9, "bold")).pack(side="left")
        self.mode_badge = tk.Label(timer_top, text="✦ DEEP WORK", bg="#30294A", fg=ACCENT,
                                   padx=12, pady=6, font=("Segoe UI", 8, "bold"))
        self.mode_badge.pack(side="right")

        mode_row = tk.Frame(timer_card, bg=PANEL)
        mode_row.pack(pady=(18, 0))
        self.mode_buttons = {}
        for mode in ("Focus", "Short break", "Long break"):
            btn = tk.Button(mode_row, text=mode, command=lambda m=mode: self._switch_mode(m),
                            bg=ACCENT if mode == "Focus" else PANEL_2,
                            fg=BG if mode == "Focus" else MUTED,
                            activebackground=ACCENT, activeforeground=BG,
                            relief="flat", bd=0, padx=13, pady=8,
                            font=("Segoe UI Semibold", 9), cursor="hand2")
            btn.pack(side="left", padx=4)
            self.mode_buttons[mode] = btn

        self.dial = tk.Canvas(timer_card, width=300, height=300, bg=PANEL, highlightthickness=0)
        self.dial.pack(pady=(8, 0))
        self._draw_dial(1.0)
        self.time_text = self.dial.create_text(150, 133, text="25:00", fill=TEXT,
                                               font=("Segoe UI Semibold", 42))
        self.timer_caption = self.dial.create_text(150, 173, text="READY WHEN YOU ARE",
