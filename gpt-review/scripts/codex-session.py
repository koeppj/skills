#!/usr/bin/env python3
"""Report what a Codex TUI running in an hc terminal actually did, from its own session log.

Usage: codex-session.py <hc terminal name or address>

Finds the rollout file the Codex process has open (via lsof on the pid hc reports;
on Windows, via the Restart Manager for that pid and its descendants, which needs
Codex to run without its shared daemon, as -c or --no-daemon do) and prints JSON: the rollout path, the model, effort, sandbox and approval policy of
every turn, whether the last turn completed, and its final answer exactly as Codex
produced it (raw Markdown). Exits 1 when the session cannot be located.
"""

import json
import os
import pathlib
import subprocess
import sys


def fail(message):
    print(json.dumps({"error": message}))
    sys.exit(1)


def process_tree(root):
    """Windows: the pid and all its descendants."""
    import ctypes
    from ctypes import wintypes

    class Entry(ctypes.Structure):
        _fields_ = [
            ("size", wintypes.DWORD), ("usage", wintypes.DWORD), ("pid", wintypes.DWORD),
            ("heap", ctypes.c_size_t), ("module", wintypes.DWORD), ("threads", wintypes.DWORD),
            ("parent", wintypes.DWORD), ("priority", wintypes.LONG), ("flags", wintypes.DWORD),
            ("exe", wintypes.WCHAR * 260),
        ]

    kernel = ctypes.WinDLL("kernel32", use_last_error=True)
    kernel.CreateToolhelp32Snapshot.restype = wintypes.HANDLE
    kernel.Process32FirstW.argtypes = kernel.Process32NextW.argtypes = [wintypes.HANDLE, ctypes.POINTER(Entry)]
    kernel.CloseHandle.argtypes = [wintypes.HANDLE]
    snapshot = kernel.CreateToolhelp32Snapshot(0x2, 0)  # TH32CS_SNAPPROCESS
    if snapshot == wintypes.HANDLE(-1).value:
        fail(f"cannot list processes (error {ctypes.get_last_error()})")
    children = {}
    entry = Entry(size=ctypes.sizeof(Entry))
    more = kernel.Process32FirstW(snapshot, ctypes.byref(entry))
    while more:
        children.setdefault(entry.parent, []).append(entry.pid)
        more = kernel.Process32NextW(snapshot, ctypes.byref(entry))
    kernel.CloseHandle(snapshot)
    tree, pending = set(), [root]
    while pending:
        pid = pending.pop()
        if pid not in tree:
            tree.add(pid)
            pending.extend(children.get(pid, []))
    return tree


def holders(path):
    """Windows: pids of the processes that have the file open."""
    import ctypes
    from ctypes import wintypes

    class Process(ctypes.Structure):
        _fields_ = [("pid", wintypes.DWORD), ("started", wintypes.FILETIME)]

    class Info(ctypes.Structure):
        _fields_ = [
            ("process", Process), ("app", wintypes.WCHAR * 256), ("service", wintypes.WCHAR * 64),
            ("type", ctypes.c_int), ("status", wintypes.ULONG), ("session", wintypes.DWORD),
            ("restartable", wintypes.BOOL),
        ]

    manager = ctypes.WinDLL("rstrtmgr")
    session = wintypes.DWORD()
    key = ctypes.create_unicode_buffer(33)
    if manager.RmStartSession(ctypes.byref(session), 0, key):
        fail("cannot start a Restart Manager session")
    try:
        files = (wintypes.LPCWSTR * 1)(path)
        if manager.RmRegisterResources(session, 1, files, 0, None, 0, None):
            return set()
        needed, count, reasons = wintypes.UINT(), wintypes.UINT(), wintypes.DWORD()
        processes = None
        while True:
            error = manager.RmGetList(session, ctypes.byref(needed), ctypes.byref(count), processes, ctypes.byref(reasons))
            if error != 234:  # ERROR_MORE_DATA
                break
            count = wintypes.UINT(needed.value)
            processes = (Info * needed.value)()
        if error or processes is None:
            return set()
        return {info.process.pid for info in processes[:count.value]}
    finally:
        manager.RmEndSession(session)


def open_rollouts(pid, created_ms):
    if sys.platform != "win32":
        lsof = subprocess.run(["lsof", "-p", str(pid), "-Fn"], capture_output=True, text=True).stdout
        return [line[1:] for line in lsof.splitlines() if line.startswith("n") and "/.codex/sessions/" in line and line.endswith(".jsonl")]
    home = pathlib.Path(os.environ.get("CODEX_HOME") or pathlib.Path.home() / ".codex")
    tree = process_tree(pid)
    # File names start with a timestamp, so sorting by name puts the newest last.
    rollouts = sorted((home / "sessions").rglob("rollout-*.jsonl"), key=lambda path: path.name)
    # Skip sessions last written before the terminal existed (with a minute of slack).
    since = (created_ms or 0) / 1000 - 60
    return [str(path) for path in rollouts if path.stat().st_mtime >= since and holders(str(path)) & tree]


def rollout_path(terminal):
    try:
        info = json.loads(subprocess.run(["hc", "get", terminal, "--json"], capture_output=True, encoding="utf-8", check=True).stdout)
    except (subprocess.CalledProcessError, json.JSONDecodeError) as error:
        fail(f"hc get {terminal} failed: {error}")
    pid = (info.get("foreground") or {}).get("pid") or info.get("pid")
    if not pid:
        fail(f"{terminal} has no running process (state: {info.get('state')})")
    paths = open_rollouts(pid, info.get("created_ms"))
    if not paths:
        fail(f"pid {pid} of {terminal} has no Codex session file open; is it Codex, and has it started?")
    return paths[-1]


def main():
    if len(sys.argv) != 2:
        fail("usage: codex-session.py <hc terminal>")
    path = rollout_path(sys.argv[1])
    turns, started, completed, aborted, errors = [], [], {}, [], []
    with open(path, encoding="utf-8") as rollout:
        for line in rollout:
            try:
                event = json.loads(line)
            except json.JSONDecodeError:
                continue
            payload = event.get("payload") or {}
            kind = event.get("type")
            subtype = payload.get("type")
            if kind == "turn_context":
                turns.append({
                    "model": payload.get("model"),
                    "effort": payload.get("effort"),
                    "sandbox": (payload.get("sandbox_policy") or {}).get("type"),
                    "approval": payload.get("approval_policy"),
                })
            elif kind == "event_msg" and subtype == "task_started":
                started.append(payload.get("turn_id"))
            elif kind == "event_msg" and subtype == "task_complete":
                completed[payload.get("turn_id")] = payload.get("last_agent_message")
            elif kind == "event_msg" and subtype in ("turn_aborted", "error", "stream_error"):
                (aborted if subtype == "turn_aborted" else errors).append(payload.get("message") or payload.get("reason") or subtype)
    last_turn = started[-1] if started else None
    print(json.dumps({
        "rollout": path,
        "turns": turns,
        "last_turn_completed": last_turn is not None and last_turn in completed,
        "aborted": aborted,
        "errors": errors,
        "final_answer": completed.get(last_turn),
    }, indent=2))


main()
