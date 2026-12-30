# Real-time TensorRT AI Upscaling for MPV (VapourSynth + vs-mlrt + ONNX models)
# 100% deklaratywny moduł NixOS:
# - Buduje plugin VapourSynth `libvstrt.so` (AmusementClub/vs-mlrt v15.16) pod TensorRT 11.5 / CUDA 13.5
# - Paczkuje 6 wyselekcjonowanych modeli ONNX (AnimeJaNai V3.1 SPANF3, AnimeJaNai SD, AniSD SPAN/RealPLKSR, ArtCNN R8F64)
# - Podpina overlay na `pkgs.mpv` (vapoursynthSupport = true + skrypt `mpv-trt-upscaler.lua` pod Alt+1..6 / Alt+0 / Alt+t)
# - Dostarcza narzędzie CLI `mpv-trt-prebuild` do wstępnego budowania cache silników TensorRT
{
  config,
  lib,
  pkgs,
  ...
}:

let
  vsMlrtVersion = "15.16";
  vsMlrtSrc = pkgs.fetchFromGitHub {
    owner = "AmusementClub";
    repo = "vs-mlrt";
    rev = "v${vsMlrtVersion}";
    hash = "sha256-mcIPNrPsVNgtGSSzLpwm7QYEbFOcB6IH2pepS9pVGCc=";
  };

  tensorrt = pkgs.cudaPackages.tensorrt;
  cudaCudart = pkgs.cudaPackages.cuda_cudart;
  cudaNvcc = pkgs.cudaPackages.cuda_nvcc;

  tensorrtHome = pkgs.symlinkJoin {
    name = "tensorrt-home-${tensorrt.version}";
    paths = [
      tensorrt.include
      tensorrt.lib
      tensorrt.dev
    ];
  };

  cudaRoot = pkgs.symlinkJoin {
    name = "cuda-root-vstrt";
    paths = [
      cudaNvcc
      cudaCudart
    ];
  };

  # 1. Natywny plugin VapourSynth TensorRT (libvstrt.so)
  vs-mlrt-vstrt = pkgs.stdenv.mkDerivation {
    pname = "vs-mlrt-vstrt";
    version = vsMlrtVersion;
    src = vsMlrtSrc;
    sourceRoot = "${vsMlrtSrc.name}/vstrt";

    nativeBuildInputs = [
      pkgs.cmake
      pkgs.ninja
      pkgs.pkg-config
      pkgs.autoAddDriverRunpath
    ];

    buildInputs = [
      pkgs.vapoursynth
      cudaCudart
      tensorrt.include
      tensorrt.lib
      tensorrt.dev
    ];

    # Brak .git w sandboxie Nix — podmieniamy blok Git describe na stały tag wersji
    postPatch = ''
      sed -i 's/\r$//' CMakeLists.txt
      sed -i '/find_package(Git REQUIRED)/,/string(STRIP/{/string(STRIP/c\    set(VCS_TAG "v${vsMlrtVersion}")
      d}' CMakeLists.txt
    '';

    cmakeFlags = [
      "-DCMAKE_BUILD_TYPE=Release"
      "-DVAPOURSYNTH_INCLUDE_DIRECTORY=${pkgs.vapoursynth}/include/vapoursynth"
      "-DTENSORRT_HOME=${tensorrtHome}"
      "-DCUDAToolkit_ROOT=${cudaRoot}"
      "-DCMAKE_INSTALL_LIBDIR=lib/vapoursynth"
      "-DCMAKE_INSTALL_RPATH=${
        lib.makeLibraryPath [
          tensorrt.lib
          cudaCudart
          pkgs.stdenv.cc.cc.lib
        ]
      }"
    ];

    meta = with lib; {
      description = "TensorRT GPU runtime plugin for VapourSynth (vs-mlrt vstrt)";
      homepage = "https://github.com/AmusementClub/vs-mlrt";
      license = licenses.lgpl3Plus;
      platforms = [ "x86_64-linux" ];
    };
  };

  # 2. VapourSynth z wbudowanym pluginem vstrt (automatycznie ładowanym przez nixPluginDir)
  vapoursynthWithTrt = pkgs.vapoursynth.withPlugins [ vs-mlrt-vstrt ];

  # 3. Wyselekcjonowane modele ONNX (przypięte hashami SRI w Nix Store)
  mpv-trt-models = pkgs.linkFarm "mpv-trt-models" [
    {
      name = "animejanai-hd-v3.1-perf-spanf3.onnx";
      path = pkgs.fetchurl {
        url = "https://raw.githubusercontent.com/the-database/mpv-AnimeJaNai/3.13.0/BuildMpvUpscale2xAnimeJaNai/mpv-upscale-2x_animejanai/animejanai/onnx/2x_AnimeJaNai_HD_V3.1_Performance_SPANF3_b5f48_unshuffle_fp16.onnx";
        hash = "sha256-e4BNhzIPN7cmnW4neWBG+9l16V4qofZdVVf1KjYoJxY=";
      };
    }
    {
      name = "animejanai-hd-v3.1-bal-spanf3.onnx";
      path = pkgs.fetchurl {
        url = "https://raw.githubusercontent.com/the-database/mpv-AnimeJaNai/3.13.0/BuildMpvUpscale2xAnimeJaNai/mpv-upscale-2x_animejanai/animejanai/onnx/2x_AnimeJaNai_HD_V3.1_Balanced_SPANF3_b8f64_unshuffle_fp16.onnx";
        hash = "sha256-swjpPD3aPE+floKVsre40cBYOnEbylOgjVETTZ0cvVw=";
      };
    }
    {
      name = "animejanai-sd-compact.onnx";
      path = pkgs.fetchurl {
        url = "https://raw.githubusercontent.com/the-database/mpv-AnimeJaNai/3.13.0/BuildMpvUpscale2xAnimeJaNai/mpv-upscale-2x_animejanai/animejanai/onnx/2x_AnimeJaNai_SD_V1beta34_Compact_1x3xHxW_dyn-HW_strong_fp16_op21_dynamo.onnx";
        hash = "sha256-3tRlkd366yKz2q+ErXs2g4M1qj78pmrPo2F3zkqyHrU=";
      };
    }
    {
      name = "anisd-span.onnx";
      path = pkgs.fetchurl {
        url = "https://github.com/Sirosky/Upscale-Hub/releases/download/AniSD/2x_AniSD_AC_G6i2b_SPAN_190K_fp32.onnx";
        hash = "sha256-wNUq5zakGAOvc4mREzP2pw9Lj0vueVwBcTo7i9gbKE0=";
      };
    }
    {
      name = "anisd-realplksr.onnx";
      path = pkgs.fetchurl {
        url = "https://github.com/Sirosky/Upscale-Hub/releases/download/AniSD-RealPLKSR/2x_AniSD_RealPLKSR_140K_fp32_FO_dynamic.onnx";
        hash = "sha256-qh/jsmbXXSFd3XuG7YBp86QxQ4puZi10C5mCnD9bCcY=";
      };
    }
    {
      name = "artcnn-r8f64.onnx";
      path = pkgs.fetchurl {
        url = "https://github.com/Artoriuz/ArtCNN/releases/download/v1.6.2/ArtCNN_R8F64.onnx";
        hash = "sha256-5Eb2fOHDbigdT8zzCClWZW1gXBAUUEBvvsCtNy9Eciw=";
      };
    }
  ];

  # 4. Skrypty VapourSynth (.vpy) — natywny builder TensorRT 11.5 (strongly-typed FP16/FP32) + 6 presetów
  mpv-trt-vpy = pkgs.runCommand "mpv-trt-vpy" { } ''
    mkdir -p "$out"

    cat > "$out/_trt_common.py" <<'PY'
