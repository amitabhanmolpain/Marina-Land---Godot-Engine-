# Grand Theft Godot V — Vice Coast

A GTA-inspired 3D open-world Vice City coastal sandbox built in **Godot 4.8 (`Forward+`)**.

## Features
- **Vice Coast Coastal Town**: Sunlit ocean boulevard, pastel Art Deco beachfront hotels, tropical bungalows, plaza park fountain, golden beach, and animated 3D Fresnel Ocean Water.
- **Walk-In Interactable Buildings**: Open-door interiors for **Ocean View Hotel**, **Vice Coast Cafe**, and **Ocean Drive Garage**, furnished with 3D photogrammetry props and `[E]` interactive stations.
- **Vehicles & Traffic**: Drivable and AI-cruising supercars, everyday sedans, Miami yellow cabs, luxury SUVs, vans, and ambulance with spinning wheels, suspension lean, and looping V8 engine audio.
- **Citizens & Voice Dialogue**: Living NPCs with `[E]` interactive dialogue voiced via Microsoft Edge Neural TTS (`edge-tts`).

## Controls
- `W A S D` — Walk / Drive
- `Shift` — Sprint / Boost
- `Space` — Jump / Handbrake
- `F` — Enter / Exit Vehicle
- `E` — Talk to Citizens / Interact inside Buildings
- `M` — Start Ocean Drive Coastal Street Race
- `ESC` — Toggle Mouse Orbit Camera

## Running
1. Open `project.godot` in **Godot 4.8+** (`Forward+`), or launch from the command line:
   ```powershell
   godot --path . res://scenes/main.tscn
   ```
2. Optional Hi3D asset generator (`tools/generate_hi3d_models.py`) requires a Hugging Face read token (`$env:HF_TOKEN`).

## Third-Party Asset Credits
- **Boujie Water Shader** (`addons/boujie_water_shader`) — MIT License
- **Vaporwave Sky** (`addons/vaporwave_sky` / `addons/vaporwavesky`) — MIT License
- **Photogrammetry Props & PBR Asphalt/Beach Textures** (`assets/models/godot_free`, `assets/textures/ph_*`) — CC0 1.0 (Poly Haven)
- **Kenney City & Car Assets** — CC0 1.0
- **Khronos glTF Sample Vehicles** (`car_concept_godot.glb`, `delivery_van_godot.glb`) & **Godot 4 Demo Vehicle Meshes** — Open Sample / MIT
