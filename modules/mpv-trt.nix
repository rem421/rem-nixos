# Real-time TensorRT AI Upscaling, TemporalFix & RIFE Runtime for MPV (VapourSynth + vs-mlrt)
# Czysta warstwa runtime w NixOS (UI, menu i skróty żyją w konfiguracji playera `~/.config/mpv/`):
# - Buduje plugin VapourSynth `libvstrt.so` (AmusementClub/vs-mlrt v15.16) pod TensorRT 11.5 / CUDA 13.5
# - Paczkuje w FP16 (Tensor Cores): 6 upscalerów (AnimeJaNai V3.1 SPANF3, AnimeJaNai SD, AniSD SPAN/Detail, ArtCNN R8F64),
#   3 modele TemporalFix (S1/S2/S3) oraz RIFE v4.26 (AI interpolacja klatek 2x/60fps)
# - Podpina overlay na `pkgs.mpv` (`vapoursynthSupport = true` + zmienne środowiskowe runtime)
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

  # Konwersja modeli FP32 ONNX -> FP16 w trakcie buildu Nix (TensorRT 11.5 jest strongly-typed;
  # dzięki FP16 wszystkie modele korzystają z Tensor Cores i 2x mniejszego transferu RGBH/GRAYH)
  onnxFp16Python = pkgs.python3.withPackages (ps: [
    ps.onnx
    ps.onnxconverter-common
  ]);

  toFp16Onnx =
    name: src:
    pkgs.runCommand "${name}-fp16.onnx" { nativeBuildInputs = [ onnxFp16Python ]; } ''
      python3 - "${src}" "$out" <<'PY'
      import sys
      import onnx
      from onnxconverter_common import float16

      model = onnx.load(sys.argv[1])
      model_fp16 = float16.convert_float_to_float16(model, keep_io_types=False)
      onnx.save(model_fp16, sys.argv[2])
      PY
    '';

  # RIFE v4.26: owinięcie dwuwejściowego grafu (input[B,6,H,W] + timestep[B,1,1,1])
  # w pojedyncze wejście 7-kanałowe [1,7,H,W] w FP16 pod core.trt.Model
  wrapRifeV426Fp16 =
    src:
    pkgs.runCommand "rife-v4.26-fp16.onnx" { nativeBuildInputs = [ onnxFp16Python ]; } ''
      python3 - "${src}" "$out" <<'PY'
      import sys
      import onnx
      from onnx import helper, TensorProto
      from onnxconverter_common import float16

      m = onnx.load(sys.argv[1])
      g = m.graph
      o0, o1 = g.input[0].name, g.input[1].name
      i0, i1 = "__rife_imgs6__", "__rife_ts1__"

      for n in g.node:
          for idx, name in enumerate(n.input):
              if name == o0:
                  n.input[idx] = i0
              elif name == o1:
                  n.input[idx] = i1

      new_in = helper.make_tensor_value_info("input", TensorProto.FLOAT, [1, 7, "height", "width"])
      g.initializer.extend([
          helper.make_tensor("__c_s0", TensorProto.INT64, [1], [0]),
          helper.make_tensor("__c_e6", TensorProto.INT64, [1], [6]),
          helper.make_tensor("__c_ax1", TensorProto.INT64, [1], [1]),
          helper.make_tensor("__c_ts_s", TensorProto.INT64, [3], [6, 0, 0]),
          helper.make_tensor("__c_ts_e", TensorProto.INT64, [3], [7, 1, 1]),
          helper.make_tensor("__c_ts_ax", TensorProto.INT64, [3], [1, 2, 3]),
      ])
      nodes = [
          helper.make_node("Slice", ["input", "__c_s0", "__c_e6", "__c_ax1"], [i0], name="__slice_imgs"),
          helper.make_node("Slice", ["input", "__c_ts_s", "__c_ts_e", "__c_ts_ax"], [i1], name="__slice_ts"),
      ] + list(g.node)
      del g.node[:]
      g.node.extend(nodes)
      del g.input[:]
      g.input.append(new_in)

      m_fp16 = float16.convert_float_to_float16(m, keep_io_types=False, disable_shape_infer=True)
      for n in m_fp16.graph.node:
          if n.op_type == "Cast":
              for attr in n.attribute:
                  if attr.name == "to" and attr.i == TensorProto.FLOAT:
                      attr.i = TensorProto.FLOAT16
      onnx.save(m_fp16, sys.argv[2])
      PY
    '';

  # 3. Wyselekcjonowane modele ONNX (wszystkie w FP16 pod Tensor Cores, przypięte hashami SRI w Nix Store)
  mpv-trt-models = pkgs.linkFarm "mpv-trt-models" [
    # --- 2x Upscalery ---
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
      name = "anisd-span-fp16.onnx";
      path = toFp16Onnx "anisd-span" (pkgs.fetchurl {
        url = "https://github.com/Sirosky/Upscale-Hub/releases/download/AniSD/2x_AniSD_AC_G6i2b_SPAN_190K_fp32.onnx";
        hash = "sha256-wNUq5zakGAOvc4mREzP2pw9Lj0vueVwBcTo7i9gbKE0=";
      });
    }
    {
      name = "anisd-span-detail-fp16.onnx";
      path = toFp16Onnx "anisd-span-detail" (pkgs.fetchurl {
        url = "https://github.com/Sirosky/Upscale-Hub/releases/download/AniSD/2x_AniSD_G6i1_SPAN_215K_fp32.onnx";
        hash = "sha256-7ERqz2/eSiOidiXvEQLXL0HrosL2ouhKRYSLmG8I/t8=";
      });
    }
    {
      name = "artcnn-r8f64-fp16.onnx";
      path = toFp16Onnx "artcnn-r8f64" (pkgs.fetchurl {
        url = "https://github.com/Artoriuz/ArtCNN/releases/download/v1.6.2/ArtCNN_R8F64.onnx";
        hash = "sha256-5Eb2fOHDbigdT8zzCClWZW1gXBAUUEBvvsCtNy9Eciw=";
      });
    }
    # --- TemporalFix (Anti-Shimmer, 7 klatek RGBH FP16 — oficjalne modele pifroggi/vs_temporalfix) ---
    {
      name = "temporalfix-s1.onnx";
      path = pkgs.fetchurl {
        url = "https://raw.githubusercontent.com/pifroggi/vs_temporalfix/d62057212cd245224640671d084fdf55616721c1/vs_temporalfix/models/temporalfix_s1_v1.1_op18_fp16.onnx";
        hash = "sha256-kN7tDUtnLJGOESp2AQdFWpoWidsitbRTEbI5U6s9018=";
      };
    }
    {
      name = "temporalfix-s2.onnx";
      path = pkgs.fetchurl {
        url = "https://raw.githubusercontent.com/pifroggi/vs_temporalfix/d62057212cd245224640671d084fdf55616721c1/vs_temporalfix/models/temporalfix_s2_v1_op18_fp16.onnx";
        hash = "sha256-nWx/bz1j6+W02w1xX5dgyUnX3B/oFC/OSMz+3MpipHc=";
      };
    }
    {
      name = "temporalfix-s3.onnx";
      path = pkgs.fetchurl {
        url = "https://raw.githubusercontent.com/pifroggi/vs_temporalfix/d62057212cd245224640671d084fdf55616721c1/vs_temporalfix/models/temporalfix_s3_v1_op18_fp16.onnx";
        hash = "sha256-ZxqgkMifoEjdMFFVH+NPCBKRqQJxODGv7a+hf7fdozM=";
      };
    }
    # --- RIFE v4.26 (AI Frame Interpolation, 7-kanałowe FP16) ---
    {
      name = "rife-v4.26-fp16.onnx";
      path = wrapRifeV426Fp16 (pkgs.fetchurl {
        url = "https://huggingface.co/SOR2171/RIFE-ONNX/resolve/main/rife2_26h.onnx";
        hash = "sha256-fyy76RifLkmQRusxHFc0/1STIZOHukn3bvxJCaCgTHA=";
      });
    }
  ];

  # 4. Skrypty VapourSynth (.vpy) — natywny builder TensorRT 11.5 (FP16) dla upscalerów, TemporalFix i RIFE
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
MAX_OUT_HEIGHT = int(os.environ.get("MPV_TRT_MAX_OUT_HEIGHT", "1440"))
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
        "max_height": 720,
    },
    "anisd-span": {
        "file": "anisd-span-fp16.onnx",
        "mode": "rgb",
        "dtype": "fp16",
        "scale": 2,
        "pad_mod": 4,
        "max_height": 720,
    },
    "anisd-span-detail": {
        "file": "anisd-span-detail-fp16.onnx",
        "mode": "rgb",
        "dtype": "fp16",
        "scale": 2,
        "pad_mod": 4,
        "max_height": 720,
    },
    "artcnn-r8f64": {
        "file": "artcnn-r8f64-fp16.onnx",
        "mode": "luma",
        "dtype": "fp16",
        "scale": 2,
        "pad_mod": 4,
        "max_height": 720,
    },
}