import os
import re
import subprocess
import vapoursynth as vs

core = vs.core

TRTEXEC = "${tensorrt.bin}/bin/trtexec"
MODELS_DIR = os.environ.get("MPV_TRT_MODELS_DIR", "${mpv-trt-models}")
CACHE_ROOT = os.environ.get("XDG_CACHE_HOME", os.path.expanduser("~/.cache"))
ENGINE_DIR = os.path.join(CACHE_ROOT, "mpv-trt", "engines")
os.makedirs(ENGINE_DIR, exist_ok=True)

PRESETS = {
    "animejanai-hd-perf": {
        "file": "animejanai-hd-v3.1-perf-spanf3.onnx",
        "mode": "rgb",
        "dtype": "fp16",
        "scale": 2,
        "pad_mod": 4,
        "max_height": 1440,
    },
    "animejanai-hd-bal": {
        "file": "animejanai-hd-v3.1-bal-spanf3.onnx",
        "mode": "rgb",
        "dtype": "fp16",
        "scale": 2,
        "pad_mod": 4,
        "max_height": 1440,
    },
    "animejanai-sd-compact": {
        "file": "animejanai-sd-compact.onnx",
        "mode": "rgb",
        "dtype": "fp16",
        "scale": 2,
        "pad_mod": 4,
        "max_height": 1080,
    },
    "anisd-span": {
        "file": "anisd-span.onnx",
        "mode": "rgb",
        "dtype": "fp32",
        "scale": 2,
        "pad_mod": 4,
        "max_height": 1080,
    },
    "anisd-realplksr": {
        "file": "anisd-realplksr.onnx",
        "mode": "rgb",
        "dtype": "fp32",
        "scale": 2,
        "pad_mod": 4,
        "max_height": 1080,
    },
    "artcnn-r8f64": {
        "file": "artcnn-r8f64.onnx",
        "mode": "luma",
        "dtype": "fp32",
        "scale": 2,
        "pad_mod": 4,
        "max_height": 1440,
    },
}


