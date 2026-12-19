{ pkgs, ... }:

let
  vcclientScript = pkgs.writeShellScript "vcclient-runner" ''
    set -euo pipefail

    DATA_DIR="''${XDG_DATA_HOME:-$HOME/.local/share}/vcclient"
    REPO_DIR="$DATA_DIR/voice-changer"
    VENV_DIR="$DATA_DIR/.venv"
    MARKER="$VENV_DIR/.installed-deiteris-cu124-v1"
    PORT="''${VCCLIENT_PORT:-18888}"

    # Expose NVIDIA driver (libcuda.so.1) and FHS libraries
    export LD_LIBRARY_PATH="/run/opengl-driver/lib:/usr/lib:/usr/lib64:''${LD_LIBRARY_PATH:-}"
    # Allow loading legacy RVC .pth checkpoints safely on newer PyTorch versions
    export TORCH_FORCE_NO_WEIGHTS_ONLY_LOAD=1

    usage() {
      cat <<EOF
Usage: vcclient [options] [-- <extra main.py args>]

Options:
  --install-only  Clone/update repo and install Python deps, then exit
  --update        Pull latest deiteris/voice-changer (master-custom) and refresh deps
  --reinstall     Recreate the Python 3.11 virtualenv from scratch
  --no-mic        Do not create the PipeWire virtual sink/mic loopback
  --port PORT     Web UI port (default: 18888)
  -h, --help      Show this help
EOF
    }

    DO_UPDATE=0
    DO_REINSTALL=0
    INSTALL_ONLY=0
    CREATE_MIC=1
    EXTRA_ARGS=()

    while [ "$#" -gt 0 ]; do
      case "$1" in
        --install-only) INSTALL_ONLY=1; shift ;;
        --update) DO_UPDATE=1; shift ;;
        --reinstall) DO_REINSTALL=1; shift ;;
        --no-mic) CREATE_MIC=0; shift ;;
        --port) PORT="$2"; shift 2 ;;
        -h|--help) usage; exit 0 ;;
        --) shift; EXTRA_ARGS+=("$@"); break ;;
        *) EXTRA_ARGS+=("$1"); shift ;;
      esac
    done

    mkdir -p "$DATA_DIR"

    if [ ! -d "$REPO_DIR/.git" ]; then
      echo "[vcclient] Cloning deiteris/voice-changer (master-custom)..."
      git clone --depth 1 -b master-custom https://github.com/deiteris/voice-changer.git "$REPO_DIR"
    elif [ "$DO_UPDATE" -eq 1 ]; then
      echo "[vcclient] Updating repository..."
      git -C "$REPO_DIR" pull --ff-only
    fi

    if [ "$DO_REINSTALL" -eq 1 ] && [ -d "$VENV_DIR" ]; then
      echo "[vcclient] Removing existing virtualenv..."
      rm -rf "$VENV_DIR"
    fi

    if [ ! -f "$MARKER" ] || [ "$DO_UPDATE" -eq 1 ]; then
      echo "[vcclient] Setting up Python 3.11 virtualenv via uv..."
      if [ ! -d "$VENV_DIR" ]; then
        uv venv --python "${pkgs.python311}/bin/python3.11" "$VENV_DIR"
      fi

      echo "[vcclient] Installing PyTorch 2.5.1 (CUDA 12.4) + RVC CUDA 12 dependencies..."
      # Single atomic uv solve so torch==2.5.1+cu124 & numpy<2 cannot be clobbered by transitive deps
      uv pip install --python "$VENV_DIR/bin/python" \
        --extra-index-url https://download.pytorch.org/whl/cu124 \
        --index-strategy unsafe-best-match \
        "torch==2.5.1+cu124" \
        "torchaudio==2.5.1+cu124" \
        -r "$REPO_DIR/server/requirements-common.txt" \
        "numpy<2" \
        "onnxruntime-gpu==1.22.0" \
        "faiss-gpu-cu12==1.12.0" \
        "onnxscript" \
        "onnxsim" \
        "torchcrepe" \
        "torchfcpe" \
        "safetensors"

      touch "$MARKER"
      echo "[vcclient] Dependencies installed successfully."
    fi

    # Expose venv PyTorch & NVIDIA CUDA 12 / cuDNN 9 shared libraries to onnxruntime-gpu & faiss
    if [ -d "$VENV_DIR/lib/python3.11/site-packages/torch/lib" ]; then
      export LD_LIBRARY_PATH="$VENV_DIR/lib/python3.11/site-packages/torch/lib:$LD_LIBRARY_PATH"
    fi
    for libdir in "$VENV_DIR"/lib/python3.11/site-packages/nvidia/*/lib; do
      if [ -d "$libdir" ]; then
        export LD_LIBRARY_PATH="$libdir:$LD_LIBRARY_PATH"
      fi
    done

    if [ "$INSTALL_ONLY" -eq 1 ]; then
      exit 0
    fi

    LOOPBACK_PID=""
    SERVER_PID=""
    cleanup() {
      if [ -n "$SERVER_PID" ] && kill -0 "$SERVER_PID" 2>/dev/null; then
        kill -TERM "$SERVER_PID" 2>/dev/null || true
        wait "$SERVER_PID" 2>/dev/null || true
      fi
      if [ -n "$LOOPBACK_PID" ] && kill -0 "$LOOPBACK_PID" 2>/dev/null; then
        kill -TERM "$LOOPBACK_PID" 2>/dev/null || true
      fi
    }
    trap cleanup EXIT INT TERM HUP

    if [ "$CREATE_MIC" -eq 1 ] && command -v pw-loopback >/dev/null 2>&1; then
      if ! pactl list short sinks 2>/dev/null | grep -q "vcclient_sink"; then
        echo "[vcclient] Creating PipeWire virtual mic ('VCClient Virtual Mic')..."
        pw-loopback \
          --capture-props='media.class=Audio/Sink node.name=vcclient_sink node.description="VCClient Output (Virtual Sink)"' \
          --playback-props='media.class=Audio/Source node.name=vcclient_mic node.description="VCClient Virtual Mic"' \
          >/dev/null 2>&1 &
        LOOPBACK_PID=$!
        # Wait briefly so PipeWire registers the virtual nodes before PortAudio scans devices
        sleep 0.5
      fi
      export PULSE_SINK="vcclient_sink"
    fi

    # Keep models & pretrained weights outside the git repo
    mkdir -p "$DATA_DIR/model_dir" "$DATA_DIR/pretrain"
    export HOST="''${VCCLIENT_HOST:-127.0.0.1}"
    export PORT="$PORT"
    export MODEL_DIR="$DATA_DIR/model_dir"
    export CONTENT_VEC_500="$DATA_DIR/pretrain/checkpoint_best_legacy_500.pt"
    export CONTENT_VEC_500_ONNX="$DATA_DIR/pretrain/content_vec_500.onnx"
    export CREPE_FULL="$DATA_DIR/pretrain/crepe_full.pth"
    export CREPE_TINY="$DATA_DIR/pretrain/crepe_tiny.pth"
    export CREPE_ONNX_FULL="$DATA_DIR/pretrain/crepe_onnx_full.onnx"
    export CREPE_ONNX_TINY="$DATA_DIR/pretrain/crepe_onnx_tiny.onnx"
    export RMVPE="$DATA_DIR/pretrain/rmvpe.pt"
    export RMVPE_ONNX="$DATA_DIR/pretrain/rmvpe.onnx"
    export FCPE="$DATA_DIR/pretrain/fcpe.pt"
    export FCPE_ONNX="$DATA_DIR/pretrain/fcpe.onnx"

    echo "[vcclient] Starting server on http://$HOST:$PORT/"
    echo "[vcclient] PipeWire JACK bridge active: select 'VCClient Output (Virtual Sink)' as Output, and 'VCClient Virtual Mic' in Discord."

    # Run through pw-jack so PortAudio/sounddevice enumerates native PipeWire nodes directly
    pw-jack "$VENV_DIR/bin/python" "$REPO_DIR/server/main.py" "''${EXTRA_ARGS[@]}" &
    SERVER_PID=$!
    wait "$SERVER_PID"
  '';

  vcclientFhs = pkgs.buildFHSEnv {
    name = "vcclient-fhs";
    unsharePid = true;
    targetPkgs = pkgs: with pkgs; [
      git
      uv
      python311

      # Runtime shared libraries for Python 3.11 + PyTorch/ONNX CUDA 12 wheels
      stdenv.cc.cc.lib
      zlib
      openssl
      bzip2
      xz
      sqlite
      ncurses
      libffi
      readline
      glib
      libGL

      # Audio stack (PortAudio + PipeWire JACK bridge + ALSA/Pulse + FFmpeg)
      portaudio
      alsa-lib
      alsa-plugins
      libpulseaudio
      pipewire
      pipewire.jack
      pulseaudio # pactl
      libsndfile
      libsamplerate
      ffmpeg
      espeak-ng
    ];
    runScript = vcclientScript;
    meta = {
      description = "Realtime RVC AI Voice Changer (deiteris/voice-changer) FHS environment";
    };
  };

  # Wrapper ensures bwrap never fails when launched from /etc/* (e.g. /etc/nixos)
  vcclient = pkgs.writeShellScriptBin "vcclient" ''
    cd "$HOME"
    exec "${vcclientFhs}/bin/vcclient-fhs" "$@"
  '';

  vcclientDesktop = pkgs.makeDesktopItem {
    name = "vcclient";
    desktopName = "VCClient (AI Voice Changer)";
    comment = "Real-time AI voice conversion (RVC) with PipeWire virtual mic";
    exec = "kitty -e vcclient";
    icon = "audio-input-microphone";
    categories = [ "AudioVideo" "Audio" ];
    terminal = false;
  };
in
{
  # Realtime RVC AI Voice Changer (deiteris/voice-changer) with CUDA 12 + PipeWire JACK virtual mic
  environment.systemPackages = [
    vcclient
    vcclientDesktop
  ];
}
