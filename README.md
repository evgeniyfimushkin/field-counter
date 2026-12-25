# Field Counter

Мобильный дневник практики для Android и iOS. Дневные счётчики, накопительный прогресс по упражнениям и итоги за выбранный период. Данные хранятся на устройстве.

[Скачать APK для Android](https://github.com/evgeniyfimushkin/field-counter/releases/latest/download/field-counter.apk) · [История выпусков](https://github.com/evgeniyfimushkin/field-counter/releases)

Версия для iPhone пока не опубликована.

## С чего начать

Установите Flutter 3.47.2 с Dart 3.13, Android SDK 36 или Xcode для iOS. Для всех проверок также нужны Node.js 22 и Python 3 с jsonschema. Команды выполняются из корня проекта в активированном окружении Python.

```sh
python3 -m pip install 'jsonschema>=4.18,<5'
tool/check.sh
flutter run
```

Android для локальной проверки — `flutter build apk --debug`. На Mac с Xcode для симулятора — `flutter build ios --simulator --debug`. Тестовые сборки не предназначены для публикации. Для установки поверх отладочной версии сначала сделайте полную резервную копию, затем удалите отладочную версию и восстановите данные в подписанной сборке. Не переходите между разными ключами без резервной копии.

Откройте «Библиотека» → «Импорт JSON», вставьте [пример](examples/field-counter-pack.json) и отметьте упражнения на день. Комментарии заполняются по значку у даты и в «Итогах». Через настройки можно выгрузить полную копию. В ней есть личные данные в открытом виде.

## Документация

- [OpenSpec и критерии приёмки](openspec/README.md) · [План](openspec/roadmap.md) · [ADR](docs/decisions/README.md)
- [Устройство приложения и базы](docs/architecture.md) · [Дизайн](docs/design-system.md)
- [JSON v1](schemas/v1/library.schema.json) · [Примеры](examples/) · [Скилл импорта](.agents/skills/field-counter-import/SKILL.md)

## Обновления

Прямой Android APK проверяет последний стабильный GitHub Release. Тег вида `v1.2.3`, файл `field-counter.apk`, SHA-256 в метаданных GitHub. Идентификатор приложения и сертификат сохраняются, номер сборки растёт. Системный установщик может потребовать разрешения и подтверждения. Для Google Play потребуется отдельный вариант без REQUEST_INSTALL_PACKAGES. В iOS обновления контролирует TestFlight. Для перехода к конкретной бете требуется TESTFLIGHT_CODE при сборке.

GitHub Actions собирает неподписанный APK. [Подпись и выпуск Android](docs/android-release.md) выполняются отдельно.

## Проверка на эмуляторе

Когда подключён один тестовый Android-эмулятор, запустите `flutter test integration_test/phone_test.dart`. Сценарий записывает результат в отдельную временную базу и проверяет повторное открытие. Используйте тестовое устройство без ценных данных.
