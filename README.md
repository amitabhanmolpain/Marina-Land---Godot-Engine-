# Marina Land

**Marina Land** is a sunny, GTA Vice City-inspired 3D coastal open-world sandbox built in **Godot 4.8 (`Forward+`)**. Cruise down Ocean Drive in exotic supercars or everyday city traffic, walk straight inside furnished Art Deco interiors, chat with voiced locals along palm-lined pavements, and explore the Ocean Beach shoreline with real-time animated Fresnel ocean waves.

---

## Highlights & Features

- **Coastal Town & Ocean Beach (`city_world.gd`)**
  - Compact 3×3 coastal avenue grid (`CELL_SIZE = 52.0`, `ROAD_WIDTH = 14.0`) locked to bright tropical morning sunlight (`09:30 AM`) with `Forward+` SSR, SSAO, ACES tonemapping, and parallel 4-split shadows.
  - Photoscanned 1K CC0 PBR asphalt roads with dashed lane markings, intersection stop bars, zebra crosswalks, sidewalks, benches, street lamps, fire hydrants, trash bins, and swaying tropical palms.
  - Beachfront row featuring Art Deco hotels (*The Colony*, *Deacon Hotel*, *Ocean View*), pastel bungalows, Plaza Park fountain, golden rippled Ocean Beach sand, patio loungers, lifeguard tower, and a custom **animated 3D Fresnel Ocean Water** shader blended with seafoam lace textures.
- **Walk-In Enterable Building Interiors (`city_world.gd`, `player.gd`)**
  - Three fully open-door walk-in interiors with warm interior lighting, 3D photogrammetry furniture, working staff, and `[E]` interactive stations:
    - **Ocean View Hotel** — Rest at reception to restore `+100` Health & Armor.
    - **Vice Coast Cafe** — Grab an espresso (`-$25`) for a full Stamina refill.
    - **Ocean Drive Garage** — Collect your showroom tuning bonus (`+$500`).
- **Exotic & Everyday Vehicles (`vehicle.gd`)**
  - Drivable and AI-cruising traffic sharing closed coastal avenues with seated NPC drivers, clearcoat metallic paint, spinning upright 3D wheels only while moving, acceleration squat / brake dive / cornering roll suspension physics, and procedural looping V8 engine audio.
  - Fleet includes **Ferrari 458 Italia**, **Lamborghini Aventador**, **Porsche 911 GT3 RS**, **Declasse Premier** (everyday sedan), **Vapid Yellow Cab** (with illuminated `TAXI` beacon), **Gallivanter Baller** (SUV), **Bravado Rumpo** (delivery van), and **LSFD Ambulance** (with flashing roof beacons).
- **Living Citizens & Edge TTS Voice Dialogues (`pedestrian.gd`, `game_manager.gd`)**
  - 20+ pedestrians, workers (hotel concierge, coffee baristas, garage mechanic, beach performer, and street boxers), using motion-captured Mixamo animations or custom skeletal gait rigging synchronized 1:1 to ground displacement.
  - Press **`E`** near any citizen to play full Neural TTS `.mp3` voice lines with GTA-style subtitles.
- **Minimap, HUD & Coastal Street Race (`hud.gd`, `minimap.gd`, `game_manager.gd`)**
  - Real-time GTA-style minimap, speedometer, district indicator (*Ocean Drive — Marina Land*, *Ocean Beach*, *Starfish Bungalows*, *Washington Beach*), cash counter, health/armor/stamina bars, and an 8-checkpoint coastal race triggered with **`M`**.

---

## Controls

| Key / Input | Action |
| :--- | :--- |
| **`W A S D` / Arrow Keys** | Move on foot / Drive & steer vehicle |
| **`Shift`** | Sprint on foot / Boost in vehicle |
| **`Space`** | Jump on foot / Handbrake drift in vehicle |
| **`F`** | Enter or exit nearby vehicle |
| **`E`** | Talk to citizens / Interact inside walk-in buildings |
| **`M`** | Start Ocean Drive Coastal Street Race |
| **`Mouse`** | 360° GTA free-orbit camera |
| **`ESC`** | Toggle mouse cursor capture |

---

## Project Structure