def _sanitize(s: str) -> str:
    return re.sub(r"[^A-Za-z0-9._-]+", "-", s).strip("-")


def _pad_to_mod(clip: vs.VideoNode, mod: int):
    pad_r = (mod - (clip.width % mod)) % mod
    pad_b = (mod - (clip.height % mod)) % mod
    if pad_r == 0 and pad_b == 0:
        return clip, 0, 0
    return core.std.AddBorders(clip, right=pad_r, bottom=pad_b), pad_r, pad_b


def _ensure_engine(model_file: str, channels: int, width: int, height: int, device_id: int = 0) -> str:
    trt_raw = core.trt.Version()["tensorrt_version"]
    trt_ver = trt_raw.decode("utf-8", "replace") if isinstance(trt_raw, bytes) else str(trt_raw)
    try:
        gpu = core.trt.DeviceProperties(device_id)["name"]
        if isinstance(gpu, bytes):
            gpu = gpu.decode("utf-8", "replace")
    except Exception:
        gpu = f"dev{device_id}"

    engine_name = f"{model_file}.{width}x{height}.trt{trt_ver}.{_sanitize(gpu)}.engine"
    engine_path = os.path.join(ENGINE_DIR, engine_name)
    if os.path.isfile(engine_path) and os.path.getsize(engine_path) >= 1024:
        return engine_path

    model_path = os.path.join(MODELS_DIR, model_file)
    tmp_path = f"{engine_path}.{os.getpid()}.tmp"
    timing_cache = os.path.join(ENGINE_DIR, f"timing.trt{trt_ver}.{_sanitize(gpu)}.cache")

    cmd = [
        TRTEXEC,
        f"--onnx={model_path}",
        f"--shapes=input:1x{channels}x{height}x{width}",
        "--inputIOFormats=chw",
        "--outputIOFormats=chw",
        "--memPoolSize=workspace:1024",
        "--builderOptimizationLevel=3",
        "--noTF32",
        "--skipInference",
        f"--device={device_id}",
        f"--timingCacheFile={timing_cache}",
        f"--saveEngine={tmp_path}",
    ]
    res = subprocess.run(cmd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
    if res.returncode != 0 or not os.path.isfile(tmp_path):
        if os.path.exists(tmp_path):
            os.remove(tmp_path)
        tail = "\n".join(res.stdout.splitlines()[-25:])
        raise RuntimeError(f"trtexec failed ({res.returncode}):\n{tail}")

    os.replace(tmp_path, engine_path)
    return engine_path


def upscale(clip: vs.VideoNode, preset_name: str) -> vs.VideoNode:
    cfg = PRESETS[preset_name]
    if clip.height > cfg["max_height"]:
        return clip

    scale = cfg["scale"]
    padded, pad_r, pad_b = _pad_to_mod(clip, cfg["pad_mod"])

    if cfg["mode"] == "luma":
        engine_path = _ensure_engine(cfg["file"], 1, padded.width, padded.height)
        y = core.std.ShufflePlanes(padded, 0, vs.GRAY)
        y_in = core.resize.Point(y, format=vs.GRAYH if cfg["dtype"] == "fp16" else vs.GRAYS)
        y_up = core.trt.Model(y_in, engine_path=engine_path, device_id=0, num_streams=2, use_cuda_graph=True)
        y_out = core.resize.Point(y_up, format=vs.GRAY10)
        u = core.std.ShufflePlanes(padded, 1, vs.GRAY)
        v = core.std.ShufflePlanes(padded, 2, vs.GRAY)
        u_up = core.resize.Spline36(u, width=y_out.width // 2, height=y_out.height // 2, format=vs.GRAY10)
        v_up = core.resize.Spline36(v, width=y_out.width // 2, height=y_out.height // 2, format=vs.GRAY10)
        out = core.std.ShufflePlanes([y_out, u_up, v_up], [0, 0, 0], vs.YUV)
    else:
        engine_path = _ensure_engine(cfg["file"], 3, padded.width, padded.height)
        matrix = "709" if padded.height >= 720 else "170m"
        rgb_fmt = vs.RGBH if cfg["dtype"] == "fp16" else vs.RGBS
        rgb_in = core.resize.Bicubic(padded, format=rgb_fmt, matrix_in_s=matrix)
        rgb_up = core.trt.Model(rgb_in, engine_path=engine_path, device_id=0, num_streams=2, use_cuda_graph=True)
        out = core.resize.Bicubic(rgb_up, format=vs.YUV420P10, matrix_s=matrix)

    if pad_r > 0 or pad_b > 0:
        out = core.std.Crop(out, right=pad_r * scale, bottom=pad_b * scale)
    return out
PY

    for preset in \
      animejanai-hd-perf \
      animejanai-hd-bal \
      animejanai-sd-compact \
      anisd-span \
      anisd-realplksr \
      artcnn-r8f64; do
      cat > "$out/$preset.vpy" <<EOF
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _trt_common import upscale

clip = upscale(video_in, "$preset")
clip.set_output()
EOF
    done
  '';

  # 5. Skrypt Lua dla MPV ładowany deklaratywnie przez wrapper NixOS
  mpv-trt-lua = pkgs.runCommand "mpv-trt-upscaler" {
    passthru.scriptName = "mpv-trt-upscaler.lua";
  } ''
    mkdir -p "$out/share/mpv/scripts"
    cat > "$out/share/mpv/scripts/mpv-trt-upscaler.lua" <<'LUA'
-- Declarative NixOS TensorRT Upscaler Controller (VapourSynth + vs-mlrt)
-- Keybindings:
--   Alt+1 : AnimeJaNai HD V3.1 SPANF3 (Perf)  [1080p -> 4K]
--   Alt+2 : AnimeJaNai HD V3.1 SPANF3 (Bal)   [720p/1080p -> 4K]
--   Alt+3 : AnimeJaNai SD V1beta34 Compact    [480p -> 960p fast]
--   Alt+4 : AniSD SPAN (Anti-Compression)     [480p -> 960p balanced]
--   Alt+5 : AniSD RealPLKSR                   [480p -> 960p max line-art]
--   Alt+6 : ArtCNN R8F64 (ResNet Luma)        [ultra-faithful 2x]
--   Alt+0 : TensorRT OFF (restores hwdec + GLSL shaders)
--   Alt+t : Interactive TensorRT menu (UOSC / OSD)

local mp = require("mp")
local utils = require("mp.utils")

local VPY_DIR = os.getenv("MPV_TRT_VPY_DIR") or "${mpv-trt-vpy}"
local CACHE_ROOT = os.getenv("XDG_CACHE_HOME") or ((os.getenv("HOME") or "") .. "/.cache")
local ENGINE_DIR = CACHE_ROOT .. "/mpv-trt/engines"
local FILTER_LABEL = "trt-upscale"

local PRESETS = {
    { id = "animejanai-hd-perf",    key = "ALT+1", title = "AnimeJaNai HD V3.1 SPANF3 (Perf)", hint = "1080p→4K fast",     onnx = "animejanai-hd-v3.1-perf-spanf3.onnx" },
    { id = "animejanai-hd-bal",     key = "ALT+2", title = "AnimeJaNai HD V3.1 SPANF3 (Bal)",  hint = "720p/1080p HQ",     onnx = "animejanai-hd-v3.1-bal-spanf3.onnx" },
    { id = "animejanai-sd-compact", key = "ALT+3", title = "AnimeJaNai SD Compact",            hint = "480p fast",         onnx = "animejanai-sd-compact.onnx" },
    { id = "anisd-span",            key = "ALT+4", title = "AniSD SPAN (Anti-Compression)",    hint = "480p balanced",     onnx = "anisd-span.onnx" },
    { id = "anisd-realplksr",       key = "ALT+5", title = "AniSD RealPLKSR (Max Detail)",     hint = "480p best lines",   onnx = "anisd-realplksr.onnx" },
    { id = "artcnn-r8f64",          key = "ALT+6", title = "ArtCNN R8F64 (ResNet Luma)",       hint = "2x ultra-faithful", onnx = "artcnn-r8f64.onnx" },
}

local active_preset = nil
local saved_hwdec = nil
local saved_shaders = nil

local function has_cached_engine(onnx_name)
    local files = utils.readdir(ENGINE_DIR, "files")
    if not files then return false end
    local w = mp.get_property_number("video-params/w")
    local h = mp.get_property_number("video-params/h")
    local shape_tag = (w and h) and string.format("%dx%d", w + ((4 - (w % 4)) % 4), h + ((4 - (h % 4)) % 4)) or nil
    for _, f in ipairs(files) do
        if f:find(onnx_name, 1, true) and f:sub(-7) == ".engine" then
            if not shape_tag or f:find(shape_tag, 1, true) then
                return true
            end
        end
    end
    return false
end

local function remove_trt_filter()
    mp.commandv("no-osd", "vf", "remove", "@" .. FILTER_LABEL)
end

local function disable_trt(silent)
    remove_trt_filter()
    if saved_hwdec ~= nil then
        mp.set_property("hwdec", saved_hwdec)
        saved_hwdec = nil
    end
    if saved_shaders ~= nil then
        mp.set_property("glsl-shaders", saved_shaders)
        saved_shaders = nil
    end
    active_preset = nil
    if not silent then
        mp.osd_message("TensorRT Upscaler: OFF (przywrócono GLSL/hwdec)", 2.5)
    end
end

local function enable_preset(preset_id)
    local chosen = nil
    for _, p in ipairs(PRESETS) do
        if p.id == preset_id then
            chosen = p
            break
        end
    end
    if not chosen then return end

    if active_preset == nil then
        saved_hwdec = mp.get_property("hwdec") or "auto"
        saved_shaders = mp.get_property("glsl-shaders") or ""
    end

    -- VapourSynth wymaga copy-back hwdec i wyłączonych shaderów GLSL (brak podwójnego upscalingu)
    mp.set_property("hwdec", "auto-copy")
    mp.set_property("glsl-shaders", "")
    remove_trt_filter()

    local cached = has_cached_engine(chosen.onnx)
    if cached then
        mp.osd_message("TensorRT: " .. chosen.title .. " (loading cached engine...)", 2.5)
    else
        mp.osd_message("TensorRT: " .. chosen.title .. "\nBudowanie silnika dla tej rozdzielczości (jednorazowo ~10-40s)...", 6)
    end

    local vpy_path = VPY_DIR .. "/" .. chosen.id .. ".vpy"
    local filter_spec = string.format("@%s:vapoursynth=file=%s:buffered-frames=4:concurrent-frames=2", FILTER_LABEL, vpy_path)
    mp.commandv("no-osd", "vf", "add", filter_spec)
    active_preset = chosen.id
end

local function open_menu()
    local items = {
        {
            title = "OFF — Wyłącz TensorRT (powrót do GLSL)",
            hint = "Alt+0",
            active = (active_preset == nil),
            value = "script-message trt-upscale-off",
        },
    }
    for _, p in ipairs(PRESETS) do
        local status = has_cached_engine(p.onnx) and " [cached]" or ""
        table.insert(items, {
            title = p.title .. status,
            hint = p.key .. " • " .. p.hint,
            active = (active_preset == p.id),
            value = "script-message trt-upscale-set " .. p.id,
        })
    end

    local menu = {
        type = "trt-upscaler-menu",
        title = "TensorRT AI Upscaler (VapourSynth + vs-mlrt)",
        items = items,
    }
    local json = utils.format_json(menu)
    mp.commandv("script-message-to", "uosc", "open-menu", json)
end

mp.register_script_message("trt-upscale-set", enable_preset)
mp.register_script_message("trt-upscale-off", function() disable_trt(false) end)
mp.register_script_message("trt-upscale-menu", open_menu)

for _, p in ipairs(PRESETS) do
    mp.add_key_binding(p.key, "trt-preset-" .. p.id, function() enable_preset(p.id) end)
end
mp.add_key_binding("ALT+0", "trt-preset-off", function() disable_trt(false) end)
mp.add_key_binding("ALT+t", "trt-menu", open_menu)
LUA
  '';

  # Wspólne zmienne środowiskowe runtime (VapourSynth + TensorRT + CUDA driver)
  trtLibPath =
    "/run/opengl-driver/lib:"
    + lib.makeLibraryPath [
      vapoursynthWithTrt
      tensorrt.lib
      cudaCudart
      pkgs.stdenv.cc.cc.lib
    ];

  # 6. Narzędzie CLI do wstępnego budowania cache silników TensorRT (zero laga przy pierwszym oglądaniu)
  mpv-trt-prebuild = pkgs.writeShellApplication {
    name = "mpv-trt-prebuild";
    runtimeInputs = [
      vapoursynthWithTrt
      tensorrt.bin
      pkgs.coreutils
    ];
    text = ''
      export PYTHONPATH="${vapoursynthWithTrt}/${pkgs.vapoursynth.python3.sitePackages}:''${PYTHONPATH:-}"
      export LD_LIBRARY_PATH="${trtLibPath}:''${LD_LIBRARY_PATH:-}"
      export MPV_TRT_MODELS_DIR="${mpv-trt-models}"
      export MPV_TRT_VPY_DIR="${mpv-trt-vpy}"

      CACHE_DIR="''${XDG_CACHE_HOME:-$HOME/.cache}/mpv-trt/engines"
      mkdir -p "$CACHE_DIR"

      usage() {
        cat <<'EOF'
Użycie:
  mpv-trt-prebuild --list                    Lista presetów i zbudowanych silników w cache
  mpv-trt-prebuild sd                        Zbuduj modele SD (640x480 i 720x480)
  mpv-trt-prebuild hd                        Zbuduj modele HD (1280x720 i 1920x1080)
  mpv-trt-prebuild <preset> <WxH>            Zbuduj konkretny preset dla rozdzielczości (np. anisd-realplksr 640x480)

Dostępne presety:
  animejanai-hd-perf      (Alt+1) AnimeJaNai HD V3.1 SPANF3 Performance
  animejanai-hd-bal       (Alt+2) AnimeJaNai HD V3.1 SPANF3 Balanced
  animejanai-sd-compact   (Alt+3) AnimeJaNai SD V1beta34 Compact
  anisd-span              (Alt+4) AniSD SPAN (Anti-Compression)
  anisd-realplksr         (Alt+5) AniSD RealPLKSR (Max Detail)
  artcnn-r8f64            (Alt+6) ArtCNN R8F64 (ResNet Luma)
EOF
      }

      build_one() {
        local preset="$1"
        local res="$2"
        local w="''${res%x*}"
        local h="''${res#*x}"
        echo "==> Budowanie TensorRT engine: $preset @ ''${w}x''${h} ..."
        local tmp_vpy
        tmp_vpy="$(mktemp --suffix=.vpy)"
        trap 'rm -f "$tmp_vpy"' RETURN
        cat > "$tmp_vpy" <<VPY
import sys
import vapoursynth as vs
sys.path.insert(0, "${mpv-trt-vpy}")
from _trt_common import upscale

clip = vs.core.std.BlankClip(width=$w, height=$h, format=vs.YUV420P8, length=1)
out = upscale(clip, "$preset")
out.set_output()
VPY
        vspipe "$tmp_vpy" /dev/null
        echo "    [OK] Zapisano w $CACHE_DIR"
      }

      if [ "$#" -eq 0 ]; then
        usage
        exit 0
      fi

      case "$1" in
        -h|--help)
          usage
          ;;
        --list)
          echo "Cache silników: $CACHE_DIR"
          ls -lh "$CACHE_DIR" 2>/dev/null || echo "(pusto)"
          ;;
        sd)
          for p in animejanai-sd-compact anisd-span anisd-realplksr artcnn-r8f64; do
            build_one "$p" 640x480
            build_one "$p" 720x480
          done
          ;;
        hd)
          for p in animejanai-hd-perf animejanai-hd-bal artcnn-r8f64; do
            build_one "$p" 1280x720
            build_one "$p" 1920x1080
          done
          ;;
        *)
          if [ "$#" -lt 2 ]; then
            usage
            exit 1
          fi
          build_one "$1" "$2"
          ;;
      esac
    '';
  };
in
{
  # Overlay na pkgs.mpv — automatycznie przejmują go Ryoku, Seanime, CLI i launchery bez kolizji
  nixpkgs.overlays = [
    (final: prev: {
      mpv = prev.mpv.override {
        mpv-unwrapped = prev.mpv-unwrapped.override {
          vapoursynthSupport = true;
          vapoursynth = vapoursynthWithTrt;
        };
        scripts = [ mpv-trt-lua ];
        extraMakeWrapperArgs = [
          "--prefix"
          "PATH"
          ":"
          "${tensorrt.bin}/bin"
          "--prefix"
          "LD_LIBRARY_PATH"
          ":"
          trtLibPath
          "--set"
          "MPV_TRT_MODELS_DIR"
          "${mpv-trt-models}"
          "--set"
          "MPV_TRT_VPY_DIR"
          "${mpv-trt-vpy}"
        ];
      };
    })
  ];

  environment.systemPackages = [
    vapoursynthWithTrt
    mpv-trt-prebuild
  ];
}
