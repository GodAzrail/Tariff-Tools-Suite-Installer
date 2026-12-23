# Tariff Tools Suite — Установщик и автообновление

Установщик для браузерного расширения [Tariff Tools Suite](https://github.com/GodAzrail/Tariff-Tools-Suite) (ветка `main`).

## Способ 1. Программа в трее (`TariffToolsUpdater.exe`)

Подходит для обычных компьютеров, где разрешён запуск `.exe`.

1. Скачайте `TariffToolsUpdater.exe` из [последнего релиза](https://github.com/GodAzrail/Tariff-Tools-Suite-Installer/releases/latest/download/TariffToolsUpdater.exe) (или из корня этого репозитория).
2. Запустите `TariffToolsUpdater.exe`. При первом запуске программа скачает расширение в `%LocalAppData%\TariffToolsSuite\extension` и откроет окно с пошаговой инструкцией.
3. Добавьте папку в браузер один раз (см. раздел ниже).
4. При закрытии окна программа остаётся в трее, проверяет новые коммиты (`git push`) каждые 10 минут и автоматически обновляет файлы на диске. После уведомления об обновлении нажмите значок обновления (`↻`) на карточке расширения или перезапустите браузер.

---

## Способ 2. Консоль PowerShell (для доменных ПК)

Подходит для компьютеров с запретом на установку и запуск сторонних программ. Используются только встроенные средства Windows без прав администратора.

### Разовая установка или ручное обновление из интернета

Откройте PowerShell и выполните:

```powershell
irm "https://raw.githubusercontent.com/GodAzrail/Tariff-Tools-Suite-Installer/main/install.ps1" | iex
```

Скрипт скачает архив ветки `main` из `GodAzrail/Tariff-Tools-Suite`, распакует файлы расширения в `%LocalAppData%\TariffToolsSuite\extension`, скопирует путь к папке в буфер обмена и выведет инструкцию. Повторный запуск этой же команды проверит последний коммит и обновит файлы.

### Установка с автообновлением через Планировщик заданий Windows

Чтобы проверка обновлений работала в фоне каждые 15 минут без `.exe`:

```powershell
$env:TTS_ACTION="RegisterTask"; irm "https://raw.githubusercontent.com/GodAzrail/Tariff-Tools-Suite-Installer/main/install.ps1" | iex
```

Задача создаётся от имени текущего пользователя (`TariffToolsSuiteAutoUpdate`), права администратора не требуются. Отключить автообновление:

```powershell
$env:TTS_ACTION="UnregisterTask"; irm "https://raw.githubusercontent.com/GodAzrail/Tariff-Tools-Suite-Installer/main/install.ps1" | iex
```

### Запуск из локальной папки или `git clone`

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\install.ps1
```

Полезные ключи `install.ps1`:
- `-Action Check` — только проверить наличие нового коммита.
- `-Action Update` — обновить файлы без повторного показа полной инструкции.
- `-Action RegisterTask -IntervalMinutes 10` — создать фоновую задачу проверки каждые 10 минут.
- `-InstallDir "C:\Путь\К\Папке"` — указать свою папку вместо `%LocalAppData%\TariffToolsSuite\extension`.
- `-Force` — перекачать файлы принудительно, даже если коммит не менялся.

---

## Как добавить расширение в браузер (один раз)

1. Откройте страницу расширений:
   - **Google Chrome:** `chrome://extensions/`
   - **Яндекс.Браузер:** `browser://extensions/`
   - **Microsoft Edge:** `edge://extensions/`
2. Включите тумблер **«Режим разработчика»** (в правом верхнем углу).
3. Нажмите **«Загрузить распакованное расширение»**.
4. Вставьте путь к папке (`%LocalAppData%\TariffToolsSuite\extension`) и выберите её.

Путь к папке менять нельзя: к нему привязан ID расширения в браузере и сохранённые настройки.

---

## Сборка `.exe` из исходников

Встроенный компилятор .NET Framework 4.x (`csc.exe`, присутствует в Windows 10/11):

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\build.ps1
```
