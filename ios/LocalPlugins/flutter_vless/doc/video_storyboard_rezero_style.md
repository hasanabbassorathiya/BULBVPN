# Сценарий и пакет промптов для горизонтального видео о `flutter_vless`

> Рабочее название: **«Одна ссылка — четыре мира: как `flutter_vless` превращает VLESS-конфигурацию в системный туннель»**
>
> Формат: горизонтальное видео 16:9, ориентировочная длительность 12–14 минут.
>
> Визуальная оговорка: ниже зафиксирована эстетика dark-fantasy isekai anime с драматичным настроением, контрастной синей/фиолетовой палитрой и эмоциональной подачей, напоминающей Re:Zero. Используются только оригинальные персонажи, символы и окружение — без копирования персонажей, кадров, логотипов и фирменных элементов франшизы.

## 1. Главная идея ролика

Главный герой ролика — не разработчик и не отдельная операционная система, а **один сетевой пакет**. Он появляется как маленький светящийся импульс в момент, когда приложение получает ссылку `vless://`, а затем проходит весь путь:

`FlutterVless.parse()` → объект профиля → Xray JSON → `MethodChannel` → нативный backend → Xray / tun2socks / VPN-туннель → `EventChannel` со статусом обратно в UI.

Так зрителю легко удерживать в голове архитектуру: один и тот же Dart API остаётся входом, а настоящая работа дальше распределяется между Android, iOS, macOS и Windows.

Основной эмоциональный вопрос ролика:

> «Что на самом деле происходит после нажатия на Connect — и почему одна и та же кнопка внутри четырёх платформ устроена по-разному?»

## 2. Производственный план

| Параметр | Решение |
|---|---|
| Соотношение сторон | 16:9, все иллюстрации делать широкими, с запасом под титры |
| Ритм | 8–12 секунд на атмосферный кадр, затем 4–8 секунд реального кода или терминала |
| Основной цвет | Midnight navy `#0D1025` |
| Акцент | Electric violet, cyan, muted crimson |
| Повторяющийся образ | Светящийся кристалл-ядро, внутри которого движется сетевой пакет |
| Повторяющийся персонаж | Нера — оригинальная девушка-инженер-архивист: короткие тёмно-индиговые волосы, янтарные глаза, асимметричное тёмно-синее пальто, малиновый шарф, латунный браслет с рунами |
| Текст на картинках | Не поручать модели мелкий код и длинные подписи; оставлять чистое место и добавлять надписи уже в монтаже |
| Реальный материал | Код и схема архитектуры показываются скринкастом из VS Code; Windows оставлен за пределами текущего монтажного среза |

### Важный приём для единого стиля

Каждый промпт ниже состоит из общей стилевой части и описания конкретной сцены. Общую часть нужно сохранять неизменной. Менять следует только сцену и расположение свободного места под титры. Это поможет удержать внешность Неры, цветовую температуру и символику кристалла от кадра к кадру.

## 3. Общий стилевой блок для промптов

Этот блок можно вставлять в начало каждого промпта:

```text
Cinematic dark-fantasy isekai anime visual language, dramatic but hopeful mood, original characters and original world only, no existing franchise characters, no franchise logos, no copied frames. Consistent protagonist: Nera, a young mage-engineer archivist with short dark indigo hair, amber eyes, an asymmetrical midnight-navy coat, a muted crimson scarf and a brass rune wrist device. Midnight navy, electric violet, cyan and restrained crimson color palette. Luminous crystal cores and elegant magical circles represent software architecture and network traffic. Detailed 2D anime illustration with subtle 3D depth, cinematic rim light, volumetric haze, rich background atmosphere, sharp focal subject, wide horizontal composition, 16:9, 4K, clean negative space for video captions, safe margins around the subject, no tiny readable text, no random letters, no watermark.
```

### Общий negative prompt / ограничения

```text
No recognizable anime characters, no character names from existing franchises, no copied costumes, no logos, no watermarks, no fake readable source code, no dense UI text, no portrait crop, no vertical composition, no chibi proportions, no flat generic corporate illustration, no excessive neon, no gore.
```

### Как добавлять текст

