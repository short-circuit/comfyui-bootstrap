# comfy-bootstrap

> One command to rule them all — get ComfyUI up and running in minutes.

Tired of manually setting up ComfyUI? Clone, install dependencies, manage custom nodes, configure environments... it's a mess. This script does it all for you automatically.

## Why this exists

Setting up ComfyUI manually means:
- Creating a virtual environment ✓
- Cloning the repo ✓
- Installing PyTorch, sympy, and a dozen other packages ✓
- Setting up ComfyUI Manager ✓
- Configuring the login node ✓
- Installing custom node requirements ✓
- ...and hoping you didn't miss anything

**This script handles all of that.** Just run it and go.

## Quick Start

```bash
./start_comfy.sh
```

That's it. Seriously.

## Features

- **Zero config needed** — works out of the box
- **Virtual environment** — keeps your system Python clean
- **Auto-updates** — handles git pulls with smart conflict resolution
- **Custom nodes** — automatically installs ComfyUI Manager + Login
- **Fresh installs** — `--fresh` flag blows away and rebuilds everything
- **Fix dependencies** — `--fix-deps` reinstalls requirements for all custom nodes
- **No cache** — `--nocache` for CI/disk-space-conscious setups

## Usage

```bash
./start_comfy.sh [OPTIONS]
```

### Options

| Option | Description |
|--------|-------------|
| `--nocache` | Disable pip cache (useful for CI or limited disk space) |
| `--fresh` | Nuke existing environment and do a clean install |
| `--fix-deps` | Reinstall requirements for all custom nodes |
| `--help` | Show help message |

## Configuration

Want to customize? Copy the example config:

```bash
cp .env.example .env
```

Then edit `.env` with your preferences:

| Variable | Default | Description |
|----------|---------|-------------|
| `COMFYUI_DIR` | `$HOME/.local/share/ComfyUI` | Where ComfyUI lives |
| `PIPENV_NAME` | `comfyenv` | Name of the virtual environment |
| `PYTHON_EXE` | `python` | Python executable to use |

## First Run Experience

The first time you run it, the script will:

1. Create a Python virtual environment
2. Clone ComfyUI (if not already there)
3. Install PyTorch, sympy, and all requirements
4. Install ComfyUI Manager
5. Install ComfyUI Login custom node
6. Auto-install requirements for all custom nodes
7. Fire up the ComfyUI server

Subsequent runs are lightning fast — it skips setup and jumps straight to launching the server.

## Problems?

If the script encounters local changes in your ComfyUI install, it'll ask what to do:

- **[u]pdate** — pull and merge (may cause conflicts)
- **[r]emove** — discard local changes and pull fresh
- **[s]tash** — save your changes, pull, then you can reapply later
- **[k]skip** — continue without pulling

## Requirements

- Linux/macOS
- Python 3.x
- Git

---

**Go run it. ComfyUI is waiting.**
