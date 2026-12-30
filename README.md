# CS:GO Legacy HvH Sandbox — Godot 4.7.2 (v10.0 Real CS:GO Skeletal Animations + Viewmodels + Audio + Panorama)

Полноценный 64-tick CS:GO Legacy HvH клиент и песочница на движке **Godot 4.7.2 (Vulkan Forward+)** с реальными скелетными анимациями и 3D-моделями оружия и бойцов **CS:GO**, реальными звуками и иконками **Valve CS:GO Panorama UI**, перетаскиваемым чит-меню **GameSense (`skeet.cc`)**, аутентичной баллистикой спрея/спреда CS:GO, 10 уникальными чит-профилями ботов, честной экономикой CS:GO (`$` и покупка оружия на `B`), живым 3D **Skin Changer**, режимами матчей **1v1 Duel**, **2v2 Wingman**, **5v5 Competitive**, **Deathmatch FFA**, **Sandbox** и **Test Range**, **18-уровневой системой ELO**, **4K-текстурами `de_dust2`** и **AMD FSR 2.2**.

## Запуск через Makefile

```bash
make run      # Скачает Godot 4.7.2 (если ещё не установлен), импортирует проект и запустит MainMenu на Vulkan Forward+
make editor   # Откроет проект в редакторе Godot 4.7.2
make test     # Прогонит headless-тесты физики, CS:GO спрея/спреда, реальных скелетных анимаций и 3D-моделей CS:GO, уникальных конфигов ботов, экономики, AutoWall, GameSense UI, ELO и сцен
make setup    # Только загрузка Godot 4.7.2 и импорт ресурсов
```

> Примечание: используется стандартная сборка `Godot_v4.7.2-stable_linux.x86_64` (GDScript), `.NET SDK` не требуется. Для запуска своим бинарником передай `make run GODOT=/путь/к/godot`.

## Что нового в v10.0

- **7 реальных анимированных CS:GO Viewmodel-моделей (`v_ak47/awp/ssg08/scar20/deagle/r8/knife.glb`) с оригинальными перчатками и скелетом (`Skeleton3D` + `AnimationPlayer`)**: полноценные анимации `idle`, `draw`, `fire`, `alt_fire` (веерный выстрел R8 и сильный удар Karambit), `prepare` (плавный взвод курка R8), `reload` (синхронизированная со звуком перезарядка) и `inspect` (включая вращение Karambit на 720°). Дульные вспышки и выброс 3D-гильз привязаны через `BoneAttachment3D`, а **3D Skin Changer** красит только `WeaponMesh`, сохраняя оригинальные перчатки CS:GO (`GloveMesh`).
- **Реальные скелетные анимации бойцов CS:GO (`ctm_sas.glb` 98 костей, `tm_phoenix.glb` 86 костей)**: 10 перенесённых анимаций (`idle`, `walk`, `run`, `crouch_idle`, `crouch_walk`, `jump`, `pistol_idle`, `pistol_run`, `knife_run`, `death`), крепление всех 7 мировых моделей оружия к кости `weapon_hand_R` через `BoneAttachment3D`, процедурный оверлей наклона позвоночника и головы для **Anti-Aim Down/Up**, экспорт живых мировых координат 15 костей в **2D Skeleton ESP**, 2-проходной **Chams XQZ** и **Desync/FakeLag Ghost**.
- **77 реальных звуков CS:GO (`.wav`) + 33 иконки Valve Panorama (`.svg`/`.png`) (`v8.5`)**: выстрелы, доставание, перезарядка, зум, dink по шлему, броня, шаги, радио раунда, все 18 званий CS:GO и иконки оружия/брони.
- **Умный AI без зависаний и 10 уникальных чит-профилей ботов (`v8.0`)**: `SKEET`, `NL`, `FT`, `PRIM`, `OT`, `AW`, `EV0`, `NIX`, `PLG`, `RIFK` + аутентичный 2D-спрей/спред CS:GO, RCS, Follow-Recoil Crosshair, 3D гильзы, искры шлема, баннеры киллстриков и живая камера наблюдателя.

## Главное меню Valve Panorama, режимы и экономика CS:GO

- **Valve CS:GO Panorama UI**: левый вертикальный сайдбар (`PLAY`, `INVENTORY / SKINS`, `VIDEO & FSR2`, `GAMESENSE`, `RANKED ELO`), карточка профиля со Skill Group / ELO справа сверху, живой 3D-фон `de_dust2` + крутящаяся модель бойца и фирменная зелёная кнопка **`GO`**.
- **Экономика CS:GO (`$` и меню покупок `B`)**:
  - Стартовый баланс по режиму (`$800` Comp/Wingman, `$1600` Duel, `$4000` Sandbox, `$16000` DM/Range); на спавне выдаются только нож и стартовый пистолет (кроме Test Range).
  - Награды за убийства (`+$300`, нож `+$1500`, AWP `+$100`), победу в раунде (`+$3250`) и серию поражений (`+$1900..+$3400`).
  - Покупка оружия, Kevlar (`$650`) и Kevlar + Helmet (`$1000` / апгрейд `$350`) в Valve Panorama Buy Menu (`B`).
