# Pulse — Офлайн Bluetooth + NFC мессенджер

Офлайн-мессенджер для **iOS** и **Android** без интернета и мобильной связи.

## Возможности
- **Автовыбор транспорта**:
  - **iPhone ↔ iPhone**: `MultipeerConnectivity` (автопоиск, высокая скорость, текст + фото + группы).
  - **iPhone ↔ Android** и **Android ↔ Android**: `Bluetooth Low Energy (BLE)` через единый GATT-протокол.
- **Добавление по NFC**:
  - **Android**: HCE (эмуляция NDEF-метки с профилем) + Reader Mode.
  - **iOS**: `CoreNFC` чтение профиля (`pulsebt://add?id=...&name=...&avatar=...`).
- **4 вкладки**: Рядом (Радар), Чаты (1-на-1 и группы), Общий эфир (локальная комната), Настройки.
- **Фичи чата**: статусы доставки (`✓` / `✓✓`), фото (Multipeer), самоуничтожающиеся сообщения, очистка чата одной кнопкой, создание групп.
- **Дизайн**:
  - **iOS**: Тёмный минимализм + **Liquid Glass**.
  - **Android**: Тёмный минимализм + переключатель на **Material You** в настройках.

## Общий BLE-протокол
- **Service UUID**: `A1B2C3D4-E5F6-47A8-9B0C-1D2E3F4A5B6C`
- **Message Characteristic UUID**: `A1B2C3D4-E5F6-47A8-9B0C-1D2E3F4A5B6D`
- **Формат пакета**: JSON (UTF-8) `{ "t": "msg|ack|group", "id": "...", "from": "...", "name": "...", "chat": "global|<peerId>|<groupId>", "body": "...", "ttl": 0 }`

## Сборка `.ipa` и `.apk` через GitHub Actions
1. Создай репозиторий на GitHub и загрузи туда эту папку.
2. Открой вкладку **Actions** → **Build Pulse (iOS IPA & Android APK)**.
3. Скачай артефакты:
   - `Pulse-iOS-unsigned-ipa` — неподписанный `.ipa` (подпиши своим сертификатом через ESign / Sideloadly / AltStore / TrollStore).
   - `Pulse-Android-apk` — готовый `.apk`.
