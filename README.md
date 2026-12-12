<div align="center">

# 🎛️ Nahimic MCP

**Let your AI assistant tune your Windows laptop audio in plain English.**

A zero-dependency **Model Context Protocol (MCP)** server for **Nahimic by SteelSeries** on Windows 10/11.  
Switch profiles, sculpt the 10-band EQ, toggle Surround Sound, or enable Night Mode — straight from Antigravity, Claude Desktop, Cursor, or any MCP-compatible client.

[![Platform](https://img.shields.io/badge/platform-Windows%2010%20%2F%2011-0078D6?style=for-the-badge&logo=windows)](https://github.com)
[![Python](https://img.shields.io/badge/Python-3.10%2B-3776AB?style=for-the-badge&logo=python&logoColor=white)](https://www.python.org/)
[![Dependencies](https://img.shields.io/badge/dependencies-Zero-10B981?style=for-the-badge)](#-quick-start)
[![MCP](https://img.shields.io/badge/MCP-Stdio%20JSON--RPC-06B6D4?style=for-the-badge)](https://modelcontextprotocol.io/)
[![License](https://img.shields.io/badge/license-MIT-8B5CF6?style=for-the-badge)](LICENSE)

[Quick Start](#-quick-start) · [What You Can Say](#-just-ask-your-ai) · [Tools Reference](#-tools-reference) · [How It Works](#-architecture) · [GitHub Pages](docs/index.html)

</div>

---

## ✨ Why Nahimic MCP?

Nahimic ships pre-installed on millions of gaming and creator laptops (Lenovo Legion, MSI, ASUS, Gigabyte, Alienware), but it has **no official CLI, SDK, or public API**. Tuning small laptop speakers by hand means hunting through sub-menus and dragging 13 separate sliders every time you switch from music to a late-night movie.

**Nahimic MCP bridges that gap:**

- 🎚️ **Full Audio + 10-Band EQ Control** — Read and adjust `32Hz` through `16kHz` (`-12` to `+12 dB`), `Voices`, `Bass`, `Treble`, `Surround Sound`, `Volume Stabilizer`, `Night Mode`, `Mute`, and `Volume`.
- 🎭 **Instant Profile Switching** — Jump between `Music`, `Movie`, `Communication`, `Gaming`, and `SMART`.
- ⚡ **Zero Pip Packages** — Pure Python 3 standard library + native Windows PowerShell `UIAutomationClient`. Clone and run.
- 🩹 **Self-Healing Bridge** — Keeps a warm PowerShell worker alive (~30–60ms per call), wakes Nahimic if minimized, and automatically recovers if Nahimic's internal UI RPC stalls.
- 🛡️ **Safe by Design** — `nahimic_reset` refuses to wipe your custom tuning unless `confirm: true` is explicitly passed.

---

## 💬 Just Ask Your AI

Once connected, talk to your AI naturally:

> *"Check my current Nahimic state and all 10 EQ bands."*

> *"Switch to Music mode, turn Surround Sound OFF, and tune the EQ for clean, punchy iPhone-like laptop speaker clarity."*

> *"I'm watching a movie late at night — switch to Movie profile, enable Volume Stabilizer with Night Mode ON, and boost Voices to +3 dB."*

> *"Give me heavier bass in Gaming mode (+5 dB at 64Hz and 125Hz), then minimize the Nahimic window."*

---

## 🧰 Tools Reference

| Tool | What It Does | Key Parameters |
| :--- | :--- | :--- |
| `nahimic_get_state` | Read active device, profile, effects, surround, stabilizer, night mode, Voices/Bass/Treble, mute/volume, and optionally all 10 EQ bands | `include_eq`, `minimize_after` |
| `nahimic_set_profile` | Switch active Nahimic profile | `profile` (`Music`, `Movie`, `Communication`, `Gaming`, `SMART`) |
| `nahimic_set_audio_controls` | Toggle effects, surround, stabilizer, night mode, mute, volume, and Voices/Bass/Treble (`-12`..`+12 dB`) | `effects_on`, `surround_sound`, `volume_stabilizer`, `night_mode`, `voices_db`, `bass_db`, `treble_db`, `volume`, `mute` |
| `nahimic_set_equalizer` | Enable/disable EQ, choose a preset (`Custom`, `Dialogues`, `Immersion`, `Dynamic`, etc.), or set individual bands | `eq_enabled`, `eq_preset`, `bands` (`32Hz`..`16000Hz`) |
| `nahimic_apply_tuning` | **Atomic one-shot:** switch profile + update main controls + set EQ bands in a single tool call | `profile` + any control + `bands` |
| `nahimic_reset` | Reset active `profile` or `equalizer` back to factory defaults | `target` (`profile` \| `equalizer`), `confirm: true` |
| `nahimic_get_features` | Read `Easy Surround`, `Sound Sharing`, `Sound Tracker Engine`, UI `Theme`, and app/driver versions | `minimize_after` |
| `nahimic_set_features` | Configure `Easy Surround`, `Sound Sharing`, `Sound Tracker Engine`, or UI `Theme` (`Dark`, `Light`, `System`) | `easy_surround`, `sound_sharing`, `sound_tracker_engine`, `theme` |

<details>
<summary><b>📦 Example: Atomic <code>nahimic_apply_tuning</code> payload (Music Clarity Preset)</b></summary>

```json
{
  "profile": "Music",
  "effects_on": true,
  "surround_sound": false,
  "volume_stabilizer": false,
  "voices_db": 1,
  "bass_db": 2,
  "treble_db": 3,
  "eq_enabled": true,
  "bands": {
    "32Hz": -2,
    "64Hz": 0,
    "125Hz": 4,
    "250Hz": -2,
    "500Hz": -1,
    "1kHz": 1,
    "2kHz": 2,
    "4kHz": 3,
    "8kHz": 3,
    "16kHz": 2
  },
  "minimize_after": true
}
```

</details>

---

## 🏗️ Architecture

Because Windows Store (`WindowsApps`) UWP binaries restrict direct `LoadLibrary` calls from standard desktop processes, Nahimic MCP drives the official Nahimic UI directly through **Windows UI Automation (`UIAutomationClient`)**, keeping Nahimic's audio graph and saved presets 100% in sync.

```mermaid
flowchart LR
    A["AI Client<br/>(Antigravity / Claude / Cursor)"] <-->|"MCP Stdio<br/>(JSON-RPC 2.0)"| B["server.py<br/>(Python 3 Stdlib)"]
    B <-->|"Persistent Pipe<br/>(JSON Lines)"| C["nahimic_uia.ps1<br/>(Warm PowerShell UIA Worker)"]
    C <-->|"RangeValue / Toggle /<br/>SelectionItem Patterns"| D["Nahimic UWP App<br/>(A-Volute.Nahimic)"]
    D --> E["Nahimic Audio APO<br/>(Live Speaker / Headphone DSP)"]
```

---

## 🚀 Quick Start

### Prerequisites
- **Windows 10 / 11** with **Nahimic** (`A-Volute.Nahimic`) installed
- **Python 3.10+**
- **Windows PowerShell 5.1** (`powershell.exe`, built into Windows)

### 1. Clone the repository

```powershell
git clone https://github.com/<your-username>/nahimic-mcp.git
```

### 2. Register in your MCP client

Add this to your `mcp_config.json` (e.g. `~/.gemini/config/mcp_config.json` for Antigravity, or your client's MCP config file):

```json
{
  "mcpServers": {
    "nahimic": {
      "command": "python",
      "args": [
        "C:\\path\\to\\nahimic-mcp\\server.py"
      ]
    }
  }
}
```

> **Tip:** If a GUI-launched MCP client can't find `python` on `PATH`, use the full path to your `python.exe` (find it via `where.exe python` in PowerShell).

### 3. Reload MCP Servers
Restart or reload MCP servers in your client, then ask your assistant: *"Check my Nahimic audio settings."*

---

## ⚠️ Good to Know

- **Window Activation:** If Nahimic is closed or minimized, the server automatically wakes it via `shell:AppsFolder` on your first command. Pass `"minimize_after": true` if you want it minimized right after.
- **Equalizer Popup:** Nahimic only mounts the 10-band EQ sliders while the Equalizer popup is open, so reading or writing EQ briefly opens and closes that dialog (~0.4s).
- **Device Scope:** Controls apply to whichever output device is currently active inside Nahimic (e.g. `Internal Speakers` or connected headphones).

---

## 🌐 Publishing the Project Page (GitHub Pages)

This repo includes a ready-to-publish landing page in [`docs/index.html`](docs/index.html).  
After pushing to GitHub, open **Settings → Pages → Build and deployment**:
- **Source:** `Deploy from a branch`
- **Branch:** `main` / `/docs`

---

## 📄 License

Released under the [MIT License](LICENSE).