Для изображений лучше просить не «напиши подробный код на экране», а «оставь чистую область справа под подпись». Реальный код в ролике будет резче, быстрее и убедительнее. На атмосферных кадрах достаточно 2–5 слов:

- `Одна ссылка`
- `Четыре платформы`
- `Dart → Native → Xray`
- `Путь пакета`
- `CONNECTED — это ещё не вся история`

## Текущий монтажный срез: VS Code, без Windows

Для первой версии ролика используем только три платформенных ветки: Dart/API → Android/Kotlin → iOS/macOS/Swift. Все технические вставки должны быть сняты в VS Code, поверх реального кода этого репозитория.

Windows-сцену 09 и изображение `09-windows.png` пока не включаем в монтаж. Сцену оставляем в документе как резерв для следующей версии, чтобы не потерять уже подготовленную драматургию.

### План скринкастов VS Code

| Вставка | Что открыть в VS Code | Куда поставить |
|---|---|---|
| `vscode-01-dart-api` | `example/lib/main.dart`, затем `lib/flutter_vless.dart` | после сцен 02–03 |
| `vscode-02-parser-config` | `lib/url/subscription.dart`, `lib/url/xray_config_validator.dart` | сцена 03–04 |
| `vscode-03-android-kotlin` | `packages/flutter_vless_android/android/src/main/kotlin/com/github/tfox/flutter_vless/xray/service/XrayVPNService.kt` и `XrayCoreManager.kt` | сцена 06 |
| `vscode-04-apple-native` | `ios/flutter_vless/Sources/flutter_vless/FlutterVlessPlugin.swift` и macOS `FlutterVlessPacketTunnelProvider.swift` | сцены 07–08 |
| `vscode-05-architecture` | `doc/architecture.md` и `doc/macos_packet_tunnel_architecture.md` | сцены 05 и 08 |

Каждый клип — 8–15 секунд, без микрофона и без Windows. В начале и конце оставить по секунде на монтажный переход; озвучку и титры добавлять отдельно.

## 4. Покадровый сценарий

### Сцена 01 — Холодное открытие: «Что происходит после Connect?»

**Тайминг:** 0:00–0:40  
**Задача:** зацепить зрителя не перечнем функций, а загадкой.

**Картинка:** крупный атмосферный establishing shot. Нера стоит слева на краю тёмной платформы. Перед ней парит светящийся кристалл, из которого выходит единственный cyan-импульс и летит к четырём далёким городам-мирам. Справа оставить место под заголовок.

**Промпт:**

```text
Wide cinematic opening shot. Nera stands on the left side of a dark floating observatory, holding a glowing crystal core. One small cyan network packet escapes from the crystal and travels across a vast midnight sky toward four distant luminous worlds: a mobile world, a glass-and-metal laptop world, a dark desktop world, and an abstract tunnel world. The packet is the only moving point of light. Strong sense of mystery, scale and anticipation, clean dark negative space on the right for a title, no readable text in the image.
```

**Текст диктора:**

> Пользователь видит одну кнопку — Connect. Но за ней не происходит никакой магии в один шаг. Сначала ссылка должна стать конфигурацией. Потом эта конфигурация должна попасть из Flutter в нативный код. И только после этого пакет действительно получает путь через Xray, прокси или VPN-туннель. Сегодня мы пройдём этот путь целиком.

**Титр:** `Одна ссылка. Четыре платформы. Один путь пакета.`

**Монтаж:** после титра — резкий match cut с cyan-импульса на реальный фрагмент `vless://` в буфере обмена или в демо-приложении.

---

### Сцена 02 — Что такое `flutter_vless`

**Тайминг:** 0:40–1:25  
**Задача:** дать зрителю правильную ментальную модель.

**Что показать в коде:** `README.md`, таблицу платформ и `doc/architecture.md`.

**Картинка:** центральный кристалл `flutter_vless`, от него расходятся четыре светящихся врата. Не делать буквальные логотипы ОС; устройства и подписи добавить в монтаже.

**Промпт:**

```text
Hero architecture illustration. Nera stands beside a large suspended crystal labeled only by abstract geometric glyphs, not readable text. Four elegant gates emerge from the crystal: a handheld mobile device gate, a silver laptop gate, a dark desktop workstation gate, and a transparent packet-tunnel gate. Thin cyan and violet energy paths connect all gates back to the same crystal. Symmetrical but cinematic composition, central object large in frame, room for four platform labels around the gates, coherent dark-fantasy anime atmosphere.
```