TEMPORALFIX_MODELS = {
    "s1": "temporalfix-s1.onnx",
    "s2": "temporalfix-s2.onnx",
    "s3": "temporalfix-s3.onnx",
}


def _sanitize(s: str) -> str:
    return re.sub(r"[^A-Za-z0-9._-]+", "-", s).strip("-")


def _pad_to_mod(clip: vs.VideoNode, mod: int):
    pad_r = (mod - (clip.width % mod)) % mod
    pad_b = (mod - (clip.height % mod)) % mod
    if pad_r == 0 and pad_b == 0:
        return clip, 0, 0
    return core.std.AddBorders(clip, right=pad_r, bottom=pad_b), pad_r, pad_b


def _ensure_engine(
    model_file: str,
    channels: int,
    width: int,
    height: int,
    device_id: int = 0,
    dynamic_w_minus: int = 0,
) -> str:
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
        "--inputIOFormats=chw",
        "--outputIOFormats=chw",
        "--memPoolSize=workspace:2048",
        "--builderOptimizationLevel=3",
        "--noTF32",
        "--skipInference",
        f"--device={device_id}",
        f"--timingCacheFile={timing_cache}",
        f"--saveEngine={tmp_path}",
    ]
    if dynamic_w_minus > 0 and width > dynamic_w_minus + 8:
        cmd.extend([
            f"--minShapes=input:1x{channels}x{height}x{width - dynamic_w_minus}",
            f"--optShapes=input:1x{channels}x{height}x{width}",
            f"--maxShapes=input:1x{channels}x{height}x{width}",
        ])
    else:
        cmd.append(f"--shapes=input:1x{channels}x{height}x{width}")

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
        if pad_r > 0 or pad_b > 0:
            rgb_up = core.std.Crop(rgb_up, right=pad_r * scale, bottom=pad_b * scale)
            pad_r, pad_b = 0, 0
        # Dla źródeł >1440p po 2x (np. 1080p -> 4K) zjeżdżamy od razu w zimg do natywnego 2K (1440p)
        # w YUV420P8 z ditheringiem z FP16 — 4.5x mniej transferu PCIe/RAM i zero downscale 4K->2K w MPV.
        if MAX_OUT_HEIGHT > 0 and rgb_up.height > MAX_OUT_HEIGHT:
            out_h = MAX_OUT_HEIGHT - (MAX_OUT_HEIGHT % 2)
            out_w = max(2, int(round(rgb_up.width * (out_h / rgb_up.height) / 2.0)) * 2)
            out = core.resize.Spline36(
                rgb_up,
                width=out_w,
                height=out_h,
                format=vs.YUV420P8,
                matrix_s=matrix,
                dither_type="ordered",
            )
        else:
            out = core.resize.Bicubic(rgb_up, format=vs.YUV420P10, matrix_s=matrix)

    if pad_r > 0 or pad_b > 0:
        out = core.std.Crop(out, right=pad_r * scale, bottom=pad_b * scale)
    return out


