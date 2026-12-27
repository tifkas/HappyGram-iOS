# HappyGram iOS

## Загрузка на GitHub
1. Add file → Upload files: перетащите папку `iOS`. Commit changes.
2. Add file → Create new file: имя `.github/workflows/ios.yml`, содержимое из одноимённого файла архива. Commit changes.

## Сборка
Actions → iOS → Run workflow (или запустится сама). Дождитесь зелёной галочки.

## Скачать IPA
Откройте запуск → Artifacts → HappyGram-ipa (нужен вход в GitHub). Скачается zip, внутри HappyGram.ipa.

## Установка
IPA не подписан. С компьютера: Sideloadly. Без компьютера: платный аккаунт Apple Developer и TestFlight (нужна отдельная настройка подписи).
