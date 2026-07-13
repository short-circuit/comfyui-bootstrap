#!/bin/bash

SCRIPT_DIR="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"
cd "$SCRIPT_DIR"

CALLED_AS_COMFYUI=false
if [ "$(basename "$0")" = "comfyui" ]; then
  CALLED_AS_COMFYUI=true
fi

if ! $CALLED_AS_COMFYUI && ! command -v comfyui &> /dev/null; then
  echo "ComfyUI command not found in PATH"
  read -p "Create symlink in ~/.local/bin/comfyui? [y/N]: " choice
  if [[ "$choice" =~ ^[Yy]$ ]]; then
    mkdir -p "$HOME/.local/bin"
    ln -sf "$SCRIPT_DIR/start_comfy.sh" "$HOME/.local/bin/comfyui"
    echo "Symlink created at ~/.local/bin/comfyui"
    
    check_path_in_file() {
      local file="$1"
      [ -f "$file" ] && grep -qF '\.local/bin' "$file"
    }
    
    add_to_bash() {
      if [ -f "$HOME/.bashrc" ] || [ ! -f "$HOME/.bashrc" ]; then
        if ! check_path_in_file "$HOME/.bashrc"; then
          echo 'export PATH="$HOME/.local/bin:$PATH"' >> "$HOME/.bashrc"
          echo "Added ~/.local/bin to PATH in ~/.bashrc"
        fi
      fi
    }
    
    add_to_zsh() {
      if [ -f "$HOME/.zshrc" ] || [ ! -f "$HOME/.zshrc" ]; then
        if ! check_path_in_file "$HOME/.zshrc"; then
          echo 'export PATH="$HOME/.local/bin:$PATH"' >> "$HOME/.zshrc"
          echo "Added ~/.local/bin to PATH in ~/.zshrc"
        fi
      fi
    }
    
    add_to_fish() {
      local fish_dir="$HOME/.config/fish"
      local fish_conf="$fish_dir/config.fish"
      mkdir -p "$fish_dir"
      if ! check_path_in_file "$fish_conf"; then
        echo 'set -gx PATH $HOME/.local/bin $PATH' >> "$fish_conf"
        echo "Added ~/.local/bin to PATH in ~/.config/fish/config.fish"
      fi
    }
    
    add_to_bash
    add_to_zsh
    add_to_fish
    
    echo "Please restart your shell or source your shell config"
    
    export PATH="$HOME/.local/bin:$PATH"
    exec comfyui "$@"
  fi
fi

if [ -f "$SCRIPT_DIR/.env" ]; then
  source "$SCRIPT_DIR/.env"
fi

if [ ! -f "$SCRIPT_DIR/.env" ] && [ -f "$SCRIPT_DIR/.env.example" ]; then
  cp "$SCRIPT_DIR/.env.example" "$SCRIPT_DIR/.env"
  echo "Created .env from .env.example"
fi

COMFYUI_DIR="${COMFYUI_DIR:-$HOME/.local/share/ComfyUI}"
PIPENV_NAME="${PIPENV_NAME:-comfyenv}"
PYTHON_EXE="${PYTHON_EXE:-python}"
ENV_CREATED="false"
FIX_DEPS="false"
PIP_FLAGS=""

pip_install() {
  local req_files=()
  local packages=()
  local to_install=()
  
  for pkg in "$@"; do
    if [[ "$pkg" == -* ]]; then
      continue
    fi
    if [[ "$pkg" == *.txt ]] || [[ "$pkg" == *requirements*.txt ]]; then
      req_files+=("$pkg")
    else
      packages+=("$pkg")
    fi
  done
  
  for req in "${req_files[@]}"; do
    output=$(python -m pip install --no-build-isolation --no-input -r "$req" 2>&1) || echo "Error installing from $req:\n$output"
  done
  
  for pkg in "${packages[@]}"; do
    local name="${pkg%%[><=]*}"
    if python -m pip show "$name" >/dev/null 2>&1; then
      echo "  $name already installed, skipping"
    else
      to_install+=("$pkg")
    fi
  done
  
  if [ ${#to_install[@]} -gt 0 ]; then
    output=$(python -m pip install --no-input "${to_install[@]}" 2>&1) || echo "Error installing packages: ${to_install[*]}\n$output"
  fi
}

while [[ $# -gt 0 ]]; do
  case $1 in
    --help)
      echo "Usage: $0 [OPTIONS]"
      echo ""
      echo "Options:"
      echo "  --nocache    Disable pip cache when installing packages"
      echo "  --fresh      Fresh install - remove existing environment and reinstall"
      echo "  --fix-deps   Reinstall all custom node requirements"
      echo "  --help       Show this help message"
      exit 0
      ;;
    --nocache)
      PIP_FLAGS="--no-cache-dir"
      shift
      ;;
    --fresh)
      PIP_FLAGS="--no-cache-dir"
      if [ -d "$COMFYUI_DIR/$PIPENV_NAME" ]; then
        echo "Deleting existing environment '$PIPENV_NAME' for fresh install."
        rm -rf "$COMFYUI_DIR/$PIPENV_NAME"
      fi
      shift
      ;;
    --fix-deps)
      FIX_DEPS="true"
      shift
      ;;
    *)
      echo "Unknown option: $1"
      exit 1
      ;;
  esac
done