def temporalfix(clip: vs.VideoNode, strength: str) -> vs.VideoNode:
    model_file = TEMPORALFIX_MODELS[strength]
    # Bezpieczny limit rozdzielczości (na 4K przekroczyłoby budżet 24 fps)
    if clip.height > 1080 or clip.num_frames < 4:
        return clip

    padded, pad_r, pad_b = _pad_to_mod(clip, 8)
    matrix = "709" if padded.height >= 720 else "170m"
    rgb = core.resize.Bicubic(padded, format=vs.RGBH, matrix_in_s=matrix)
    rgb = core.std.Expr(rgb, expr=["x 0 max 1 min"])

    # 7 klatek czasowych [-3, -2, -1, 0, +1, +2, +3] z bezpiecznym klamrowaniem na końcach strumienia
    n = rgb.num_frames
    ext = rgb[0] * 3 + rgb + rgb[n - 1] * 3
    shifts = [ext[3 + off : 3 + off + n] if off != 0 else rgb for off in range(-3, 4)]

    # dynamic_w_minus=8 zmniejsza rozmiar silnika TensorRT zgodnie z upstream vs_temporalfix
    engine_path = _ensure_engine(model_file, 21, padded.width, padded.height, dynamic_w_minus=8)
    out_rgb = core.trt.Model(shifts, engine_path=engine_path, device_id=0, num_streams=1, use_cuda_graph=True)
    out_rgb = core.std.CopyFrameProps(out_rgb, rgb)
    out = core.resize.Bicubic(out_rgb, format=vs.YUV420P10, matrix_s=matrix)

    if pad_r > 0 or pad_b > 0:
        out = core.std.Crop(out, right=pad_r, bottom=pad_b)
    return out


