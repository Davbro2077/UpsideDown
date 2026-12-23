# CONTEXT.md — UpsideDown

> Состояние проекта после завершения **Шага 6** (на следующую сессию).

## 1. Общие сведения
- **Проект:** `UpsideDown` — шутер от 1-го лица внутри полой сферы с инвертированной гравитацией.
- **Путь:** `d:\Work\Projects\UpsideDown`
- **GitHub:** https://github.com/Davbro2077/UpsideDown (`main`)
- **Движок:** Godot 4.8 (`Forward Plus`), CLI: `D:\Work\Godot\Godot_v4.8-stable_win64_console.exe`
- **Язык:** строго типизированный GDScript.

## 2. Выполненные этапы
- [x] **Шаг 1 (`6bc8fc8`):** Визуальная сцена — полая сфера, центральное солнце, трава `MultiMesh`, декор, первый пуш.
- [x] **Шаг 2 (`5c45542`):** Игрок от 1-го лица, инвертированная гравитация (кватернионное выравнивание), coyote time, буфер прыжка, защита от центра.
- [x] **Шаг 3 (`4ba1b34`):** Руки (`FPSViewmodel`), 6 бластеров Kenney (`1–6`), анимации дыхания/бега/sway/отдачи, стрельба лучом, трассеры, искры.
- [x] **Шаг 4 (`61c0434`):** Мишени, спавнер, процедурные SFX (`SFXManager`), счёт/комбо/HUD.
- [x] **Графика и природа (`c04917d`, `1065595`, `c1da571`, `4ef3ba9`):** Quaternius Stylized Nature MegaKit (42 `.gltf`), многослойный рельеф (`radius = 72.0 м`, `subdivisions = 5`), тропинки, `foliage_wind.gdshader`, `sphere_ground.gdshader`, `grass_wind.gdshader`, орбитальное солнце, SSAO, 4096 shadow atlas, точные хитбоксы (`bark_trimesh` / `convex`), `MultiMesh`-батчинг, комбо `x1..x5`, рестарт на `R`.
- [x] **Шаг 5 (`3c3b78a`):** Рост игрока `2.35 м` (глаза `2.12 м`), присед `1.50 м` (глаза `1.32 м`, `C`/`Ctrl` с проверкой потолка), видимое тело `PlayerBody` с тенью `SHADOWS_ONLY`, броненаручи и подвижный палец на спусковом крючке.
- [x] **Калибровка пропорций (`65682a5`):** Автоматический AABB-масштаб `Tier 0`–`Tier 6` в `PropScatter` относительно роста игрока `2.35 м`, трава `0.27–0.46 м`, мишени `1.15 / 1.65 м`.
- [x] **Шаг 6 (текущий):** Прицельная стрельба (ADS) на ПКМ (`aim`), щелчок SFX (`play_aim`), FOV `55°`/`44°`, чувствительность `×0.55`, скорость `×0.72`, блокировка спринта в ADS, 3D коллиматорные прицелы на базе `scope-small.glb` / `scope-large-a.glb` + открытая П-образная рамка/линза/точка, выравнивание `blaster-e.glb` и скрытие встроенных непрозрачных `scope` у `blaster-e`/`f`, разброс пуль (`1.4° + move + bloom` → `0.06°` в ADS), скрытие рисок перекрестия в ADS с сохранением hitmarker.

## 3. Ключевые файлы проекта
- `project.godot` — настройки Godot 4.8 (`forward_plus`, 4096 shadow atlas), ввод: `move_*`, `jump`, `sprint`, `crouch`, `shoot`, `aim`.
- `scenes/main.tscn` — основная сцена, солнце, окружение, `HollowSphere`, `Player`, `TargetSpawner`, `SFXManager`.
- `scenes/player/player.tscn` — `Player` (`CapsuleShape3D` `r=0.44, h=2.35`), `ViewmodelMount` с масштабом `0.38` в `(0, 0, 0)` камеры.
- `scripts/player/player_controller.gd` — сферическая физика, присед, спринт, ADS (`is_aiming`, `ads_blend`, `custom_ads_fov`, `aim_toggled`).
- `scripts/player/fps_viewmodel.gd` — 6 бластеров, 3D коллиматоры (`_build_holo_sight`), ADS-центрирование (`Vector3(-_optic_offset.x, -_optic_offset.y, -0.34)`), руки.
- `scripts/player/weapon_shooter.gd` — луч (`collision_mask = 1 | 2 | 8`), разброс/bloom, трассеры, искры.
- `scripts/ui/crosshair_hud.gd` — перекрестие (расхождение от разброса, скрытие в ADS, hitmarker), счёт/комбо, номер бластера, FPS, подсказка управления.
- `scripts/audio/sfx_manager.gd` — процедурный 16-битный PCM звук (выстрел, попадание, уничтожение, прыжок, шаги, приземление, `play_aim`).
- `scripts/world/hollow_sphere.gd` — геометрия полой сферы (`72 м`) и карта высот/тропинок.
- `scripts/world/prop_scatter.gd` — AABB-калибровка и расстановка Quaternius Stylized Nature.
- `scripts/world/grass_scatter.gd` — ковёр травы `MultiMeshInstance3D` (`55000` пучков).
- `scripts/main.gd` — связка сигналов (`score_changed`, `target_destroyed_sfx`, `jumped`, `stepped`, `landed`, `aim_toggled`, `fired`, `hit_target`, `blaster_changed`).
- `PRD.md`, `SPEC.md`, `tasks.md` — актуальная документация.

## 4. Загруженные ассеты
- `assets/models/stylized_nature/` — 42 `.gltf` Quaternius Stylized Nature MegaKit.
- `assets/models/weapons/kenney_blaster/`:
  - `blaster-a..f.glb`, `target-large.glb`, `target-small.glb`
  - `scope-small.glb`, `scope-large-a.glb`, `scope-large-b.glb` (используются в Шаге 6)
  - `crate-small.glb`, `crate-medium.glb`, `crate-wide.glb` (заранее скачаны и импортированы для **Шага 7**)

## 5. Следующие задачи (на следующие сессии — НЕ начаты)
- **Шаг 7 (`7.1`–`7.4`):** Шутерные пропсы — дозагрузка бочек/контейнеров при необходимости, расстановка ящиков/укрытий с точными хитбоксами, разрушаемые/взрывные объекты, энергопаки.
- **Шаг 8 (`8.1`–`8.4`):** Сферические водоёмы в низинах рельефа (`WaterSphere` с Ghibli-шейдером воды, пеной, всплесками, звуком и прибрежным декором).
- **Шаг 9 (`9.1`–`9.4`):** Продвинутая пост-обработка (`SSIL`/`SDFGI`, God Rays, облака Ghibli, виньетка, профилирование FPS).

## 6. Технические заметки
- В Godot 4.8 Shading Language нельзя писать `: float` после `uniform float x`.
- Коллизионные слои: `1` = земля, `2` = пропсы, `4` = игрок (mask `11`), `8` = мишени.
- Проверки выполнять через `D:\Work\Godot\Godot_v4.8-stable_win64_console.exe --headless --path "d:\Work\Projects\UpsideDown" --quit-after 4`.
- Godot MCP сейчас не подключён в редакторе (проверка через консольный exe).
- Косметический `WARNING: 2 ObjectDB instances were leaked at exit` появляется на выходе `--quit-after` и не связан с ошибками шейдеров/скриптов.
