# NixOS: рабочая памятка

## Где менять конфиг

- `flake.nix` — хосты `main` и `laptop`; `settings.nix` — общие параметры.
- `common/system/` — общие NixOS-модули. Программа, которой нужна системная часть (пакет
  в системном профиле, MIME, firewall), настраивается одним модулем здесь же: её настройки
  Home Manager задаются через `home-manager.users`. `common/home/` — только Home Manager.
- `main/` и `laptop/` — настройки конкретного хоста, также разделены на `system/` и `home/`.
- Собственные пакеты лежат рядом с модулем программы (`package.nix` и т.п.).
- Агентская VM: [agent/README.md](agent/README.md).
- MIME-ассоциации — `xdg.mime.defaultApplications` в `common/system/vscode/default.nix`:
  `text/*`, JSON, YAML, TOML, XML и скрипты открываются в VS Code. NixOS разворачивает
  MIME-маски при сборке; PDF, изображения, архивы и ссылки сохраняют свои приложения.
  `audio/*` и `video/*` открываются в mpv (`common/system/mpv.nix`); Elisa исключена из Plasma.

Рабочая копия ожидается в `~/config`. Применение на текущем хосте:

```bash
nh os build ~/config
nh os switch ~/config
```

Donut добавлен в `environment.systemPackages` из приложения `release-start`
flake `donutbrowser`; команда запуска — `donut-release-start`.

`Meta+.` открывает EmojiPick (`guitaripod/emojipick`) вместо штатного Emoji Selector.
Home Manager скрывает старый ярлык и отключает его хоткеи без пересборки Plasma.
После применения конфигурации перезайди в Plasma, чтобы она перечитала хоткеи.

Клавиша `Del` в Dolphin и на рабочем столе Plasma удаляет файлы без корзины,
с подтверждением. Чтобы убрать сам пункт в Dolphin: ПКМ по «Корзине» в панели
«Места» → «Скрыть». Это не очищает корзину и не отключает `trash:/`.
Восстановление из ZFS возможно только для файлов, попавших в снимок датасета.

`ffmp4` — команда в терминале; в Dolphin: ПКМ по локальному видео →
**Сконвертировать в MP4…** (`Convert to MP4…`). Код и значения по умолчанию
для обоих входов находятся в [`common/home/soft/media/ffmp4/`](common/home/soft/media/ffmp4/).
По умолчанию видео вписывается в `1080p` без увеличения. В списке можно
выбрать другой предел или **Без изменения** (`--resolution source`); например,
`ffmp4 input.mkv --resolution 720p --size 25.5`. Целевой размер указывается
в МБ и заменяет ручной видеобитрейт. Он учитывает обрезку и аудио, но не
гарантирует точный размер при переменном битрейте.
Окно показывает процент, примерное время до конца, обработанное время, число
кадров, скорость и размер MP4. Процент и оценка учитывают обрезку; если
длительность неизвестна, они остаются пустыми до завершения. Результат
показывается в том же окне, без всплывающих сообщений.
Существующий MP4 без явного разрешения не перезаписывается. Конвертация
требует устройства VAAPI с поддержкой AV1.

`Ctrl+Shift+Esc` открывает Task Explorer вместо системного монитора Plasma.
Готовый Linux-релиз закреплён в `flake.lock`; обновление: `nix flake update taskexplorer`.
Встроенная тёмная тема включена явно: цвета процессов выделяют текст, а не фон строк.

Штатный пакет Spectacle собирается с английской и русской моделями OCR.
Оба языка включены через `common/system/desktop/spectacle/default.nix`; QR-коды
распознаются автоматически в окне просмотра снимка.

- `Print` открывает выделение области. Верхняя боковая кнопка мыши (`Forward`) выделяет весь монитор под курсором, а прокрутка не меняет рамку. `Enter` подтверждает снимок.
- `Ctrl+Print` открывает тот же оверлей, но сразу выделяет активное окно. Границы можно перетянуть, а файл сохранить вручную (`Ctrl+S`).
- `Shift+Print` начинает запись выбранной области в MP4 (H.264); повторное нажатие останавливает запись.

