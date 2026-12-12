"""MCP stdio server for controlling Nahimic audio settings on Windows via UI Automation."""

from __future__ import annotations

import json
import subprocess
import sys
import threading
from pathlib import Path
from typing import Any

SCRIPT_DIR = Path(__file__).resolve().parent
PS_BRIDGE_PATH = SCRIPT_DIR / "nahimic_uia.ps1"

TOOLS: list[dict[str, Any]] = [
    {
        "name": "nahimic_get_state",
        "description": (
            "Read the current Nahimic Audio page state for the active output device: "
            "active profile, Effects ON/OFF, Surround Sound, Volume Stabilizer, Night Mode, "
            "Voices/Bass/Treble dB, mute/volume, and optionally the 10-band Equalizer."
        ),
        "inputSchema": {
            "type": "object",
            "properties": {
                "include_eq": {
                    "type": "boolean",
                    "description": "Briefly open the Equalizer popup and read all 10 bands and presets.",
                    "default": False,
                },
                "minimize_after": {
                    "type": "boolean",
                    "description": "Minimize the Nahimic window after reading.",
                    "default": False,
                },
            },
            "additionalProperties": False,
        },
    },
    {
        "name": "nahimic_set_profile",
        "description": "Switch the active Nahimic audio profile tab (Music, Movie, Communication, Gaming, SMART).",
        "inputSchema": {
            "type": "object",
            "properties": {
                "profile": {
                    "type": "string",
                    "enum": ["Music", "Movie", "Communication", "Gaming", "SMART"],
                    "description": "Target Nahimic profile.",
                },
                "include_eq": {
                    "type": "boolean",
                    "description": "Include the profile's 10-band EQ state in the response.",
                    "default": False,
                },
                "minimize_after": {"type": "boolean", "default": False},
            },
            "required": ["profile"],
            "additionalProperties": False,
        },
    },
    {
        "name": "nahimic_set_audio_controls",
        "description": (
            "Adjust main Audio page controls in the currently active Nahimic profile: "
            "Effects ON/OFF, Surround Sound, Volume Stabilizer, Night Mode, Voices/Bass/Treble toggles and dB (-12 to +12), "
            "and master Volume/Mute."
        ),
        "inputSchema": {
            "type": "object",
            "properties": {
                "effects_on": {"type": "boolean"},
                "surround_sound": {"type": "boolean"},
                "volume_stabilizer": {"type": "boolean"},
                "night_mode": {
                    "type": "boolean",
                    "description": "Only works when Volume Stabilizer is ON.",
                },
                "voices_enabled": {"type": "boolean"},
                "voices_db": {"type": "integer", "minimum": -12, "maximum": 12},
                "bass_enabled": {"type": "boolean"},
                "bass_db": {"type": "integer", "minimum": -12, "maximum": 12},
                "treble_enabled": {"type": "boolean"},
                "treble_db": {"type": "integer", "minimum": -12, "maximum": 12},
                "mute": {"type": "boolean"},
                "volume": {"type": "integer", "minimum": 0, "maximum": 100},
                "minimize_after": {"type": "boolean", "default": False},
            },
            "additionalProperties": False,
        },
    },
    {
        "name": "nahimic_set_equalizer",
        "description": (
            "Configure the 10-band Equalizer in the active Nahimic profile: enable/disable EQ, "
            "select a preset (e.g. Custom, Dialogues, Immersion, Dynamic), or set individual band gains (-12 to +12 dB)."
        ),
        "inputSchema": {
            "type": "object",
            "properties": {
                "eq_enabled": {"type": "boolean", "description": "Turn Equalizer ON or OFF."},
                "eq_preset": {
                    "type": "string",
                    "description": "Preset name from the Equalizer dropdown (e.g. 'Custom', 'Dialogues', 'Immersion').",
                },
                "bands": {
                    "type": "object",
                    "description": (
                        "Map of frequency band to integer gain in dB (-12 to 12). "
                        "Keys: 32Hz, 64Hz, 125Hz, 250Hz, 500Hz, 1kHz/1000Hz, 2kHz/2000Hz, "
                        "4kHz/4000Hz, 8kHz/8000Hz, 16kHz/16000Hz."
                    ),
                    "additionalProperties": {"type": "integer", "minimum": -12, "maximum": 12},
                },
                "minimize_after": {"type": "boolean", "default": False},
            },
            "additionalProperties": False,
        },
    },
    {
        "name": "nahimic_apply_tuning",
        "description": (
            "Atomically switch to a Nahimic profile and apply any combination of main audio controls "
            "(Surround Sound, Volume Stabilizer, Voices/Bass/Treble) and 10-band Equalizer settings in one call."
        ),
        "inputSchema": {
            "type": "object",
            "properties": {
                "profile": {
                    "type": "string",
                    "enum": ["Music", "Movie", "Communication", "Gaming", "SMART"],
                },
                "effects_on": {"type": "boolean"},
                "surround_sound": {"type": "boolean"},
                "volume_stabilizer": {"type": "boolean"},
                "night_mode": {"type": "boolean"},
                "voices_enabled": {"type": "boolean"},
                "voices_db": {"type": "integer", "minimum": -12, "maximum": 12},
                "bass_enabled": {"type": "boolean"},
                "bass_db": {"type": "integer", "minimum": -12, "maximum": 12},
                "treble_enabled": {"type": "boolean"},
                "treble_db": {"type": "integer", "minimum": -12, "maximum": 12},
                "mute": {"type": "boolean"},
                "volume": {"type": "integer", "minimum": 0, "maximum": 100},
                "eq_enabled": {"type": "boolean"},
                "eq_preset": {"type": "string"},
                "bands": {
                    "type": "object",
                    "additionalProperties": {"type": "integer", "minimum": -12, "maximum": 12},
                },
                "minimize_after": {"type": "boolean", "default": False},
            },
            "additionalProperties": False,
        },
    },
    {
        "name": "nahimic_reset",
        "description": (
            "Reset the active Nahimic profile or its Equalizer back to defaults. "
            "Requires confirm=true to prevent accidental loss of custom tuning."
        ),
        "inputSchema": {
            "type": "object",
            "properties": {
                "target": {
                    "type": "string",
                    "enum": ["profile", "equalizer"],
                    "default": "profile",
                    "description": "Reset the entire active profile or only its Equalizer.",
                },
                "confirm": {
                    "type": "boolean",
                    "description": "Must be true to execute reset.",
                },
                "minimize_after": {"type": "boolean", "default": False},
            },
            "required": ["confirm"],
            "additionalProperties": False,
        },
    },
    {
        "name": "nahimic_get_features",
        "description": (
            "Read Nahimic secondary pages: Easy Surround, Sound Sharing, and Settings "
            "(App/Driver version, Theme, and Sound Tracker Engine status), then return to the Audio page."
        ),
        "inputSchema": {
            "type": "object",
            "properties": {
                "minimize_after": {"type": "boolean", "default": False},
            },
            "additionalProperties": False,
        },
    },
    {
        "name": "nahimic_set_features",
        "description": (
            "Configure Nahimic secondary features: Easy Surround ON/OFF, Sound Sharing ON/OFF, "
            "App Theme (Dark/Light/System), or Sound Tracker Engine ON/OFF."
        ),
        "inputSchema": {
            "type": "object",
            "properties": {
                "easy_surround": {"type": "boolean"},
                "sound_sharing": {"type": "boolean"},
                "theme": {"type": "string", "enum": ["Dark", "Light", "System"]},
                "sound_tracker_engine": {"type": "boolean"},
                "minimize_after": {"type": "boolean", "default": False},
            },
            "additionalProperties": False,
        },
    },
]

