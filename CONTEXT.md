# CONTEXT — UpsideDown

- **Проект:** `d:\Work\Projects\UpsideDown` (`https://github.com/Davbro2077/UpsideDown`, ветка `main`)
- **Движок:** Godot 4.8 (`Forward Plus`, Vulkan 1.4.357, `Jolt Physics`, `GTX 1660 SUPER`)
- **Актуальный завершённый этап:** **Шаг 27 — Скрытое тело от 1-го лица (только руки + тень) и длинный инерционный подкат** (выполнено и отправлено в `origin/main`)

## Что сделано в Шаге 24
1. **Шрифты и готовые UI-ассеты:**
   - `assets/ui/fonts/RussoOne-Regular.ttf` и `Exo2-Variable.ttf` (SIL OFL, полная кириллица + `OFL_*.txt`).
   - Kenney `UI Pack: Sci-Fi` (CC0) в `assets/ui/scifi/`.
   - `assets/ui/controls/q_white.png` (`56×56`, в стиле RhosGFX; удалён fallback `__badge:Q__`).
2. **Blender 5.3.1 MCP (`assets/ui/weapons/`):**
   - `blaster_icon_0..5.png` (6 бластеров 1:1 к viewmodel), `grapple_claw_icon.png`, `hollow_planet_emblem.png` (гладкий Boolean-срез сферы с солнцем и орбитальными кольцами).
3. **Aseprite 1.3.17 MCP (`image-generator` → `assets/concepts/` → `aseprite_source/` → `assets/ui/icons/`):**
   - `icon_hp_shield.png`, `icon_zombie_skull.png`, `icon_score_star.png`, `icon_overcharge_bolt.png` (`64×64` RGBA, чистая альфа, `.gdignore` в `assets/concepts/` и `aseprite_source/`).
4. **Шейдеры, тема и экраны:**
   - `shaders/ui_scifi_panel.gdshader` (`fwidth(UV)` для идеальных 45° скошенных углов на любом разрешении).
   - `scripts/ui/ui_theme_helper.gd` (`UIThemeHelper`: `Theme`, `HSlider`, 9-patch кнопки, пропорциональные иконки клавиш).
   - `scripts/ui/spherical_radar.gd` (`136×136`, sweep-луч, безель, деления, индикация пол/потолок/громилы/гейзеры/энергопаки).
   - `scripts/ui/crosshair_hud.gd` (4 изолированных угла, 3D-иконка оружия и слоты `1..6`, сегментированный HP, энергозаряд, модуль крюка `Q`, прицел по архетипам оружия, модальные экраны паузы/управления/смерти; низ-центр пуст).
   - `scripts/ui/main_menu.gd` (бренд-карточка с эмблемой полой планеты + правая панель настроек и управления).
   - `scripts/player/weapon_shooter.gd` (`RussoOne-Regular.ttf` для 3D-цифр урона).
   - `project.godot`: `[display]` `1280×720`, `canvas_items`, `expand`.

## Проверки
- `--headless --import` и `_tmp_verify_ui_headless.gd`: `16/16` ресурсов OK, `0` ошибок.
- GPU-проверка 4 скриншотов на `GTX 1660 SUPER` (`1280×720`): `OVERLAPS=0 OUT_OF_BOUNDS=0` в `main_menu.tscn` и `main.tscn`, визуально проверены прозрачность иконок, углы панелей и кириллица.
- Все временные файлы `_tmp_*` удалены.

## Что можно делать дальше
- Ожидание одобрения пользователя на следующий шаг (например, правки по балансу/геймплею, звуки UI hover, волны/босс, либо оптимизация draw calls / FPS).