Ядро для `main` и `laptop` выбирается через `pkgs.linuxPackages` в
`common/system/default.nix`: используется ядро по умолчанию из nixpkgs,
обычно LTS. При обновлении nixpkgs ветка ядра может измениться.
После смены ядра нужна перезагрузка; до проверки загрузки, графики, сети и
сна/пробуждения сохраняй предыдущую рабочую генерацию.

## Данные и доступ

- При загрузке `/` откатывается к `zroot/root@blank`. Новые каталоги с важными
  данными добавляй в `common/system/impermanence.nix`, иначе они пропадут после ребута.
- `/persistent` сохраняется и снапшотится; `/shit` — сохраняемые кэши без
  автоснапшотов. Хранилище контейнеров в `/var/lib/docker` тоже без автоснапшотов.
  Снапшоты на том же диске не заменяют резервную копию.
- `laptop` использует шифрование ZFS с запросом пароля; `main` не зашифрован.
- После установки задай пароль через `passwd`. Начальный пароль указан в
  `common/system/users.nix` и не сбрасывает пароль существующего пользователя.
  Пароль пользователя и пароль ZFS независимы.
- SSH в установленную систему — только по ключу обычного пользователя, не root.
- Подпись Git включается вместе с GPG; ключ выбирается по email в `common/home/git.nix`.
  Перед первым коммитом импортируй или создай соответствующий приватный ключ.
  `~/.gnupg` сохраняется, но ключ и сертификат отзыва нужно резервировать отдельно.
  Не помещай их в Git или Nix store.

## Бекап Sync в Google Drive

`common/system/sync/backup.nix` включает на обоих хостах ежечасный бекап
`~/Sync` через restic и rclone. Репозитории раздельные:
`gdrive:backups/sync/main` и `gdrive:backups/sync/laptop`.
Restic шифрует содержимое и имена файлов до отправки, хранит последние 20
снимков каждого хоста и удаляет ненужные данные без корзины Google Drive.
Без изменений новый снимок не создаётся; проверка запускается каждый час.
Это 20 состояний всей папки, не 20 версий каждого файла и не лимит в байтах.

Авторизация и пароль находятся только в локальных файлах:

- `~/.config/rclone/rclone.conf` — OAuth-токен Google Drive;
- `~/.config/restic/sync-password` — пароль шифрования restic.

В Nix передаются только пути строками: содержимое секретов не попадает в Git
или Nix store. `~/.config` уже сохраняется через impermanence. Пока одного из
файлов нет, systemd пропускает запуск бекапа.

Примени конфиг: `nh os switch "path:$HOME/config"`. Префикс `path:` включает
новый модуль, даже если он ещё не добавлен в индекс Git.
Затем на каждом хосте выполни от обычного пользователя:

```bash
umask 077
mkdir -p ~/.config/rclone ~/.config/restic
chmod 700 ~/.config/rclone ~/.config/restic
rclone config --config "$HOME/.config/rclone/rclone.conf"
chmod 600 ~/.config/rclone/rclone.conf

if [ ! -e "$HOME/.config/restic/sync-password" ]; then
  dd if=/dev/urandom bs=32 count=1 status=none | base64 > "$HOME/.config/restic/sync-password"
fi
chmod 600 ~/.config/restic/sync-password
```

В `rclone config` создай remote **`gdrive`** типа **Google Drive** и пройди
авторизацию в браузере. Используй собственный Google OAuth client ID:
общий client ID rclone выводится из эксплуатации в 2026 году.
Инструкция: <https://rclone.org/drive/#making-your-own-client-id>.
Токену нужен доступ на запись и удаление; для отдельного бекапа подходит
scope `drive.file`, ограничивающий доступ файлами, созданными приложением.

Сохрани пароль restic отдельно от этого компьютера, например в менеджере
паролей. Без него восстановить бекап нельзя. Не генерируй новый пароль
для существующего репозитория; при переустановке верни сохранённый.

Первый запуск автоматически создаёт зашифрованный репозиторий:

```bash
sudo systemctl start restic-backups-sync.service
journalctl -u restic-backups-sync.service -n 50 --no-pager
systemctl list-timers restic-backups-sync.timer
restic-sync snapshots
restic-sync restore latest --target "$HOME/Sync-restored"
```

`restic-sync` — штатная обёртка с теми же путями к секретам и репозиторию.
Восстанавливай сначала в отдельную папку, не поверх рабочего `Sync`.

## Переустановка laptop с main

**Disko стирает весь SSD, указанный в `laptop/system/disk-config.nix`, включая
существующую Windows.** Создаёт ESP 2 GiB и зашифрованный ZFS, оставляет около
100 GiB под Windows. Сначала сделай резервную копию и проверь целевой диск.
Обычный rebuild диск не переразмечает; уменьшить существующий ZFS на месте нельзя.

Загрузи ноутбук с NixOS live-ISO, подключи сеть и обеспечь SSH-доступ root.
Следующие команды выполняются на `main` в Bash из корня репозитория;
замени `<ip>` адресом ноутбука:

```bash
TARGET='root@<ip>'
ssh "$TARGET" 'hostname; lsblk -o NAME,SIZE,FSTYPE,MOUNTPOINTS,MODEL; readlink -f /dev/disk/by-id/nvme-Micron_MTFDHBA512QFD_20432B2E2878'
ssh-copy-id "$TARGET"
ssh "$TARGET" 'nixos-generate-config --no-filesystems --show-hardware-config' \
  > laptop/system/hardware-configuration.nix

P=$(nix build .#nixosConfigurations.laptop.config.system.build.diskoScript --print-out-paths --no-link)
nix copy --to "ssh://$TARGET" --no-check-sigs "$P"
```

Запуск разметки; пароль ZFS — не менее 8 символов, не записывай его в команду:

```bash
read -r -s -p 'Пароль ZFS: ' PASSPHRASE; printf '\n'
printf '%s\n%s\n' "$PASSPHRASE" "$PASSPHRASE" | ssh "$TARGET" "$P"
unset PASSPHRASE
```

Только после успешной разметки и монтирования `/mnt`:

```bash
nix run github:nix-community/nixos-anywhere -- \
  --flake .#laptop --phases install,reboot --target-host "$TARGET"
```

Фаза `reboot` экспортирует пул. Если перезагружаешь live-систему вручную,
сначала выполни **на ноутбуке** `umount /mnt/boot` и `zpool export zroot`:
иначе `forceImportRoot = false` не позволит загрузиться с пулом, оставшимся
импортированным под hostid установщика.

Windows устанавливай в свободное место, не форматируя EFI и ZFS.
Secure Boot в этом конфиге не настроен. Рабочую копию в `~/config` после
установки нужно разместить самостоятельно.

### Особенность main

`main/system/disk-config.nix` сохраняет таблицу разделов (`destroy = false`),
но не описывает ZFS-раздел и ESP. Это **не готовый сценарий установки с нуля**:
перед переустановкой нужно определить существующие разделы, подключить нужный
раздел к пулу в disko и учесть монтирование ESP. Не применяй к этому диску
разметку ноутбука — рядом находится Windows.

## Контейнеры

На хостах используется rootless Podman; `docker` — совместимая команда,
Compose — `podman-compose`. Конфиг: `common/system/podman.nix`.

- Docker API: `unix://$XDG_RUNTIME_DIR/podman/podman.sock`.
  После изменения окружения перелогинься; проверка сокета —
  `systemctl --user status podman.socket`.
- `~/.local/share/containers` сохраняется на ZFS dataset `zroot/docker`,
  смонтированном в `/var/lib/docker`. Старые данные Docker автоматически не импортируются.
- `keep-id` включается только для отдельных сервисов через `userns_mode` в Compose.
- `:U` у bind mount рекурсивно меняет владельцев файлов на хосте.
- Данные PostgreSQL храни на Linux-ФС, не NTFS.

## Песочница приложений