ACTION_MAP: dict[str, str] = {
    "nahimic_get_state": "get_state",
    "nahimic_set_profile": "set_profile",
    "nahimic_set_audio_controls": "set_audio_controls",
    "nahimic_set_equalizer": "set_equalizer",
    "nahimic_apply_tuning": "apply_tuning",
    "nahimic_reset": "reset",
    "nahimic_get_features": "get_features",
    "nahimic_set_features": "set_features",
}


class PowerShellBridge:
    """Keeps a warm PowerShell UIA worker process alive across MCP tool calls."""

    def __init__(self, script_path: Path) -> None:
        self._script_path = script_path
        self._lock = threading.Lock()
        self._proc: subprocess.Popen[bytes] | None = None

    def _start_locked(self) -> None:
        creationflags = getattr(subprocess, "CREATE_NO_WINDOW", 0)
        self._proc = subprocess.Popen(
            [
                "powershell.exe",
                "-NoLogo",
                "-NoProfile",
                "-ExecutionPolicy",
                "Bypass",
                "-File",
                str(self._script_path),
            ],
            stdin=subprocess.PIPE,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            creationflags=creationflags,
        )
        assert self._proc.stdout is not None
        ready_line = self._proc.stdout.readline().decode("utf-8", errors="replace").strip()
        if not ready_line:
            stderr_out = ""
            if self._proc.stderr is not None:
                stderr_out = self._proc.stderr.read().decode("utf-8", errors="replace")
            raise RuntimeError(f"PowerShell UIA bridge failed to start: {stderr_out}")
        parsed = json.loads(ready_line)
        if not parsed.get("ready"):
            raise RuntimeError(f"Unexpected bridge handshake: {ready_line}")

    def call(self, payload: dict[str, Any]) -> dict[str, Any]:
        with self._lock:
            if self._proc is None or self._proc.poll() is not None:
                self._start_locked()
            assert self._proc is not None
            assert self._proc.stdin is not None
            assert self._proc.stdout is not None

            line = (json.dumps(payload, separators=(",", ":")) + "\n").encode("utf-8")
            try:
                self._proc.stdin.write(line)
                self._proc.stdin.flush()
                raw = self._proc.stdout.readline().decode("utf-8", errors="replace").strip()
            except BrokenPipeError:
                self.close_locked()
                self._start_locked()
                assert self._proc.stdin is not None and self._proc.stdout is not None
                self._proc.stdin.write(line)
                self._proc.stdin.flush()
                raw = self._proc.stdout.readline().decode("utf-8", errors="replace").strip()

            if not raw:
                self.close_locked()
                raise RuntimeError("PowerShell UIA bridge returned empty response.")
            return json.loads(raw)

    def close_locked(self) -> None:
        if self._proc is not None:
            try:
                self._proc.terminate()
            except OSError:
                pass
            self._proc = None

    def close(self) -> None:
        with self._lock:
            self.close_locked()