**Текст диктора:**

> `flutter_vless` — это не просто парсер ссылок и не просто кнопка для запуска Xray. Это мост между Flutter-приложением, конфигурацией Xray и нативным сетевым runtime. Снаружи у нас общий Dart API. Внутри — отдельная реализация под Android, iOS, macOS и Windows. Поэтому приложение говорит с платформами одинаковыми словами, а работают они уже по-разному.

**Титр:** `Общий Dart API → разные native backends`

---

### Сцена 03 — Точка входа: ссылка или подписка

**Тайминг:** 1:25–2:15  
**Задача:** показать, что входом может быть не только одна VLESS-ссылка.

**Что показать в коде:** `lib/flutter_vless.dart`, `lib/url/vless.dart`, `lib/url/subscription.dart`; вызовы `FlutterVless.parse()` и `parseMany()`.

**Картинка:** свиток с абстрактными символами протоколов раскрывается в несколько карточек профилей. В центре — маленький кристалл-идентификатор, который сортирует входы.

**Промпт:**

```text
Nera opens a floating ancient data scroll in the center of the frame. From the scroll emerge several distinct luminous profile cards represented by abstract symbols: a single link, a subscription stream, a JSON document, a YAML sheet and a structured box. The cards spiral toward a small crystal parser that separates them into clean ordered profiles. Put the main action on the left and leave the right third calm for explanatory captions. Elegant magical data-flow metaphor, no readable code.
```

**Текст диктора:**

> На вход может прийти одна ссылка, список профилей из подписки, raw Xray JSON, Clash YAML или sing-box JSON. Для одного входа используется `parse()`, а если важно сохранить все профили из подписки — `parseMany()`. Здесь полезно подчеркнуть: парсер не должен превращать неизвестный формат в красивую, но сломанную конфигурацию. Неподдерживаемые элементы лучше пропустить, чем тихо создать неверный маршрут.

**Титр:** `parse()` — один профиль  /  `parseMany()` — весь набор

---

### Сцена 04 — Превращение ссылки в Xray-конфигурацию

**Тайминг:** 2:15–3:15  
**Задача:** объяснить, где заканчивается «текст ссылки» и начинается реальная конфигурация.

**Что показать в коде:** `getFullConfiguration()`, `lib/url/xray_config.dart`, `lib/url/xray_config_model.dart`, `lib/url/xray_config_validator.dart`.

**Картинка:** из одного светящегося символа-ссылки собирается объёмный инженерный чертёж: inbound, outbound, routing, stream settings. Не просить модель печатать эти слова мелко — подписи наложить в монтаже.

**Промпт:**

```text
Large cinematic transformation scene. On the left, a tiny glowing link sigil enters a rotating crystal mechanism. In the center, the mechanism unfolds into a precise luminous engineering blueprint made of four connected layers: an inbound gateway, an outbound route, a branching routing map and a transport tunnel. On the right, the finished configuration appears as a stable faceted crystal with a clean cyan core. Nera observes the transformation with one hand on her brass rune device. Leave clear space on the upper right for four short labels.
```

**Текст диктора:**

> После разбора профиль становится объектом `FlutterVlessURL`. Из него собирается полная Xray-конфигурация: вход, выход, правила маршрутизации и транспорт. Это место особенно интересно для разработчика: можно использовать готовую конфигурацию, а можно вмешаться в routing или собрать её через типизированные helper’ы. Но перед нативным слоем конфигурация должна пройти структурную проверку: это JSON-объект, есть `outbounds`, у каждого outbound указан protocol.

**Титр:** `Ссылка ≠ runtime`  /  `Ссылка → валидный Xray JSON`

---

### Сцена 05 — Мост между Dart и native

**Тайминг:** 3:15–4:15  
**Задача:** визуально объяснить `MethodChannel` и `EventChannel`.