AyuGram и Discord Phoenix запускаются через [nix-bwrapper](common/system/sandbox/default.nix).
Весь профиль `~/.bwrapper/<профиль>` сохраняется в `/persistent`, включая `cache`.
Приложение видит свои `config`, `local` и `cache` как `~/.config`, `~/.local` и `~/.cache`
через симлинки на реальные пути `~/.bwrapper/<профиль>/{config,local,cache}` — так
порталы (`OpenFile` / `OpenDirectory`) видят совпадающий с хостом путь по файловому
дескриптору. Приватный `/tmp` приложения лежит в `$XDG_RUNTIME_DIR/sandbox-<id>/tmp`
(`0700`), а из сокетов пробрасываются только активный `$WAYLAND_DISPLAY`, `pulse/native`
и клиентский `pipewire-0` (без `pipewire-0-manager`).
Для передачи файлов работают перетаскивание и системный диалог выбора.
У AyuGram есть доступ на чтение и запись к `~/Downloads/AyuGram Desktop`.
Путь внутри песочницы совпадает с путём в Dolphin. Остальные файлы в
`~/Downloads` скрыты.

Для новых загрузок выбери в AyuGram папку по умолчанию. Файлы, скачанные
до подключения папки, могут остаться в
`~/.bwrapper/ayugram/local/share/AyuGramDesktop/tdata/temp_data` и продолжают
открываться из чата.

Чтобы перенести старые загрузки в `~/Downloads/AyuGram Desktop`, полностью
закрой AyuGram и выполни `bash ~/config/common/system/telegram/restore-downloads.sh`.
Скрипт сохраняет время изменения, добавляет номер при совпадении имён и оставляет
в `temp_data` ссылки на перенесённые файлы для открытия из чата.

| Приложение | Профиль | ID для systemd | `process_name` в TUN |
|---|---|---|---|
| AyuGram | `ayugram` | `com.ayugram.desktop` | `AyuGram` |
| Discord Phoenix | `discord` | `com.discord.libdiscord` | `discord-phoenix` |

Для обновления Discord и плагинов запусти `nix flake update sunbird sunbird-plugins`.
nix-obtainium скачивает архив Sunbird и каталог внешних плагинов `external.json`.
Включай плагины в списке `plugins` в [home.nix](common/system/discord-phoenix/home.nix).
Nix берёт URL и хеши внешних плагинов из каталога, остальные плагины — из архива.
Версию, адрес и хеш Phoenix для сборки через Nixcord задаёт `discord.json` из архива.

Меню и панель Plasma используют `com.discord.libdiscord.desktop`. Home Manager
управляет этим ярлыком в `~/.local/share/applications`, где мог остаться локальный
ярлык Sunbird. При первом переключении прежний файл сохраняется с суффиксом `.backup`.

Phoenix с `--secrets file` хранит токен без шифрования в `secrets.json` с правами
`0600`. В песочнице путь на хосте — `~/.bwrapper/discord/local/share/discord-phoenix/secrets.json`.
У клиента вне песочницы — `~/.local/share/discord-phoenix/secrets.json`.
Доступа к записям KeePassXC у песочницы нет.

### Подключение приложения

```nix
environment.systemPackages = [ (pkgs.sandbox.app pkgs.ayugram-desktop) ];
```

Команды меню и действий из `.desktop` выполняются внутри песочницы. ID берётся из имени
единственного ярлыка или его `StartupWMClass`, если значение имеет вид `com.example.App`.
Запасной вариант строится из имени пакета. Имя профиля по умолчанию — `meta.mainProgram`
в нижнем регистре.

- Явные параметры можно задать через `pkgs.sandbox.app { app = { package = …; id = …; bwrapPath = …; }; }`.
  Там же доступны параметры nix-bwrapper, например `mounts.readWrite`, `dbus.session.talks`
  и `fhsenv.bwrap.additionalArgs` для отдельных устройств.
- Автозапуск задавай через `xdg.autostart.entries` Home Manager. Встроенный автозапуск
  может записать нерабочий `flatpak run …`.
- X11 выключен. Для приложения без Wayland можно включить `sockets.x11 = true`
  и запускать одну копию из-за общего сокета xwayland-satellite.
- Вложенные user namespaces отключены по умолчанию. Для Electron/Chromium-приложений,
  которым нужен собственный sandbox, включи `fhsenv.opts.allowNestedUserNamespaces = true`.

