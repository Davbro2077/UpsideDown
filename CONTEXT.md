# CONTEXT.md — UpsideDown

> Состояние проекта после завершения **всех 16 этапов** (включая интеграцию 4 паков с itch.io: Post-Apocalyptic World, Vector Keyboard Controls, Godot Ultimate Toon Shader и Combat Effects Sample).

## 1. Общие сведения
- **Проект:** `UpsideDown` — шутер выживания от 1-го лица внутри полой сферы с инвертированной гравитацией.
- **Путь:** `d:\Work\Projects\UpsideDown`
- **GitHub:** https://github.com/Davbro2077/UpsideDown (`main`)
- **Движок:** Godot 4.8 (`Forward Plus`), CLI: `D:\Work\Godot\Godot_v4.8-stable_win64_console.exe`
- **Точка входа (`run/main_scene`):** `res://scenes/ui/main_menu.tscn`

## 2. Выполненные этапы (16 / 16)
- **Шаги 1–4:** Полая сфера, инвертированная гравитация, FPS viewmodel с 6 бластерами, мишени, звук и HUD.
- **Природа и рельеф:** Quaternius Stylized Nature MegaKit, многослойные холмы и тропы (`72 м`), ветровые шейдеры, орбитальное солнце, тени 4096.
- **Шаг 5:** Рост игрока `2.35 м`, присед `1.50 м`, видимое тело `PlayerBody`, тень `SHADOWS_ONLY`, sci-fi руки.
- **Шаг 6:** Прицельная стрельба (ADS) на ПКМ, 3D-коллиматоры на всех 6 бластерах, разброс и скрытие перекрестия в ADS.
- **Шаг 7:** Укрытия (Kenney Survival/Space/Blaster), разрушаемые ящики, взрывные бочки с цепной реакцией и энергопаки.
- **Шаг 8:** Сферические озёра (макс. глубина `1.18 м`), `WaterSphere` + `ghibli_water.gdshader`, всплески, звуки воды, береговой декор.
- **Шаг 9:** `SSIL`, `MSAA 2x`, `MeadowBounceLight`, лучи солнца (`SunGodRays`), облака Ghibli (`SkyClouds`), виньетка и профиль графики `F3`.
- **Шаг 10:** `GameSettings`, живое 3D главное меню (`main_menu.tscn`), настройки, кнопка **«⏸ СТОП»**, пауза (`Esc`/`P`), курсор (`Tab`), полоса здоровья, виньетка урона, экран поражения.
- **Шаг 11:** Зомби-НПС (`Kenney Graveyard Kit`: `character-zombie.glb`, `character-skeleton.glb`) с 3 архетипами, сферическим преследованием, бесконечным спавном со строгим лимитом, хэдшотами `×2` и ближним боем.
- **Шаг 12:** Оптимизация — `init_ms` `2600.7 → 2012.2 мс`, `MultiMesh` для кустов, `GodRays` `16 → 1` draw call, пулы ресурсов, Distance-LOD в 4 шейдерах, time-slicing ИИ (`10 Hz`), трава на `F3`, `DC` в HUD.
- **Шаг 13:** Точная посадка на реальные треугольники икосферы (`get_exact_surface_hit`, `compute_grounded_transform`), реестр препятствий (`is_space_free`), точные `1:1` коллизии, 3 биома-рощи без наложений и висения, постаменты стационарных мишеней и парящие дроны без палки, броня Громилы, уникальные походки/трекинг головы/hit-flinch/падение зомби и спринт/присед/хватка левой руки в `FPSViewmodel`.
- **Шаг 14:** Исправление критического зависания (`3–4 → 145 FPS` headless, `4–6 → 180 FPS` на GTX 1660 SUPER, `0` ошибок). Включён `Jolt Physics`, тени `2048`/`quality = 2`, однопроходный `sample_surface_fast()`, составные `ConvexPolygonShape3D` вместо вогнутых `ConcavePolygonShape3D`, плиты троп в `MultiMesh`, `SphereTarget` на `AnimatableBody3D`, фикс `!is_inside_tree()` / `!v.is_finite()`.
- **Шаг 15:** Возврат облаков (`ecb594d`) с тенями на земле (`SHADOW_CASTING_SETTING_ON`, переключатель `F3`), запекание `27` ассетов / `220` точных convex-коллайдеров в Blender 5.3.1 (`baked_colliders.json`), генерация и подключение карт нормалей (`rock_stylized_normal.png`, `prop_surface_normal.png` + `Bark_*_Normal.png`), 5 авторских `.glb` моделей (`scifi_fps_arms.glb`, `energy_cell.glb`, `hover_drone_pod.glb`, `target_pedestal.glb`, `brute_armor.glb`).
- **Шаг 16 (текущий):** Интеграция 4 паков с itch.io — `Post-Apocalyptic World` (10 нормализованных `.glb` через Blender, `37` ассетов в `baked_colliders.json`, 4 лагеря выживших), `Vector Keyboard Controls` (21 UI-иконка в `CrosshairHUD` и `MainMenu`, подсказки перенесены вниз экрана), `Godot Ultimate Toon Shader` (`ToonMaterialHelper` на зомби, руках/оружии и пропах), `Combat Effects Sample` (`loot_rare`, `heal`, `slash_hit` VFX). GPU GTX 1660 SUPER: **`120 FPS (8.33 мс)`**, `0` ошибок.

## 3. Управление
- `WASD` — передвижение | `Shift` — спринт | `Space` — прыжок | `C / Ctrl` — присесть
- `ЛКМ` — огонь | `ПКМ` — прицеливание (ADS) | `1–6` — смена бластера
- `Esc / P` или кнопка **«⏸ СТОП»** — пауза | `Tab` — показать/скрыть курсор без паузы
- `R` — перезапуск раунда | `F3` — графика (`Высокое GI` ↔ `Производительность`, вкл. траву и частицы)

## 4. Следующие возможные направления (см. `game_design_roadmap.md`)
- **Пакет A (P0):** Уникальные роли 6 бластеров (дробовик, гранатомёт обратной гравитации, рельсотрон, DMR), перегрев с активным сбросом, сочный фидбек хэдшотов, подкат.
- **Пакет B (P1):** Грави-гейзеры через центр сферы, крюк-кошка, 4 биома-ориентира, голографический радар на запястье и 3D-звук.
- **Пакет C (P2):** Кредитный ИИ-Директор волн (по принципам *Left 4 Dead* / *Risk of Rain 2*), цикл солнца (День / Багровое затмение) и новые типы врагов + босс.
- **Пакет D (P3):** Roguelite-капсулы улучшений, события на сфере и таблица рекордов.
