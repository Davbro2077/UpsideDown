# CONTEXT — UpsideDown

- **Проект:** `d:\Work\Projects\UpsideDown` (`https://github.com/Davbro2077/UpsideDown`, ветка `main`)
- **Движок:** Godot 4.8 (`Forward Plus`, Vulkan 1.4.357, `Jolt Physics`, `ENetMultiplayerPeer`, `GTX 1660 SUPER`)
- **Оптимизация веса билда и текстур:** все `11` 2K-текстур (`2048×2048`) в `assets/models/stylized_nature/` сжаты до `1024×1024` (с пере-нормализацией `*_Normal.png` и `fix_alpha_edges()` для листвы, `process/size_limit=1024`, `TEXTURES_OVER_1080=0`); в `export_presets.cfg` исключены неиспользуемые ассеты (`concepts`, `blender_source`, `aseprite_source`, `retro_urban`, `industrial/building-*`, `*.md`) и отключён `debug/export_console_wrapper=0`; удалены `6` временных `UpsideDown.exe~RF*.TMP` (`~598 MB`). **`UpsideDown.pck`: `56.76 → 30.29 MB` (−46.6%).**
- **Актуальный завершённый этап:** Уменьшен запас энергощита `100 → 50` ед. (синхронно в `player_controller.gd`, `main.gd`, `network_manager.gd`, `remote_player.gd`, стартовый текст HUD `"50"`). Исправлен кооперативный краш `0xC0000005` (`Dictionary::getptr`, `R8=0x0` в `CombatFXPool._spawn_shock_ring`): добавлен `_ensure_initialized()` + `call_deferred("add_child", pool)` и убрать ранний вызов `get_or_create()` из `WeaponShooter._ready()`, добавлен `is_read_only()` для `_rail_exclude_rids` и проверка `get_peers().is_empty()` в `main.gd`. Версия сборки: `1.0.0.0`.
- **Пользовательские правки от `01.01.2027` (приняты к сведению):**
  - `scripts/player/weapon_shooter.gd` (`WEAPON_SPECS`): Карабин `50.0`, ПП `15.0`, Дробовик `8×20.0`, `interval=0.40`, `mag_size=8`, Гранатомёт `78.0`, DMR `75.0`, Рельсотрон `250.0`.
  - `scripts/world/prop_scatter.gd`: высота деревьев увеличена — `TwistedTree` `18.0–27.0 м`, `Pine` `20.0–30.0 м`, `CommonTree` `12.5–24.5 м`, `DeadTree` `8.5–12.0 м`.
  - `export_presets.cfg`: `export_path="build/win64/UpsideDown.exe"`.
  - В `scripts/main.gd:627` лимит `_rpc_request_pvp_damage()` поднят до `clampf(damage, 0.0, 400.0)` под новый урон Рельсотрона (`250 × 1.45 = 362.5`).
- **Результаты бенчмарка Шага 54 (полный обзор всей 144м сферы, 1280×720, Vulkan GTX 1660 SUPER):**
  - `Draw Calls` День: `865.1 → 577.2` (**−33.3%**), `est_fps = 130.2 FPS`.
  - `Draw Calls` Ночь: `891.9 → 593.0` (**−33.5%**), `est_fps = 135.5 FPS`, `NIGHT_ROOM_LUMA = 0.225`.
  - Статические `StaticBody3D` мира: `~341 → 13` (**−96.2%**; отдельно `22` мишени + `46` разрушаемых ящиков/бочек).
  - Видимые `OmniLight3D` днём: `66+ → 18` (фонари `LampSpawner` полностью выключены днём).
  - Все 5 префабов сцены: `building_prefab.tscn`, `gravity_geyser_prefab.tscn`, `weapon_pickup_prefab.tscn`, `destructible_prop_prefab.tscn`, `sphere_target_prefab.tscn`.
- **Следующие запланированные шаги (не начаты, ждут одобрения пользователя):** Шаг 52 (стрельба на крюк-кошке), Шаг 53 (полировка крюка / анти-застревание), Шаг 55 (шкала энергощита `100` ед. как здоровье).

## Ключевые системы после Шага 29
1. **Сеть и персонажи:**
   - `scripts/net/network_manager.gd` (autoload `NetworkManager`): `SOLO` / `HOST` / `CLIENT`, UDP порт `7777`, до `8` игроков, 6 цветов брони, автоопределение LAN/Radmin VPN IP.
   - `scripts/net/remote_player.gd` (`RemotePlayer`, слой `16`): полная 3D-модель `scifi_hero.glb` (обе части тела видимы с тенями), активный бластер на `hand_r`, крюк-кошка, ник + HP-бар, раздельные `HeadHitbox` и капсула тела.
   - `scripts/main.gd`: `30 Hz` синхронизация, RPC трассеров/гранат/грави-ударов, хост-валидированный урон, киллфид, таблица бойцов по `Tab`, автовозрождение через `3.0 с` внутри случайного здания со щитом `2.0 с`.
2. **Мир и здания:**
   - `assets/models/buildings/` (CC0 Kenney **Space Station Kit** + **Building Kit**).
   - `scripts/world/building_spawner.gd`: `10` детерминированных проходимых аванпостов (3 архетипа, проёмы `2.8×3.15 м`, бойницы, пандусы, крыши, раздельные `BoxShape3D`-коллайдеры). `GrassScatter` очищает траву внутри зданий.
3. **Удаление зомби и ребинд рестарта:**
   - Зомби полностью удалены (`ZOMBIE_REFS=0`); `icon_zombie_skull.*` → `icon_elim_skull.*`.
   - `R` — только активное охлаждение; сброс раунда перенесён на `F5` (`assets/ui/controls/f5_white.png`) только в Соло-режиме (в PvP отключён).
4. **Баланс PvP (`100 HP + 50 Щит`):** Карабин `50 / ×1.75`, ПП `15 / ×1.55`, Дробовик `8×20 / ×1.35` (`interval 0.40`, `mag 8`), Гранатомёт `78`, DMR `75 / ×1.85`, Рельсотрон `250 / ×1.45` (ваншот даже в тело; лимит входящего RPC-урона в `main.gd` поднят до `400.0`).
5. **Готовая сборка (диск `D:`, в `.gitignore`):**
   - `d:\Work\Projects\UpsideDown\build\win64\UpsideDown.exe` + `UpsideDown.pck` + `КАК_ИГРАТЬ_ПО_СЕТИ.txt`
   - `d:\Work\Projects\UpsideDown\build\UpsideDown_Win64_Multiplayer.zip`
   - Шаблон экспорта: `D:\Work\Godot\editor_data\export_templates\4.8.stable\windows_release_x86_64.exe`

## Проверки
- Zero-zombie grep: `0` совпадений.
- `--headless` и реальный 2-процессный ENet E2E-тест: `16/16 PASS`.
- Vulkan GPU-скриншоты: лобби PvP, проходимое здание, полный `RemotePlayer` с рельсотроном, киллфид, радар со зданиями и врагами.
- Дымовой запуск `UpsideDown.exe --headless --quit-after 3`: exit `0`, без ошибок.