**Что показать в коде:** `doc/architecture.md`, `lib/flutter_vless.dart`, `ios/flutter_vless/Sources/flutter_vless/FlutterVlessPlugin.swift`, `packages/flutter_vless_android/android/src/main/kotlin/com/github/tfox/flutter_vless/FlutterVlessPlugin.kt`, `packages/flutter_vless_windows/windows/flutter_vless_plugin.cpp`.

**Картинка:** большой мост над пропастью. Слева — светлая башня Flutter/Dart, справа — четыре нативные башни. Один поток вызовов идёт к native, а поток статусов возвращается по отдельному сияющему руслу.

**Промпт:**

```text
Epic wide shot of a luminous bridge over a deep dark chasm. On the left, a single elegant tower made of warm violet glass represents the Dart and Flutter layer. On the right, four distinct native towers represent four platform backends. A bright cyan stream travels from left to right as a command, while a second thinner stream of pulsing lights returns from right to left as live status events and traffic counters. Nera stands at the center of the bridge, tiny compared with the architecture. Leave empty lower-right space for labels.
```

**Текст диктора:**

> Здесь появляется ключевой контракт. Flutter вызывает native через `MethodChannel`: initialize, permission, start, stop, delay, диагностика. Обратно состояние приходит через `EventChannel`: connecting, connected, disconnected, скорость и счётчики трафика. Благодаря этому UI не обязан знать, как именно на платформе создаётся туннель. Он слушает состояние и реагирует на него.

**Титр:** `MethodChannel: команда`  /  `EventChannel: состояние`

---

### Сцена 06 — Android: VpnService и TUN-маршрут

**Тайминг:** 4:15–5:25  
**Задача:** показать путь именно Android-трафика и полезный практический нюанс.

**Что показать в коде:** `packages/flutter_vless_android/android/src/main/kotlin/com/github/tfox/flutter_vless/xray/service/XrayVPNService.kt`, `XrayCoreManager.kt`, `FlutterVlessPlugin.kt`.

**Картинка:** смартфон в центре окружён защитным куполом. От купола уходит TUN-поток в `tun2socks`, затем в Xray и к удалённому кристаллу. Отдельное маленькое ответвление обходит туннель для исключённого приложения.

**Промпт:**

```text
Android-focused dark-fantasy network scene. A modern generic smartphone floats in the center inside a translucent cyan protective shield. From the phone, many tiny IP-packet lights enter a glowing TUN gateway, flow through a mechanical bridge symbolizing tun2socks, then pass into a violet Xray crystal core and continue toward a distant server constellation. One smaller side path cleanly bypasses the tunnel toward a separate app icon silhouette, representing an excluded application. Nera watches from the lower left. Leave the right side open for a short flow diagram.
```

**Текст диктора:**

> На Android VPN-режим строится вокруг `VpnService`. Приложение получает TUN-интерфейс, а дальше поток попадает в связку tun2socks и Xray. Здесь же появляется полезная возможность `blockedApps`: отдельные приложения можно не отправлять в туннель. Важно не путать это с общим split routing: исключение приложения — это политика VPN-слоя, а правила доменов — уже часть Xray-конфигурации.

**Титр:** `Android: VpnService → TUN → tun2socks → Xray`

---

### Сцена 07 — iOS: Packet Tunnel, App Group и Keychain

**Тайминг:** 5:25–6:35  
**Задача:** показать, почему iOS требует больше инфраструктуры, чем кажется из Dart-кода.

**Что показать в коде:** `ios/flutter_vless/Sources/flutter_vless/FlutterVlessPlugin.swift`, `ios/flutter_vless/Sources/flutter_vless_tunnel_support/TunnelDNSPolicy.swift`, `TunnelRuntimeSupport.swift`, настройки `XrayTunnel` в example.

**Картинка:** iPhone находится внутри стеклянных ворот Network Extension. Слева приложение, справа Packet Tunnel extension, между ними общий защищённый кристалл App Group и маленький Keychain vault. В воздухе заметен виртуальный DNS-кристалл с подписью, добавленной в монтаже: `198.18.0.2`.

**Промпт:**