### Сеть и диагностика

Все запуски одного приложения используют общее сетевое пространство. Наружу работает
IPv4. Локальные диапазоны закрыты [правилами nftables](common/system/sandbox/nft-rules).
`pasta` пересылает запросы с виртуального адреса `dnsForward` первому DNS-серверу
хоста. Исключение в nftables действует только для TCP и UDP на портах 53 и 853.

В правилах Throne используй имя команды приложения из таблицы. Для обычной
и AVX2-сборки оно одинаковое. Сетевые соединения на хосте открывает служба `pasta`.
Для диагностики смотри `process_name` в журнале sing-box. Колонка `comm` в `ps`
может показывать `pasta` или имя с суффиксом `.avx2`.
Если пропала сеть, перезапусти только `systemctl --user restart sandbox-pasta@<id>`.
Остановка `sandbox-net@<id>` отделит новые запуски от работающей копии.

Для проверки изоляции, одновременных запусков, восстановления сети и FileTransfer
выполни `bash ~/config/common/system/sandbox/check.sh` в сеансе Plasma.

После `nh os switch` обёртка подключается к уже работающей сети приложения.
Запущенная `pasta` сохраняет соединения и прежнее имя до перезапуска службы.
Повторно переносить данные действующего профиля не нужно.

### Первый перенос данных

Закрой оба приложения перед `nh os switch`. После переключения и до первого запуска
скопируй данные, сохранив ссылки на плагины Sunbird, которые создал Home Manager.

```sh
old=~/.local/share/discord-phoenix
new=~/.bwrapper/discord/local/share/discord-phoenix
mkdir -p ~/.bwrapper/ayugram/local/share ~/.bwrapper/discord/local/state "$new/sunbird-nix"
rsync -a ~/.local/share/AyuGramDesktop ~/.bwrapper/ayugram/local/share/
rsync -a ~/.local/state/discord-phoenix ~/.bwrapper/discord/local/state/
rsync -a --exclude=/sunbird-nix/ "$old/" "$new/"
cp "$old/sunbird-nix/plugins.json" "$new/sunbird-nix/"
```

Проверь вход и настройки плагинов до удаления старых каталогов.

## Syncthing

GUI: `http://127.0.0.1:8384`. В `common/system/sync/default.nix` включены только
пользовательская служба и трей. Устройства, папки и исключения настраиваются
в GUI; декларативного `.stignore` для OMP сейчас нет.

- Для `~/.omp` до включения синхронизации задай исключения: не переноси сессии,
  историю, SQLite-базы и runtime-состояние. `~/config` обновляй через Git.
- Для Minecraft: `main` — `/mnt/data/Games/Minecraft/Prism/instances`,
  `laptop` — `~/.local/share/FreesmLauncher/instances`. Включи Ignore Permissions
  на обеих сторонах из-за NTFS на ПК. Эти данные на NTFS не покрываются ZFS-снапшотами.
- Перед сменой устройства закрой игру и дождись синхронизации.
  Удаления распространяются между устройствами; живые миры безопасно не объединяются.

## SSH

- `common/system/ssh/default.nix` задаёт ссылки
  `~/.ssh/config` и `~/.ssh/known_hosts`
  на одноимённые файлы в `~/Sync/SSH` через `mkOutOfStoreSymlink` для обоих хостов.
  Содержимое файлов не попадает в Git или Nix store.
  Общий `cli.nix` этих ссылок не содержит; в агентскую VM они не подключаются.
- На новом устройстве дождись синхронизации `~/Sync/SSH` перед использованием SSH.
  Права: каталог `0700`, файлы `0600`.
- `authorized_keys`, `known_hosts.old`, `agent/` и `cherrygitops` остаются локальными.
  Приватные ключи этими ссылками не синхронизируются.
- Любой `ssh` пользователя (git, sshfs, `sshm`, IDE) через `Match exec` в
  `/etc/ssh/ssh_config` запускает `keepass-unlock`: при заблокированной базе открывается окно
  разблокировки KeePassXC. При отмене ssh продолжает без ключей и не проходит аутентификацию.