def _send_message(msg: dict[str, Any]) -> None:
    encoded = (json.dumps(msg, separators=(",", ":")) + "\n").encode("utf-8")
    sys.stdout.buffer.write(encoded)
    sys.stdout.buffer.flush()


def _make_response(req_id: Any, result: Any) -> dict[str, Any]:
    return {"jsonrpc": "2.0", "id": req_id, "result": result}


def _make_error(req_id: Any, code: int, message: str) -> dict[str, Any]:
    return {"jsonrpc": "2.0", "id": req_id, "error": {"code": code, "message": message}}


def _dispatch_tool(bridge: PowerShellBridge, name: str, args: dict[str, Any]) -> dict[str, Any]:
    action = ACTION_MAP.get(name)
    if action is None:
        return {
            "content": [{"type": "text", "text": f"Unknown tool: {name}"}],
            "isError": True,
        }

    payload = {"action": action, **args}
    res = bridge.call(payload)
    if res.get("ok"):
        return {
            "content": [{"type": "text", "text": json.dumps(res.get("data"), indent=2)}],
            "isError": False,
        }
    return {
        "content": [{"type": "text", "text": f"Nahimic error: {res.get('error', 'unknown error')}"}],
        "isError": True,
    }


def main() -> None:
    if not PS_BRIDGE_PATH.exists():
        sys.stderr.write(f"Missing PowerShell bridge script at {PS_BRIDGE_PATH}\n")
        sys.exit(1)

    bridge = PowerShellBridge(PS_BRIDGE_PATH)
    try:
        while True:
            raw_line = sys.stdin.buffer.readline()
            if not raw_line:
                break
            line = raw_line.decode("utf-8", errors="replace").strip()
            if not line:
                continue

            try:
                req = json.loads(line)
            except json.JSONDecodeError as exc:
                _send_message(_make_error(None, -32700, f"Parse error: {exc}"))
                continue

            req_id = req.get("id")
            method = req.get("method")
            params = req.get("params") or {}

            if req_id is None:
                continue

            if method == "initialize":
                client_ver = params.get("protocolVersion", "2024-11-05")
                _send_message(
                    _make_response(
                        req_id,
                        {
                            "protocolVersion": client_ver,
                            "capabilities": {"tools": {"listChanged": False}},
                            "serverInfo": {"name": "nahimic-mcp", "version": "0.2.0"},
                        },
                    )
                )
            elif method == "ping":
                _send_message(_make_response(req_id, {}))
            elif method == "tools/list":
                _send_message(_make_response(req_id, {"tools": TOOLS}))
            elif method == "tools/call":
                tool_name = params.get("name", "")
                tool_args = params.get("arguments") or {}
                try:
                    result = _dispatch_tool(bridge, tool_name, tool_args)
                    _send_message(_make_response(req_id, result))
                except Exception as exc:  # noqa: BLE001
                    _send_message(
                        _make_response(
                            req_id,
                            {
                                "content": [{"type": "text", "text": f"Bridge execution failed: {exc}"}],
                                "isError": True,
                            },
                        )
                    )
            else:
                _send_message(_make_error(req_id, -32601, f"Method not found: {method}"))
    finally:
        bridge.close()


if __name__ == "__main__":
    main()