```text
Wide iOS Network Extension scene. A generic modern smartphone stands on the left behind a luminous glass gate. On the right is a separate sealed packet-tunnel chamber, connected to the app by a shared crystal vault symbolizing an App Group and a smaller locked keychain vault. A controlled stream of packets enters the chamber and emerges through a tiny cyan virtual DNS crystal. Nera stands between the app and extension, keeping both sides aligned. Clean ceremonial engineering mood, no Apple logo, no readable system text, empty top-right area for captions.
```

**Текст диктора:**

> На iOS Dart-метод тот же, но сетевой путь уже принадлежит Network Extension. Нужен отдельный Packet Tunnel target, подпись, App Group и общий доступ к сохранённому профилю. В текущей реализации важна и защита трафика: система не должна показать пользователю красивый значок VPN, пока реальный forwarding path не готов. Поэтому `CONNECTED` — это не просто событие от Network Extension, а результат проверки локального SOCKS и рабочего пути через туннель.

**Титр:** `iOS: приложение ≠ Packet Tunnel`

---

### Сцена 08 — macOS: два режима вместо одного

**Тайминг:** 6:35–7:45  
**Задача:** объяснить отличие Packet Tunnel от proxy-only на macOS.

**Что показать в коде:** `packages/flutter_vless_macos/macos/flutter_vless_macos/Sources/flutter_vless_macos/FlutterVlessPlugin.swift`, `flutter_vless_macos_tunnel_support/FlutterVlessPacketTunnelProvider.swift`, `TunnelPacketBridge.swift`, `doc/macos_packet_tunnel_architecture.md`.

**Картинка:** широкий macOS-ландшафт с двумя параллельными дорогами. Левая — локальный proxy-only путь, ведущий к Xray. Правая — полноценный Packet Tunnel: `utun`-подобный световой тоннель, мост HEV/tun2socks и виртуальный DNS. Нера стоит на развилке.

**Промпт:**

```text
Wide macOS architecture landscape with two clearly separated luminous roads. The left road is a compact local proxy-only path ending at a violet Xray crystal. The right road is a larger packet-tunnel route: a translucent virtual network interface, a glowing HEV bridge, a protected DNS node and a full stream of packets moving through a long cyan tunnel. Nera stands at the fork, choosing carefully. Metallic desktop silhouettes in the distance, restrained neon, large clean space on the left for a two-line comparison.
```

**Текст диктора:**

> На macOS важно не считать proxy-only и VPN одним и тем же режимом. Proxy-only запускает локальный сервис и меняет системный proxy-путь. Packet Tunnel проходит через Network Extension и требует отдельной маршрутизации, DNS-политики и корректного восстановления runtime. В архитектурных файлах хорошо видно, что HEV/tun2socks здесь выступает мостом между пакетами Network Extension и Xray. Поэтому маленькая проверка delay ещё не доказывает, что браузерный трафик действительно проходит через `utun`.

**Титр:** `proxy-only — локальный сервис`  /  `Packet Tunnel — системный маршрут`

---

### Сцена 09 — Windows: Xray, tun2socks, Wintun и WFP

**Тайминг:** 7:45–8:55  
**Задача:** показать самую «железную» платформенную часть.

**Что показать в коде:** `packages/flutter_vless_windows/windows/vpn_service.cpp`, `traffic_protection.cpp`, `protected_runtime.cpp`, `xray_config.h`, `flutter_vless_plugin.cpp`, а также содержимое папки `xray` в example.

**Картинка:** Windows-мир как крепость. В центре — адаптер Wintun, от него мост tun2socks к Xray.exe. Вокруг — полупрозрачный WFP-барьер, который остаётся активным, пока worker’ы восстанавливаются. В углу маленький знак администратора, без буквального системного интерфейса.

**Промпт:**

```text
Windows-focused cinematic fortress. At the center, a glowing virtual network adapter shaped like a circular ring represents Wintun. Packets flow from the ring through a sturdy mechanical bridge symbolizing tun2socks and into a bright violet Xray executable crystal. A transparent protective wall surrounds the entire route, symbolizing a persistent traffic barrier that remains during worker recovery. A small elevated-permission sigil appears near the gate. Nera stands outside the fortress with a diagnostic lantern. Leave the upper-left quadrant uncluttered for labels.
```

**Текст диктора:**

