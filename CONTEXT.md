# CONTEXT — UpsideDown

- **Проект:** `d:\Work\Projects\UpsideDown` (`https://github.com/Davbro2077/UpsideDown`, ветка `main`)
- **Движок:** Godot 4.8 (`Forward Plus`, Vulkan 1.4.357, `Jolt Physics`, `ENetMultiplayerPeer`, `GTX 1660 SUPER`)
- **Актуальный завершённый этап:** **Шаг 41 — настраиваемая вкладка «Картинка» в `SettingsPanel` (ползунки: Яркость/гамма `65–140%`, Контрастность `70–135%`, Насыщенность `55–135%`, Яркость подсветки игроков `25–160%`, Толщина обводки игроков `40–180%`, кнопка сброса на `100%`, сохранение в `user://settings.cfg`, живое обновление в меню и в матче; `STEP41_SUMMARY failures=0`)**. Шаги **32** (`3c183f1`, в GitHub), **33–41** (локально, **НЕ закоммичены и НЕ запушены**) готовы и упакованы в `build/win64/UpsideDown.exe` и `build/UpsideDown_Win64_Multiplayer.zip`.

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
4. **Баланс PvP (`100 HP`):** Карабин `19 / ×1.75`, ПП `11.5 / ×1.55`, Дробовик `8×11.5 / ×1.35`, Гранатомёт `78`, DMR `36 / ×1.85`, Рельсотрон `86 / ×1.45` (ваншот только в голову при полном заряде).
5. **Готовая сборка (диск `D:`, в `.gitignore`):**
   - `d:\Work\Projects\UpsideDown\build\win64\UpsideDown.exe` + `UpsideDown.pck` + `КАК_ИГРАТЬ_ПО_СЕТИ.txt`
   - `d:\Work\Projects\UpsideDown\build\UpsideDown_Win64_Multiplayer.zip`
   - Шаблон экспорта: `D:\Work\Godot\editor_data\export_templates\4.8.stable\windows_release_x86_64.exe`

## Проверки
- Zero-zombie grep: `0` совпадений.
- `--headless` и реальный 2-процессный ENet E2E-тест: `16/16 PASS`.
- Vulkan GPU-скриншоты: лобби PvP, проходимое здание, полный `RemotePlayer` с рельсотроном, киллфид, радар со зданиями и врагами.
- Дымовой запуск `UpsideDown.exe --headless --quit-after 3`: exit `0`, без ошибок.
