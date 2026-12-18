# mucke (доработанный форк)

<p align="center">
<img src="src/android/app/src/main/res/mipmap-xxxhdpi/ic_launcher.png" width="144px"/>
<br>
Доработанная версия офлайн-музыкального плеера <a href="https://github.com/moritz-weber/mucke">moritz-weber/mucke</a> с улучшенным управлением в шторке уведомлений, поддержкой Android 13–16 (включая OriginOS / Vivo), быстрым дизлайком, лайком в одно нажатие и доработками для Bluetooth-наушников и умных часов.
</p>

## Что доработано в этой версии

1. **Уведомления на Android 13–16 (включая Vivo / OriginOS):**
   - Добавлено разрешение `POST_NOTIFICATIONS` в манифест и запрос разрешения на уведомления при первом запуске приложения.
   - В шторку `MediaStyle` передаётся расширенный набор из 5 кнопок (`♡/♥`, `⏮`, `▶/⏸`, `⏭`, `👎`) через локально пропатченный пакет `src/third_party/audio_service` с поддержкой кастомных `PendingIntent`-действий (`toggle_like`, `dislike`).

2. **Лайк и дизлайк в одно нажатие:**
   - Кнопка лайка (`♡`/`♥`) в плеере и в шторке уведомлений переключает оценку сразу между `0` и `3` (`MAX_LIKE_COUNT`) без многократных нажатий.
   - Кнопка дизлайка (`👎`) в шторке уведомлений в одно нажатие обнуляет лайк (если он был), выставляет треку уровень блокировки `blockLevel = 3` («Всегда исключать эту песню», сам аудиофайл на устройстве **не удаляется**), сразу убирает его из текущей очереди и переключает плеер на следующий трек.

3. **Управление с Bluetooth-наушников и умных часов:**
   - В `AudioPlayerDataSourceImpl.seekToPrevious()` убрана 3-секундная перемотка на начало текущего трека и исправлено переключение `⏮`/`⏭` на границах загруженного окна очереди (`LOAD_MAX = 6`) и в режиме `LoopMode.all`.
   - На `MediaSessionCompat` выставлены флаги `FLAG_HANDLES_MEDIA_BUTTONS | FLAG_HANDLES_TRANSPORT_CONTROLS | FLAG_HANDLES_QUEUE_COMMANDS`, добавлены `ACTION_SKIP_TO_PREVIOUS` / `ACTION_SKIP_TO_NEXT` в `AUTO_ENABLED_ACTIONS`, сессия и foreground-сервис остаются активными на паузе (`androidStopForegroundOnPause: false`), `KEYCODE_MEDIA_PLAY` и `KEYCODE_MEDIA_PAUSE` обрабатываются раздельно, убран лишний бит кастомных действий из `PlaybackStateCompat.actions` и устранён дрейф позиции на паузе.

4. **Автозапуск при переключении трека:**
   - Переключение на следующий или предыдущий трек (кнопками в плеере, свайпом по обложке, из шторки уведомлений или с гарнитуры) автоматически запускает воспроизведение, даже если предыдущий трек стоял на паузе.

5. **Закрытие плеера при смахивании из «Недавних»:**
   - При удалении приложения из списка недавно использованных (`onTaskRemoved()` и `android:stopWithTask="true"`) воспроизведение ставится на паузу, foreground-уведомление полностью снимается (`STOP_FOREGROUND_REMOVE`), `MediaSession` деактивируется и `AudioService` останавливается. При обычном сворачивании приложения или блокировке экрана фоновое воспроизведение продолжает работать.

## Базовые возможности mucke

- Взвешенное перемешивание (`ShuffleMode.plus`): треки с лайком звучат чаще.
- Гибкие уровни исключения треков (`blockLevel` 0–3): не исключать, исключать при перемешивании всех песен, при любом перемешивании или всегда.
- Связывание треков (`link_prev` / `link_next`), чтобы композиции шли друг за другом даже в режиме перемешивания.
- Умные плейлисты (SmartList) с фильтрацией и сортировкой по библиотеке.
- Настраиваемая стартовая страница.

## Превью интерфейса (базовая версия)

<img src="metadata/en-US/images/phoneScreenshots/1.png" width="18%" />&nbsp;<img src="metadata/en-US/images/phoneScreenshots/2.png" width="18%" />&nbsp;<img src="metadata/en-US/images/phoneScreenshots/3.png" width="18%" />&nbsp;<img src="metadata/en-US/images/phoneScreenshots/4.png" width="18%" />&nbsp;<img src="metadata/en-US/images/phoneScreenshots/5.png" width="18%" />

## Сборка APK

Исходный код Flutter-проекта находится в каталоге [`src`](src). Ключи подписи (`key.properties`, `*.jks`, `*.keystore`) и локальные настройки SDK (`src/android/local.properties`) исключены из Git в [`.gitignore`](.gitignore).

```bash
cd src
flutter pub get
flutter build apk --release --flavor github --split-per-abi --target-platform android-arm64 --dart-define=PACKAGE_NAME=rocks.mucke.github
```

Готовые сборки также можно публиковать в разделе **Releases** на GitHub.

## Оригинальный проект и благодарности

- Оригинальный проект: [moritz-weber/mucke](https://github.com/moritz-weber/mucke).
- Благодарности от автора оригинала: [@maxxs.arts](https://www.instagram.com/maxxs.arts/) за логотип, а также разработчикам зависимостей [ryanheise](https://github.com/sponsors/ryanheise) (`audio_service` / `just_audio`), [simolus3](https://github.com/sponsors/simolus3) (`drift`) и [Baseflow](https://github.com/sponsors/Baseflow) (`permission_handler`).

## Лицензия

Проект распространяется под лицензией **GNU General Public License v3.0** — подробности в файле [LICENSE.md](LICENSE.md).