> На Windows плагин не скачивает runtime сам: рядом с приложением должны находиться `xray.exe`, `tun2socks.exe`, `wintun.dll` и geo-файлы. В VPN-режиме сначала создаётся путь через Wintun, затем tun2socks и Xray. Отдельно стоит WFP-защита: она не должна исчезнуть только потому, что один из worker’ов временно упал. Это и есть хороший пример того, как desktop backend отвечает не только за запуск процесса, но и за безопасный жизненный цикл маршрута.

**Титр:** `Windows: runtime-файлы + Wintun + WFP`

---

### Сцена 10 — Главный лайфхак: `CONNECTED` не означает «весь интернет работает»

**Тайминг:** 8:55–10:00  
**Задача:** дать зрителю практическую мысль, ради которой стоит досмотреть ролик.

**Что показать в коде:** `getServerDelay()`, `getConnectedServerDelay()`, status callback, `doc/troubleshooting.md`, `doc/security.md`.

**Картинка:** две чаши весов. На одной лежит быстрый ping/delay-кристалл, на другой — настоящий поток браузерных пакетов, который проходит через TUN и возвращается с ответом. Чаша delay поднимается первой, но вторая ещё не достигла равновесия.

**Промпт:**

```text
Symbolic cinematic scene about two different health checks. A large magical balance fills the frame. On the left pan, a small bright crystal pulse represents a fast delay probe and rises quickly. On the right pan, a much larger stream of browser-like packet lights travels through a complete tunnel, reaches a distant gateway and returns slowly. Nera studies the imbalance with a serious expression. Deep navy background, cyan and crimson contrast, empty lower-right space for a warning caption, no readable text.
```

**Текст диктора:**

> Один из самых полезных выводов: быстрый delay — это не доказательство того, что весь пользовательский трафик работает. `getServerDelay()` проверяет конфигурацию и endpoint, а `getConnectedServerDelay()` смотрит на активную сессию. Но для VPN нужно ещё убедиться, что реально работает локальный SOCKS, TUN-путь, DNS и forwarding. Поэтому хороший статус `CONNECTED` должен быть связан не только с удалённым сервером, но и с готовностью локального маршрута.

**Титр:** `Delay ≠ полный health check`

---

### Сцена 11 — Split routing: где находится правило

**Тайминг:** 10:00–10:55  
**Задача:** объяснить, где редактировать маршрутизацию и чего не следует делать.

**Что показать в коде:** пример с `parsed.routing['rules']`, `bypassSubnets`, `blockedApps`, `doc/examples.md`, `doc/configuration.md`.

**Картинка:** карта с двумя дорогами: домены `private` и локальные сети идут по прямому маршруту, остальные пакеты — в защищённый кристаллический тоннель. Важный визуальный акцент — правило находится внутри схемы Xray, а не «магически» поверх всего.

**Промпт:**

```text
Wide magical routing map. A luminous network city has two roads leaving the same gateway. One calm golden road carries a small group of local and private-domain packet lights directly to a nearby safe district. The main road carries the remaining packets through a violet protected crystal tunnel toward a distant constellation. Nera edits a branching rule on a floating transparent map. Make the split-routing decision visually obvious, with clean negative space on the right for two short labels.
```

**Текст диктора:**

> Split routing лучше объяснять на уровне ответственности. Правила доменов и outbound’ов живут в Xray routing. `blockedApps` на Android — отдельная политика VPN-сервиса. `bypassSubnets` — ещё более чувствительная вещь: на Apple-платформах текущий контракт не разрешает произвольные исключения, если они ломают обязательную защиту трафика. То есть нельзя просто добавить bypass и ожидать, что вся система останется такой же безопасной.

**Титр:** `Xray routing ≠ platform exclusion policy`

---

### Сцена 12 — Диагностика без утечки секретов

**Тайминг:** 10:55–11:50  
**Задача:** показать зрелый production-подход к ошибкам.

**Что показать в коде:** `getProviderDebugSnapshot()`, `BoundedNativeLogStore`, платформенные diagnostics store, `doc/security.md`.

**Картинка:** повреждённый кристалл окружён тонкими строками диагностики. Нера закрывает ладонью UUID, пароль и адрес сервера, а наружу оставляет только безопасный bounded snapshot: состояние, этап запуска, компонент, причина ошибки.

