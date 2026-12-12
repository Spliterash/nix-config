# Proposal

## Why

Discord (Phoenix + Sunbird) и AyuGram — клиенты, через которые чаще всего прилетает чужой код (RCE в клиенте, плагины Sunbird, разбор медиа). Сейчас они работают с полными правами пользователя: видят весь домашний каталог, ssh-agent и gpg-agent, D-Bus без фильтра, сервисы на localhost, `/dev/input` и `/dev/uinput` (владелец в группах `input`/`uinput`), привилегированные протоколы KWin. Phoenix уже собран через `buildFHSEnv`, который ничего не изолирует. Цель владельца: «спрятать discord и aygram» при максимальном удобстве — рабочие перетаскивание и выбор файла, демонстрация экрана, данные приложения в отдельной папке, решение годится для любых приложений.

## What Changes

- Новый вход флейка `nix-bwrapper` (v1.5.0) и оверлей `pkgs.sandbox` — общий способ запустить любое приложение в песочнице: пресет, обёртка запуска, сетевое пространство на приложение.
- AyuGram ставится только в песочнице (**BREAKING** для данных: `~/.local/share/AyuGramDesktop` переезжает в `~/.bwrapper/ayugram/local/share/AyuGramDesktop`).
- Discord Phoenix собирается через `mkBwrapperFHSEnv` вместо голого `buildFHSEnv` (**BREAKING** для данных: `~/.local/{share,state}/discord-phoenix` → `~/.bwrapper/discord/local/…`; файлы Sunbird раскладываются туда же).
- `~/.bwrapper` сохраняется impermanence.
- Проба `sandbox-probe` и скрипт `common/system/sandbox/check.sh` — проверяют изоляцию той же обёрткой, что и приложения.
- Сеть приложения закрыта до интернета: адреса хоста и локальная сеть недоступны.
- Раздел в `SLOP.md`: как добавить приложение, как проверить, как чинить сеть.

## Capabilities

### New Capabilities
- `app-sandbox`: запуск настольного приложения в изоляции от домашнего каталога, устройств ввода, сервисов хоста и привилегированных протоколов композитора, с обменом файлами через порталы и собственной папкой данных.

### Modified Capabilities

## Impact

- `flake.nix`, `flake.lock` — вход `nix-bwrapper` (тянет `sscli`, `treefmt-nix`, `nuschtosSearch`).
- Новый модуль `common/system/sandbox/`, импорт в `common/system/default.nix`.
- `common/system/telegram/default.nix`, `common/system/discord-phoenix/{home.nix,package.nix}`, `common/system/impermanence.nix`, `SLOP.md`.
- Хост: перенос данных двух приложений вручную, один раз; Discord может попросить войти заново один раз.

## Цена

| Строка | Часы |
|---|---|
| Суть: основа `pkgs.sandbox`, юниты сети, nft, KWin, `/dev` — группа 1 | 0.7 |
| Суть: AyuGram в песочнице — группа 4 | 0.4 |
| Суть: Discord Phoenix + Sunbird — группа 5 | 0.7 |
| Добавка: проба `sandbox-probe` — группа 2 | 0.4 |
| Добавка: `check.sh` — изоляция, одновременные события, FileTransfer — группа 3 | 0.7 |
| Добавка: раздел в `SLOP.md` и сборка обоих хостов — группа 6 | 0.5 |
| Ручная приёмка владельца на хосте с переносом данных — группа 7 | 0.8 |
| **Работа всего** | **4.2** |
| **До слияния при трёх исполнителях** (1 → 2‖4‖5 → 3 → 6 → 7) | **≈3.1** |
