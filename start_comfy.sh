#!/bin/bash

SCRIPT_DIR="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"
cd "$SCRIPT_DIR"

if ! command -v comfyui &> /dev/null; then
  echo "ComfyUI command not found in PATH"
  read -p "Create symlink in ~/.local/bin/comfyui? [y/N]: " choice
  if [[ "$choice" =~ ^[Yy]$ ]]; then
    mkdir -p "$HOME/.local/bin"
    ln -sf "$SCRIPT_DIR/start_comfy.sh" "$HOME/.local/bin/comfyui"
    echo "Symlink created at ~/.local/bin/comfyui"
    echo "NOTE: Add ~/.local/bin to your PATH if not already present"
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
PIP_FLAGS=""

pip_install() {
  output=$(pip install "$@" 2>&1) || echo "Error installing packages: $*\n$output"
}

while [[ $# -gt 0 ]]; do
  case $1 in
    --help)
      echo "Usage: $0 [OPTIONS]"
      echo ""
      echo "Options:"
      echo "  --nocache    Disable pip cache when installing packages"
      echo "  --fresh      Fresh install - remove existing environment and reinstall"
      echo "  --help       Show this help message"
      exit 0
      ;;
    --nocache)
      PIP_FLAGS="--no-cache-dir"
      shift
      ;;
    --fresh)
      PIP_FLAGS="--no-cache-dir"
      if [ -d "$PIPENV_NAME" ]; then
        echo "Deleting existing environment '$PIPENV_NAME' for fresh install."
        rm -rf "$PIPENV_NAME"
      fi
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
python -m pip install pip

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
    echo "  [s] Stash - stash local changes"
    echo "  [k] Skip  - continue without pulling"
    read -p "Choose an option [u/r/s/k]: " choice
    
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
pip_install $PIP_FLAGS anthropic openai triton protobuf
pip_install $PIP_FLAGS sageattention>=2.1.1
pip_install $PIP_FLAGS yaml

# Setup custom login node
CUSTOM_LOGIN_NODE_DIR="$COMFYUI_DIR/custom_nodes/comfyui-login"
if [ ! -d "$CUSTOM_LOGIN_NODE_DIR" ]; then
  echo "Cloning custom login node into '$CUSTOM_LOGIN_NODE_DIR'."
  git clone https://github.com/liusida/ComfyUI-Login $CUSTOM_LOGIN_NODE_DIR
fi

echo "Installing custom login node requirements..."
pip_install $PIP_FLAGS -r $CUSTOM_LOGIN_NODE_DIR/requirements.txt

if [ "$ENV_CREATED" = "true" ]; then
  for folder in "$COMFYUI_DIR"/custom_nodes/*/; do
    if [ -f "$folder/requirements.txt" ]; then
      echo "Installing requirements for custom node: $(basename $folder)"
      pip_install $PIP_FLAGS -r "$folder/requirements.txt"
    fi
  done
fi

# Start the ComfyUI server
echo "Starting ComfyUI server."
python main.py --listen