**Промпт:**

```text
Close but still wide cinematic troubleshooting scene. A cracked violet runtime crystal emits controlled diagnostic ribbons. Some ribbons contain deliberately abstract blurred symbols representing private UUIDs, passwords and server addresses; Nera covers those symbols with one hand. Other ribbons remain clean and bounded, showing only simple geometric status markers for startup, tunnel, DNS and worker health. A small repaired cyan section appears at the center, suggesting recovery. Leave the left side dark and uncluttered for a security note.
```

**Текст диктора:**

> Для production-поддержки одного сообщения «не подключилось» мало. У плагина есть `getProviderDebugSnapshot()`: он собирает ограниченную диагностику Xray, tun2socks, Packet Tunnel или Windows runtime. Но это не повод автоматически отправлять логи наружу. В них могут быть адреса, маршруты и локальные пути. Поэтому правильный сценарий — показать snapshot пользователю, дать его проверить и только потом копировать. Структурная валидность конфигурации также не означает, что сервер доверенный или безопасный.

**Титр:** `Диагностика должна помогать, а не раскрывать секреты`

---

### Сцена 13 — Финал: один контракт, много реализаций

**Тайминг:** 11:50–13:00  
**Задача:** собрать всё в один запоминающийся образ и вернуть зрителя к холодному открытию.

**Картинка:** тот же кристалл из первой сцены теперь полностью активен. Нера стоит в центре, а четыре платформенных мира соединены одним устойчивым контуром. Cyan-пакет возвращается в Flutter-слой как статус и счётчики трафика.

**Промпт:**

```text
Final wide hero shot with visual continuity from the opening. Nera stands in the center of a vast dark observatory, holding the now-stable crystal core. Four distant platform worlds are connected by one elegant cyan-violet circuit: mobile, iOS-like packet chamber, metal desktop tunnel, and Windows-like fortress, all generic and logo-free. A single network packet completes its journey and returns as a calm ring of status lights around the crystal. Hopeful, resolved, emotionally cinematic, large clean space at the top for the final title.
```

**Текст диктора:**

> В итоге `flutter_vless` — это хороший пример кроссплатформенного плагина, где одинаковый API не отменяет платформенную специфику. Dart принимает вход и формирует конфигурацию. Native-слой выбирает правильный способ запуска. Xray обрабатывает соединение. Туннель, DNS, разрешения, recovery и диагностика зависят от конкретной системы. И именно поэтому, когда мы видим зелёный статус, важно понимать: за ним стоит не одна кнопка, а целая цепочка проверок.

**Финальный титр:**

`flutter_vless`  
`Dart → Native → Xray → Tunnel`

**Последняя фраза:**

> Одна команда запускает сессию. Но хорошая архитектура объясняет, почему она действительно работает.

## 5. Переходы между сценами

1. **Сцена 01 → 02:** cyan-пакет из космоса превращается в линию архитектурной схемы.
2. **Сцена 02 → 03:** один из четырёх врат закрывается и становится свитком входной ссылки.
3. **Сцена 03 → 04:** карточки профилей сжимаются в один кристалл-конфигуратор.
4. **Сцена 04 → 05:** луч из собранного JSON проходит по мосту между Dart и native.
5. **Сцена 05 → платформы:** камера двигается по одной и той же cyan-линии, а окружение меняется под Android/iOS/macOS/Windows.
6. **Сцена 09 → 10:** WFP-барьер превращается в чашу весов — защита остаётся, пока readiness ещё проверяется.
7. **Сцена 12 → 13:** закрытые секреты в диагностике растворяются, а безопасные статусные огни собираются в финальный контур.

## 6. Какие реальные фрагменты кода вставить поверх иллюстраций

Не показывать весь файл. На каждый фрагмент достаточно 10–20 строк с подсветкой одной идеи.