def _rife_interp(img0: vs.VideoNode, img1: vs.VideoNode, t: float, engine_path: str, sc_stats: vs.VideoNode) -> vs.VideoNode:
    ts = core.std.BlankClip(img0, format=vs.GRAYH, color=t)
    gen = core.trt.Model([img0, img1, ts], engine_path=engine_path, device_id=0, num_streams=2, use_cuda_graph=True)
    # Ochrona przed artefaktami na cięciach sceny (PlaneStatsDiff > 0.25 -> zostaw oryginalną klatkę)
    def _select(n, f):
        if f.props.get("PlaneStatsDiff", 0.0) > 0.25:
            return img0
        return gen
    return core.std.FrameEval(gen, _select, prop_src=sc_stats)


def rife(clip: vs.VideoNode, mode: str, src_fps: float = 24.0) -> vs.VideoNode:
    # Bezpieczne limity (nie interpoluj już płynnego 55+ fps ani 4K)
    if clip.height > 1600 or clip.num_frames < 2 or src_fps >= 55.0:
        return clip

    # RIFE v4.26 wymaga wymiarów podzielnych przez 64 (np. 720 -> 768, 1080 -> 1088)
    padded, pad_r, pad_b = _pad_to_mod(clip, 64)
    matrix = "709" if padded.height >= 720 else "170m"
    rgb = core.resize.Bicubic(padded, format=vs.RGBH, matrix_in_s=matrix)

    n = rgb.num_frames
    rgb_next = rgb[1:] + rgb[n - 1]
    sc_y0 = core.std.ShufflePlanes(padded, 0, vs.GRAY)
    sc_y1 = sc_y0[1:] + sc_y0[n - 1]
    sc_stats = core.std.PlaneStats(sc_y0, sc_y1)

    engine_path = _ensure_engine("rife-v4.26-fp16.onnx", 7, padded.width, padded.height)

    if mode == "60fps" and src_fps < 28.0:
        # Dokładne 5/2 (23.976 -> 59.94 fps / 24 -> 60 fps): tylko 3 inferencje na 2 klatki źródłowe!
        # Klatki parzyste (A = 2k, B = 2k+1, C = 2k+2):
        #   out[5k+0] = A (t=0.0)
        #   out[5k+1] = interp(A, B, 0.4)
        #   out[5k+2] = interp(A, B, 0.8)
        #   out[5k+3] = interp(B, C, 0.2)
        #   out[5k+4] = interp(B, C, 0.6)
        even_a = rgb[::2]
        even_b = rgb_next[::2]
        even_sc = sc_stats[::2]

        odd_b = rgb[1::2]
        odd_c = rgb_next[1::2]
        odd_sc = sc_stats[1::2]
        # Wyrównaj długość dla nieparzystej liczby klatek
        if odd_b.num_frames < even_a.num_frames:
            odd_b = odd_b + rgb[n - 1]
            odd_c = odd_c + rgb[n - 1]
            odd_sc = odd_sc + sc_stats[n - 1]

        f1 = _rife_interp(even_a, even_b, 0.4, engine_path, even_sc)
        f2 = _rife_interp(even_a, even_b, 0.8, engine_path, even_sc)
        f3 = _rife_interp(odd_b, odd_c, 0.2, engine_path, odd_sc)
        f4 = _rife_interp(odd_b, odd_c, 0.6, engine_path, odd_sc)

        out_rgb = core.std.Interleave([even_a, f1, f2, f3, f4])
        if clip.fps_num > 0 and clip.fps_den > 0:
            out_rgb = core.std.AssumeFPS(out_rgb, fpsnum=clip.fps_num * 5, fpsden=clip.fps_den * 2)
    else:
        # 2x (24 -> 48 fps, 30 -> 60 fps): tylko 1 inferencja na klatkę źródłową!
        mid = _rife_interp(rgb, rgb_next, 0.5, engine_path, sc_stats)
        out_rgb = core.std.Interleave([rgb, mid])
        if clip.fps_num > 0 and clip.fps_den > 0:
            out_rgb = core.std.AssumeFPS(out_rgb, fpsnum=clip.fps_num * 2, fpsden=clip.fps_den)

    out = core.resize.Bicubic(out_rgb, format=vs.YUV420P10, matrix_s=matrix)
    if pad_r > 0 or pad_b > 0:
        out = core.std.Crop(out, right=pad_r, bottom=pad_b)
    return out