```text
Marina Land/
├── project.godot                # Godot 4.8 Forward+ config (main scene: title_screen.tscn)
├── addons/
│   ├── boujie_water_shader/     # MIT water shader & foam lace textures
│   └── vaporwave_sky/           # MIT sky shader resource
├── assets/
│   ├── audio/dialogues/         # Neural Edge TTS citizen voice lines (.mp3)
│   ├── concepts/hi3d/           # Studio reference renders for optional Hi3D generation
│   ├── models/
│   │   ├── animations/          # Male & female idle/walk/run/talk/work/dance GLBs
│   │   ├── cars/                # Ferrari, Lamborghini, Porsche, Sedan, Taxi, SUV, Van, Ambulance
│   │   ├── characters/          # Rigged protagonist & citizen avatars
│   │   ├── godot_free/          # CC0 1K photogrammetry benches, street lamps, furniture, tools
│   │   └── thrixel/             # Palm trees, hotels, bungalows, lifeguard tower, custom NPCs
│   └── textures/                # PBR asphalt, concrete, sand, grass, bark, stucco, facade maps
├── scenes/                      # Godot scene files (.tscn)
├── scripts/
│   ├── game_manager.gd          # Autoload: runtime GLB/texture loaders, anim retargeting, race, audio
│   ├── title_screen.gd          # Main menu & starter vehicle selector
│   ├── main.gd                  # Spawns Marina Land world, player, traffic, workers, and HUD
│   ├── city_world.gd            # Procedural blocks, roads, enterable interiors, beach & ocean shader
│   ├── player.gd                # Character movement, 360° orbit cam, car enter/exit & [E] interactions
│   ├── vehicle.gd               # Vehicle physics, suspension, wheel rotation, AI traffic & V8 audio
│   ├── pedestrian.gd            # AI stroll/chat/work/fight behaviors & zero-slide skeletal animation
│   ├── hud.gd                   # Speedometer, subtitles, bars, notifications & district HUD
│   └── minimap.gd               # 2D coastal street grid, vehicles, beach & checkpoint radar
└── tools/
    ├── download_free_godot_assets.py  # Fetches Godot AssetLib addons, demo cars & CC0 props
    └── generate_hi3d_models.py        # Optional Stable-X/Hi3DGen batch GLB converter (HF_TOKEN)
```

---

## Getting Started

1. **Requirements:** [Godot Engine 4.8+](https://godotengine.org/) (Vulkan `Forward+` renderer recommended).
2. **Run from Godot Editor:** Open `project.godot` and press **F5** (or **F6** on `scenes/main.tscn` to jump straight into freeroam).
3. **Run from Command Line (Windows PowerShell):**
   ```powershell
   godot --path . res://scenes/title_screen.tscn
   ```
4. *(Optional)* Refresh or re-download free CC0 / Godot AssetLib assets:
   ```powershell
   python tools/download_free_godot_assets.py
   ```
5. *(Optional)* Convert the studio concept images in `assets/concepts/hi3d/` using `Stable-X/Hi3DGen`:
   ```powershell
   $env:HF_TOKEN = "hf_your_read_token"
   python tools/generate_hi3d_models.py
   ```

---

## Asset & Addon Credits

- **Boujie Water Shader** (`addons/boujie_water_shader`) — MIT License ([Chrisknyfe/boujie_water_shader](https://github.com/Chrisknyfe/boujie_water_shader))
- **Vaporwave Sky** (`addons/vaporwave_sky` / `addons/vaporwavesky`) — MIT License ([stur86/VaporwaveSky](https://github.com/stur86/VaporwaveSky))
- **1K Photogrammetry Street/Interior Props & Asphalt/Beach PBR Maps** (`assets/models/godot_free`, `assets/textures/ph_*`) — CC0 1.0 Public Domain ([Poly Haven](https://polyhaven.com/))
- **Sample Vehicles** (`car_concept_godot.glb`, `delivery_van_godot.glb`, `godot_truck_town_vehicles.glb`) — [Khronos glTF Sample Assets](https://github.com/KhronosGroup/glTF-Sample-Assets) & [Godot Demo Projects](https://github.com/godotengine/godot-demo-projects) (MIT)
- **Kenney City & Vehicle Kits** — CC0 1.0 Public Domain
- **Citizen Voice Audio** — Generated locally via `edge-tts`