| Момент | Файл | Что подсветить |
|---|---|---|
| Вход | `lib/flutter_vless.dart` | `FlutterVless.parse()`, `initializeVless()`, `startVless()` |
| Парсинг | `lib/url/subscription.dart` | `parseMany()` и поддерживаемые форматы |
| Конфигурация | `lib/url/xray_config_validator.dart` | проверка объекта и `outbounds` |
| Каналы | `ios/flutter_vless/Sources/flutter_vless/FlutterVlessPlugin.swift` | `MethodChannel` и `EventChannel` |
| Android | `packages/flutter_vless_android/android/src/main/kotlin/com/github/tfox/flutter_vless/xray/service/XrayVPNService.kt` | TUN и запуск `tun2socks` |
| iOS | `ios/flutter_vless/Sources/flutter_vless_tunnel_support/TunnelDNSPolicy.swift` | virtual DNS `198.18.0.2` |
| macOS | `packages/flutter_vless_macos/macos/flutter_vless_macos/Sources/flutter_vless_macos_tunnel_support/FlutterVlessPacketTunnelProvider.swift` | bridge между Packet Tunnel и runtime |
| Windows | `packages/flutter_vless_windows/windows/vpn_service.cpp` | Wintun, tun2socks, readiness |
| Защита | `packages/flutter_vless_windows/windows/traffic_protection.cpp` | отдельный lifecycle WFP-защиты |
| Диагностика | `doc/security.md` + `getProviderDebugSnapshot()` | bounded snapshot и redaction |

## 7. Короткая версия для тизера на 45–60 секунд

> Мы нажимаем Connect и видим зелёный статус. Но что происходит внутри? `flutter_vless` принимает ссылку, превращает её в Xray-конфигурацию и отправляет через `MethodChannel` в нативный backend. На Android это `VpnService`, TUN и tun2socks. На iOS и macOS — Packet Tunnel, App Group, DNS и отдельный extension. На Windows — Xray, Wintun и WFP-защита. А `CONNECTED` появляется только тогда, когда готов не только сервер, но и реальный локальный путь пакетов. Одна кнопка — четыре реализации — один маршрут от Dart до Xray.

## 8. Практические настройки генерации

- Выбирать широкое соотношение сторон 16:9 и не кадрировать портретный результат.
- Для ключевых сцен делать по 2–3 варианта, но сохранять один и тот же стилевой блок и описание Неры.
- Просить `clean negative space` там, где появится титр.
- Не поручать модели длинный код, UUID, домены и системные логи. Такие элементы вставлять настоящим скринкастом или типографикой в монтаже.
- Если лицо Неры начинает «плавать», сначала закрепить референсный портрет Неры, а затем использовать его как image input для следующих сцен.
- Если одна сцена должна продолжать другую, в промпте явно писать `visual continuity from the previous shot`, повторять палитру и указывать положение персонажа.
- Для иллюстраций использовать медленные push-in / parallax-движения; для кода — быстрые zoom и подсветку одной строки.

## 9. Что важно проверить перед записью голоса

1. Версия пакета и фактический runtime должны совпадать с тем, что показано в видео.
2. Для iOS и macOS заранее подготовить подписанный Packet Tunnel и App Group.
3. Для Windows проверить наличие `xray.exe`, `tun2socks.exe`, `wintun.dll`, `geoip.dat` и `geosite.dat` в ожидаемой папке.
4. В демо не показывать реальные UUID, пароли, subscription URL и адреса серверов.
5. Реальный VPN-тест проводить на устройстве или системе, где платформа действительно поддерживает нужный режим; не выдавать proxy-only проверку за доказательство полноценного туннеля.

## 10. Примечание по целевому генератору изображений

Под формулировкой «ChatGPT Image 2 и 5» в этом документе понимается актуальная линейка ChatGPT Images 2.5; для API-ориентированного workflow — GPT-Image-2. Промпты намеренно написаны как обычные подробные текстовые инструкции: с субъектом, композицией, светом, палитрой, свободным местом под титры и ограничениями. Для горизонтального видео достаточно выбрать 16:9 в редакторе или явно оставить это требование в запросе.

### Источники по проекту

- `README.md`
- `doc/architecture.md`
- `doc/platform/android.md`
- `doc/platform/ios.md`
- `doc/platform/macos.md`
- `doc/platform/windows.md`
- `doc/macos_packet_tunnel_architecture.md`
- `doc/security.md`
- `doc/troubleshooting.md`

### Сгенерированные кадры

Готовый набор изображений находится в [doc/video_assets/README.md](video_assets/README.md).
