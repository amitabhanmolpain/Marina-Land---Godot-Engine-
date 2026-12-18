"""
Downloads 2K pure-sky coastal HDRI, 1K photoscanned PBR surface maps (sidewalk, plaster,
grass, interior tiles), and 14 additional CC0 1K photogrammetry 3D GLB assets (trees,
shrubs, planters, urban facade, coastal cliffs/rocks, bronze marine sculpture, interior details)
from Poly Haven for Marina Land.
"""

import json
import shutil
import subprocess
import tempfile
from concurrent.futures import ThreadPoolExecutor, as_completed
from pathlib import Path
from urllib.request import Request, urlopen

ROOT = Path(__file__).resolve().parent.parent
FREE_MODELS_DIR = ROOT / "assets" / "models" / "godot_free"
TEX_DIR = ROOT / "assets" / "textures"
UA = {"User-Agent": "GodotEngine/4.8.stable.official"}

HDRI_URL = "https://dl.polyhaven.org/file/ph-assets/HDRIs/hdr/2k/kloofendal_48d_partly_cloudy_puresky_2k.hdr"

NEW_MODELS = [
    "modular_urban_apartments_facade",
    "jacaranda_tree",
    "island_tree_01",
    "searsia_lucida",
    "planter_box_01",
    "fern_02",
    "bronze_whale_statue",
    "coast_rocks_01",
    "coastal_cliff_01",
    "CashRegister_01",
    "Chandelier_01",
    "Television_01",
    "classic_laptop",
    "lifebuoy",
]

NEW_TEXTURES = [
    ("concrete_pavement_02", "ph_sidewalk"),
    ("painted_plaster_wall", "ph_plaster"),
    ("leafy_grass", "ph_grass"),
    ("checkered_pavement_tiles", "ph_interior_tile"),
]


def fetch_bytes(url: str) -> bytes:
    req = Request(url, headers=UA)
    with urlopen(req, timeout=60) as resp:
        return resp.read()


def download_file(url: str, dst: Path) -> None:
    dst.parent.mkdir(parents=True, exist_ok=True)
    dst.write_bytes(fetch_bytes(url))


def fetch_polyhaven_model(slug: str) -> str:
    out_glb = FREE_MODELS_DIR / f"{slug}.glb"
    if out_glb.exists() and out_glb.stat().st_size > 10_000:
        return f"[SKIP] {slug}.glb"

    meta = json.loads(fetch_bytes(f"https://api.polyhaven.com/files/{slug}").decode("utf-8"))
    gltf_entry = meta.get("gltf", {}).get("1k", {}).get("gltf", {})
    if not gltf_entry or "url" not in gltf_entry:
        return f"[WARN] No 1k gltf for {slug}"

    with tempfile.TemporaryDirectory() as tmp:
        tmpdir = Path(tmp)
        gltf_path = tmpdir / f"{slug}.gltf"
        download_file(gltf_entry["url"], gltf_path)
        for rel_path, info in gltf_entry.get("include", {}).items():
            download_file(info["url"], tmpdir / rel_path)

        npx = shutil.which("npx.cmd") or shutil.which("npx") or "npx"
        FREE_MODELS_DIR.mkdir(parents=True, exist_ok=True)
        subprocess.run(
            [npx, "--yes", "@gltf-transform/cli", "copy", str(gltf_path), str(out_glb)],
            check=True,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
        )
    return f"[OK] {slug}.glb ({out_glb.stat().st_size // 1024} KB)"


def fetch_polyhaven_texture(slug: str, prefix: str) -> str:
    meta = json.loads(fetch_bytes(f"https://api.polyhaven.com/files/{slug}").decode("utf-8"))
    saved = []
    for map_key, suffix in [("Diffuse", "diff"), ("nor_gl", "nor"), ("Rough", "rough")]:
        entry = meta.get(map_key, {}).get("1k", {}).get("jpg", {})
        if entry and "url" in entry:
            dst = TEX_DIR / f"{prefix}_{suffix}.jpg"
            if not dst.exists():
                download_file(entry["url"], dst)
            saved.append(dst.name)
    return f"[OK] Texture {slug} -> {saved}"


def main() -> None:
    hdri_dst = TEX_DIR / "puresky_2k.hdr"
    if not hdri_dst.exists():
        print("Downloading 2K Pure-Sky HDRI...")
        download_file(HDRI_URL, hdri_dst)
    print(f"[OK] puresky_2k.hdr ({hdri_dst.stat().st_size // 1024} KB)")

    for slug, pref in NEW_TEXTURES:
        print(fetch_polyhaven_texture(slug, pref))

    print("Downloading 14 CC0 Photogrammetry 3D models...")
    with ThreadPoolExecutor(max_workers=5) as pool:
        futs = {pool.submit(fetch_polyhaven_model, s): s for s in NEW_MODELS}
        for fut in as_completed(futs):
            try:
                print(fut.result())
            except Exception as exc:
                print(f"[ERR] {futs[fut]}: {exc}")


if __name__ == "__main__":
    main()
