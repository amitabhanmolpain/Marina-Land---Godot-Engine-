"""
Downloads official free Godot Asset Library addons, official Godot 4 Demo vehicle meshes,
Khronos glTF-Sample-Assets CarConcept.glb, and CC0 1K Photogrammetry 3D models & road/sand
PBR textures from Poly Haven, packing multi-file glTFs into self-contained Godot 4 .glb files.
"""

import io
import json
import os
import shutil
import subprocess
import tempfile
import zipfile
from concurrent.futures import ThreadPoolExecutor, as_completed
from pathlib import Path
from urllib.request import Request, urlopen

ROOT = Path(__file__).resolve().parent.parent
FREE_MODELS_DIR = ROOT / "assets" / "models" / "godot_free"
CARS_DIR = ROOT / "assets" / "models" / "cars"
TEX_DIR = ROOT / "assets" / "textures"
ADDONS_DIR = ROOT / "addons"

UA = {"User-Agent": "GodotEngine/4.8.stable.official"}

POLYHAVEN_MODELS = [
    "painted_wooden_bench",
    "street_lamp_01",
    "fire_hydrant",
    "metal_trash_can",
    "CoffeeCart_01",
    "outdoor_table_chair_set_01",
    "potted_plant_02",
    "round_wooden_table_01",
    "dining_chair_02",
    "modern_coffee_table_01",
    "modern_arm_chair_01",
    "sofa_03",
    "metal_tool_chest",
    "tool_cart",
]

POLYHAVEN_TEXTURES = [
    ("asphalt_02", "ph_asphalt"),
    ("coast_sand_01", "ph_beach_sand"),
]

GODOT_ASSETLIB_ZIPS = [
    (2070, "boujie_water_shader"),
    (3184, "vaporwave_sky"),
]


def fetch_bytes(url: str) -> bytes:
    req = Request(url, headers=UA)
    with urlopen(req, timeout=45) as resp:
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


def fetch_godot_assetlib_addon(asset_id: int, label: str) -> str:
    info = json.loads(
        fetch_bytes(f"https://godotengine.org/asset-library/api/asset/{asset_id}").decode("utf-8")
    )
    zip_bytes = fetch_bytes(info["download_url"])
    ADDONS_DIR.mkdir(parents=True, exist_ok=True)
    with zipfile.ZipFile(io.BytesIO(zip_bytes)) as zf:
        for member in zf.namelist():
            if member.endswith("/"):
                continue
            parts = member.split("/")
            if "addons" in parts:
                idx = parts.index("addons")
                rel = Path(*parts[idx + 1 :])
                dst = ADDONS_DIR / rel
            else:
                rel = Path(*parts[1:]) if len(parts) > 1 else Path(parts[0])
                dst = ADDONS_DIR / label / rel
            dst.parent.mkdir(parents=True, exist_ok=True)
            dst.write_bytes(zf.read(member))
    return f"[OK] Godot AssetLib #{asset_id} ({info.get('title')})"


def fetch_cars() -> list[str]:
    msgs = []
    CARS_DIR.mkdir(parents=True, exist_ok=True)
    npx = shutil.which("npx.cmd") or shutil.which("npx") or "npx"

    # 1. Khronos Realistic PBR CarConcept.glb (everyday modern coupe/sedan)
    car_concept = CARS_DIR / "car_concept_godot.glb"
    if not car_concept.exists():
        raw_cc = CARS_DIR / "_raw_car_concept.glb"
        download_file(
            "https://raw.githubusercontent.com/KhronosGroup/glTF-Sample-Assets/main/Models/CarConcept/glTF-Binary/CarConcept.glb",
            raw_cc,
        )
        subprocess.run(
            [npx, "--yes", "@gltf-transform/cli", "copy", str(raw_cc), str(car_concept)],
            check=True,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
        )
        raw_cc.unlink(missing_ok=True)
    msgs.append(f"[OK] car_concept_godot.glb ({car_concept.stat().st_size // 1024} KB)")

    # 2. Official Godot 4 Demo truck_town vehicles (meshes.glb: minivan, tow_truck, truck_cab)
    truck_town_glb = CARS_DIR / "godot_truck_town_vehicles.glb"
    if not truck_town_glb.exists():
        download_file(
            "https://raw.githubusercontent.com/godotengine/godot-demo-projects/master/3d/truck_town/vehicles/meshes/meshes.glb",
            truck_town_glb,
        )
    msgs.append(f"[OK] godot_truck_town_vehicles.glb ({truck_town_glb.stat().st_size // 1024} KB)")

    # 3. Khronos CesiumMilkTruck.glb (classic American step-van / delivery van with spinning wheels!)
    milk_truck = CARS_DIR / "delivery_van_godot.glb"
    if not milk_truck.exists():
        download_file(
            "https://raw.githubusercontent.com/KhronosGroup/glTF-Sample-Assets/main/Models/CesiumMilkTruck/glTF-Binary/CesiumMilkTruck.glb",
            milk_truck,
        )
    msgs.append(f"[OK] delivery_van_godot.glb ({milk_truck.stat().st_size // 1024} KB)")
    return msgs


def main() -> None:
    print("Downloading cars & Godot AssetLib addons...")
    for m in fetch_cars():
        print(m)
    for aid, lbl in GODOT_ASSETLIB_ZIPS:
        print(fetch_godot_assetlib_addon(aid, lbl))
    for slug, pref in POLYHAVEN_TEXTURES:
        print(fetch_polyhaven_texture(slug, pref))

    print("Downloading & packing 14 CC0 1K Photogrammetry 3D GLB props...")
    with ThreadPoolExecutor(max_workers=4) as pool:
        futs = {pool.submit(fetch_polyhaven_model, s): s for s in POLYHAVEN_MODELS}
        for fut in as_completed(futs):
            try:
                print(fut.result())
            except Exception as exc:
                print(f"[ERR] {futs[fut]}: {exc}")


if __name__ == "__main__":
    main()