- Ключи живут только в KeePassXC. После разблокировки публичные части ключей агента
  выгружаются в `/run/user/$UID/ssh-keys/<отпечаток>.pub` (tmpfs), а Host в config
  указывает `IdentityFile /run/user/%i/ssh-keys/…` и `IdentitiesOnly yes`. Выгрузку делает тот же
  `keepass-unlock` перед каждым подключением.
- `sshi user@ip <name>`: один вход по init-паролю → ключ из fzf → вход по ключу,
  выключение пароля, порт 2222 → вход на 2222, закрытие 22 → запись Host. Если 2222
  недоступен (фаервол провайдера), остаётся 22.
- `ssha user@ip <name> [-a] [-p порт=2222]`: уже настроенный сервер — ключ из fzf (с `-a` ssh
  сам перебирает ключи агента), одно подключение для проверки, запись Host. Сервер не меняется.

## KeePassXC

Конфиг: `common/system/keepassxc.nix`. Штатный модуль Home Manager включает
автозапуск, браузерную интеграцию и Secret Service; KeePassXC-Browser устанавливается
в Firefox. INI обновляет уже подключённый plasma-manager, оставляя его изменяемым.
KWallet отключён в настройках KDE, Secret Service API и PAM (`login`, `kde`, `sddm`).

- Базу создай или перенеси в `~/Sync/KeePassXC/Passwords.kdbx`, мастер-пароль задай
  в KeePassXC. Пароль и содержимое базы не должны попадать в Nix-конфиг или store.
- `~/.local/share/keepassxc` декларативно ссылается на `~/Sync/KeePassXC` целиком:
  атомарное сохранение базы не заменит ссылку отдельным файлом.
- `Sync`, `.config` и `.local` уже сохраняются через impermanence; отдельный bind mount
  на каталог-ссылку не нужен. Состояние KeePassXC остаётся локальным в `.config/keepassxc`.
- Один раз в настройках базы → Secret Service Integration создай/выбери отдельную
  группу для выдаваемых приложениям секретов. Эта настройка хранится внутри
  зашифрованной базы; до её создания и разблокировки хранилище недоступно.
- Старый KWallet не удаляется и автоматически не импортируется. Перед переходом
  проверь нужные секреты. После применения конфигурации перелогинься.
- Дождись синхронизации перед открытием базы на другом устройстве; конфликты
  Syncthing не удаляй без проверки. Синхронизация не заменяет резервную копию.

## GPU Screen Recorder

`gsr-ui` запускает 10-минутный буфер при входе в Plasma. Сам GSR, без захвата
клавиатуры, обрабатывает левый `Alt+Z` (оверлей) и левый `Ctrl+Num+0`
(сохранение повтора в `~/Videos/Replays`). Хоткеи скриншотов остаются в Plasma.
Первая аудиодорожка — общий звук приложений без микрофона, вторая — микрофон.
Неизвестные приложения идут в `Other apps`.

Для AyuGram и Phoenix GSR смотрит на `application.name` потока PipeWire, а при его
отсутствии на `node.name`. Список активных потоков во время звонка можно увидеть
через `gpu-screen-recorder --list-application-audio`. При смене имени добавь его
в дорожку приложения и в исключения `Other apps` в секциях `record` и `replay`.

`~/.config/gpu-screen-recorder/config_ui` ссылается на `<хост>/home/gpu-screen-recorder.json`,
как настройки VSCode: изменения из GUI сразу попадают в файл репозитория.
При первом применении Home Manager сохраняет отличающийся локальный файл
в `config_ui.backup`. Не коммить ключи стриминга, если добавишь их через GUI.

## Графика laptop

Встроенный экран подключён к AMD, HDMI — к NVIDIA. Запуск на дискретной карте:
`nvidia-offload <команда>`. PCI-адреса и драйвер заданы в `laptop/system/gpu.nix`;
при смене железа или режима GPU в BIOS их нужно перепроверить.
После изменений графики проверяй запрос пароля ZFS, сон/пробуждение и HDMI на ноутбуке.