PY

    for preset in \
      animejanai-hd-perf \
      animejanai-hd-bal \
      animejanai-sd-compact \
      anisd-span \
      anisd-span-detail \
      artcnn-r8f64; do
      cat > "$out/$preset.vpy" <<EOF
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _trt_common import upscale

clip = upscale(video_in, "$preset")
clip.set_output()
EOF
    done

    for strength in s1 s2 s3; do
      cat > "$out/temporalfix-$strength.vpy" <<EOF
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _trt_common import temporalfix

clip = temporalfix(video_in, "$strength")
clip.set_output()
EOF
    done

    for rmode in 2x 60fps; do
      cat > "$out/rife-$rmode.vpy" <<EOF
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _trt_common import rife

fps_val = float(globals().get("container_fps", 24.0) or 24.0)
clip = rife(video_in, "$rmode", src_fps=fps_val)
clip.set_output()
EOF
    done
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

  # 5. Narzędzie CLI do wstępnego budowania cache silników TensorRT (zero laga przy pierwszym oglądaniu)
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
  mpv-trt-prebuild sd                        Zbuduj modele SD (640x480 i 768x576)
  mpv-trt-prebuild hd                        Zbuduj modele HD (1280x720 i 1920x1080)
  mpv-trt-prebuild <preset> <WxH>            Zbuduj konkretny preset dla rozdzielczości (np. anisd-span-detail 768x576)

Dostępne presety:
  animejanai-hd-perf      (Alt+1) AnimeJaNai HD V3.1 SPANF3 Performance
  animejanai-hd-bal       (Alt+2) AnimeJaNai HD V3.1 SPANF3 Balanced
  animejanai-sd-compact   (Alt+3) AnimeJaNai SD V1beta34 Compact
  anisd-span              (Alt+4) AniSD SPAN (Anti-Compression)
  anisd-span-detail       (Alt+5) AniSD SPAN (Clean / Detail)
  artcnn-r8f64            (Alt+6) ArtCNN R8F64 (ResNet Luma FP16)
  temporalfix-s1/s2/s3    (Alt+7) TemporalFix Anti-Shimmer (S1/S2/S3)
  rife-2x / rife-60fps    (Alt+8) RIFE v4.26 AI Interpolation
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
from _trt_common import upscale, temporalfix, rife

clip = vs.core.std.BlankClip(width=$w, height=$h, format=vs.YUV420P8, length=8, fpsnum=24, fpsden=1)
preset = "$preset"
if preset.startswith("temporalfix-"):
    out = temporalfix(clip, preset.split("-", 1)[1])
elif preset.startswith("rife-"):
    out = rife(clip, preset.split("-", 1)[1], src_fps=24.0)
else:
    out = upscale(clip, preset)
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
          for p in animejanai-sd-compact anisd-span anisd-span-detail artcnn-r8f64 temporalfix-s1 temporalfix-s2 rife-2x; do
            build_one "$p" 640x480
            build_one "$p" 768x576
          done
          ;;
        hd)
          for p in animejanai-hd-perf animejanai-hd-bal rife-2x; do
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
