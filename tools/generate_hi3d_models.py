"""
Batch Image-to-3D GLB generator using Stable-X/Hi3DGen on Hugging Face Spaces.

Usage (PowerShell):
    $env:HF_TOKEN = "hf_your_token_here"
    python tools/generate_hi3d_models.py

All generated .glb meshes are saved directly into:
    assets/models/hi3d/
where Grand Theft Godot V (Vice Coast) loads them automatically at runtime.
"""

import os
import shutil
import sys
from pathlib import Path
from gradio_client import Client, handle_file

ROOT = Path(__file__).resolve().parent.parent
CONCEPTS_DIR = ROOT / "assets" / "concepts" / "hi3d"
OUT_DIR = ROOT / "assets" / "models" / "hi3d"

ASSETS = [
    ("sedan_hi3d.jpg", "sedan_hi3d.glb"),
    ("taxi_hi3d.jpg", "taxi_hi3d.glb"),
    ("suv_hi3d.jpg", "suv_hi3d.glb"),
    ("bench_hi3d.jpg", "bench_hi3d.glb"),
    ("beach_set_hi3d.jpg", "beach_set_hi3d.glb"),
    ("interior_lounge_hi3d.jpg", "interior_lounge_hi3d.glb"),
]


def extract_path(val) -> str:
    if isinstance(val, dict):
        return val.get("path") or val.get("value") or ""
    return str(val)


def main() -> int:
    token = os.environ.get("HF_TOKEN") or os.environ.get("HUGGING_FACE_HUB_TOKEN")
    if not token:
        try:
            from huggingface_hub import get_token
            token = get_token()
        except Exception:
            token = None

    if not token:
        print(
            "ERROR: No Hugging Face token found. Stable-X/Hi3DGen runs on Hugging Face ZeroGPU "
            "and requires a free HF_TOKEN once anonymous ZeroGPU quota is exhausted.\n"
            "Get a free token at https://huggingface.co/settings/tokens and run:\n"
            '  $env:HF_TOKEN = "hf_..."\n'
            "  python tools/generate_hi3d_models.py",
            file=sys.stderr,
        )
        return 1

    OUT_DIR.mkdir(parents=True, exist_ok=True)
    client = Client("Stable-X/Hi3DGen", token=token)

    for img_name, glb_name in ASSETS:
        src_img = CONCEPTS_DIR / img_name
        dst_glb = OUT_DIR / glb_name
        if dst_glb.exists() and dst_glb.stat().st_size > 10_000:
            print(f"[SKIP] {glb_name} already exists ({dst_glb.stat().st_size} bytes)")
            continue
        if not src_img.exists():
            print(f"[WARN] Missing source image: {src_img}")
            continue

        print(f"[Hi3DGen] Preprocessing {img_name}...")
        prep = client.predict(image=handle_file(str(src_img)), api_name="/preprocess_image")
        prep_path = extract_path(prep)

        print(f"[Hi3DGen] Generating 3D mesh for {img_name}...")
        res = client.predict(
            image=handle_file(prep_path),
            seed=0,
            ss_guidance_strength=3.0,
            ss_sampling_steps=50,
            slat_guidance_strength=3.0,
            slat_sampling_steps=6,
            api_name="/generate_3d",
        )
        preview_glb = extract_path(res[2])
        export_file = client.predict(
            mesh_path=handle_file(preview_glb),
            export_format="glb",
            api_name="/update_download_button",
        )
        glb_src = extract_path(export_file) or preview_glb
        shutil.copy2(glb_src, dst_glb)
        print(f"[OK] Saved {dst_glb} ({dst_glb.stat().st_size} bytes)")

    return 0


if __name__ == "__main__":
    raise SystemExit(main())