# change to ComfyUI directory
mkdir -p "$COMFYUI_DIR"
cd "$COMFYUI_DIR" 
# Check if the pipenv environment already exists
if [ -d "$PIPENV_NAME" ]; then
  echo "Environment '$PIPENV_NAME' already exists."
else
  echo "Creating environment '$PIPENV_NAME'."
  $PYTHON_EXE -m venv $PIPENV_NAME
  ENV_CREATED="true"
fi

# Activate the pipenv environment
echo "Activating environment '$PIPENV_NAME'."
source "$COMFYUI_DIR/$PIPENV_NAME/bin/activate"

python -m ensurepip --default-pip --upgrade
python -m pip install --upgrade pip
# python -m pip pip-missing-reqs

# Check if ComfyUI repo exists (has .git directory)
if [ -d "$COMFYUI_DIR/.git" ]; then
  echo "ComfyUI repository found, checking for updates..."
  # Check for uncommitted changes in tracked files (ignore untracked)
  if [ -n "$(git status --porcelain | grep -v '^??')" ]; then
    echo "There are uncommitted changes in $COMFYUI_DIR:"
    git status --short
    echo ""
    echo "Options:"
    echo "  [u] Update - pull and merge (may cause conflicts)"
    echo "  [r] Remove - discard all local changes"
    echo "  [s] Stash - stash local changes (default after 10s)"
    echo "  [k] Skip  - continue without pulling"
    if ! read -t 10 -p "Choose an option [u/r/s/k]: " choice; then
      echo ""
      echo "Timeout — auto-selecting stash"
      choice="s"
    fi
    
    case $choice in
      u|U) git checkout master && git pull ;;
      r|R) git checkout . && git checkout master && git pull ;;
      s|S) git stash && git checkout master && git pull ;;
      k|K) echo "Skipping update..." ;;
      *) echo "Invalid option, skipping..." ;;
    esac
  else
    git checkout master
    git pull
  fi
else
  echo "ComfyUI repository not found. Cloning into '$COMFYUI_DIR'."
  git clone https://github.com/comfyanonymous/ComfyUI.git "$COMFYUI_DIR"
  cd "$COMFYUI_DIR"
fi

echo "Installing PyTorch (this may take a while)..."
pip_install $PIP_FLAGS sympy torch torchvision torchaudio
# pip_install torch torchvision torchaudio sympy --index-url https://download.pytorch.org/whl/nightly/cu130


echo "Installing ComfyUI requirements..."
pip_install $PIP_FLAGS -r requirements.txt

# Clone extension ComfyUI manager to extensions directory
COMFYUI_MANAGER_DIR="$COMFYUI_DIR/custom_nodes/comfyui-manager"
if [ ! -d "$COMFYUI_MANAGER_DIR" ]; then
  echo "Cloning ComfyUI manager into '$COMFYUI_MANAGER_DIR'."
  git clone https://github.com/ltdrdata/ComfyUI-Manager $COMFYUI_MANAGER_DIR
fi

echo "Installing ComfyUI manager requirements..."
pip_install $PIP_FLAGS -r $COMFYUI_MANAGER_DIR/requirements.txt

echo "Installing extra dependencies..."
pip_install $PIP_FLAGS anthropic openai triton protobuf aisuite
pip_install $PIP_FLAGS sageattention>=2.1.1
pip_install $PIP_FLAGS opencv-python accelerate diffusers soundfile piexif
pip_install $PIP_FLAGS numba beautifulsoup4 yt-dlp boto3 deepdiff
pip_install $PIP_FLAGS pyhocon ollama gguf imageio-ffmpeg fal-client
pip_install $PIP_FLAGS pyyaml cython
pip_install $PIP_FLAGS mediapipe

# Setup custom login node
CUSTOM_LOGIN_NODE_DIR="$COMFYUI_DIR/custom_nodes/comfyui-login"
if [ ! -d "$CUSTOM_LOGIN_NODE_DIR" ]; then
  echo "Cloning custom login node into '$CUSTOM_LOGIN_NODE_DIR'."
  git clone https://github.com/liusida/ComfyUI-Login $CUSTOM_LOGIN_NODE_DIR
fi

echo "Installing custom login node requirements..."
pip_install $PIP_FLAGS -r $CUSTOM_LOGIN_NODE_DIR/requirements.txt

if [ "$ENV_CREATED" = "true" ] || [ "$FIX_DEPS" = "true" ]; then
  if ! python -c "import torch" 2>/dev/null; then
    echo "torch not found, installing before custom node requirements..."
    pip_install $PIP_FLAGS sympy torch torchvision torchaudio
  fi
  for folder in "$COMFYUI_DIR"/custom_nodes/*/; do
    if [ -f "$folder/requirements.txt" ]; then
      echo "Installing requirements for custom node: $(basename $folder)"
      pip_install $PIP_FLAGS -r "$folder/requirements.txt"
    fi
  done
fi

# Pin numpy to 2.4.x to satisfy both opencv (needs >=2) and numba (needs <=2.4)
python -m pip install "numpy>=2.0,<2.5" --force-reinstall 2>/dev/null || true

# Install OmniSVG build deps and IPython
pip_install $PIP_FLAGS meson-python pycairo CairoSVG IPython 2>/dev/null || true

echo "Checking for missing requirements..."
echo "Note: Relying on ComfyUI-Manager to handle missing dependencies"

# Start the ComfyUI server
echo "Starting ComfyUI server."
export PIP_YES=true
python main.py --listen
