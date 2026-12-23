# SPEC — Техническая спецификация UpsideDown

## 1. Стек и целевая платформа
- **Движок:** Godot 4.3+ (`Forward Plus`).
- **Язык:** GDScript (со строгой типизацией).
- **Платформа:** Windows (PC), мышь + клавиатура.
- **Корневая папка проекта:** `d:\Work\Projects\UpsideDown`.

## 2. Математика полой сферы
- **Базовый радиус:** `SPHERE_RADIUS = 60.0` м.
- **Сетка:** геодезическая икосфера (`subdivisions = 4`, 5 120 треугольников) для равномерной плотности полигонов без артефактов на полюсах.
- **Рельеф:** `FastNoiseLite` (`TYPE_SIMPLEX_SMOOTH`, `noise_seed = 42`, `noise_frequency = 0.045`, `RELIEF_AMPLITUDE = 2.0`).
  ```
  r(dir) = sphere_radius + noise.get_noise_3dv(dir * sphere_radius) * relief_amplitude
  p(dir) = dir.normalized() * r(dir)
  ```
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
- **Трава:** `MultiMeshInstance3D` (`grass_count = 16000`), распределение по спирали Фибоначчи со случайным угловым джиттером. Каждый пучок состоит из 3 скрещённых треугольных травинок с градиентом цвета в `COLOR.r` (`0.0` у корня, `1.0` на кончике).
- **Шейдер ветра:** `shaders/grass_wind.gdshader` (`render_mode cull_disabled;`), смещение вершин по `TIME` и `NODE_POSITION_WORLD`, масштабированное на `COLOR.r`.
- **Декор:** `PropScatter` размещает деревья (`CommonTree`, `Pine`, `TwistedTree`, `DeadTree`), валуны, тропинки, кусты, папоротники, цветы, клевер и грибы из `res://assets/models/stylized_nature/*.gltf` с шейдером ветра `foliage_wind.gdshader` и точными хитбоксами (`bark_trimesh` для стволов, `convex` для камней).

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