- **Режимы**: **1v1 Duel [Ranked]**, **2v2 Wingman [Ranked]**, **5v5 Competitive [Ranked]**, **Deathmatch FFA**, **HvH Sandbox (`de_dust2`)**, **Ballistics Test Range**.

## Чит-меню GameSense (`skeet.cc`) — `PageUp` / `Insert`

- **Перетаскиваемое окно**: захвати верхний заголовок или анимированную радужную полосу GameSense и перетащи меню в любое место экрана.
- **RAGEBOT**: `Target Selection` (`Damage` / `Hitchance` / `Crosshair` / `Cycle`), `Accuracy Boost`, `pSilent`, `Auto Fire`, реалистичный `Auto Wall` (без прострелов через всю карту), `Quick Stop`, `Auto Scope`, **Double Tap (`Offensive` / `Defensive` + DT Hitchance)**, **Hide Shots**, **Quick Peek (`X`)**, **Min Damage Override (`Alt`)**, **Recoil Control System (RCS)**, `Resolver`, `Prefer / Force Safe Point`, `BAIM`, `Multipoint`.
- **ANTI-AIM**: `Pitch`, `Yaw Base` (`At targets` / `Local`), `Yaw` (`180` / `Jitter` / `Spin` / `Side`), `Body Yaw` (`Jitter` / `Opposite` / `Static`), `Freestanding`, `Desync Ghost` (`0–58°` + Invert), `Fake Lag` (`Limit` + `Variance` + `Trigger`), **Slow Walk (`Shift`)**, **Fake Duck (`Ctrl`)**, `Leg Movement`, `Third-Person (V)`.
- **VISUALS**: 2D/3D ESP (`Box`, `Skeleton`, `Head Dot`, `OOF Arrows`, `Health/Ammo`, `Flags` с профилями ботов, `Dormant`, `Snaplines`), 3D эффекты (`Tracers`, `Impacts`, `Hit Matrix`, `Sound Rings`, `Damage Popups`, `Kill Lightning`, 3D гильзы, искры шлема), **Chams XQZ** (`Glow`, `Glass`, `Pearlescent`, `Metallic`, `Wireframe`, `Flat`), **Remove Scope Overlay (No-Scope)**, **Force Sniper Crosshair**, **Follow Recoil Crosshair (CS:GO)**, **Remove Visual Recoil**, **Remove Fog**.
- **WORLD & GFX**: `Nightmode`, пресеты неба, **AMD FSR 2.2**, `TAA`, `MSAA`, **Vulkan Forward+ SSAO, SSIL, SDFGI, SSR, Bloom, Volumetric Fog**, 4K-текстуры `de_dust2`.
- **MISC**: `Bunnyhop`, **Directional Straight Auto-Strafe** (ускоряет по прямой без увода вбок), `Fast Stop`, `Edge Jump`, `Air Duck`, `Hitsound` (`Skeet Tick` / `Bell` / `COD` / `Laser`), **Watermark**, **Keybinds List**, **Animated Clan Tag (`gamesense.cc`)**, **Kill Say**, `Infinite Sandbox Money`.
- **SKINS**: 3D-скины оружия (`Dragon Lore`, `Full Fade`, `Asiimov`, `Hyper Beast`, `Printstream`, `Doppler Ruby/Sapphire`, `Crimson Web`), скины ножа и настройка износа (`Float 0.00–1.00`).
- **CONFIG**: готовые пресеты (`Skeet Rage`, `Scout Jump`, `Semi-Rage`, `Legit`) и сохранение/загрузка 4 слотов конфига.

## Управление в игре

- `PageUp` / `Insert` — открыть/закрыть меню GameSense (перетаскивается за верхнюю панель)
- `B` — меню покупки оружия и брони CS:GO Panorama (`$`); `Tab` — таблица счёта
- `1`–`7` — экипировка купленного оружия (`1:R8`, `2:SSG08`, `3:AWP`, `4:Deagle`, `5:Knife`, `6:SCAR-20`, `7:AK-47`)
- `ЛКМ` / `Space` (в режиме наблюдателя) — переключить камеру на следующего живого бота
- `Alt` — Min Damage Override; `Shift` — Slow Walk; `V` — 3-е лицо; `F` — осмотр оружия
- `X` — Quick Peek Assist; `Z` / `C` — ручной Anti-Aim; `F2` — `de_dust2` <-> `Test Range`; `F3` — смена стороны в Sandbox
