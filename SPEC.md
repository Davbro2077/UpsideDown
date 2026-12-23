# SPEC — Техническая спецификация UpsideDown

## 1. Стек и целевая платформа
- **Движок:** Godot 4.3+ (`Forward Plus`).
- **Язык:** GDScript (со строгой типизацией).
- **Платформа:** Windows (PC), мышь + клавиатура.
- **Корневая папка проекта:** `d:\Work\Projects\UpsideDown`.

## 2. Математика полой сферы
- **Базовый радиус:** `SPHERE_RADIUS = 72.0` м.
- **Сетка:** геодезическая икосфера (`subdivisions = 5`, 20 480 треугольников) со сглаженными вершинными нормалями, направленными внутрь к центру.
- **Многослойный рельеф:** три генератора `FastNoiseLite`:
  - макро-холмы (`hill_amplitude = 6.2`, `FRACTAL_FBM`, 3 октавы),
  - плавные террасы (`terrace_amplitude = 3.8`, `terrace_steps = 3.0`, `FRACTAL_RIDGED`),
  - извилистые тропинки (`domain_warp_enabled = true`, выравнивание рельефа вдоль тропы).
  ```
  elevation(dir) = clamp(hills + terraces + micro, -7.5, 9.5)  # сглажено на тропах и спавне
  r(dir) = sphere_radius - elevation(dir)
  ```
- **Цветовые атрибуты вершин:** `COLOR.r` — маска тропинок, `COLOR.g` — нормализованная высота; `sphere_ground.gdshader` красит склоны в серо-оливковые скалы, плато — в золотисто-оливковый, тропинки — в тёплую охру.
- **Ориентация граней (winding order):** для каждой грани `(v0, v1, v2)` вычисляется направление внутрь `inward = -center.normalized()`. В Godot 4 `SurfaceTool` считает лицевой сторону по правилу CW (при взгляде на лицевую сторону), при этом `normal = (v2 - v0).cross(v1 - v0)`. Если `normal.dot(inward) < 0.0`, вершины `v1` и `v2` меняются местами.
- **Коллизия:** `ConcavePolygonShape3D` через `mesh.create_trimesh_shape()` внутри `StaticBody3D`.
- **Материал земли:** `shaders/sphere_ground.gdshader` — процедурное 3D-смешивание цветов по мировой позиции (`world_pos`) без UV-швов (луговой зелёный, тёмный мох, тёплая земля).

## 3. Инвертированная гравитация (для Шага 2)
- Центр сферы: `C = Vector3.ZERO`.
- Направление «вверх» в точке `P`: `up_dir = (C - P).normalized()`.
- `CharacterBody3D.up_direction = up_dir` — штатная работа `is_on_floor()` и `move_and_slide()`.
- Гравитация действует вдоль `-up_dir` (к стенкам сферы), прыжок даёт импульс вдоль `+up_dir` (к центру).
- Выравнивание базиса игрока без gimbal lock: кватернион кратчайшего поворота `Quaternion(current_up, up_dir)` с плавной интерполяцией; yaw вращает тело вокруг локальной оси `Y`, pitch вращает `CameraPivot` вокруг локальной оси `X` (ограничение `±85°`).

## 4. Система травы и декора
- **Трава:** `MultiMeshInstance3D` (`grass_count = 44000`), распределение по спирали Фибоначчи с пропуском тропинок (`trail_mask > 0.46`). Каждый пучок состоит из 4 скрещённых травинок; дальние инстансы плавно схлопываются в `grass_wind.gdshader` по дистанции до камеры.
- **Оптимизация и декор:** `PropScatter` кэширует материалы и хитбоксы по имени модели, батчит мелкую флору (3D-траву Quaternius, папоротники, растения, цветы, клевер, грибы, камешки) через `MultiMeshInstance3D`, а крупные деревья (`CommonTree_1..5`, `Pine_1..5`, огненно-оранжевые `TwistedTree_1..5`, `DeadTree_1..2`), скальные утёсы и валуны получают точные хитбоксы (`bark_trimesh` / `convex`).
- **Мишени и комбо:** 22 мишени (`target-large`/`target-small`, 30% подвижных патрулей на `300` очков) с системой комбо `x1..x5` (`4.5 с`) и перезапуском раунда по `R`.

## 5. Структура проекта
```text
UpsideDown/
├── project.godot
├── icon.svg
├── .gitignore
├── PRD.md
├── SPEC.md
├── tasks.md
├── assets/
│   └── models/
│       ├── stylized_nature/      # Quaternius Stylized Nature MegaKit (.gltf/.bin/.png)
│       ├── weapons/
│       │   └── kenney_blaster/   # Kenney Blaster Kit (.glb)
│       └── arms/                 # PSX First Person Arms (для Шага 3)
├── scenes/
│   ├── main.tscn
│   └── world/
│       └── hollow_sphere.tscn
├── scripts/
│   ├── world/
│   │   ├── hollow_sphere.gd
│   │   ├── grass_scatter.gd
│   │   └── prop_scatter.gd
│   └── debug/
│       └── orbit_preview_camera.gd
└── shaders/
    ├── sphere_ground.gdshader
    └── grass_wind.gdshader
```

## 6. Модель игрока (Шаг 5)
- **Рост и коллизия:** `CapsuleShape3D` (`radius = 0.44`, `standing_height = 2.35 м`, `crouch_height = 1.50 м`).
- **Камера:** `standing_eye_y = 2.12 м`, `crouch_eye_y = 1.32 м` (приседание на `C`/`Ctrl` с raycast-проверкой свободного пространства сверху).
- **Тело бойца (`PlayerBody`):** видимые при взгляде вниз торс в жилете, пояс с подсумками, шарнирные бёдра/колени/наколенники и тактические ботинки + верхняя часть груди, плечи, шлем и руки в режиме `SHADOW_CASTING_SETTING_SHADOWS_ONLY` для полноценной тени на земле.
- **Руки (`FPSViewmodel`):** гранёные броненаручи, светящийся бирюзовый индикатор на левом запястье, защитная накладка костяшек, большой палец и подвижный указательный палец на спусковом крючке.
