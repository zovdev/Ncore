# Ncore

**RU** | [EN](README_ENG.md) | [DOCUMENTATION](DOCUMENTATION.md)

Ncore: высокопроизводительная асинхронная библиотека для работы с Telegram API через собственную реализацию MTProto 2.0. Скорость критичных участков обеспечивают компилируемые Cython-модули сериализации TL и шифрования AES-IGE-256 / AES-CTR-256, а весь интерфейс библиотеки построен на asyncio.

## Основные сведения

- Версия: 0.9.888
- TL-схема: layer 237
- Python: от 3.10 до 3.14 (включая 3.14t)
- Зависимости: msgpack
- Репозиторий: https://github.com/zovdev/Ncore
- Лицензия: Apache License 2.0

## Ключевые возможности

- Роутер команд с типизированными аргументами `int`, `str`, `float`, `bool`: теги в шаблоне команды превращаются в готовые именованные параметры обработчика, поддерживаются обязательные и опциональные аргументы, настраиваемые префиксы, регистронезависимое сопоставление и асинхронные фильтры.
- Апдейты приходят в обработчик объектами классов событий с типизированными свойствами: `event.message`, `event.pts`, `event.client`, `event.raw_update`, без ручного разбора словарей.
- Поддержка free-threaded Python (`3.13t` / `3.14t` без GIL): Cython-модули сериализации TL и шифрования освобождают GIL и потокобезопасны для параллельной работы в реальных потоках ОС.
- Метод `event.answer()`: адресат ответа вычисляется по данным самого апдейта, включая пользователей, чаты и форумы-топики, без ручного построения input peer.
- Прямой доступ ко всей TL-схеме layer 237 через `client.invoke()`: запрос описывается обычным словарём, ответ возвращается типизированным объектом.
- Конструкторы клавиатур `InlineKeyboard` и `ReplyKeyboard` со всеми типами кнопок текущего слоя схемы и стилями кнопок.
- Соединение: прямое TCP-подключение, SOCKS5, HTTP(S) CONNECT, MTProxy (простая обфускация, dd-padded, ee с Fake-TLS), а также собственный WebProxy-транспорт, маскирующий MTProto под браузерный HTTPS/WebSocket трафик.
- Сессия в одном msgpack-файле, привязанном к токену бота: первичная авторизация и миграция между дата-центрами выполняются автоматически, поддерживается режим без записи на диск.
- Одна внешняя зависимость: `msgpack`.

## Установка

```bash
pip install Ncore
```

Сборка из исходников (требуются Cython и компилятор C):

```bash
git clone https://github.com/zovdev/Ncore.git
cd Ncore
pip install .
```

## Минимальный эхо-бот

```python
from Ncore import Client, Router
from Ncore.types import EventType

client = Client(
    api_id=123456,
    api_hash="0123456789abcdef0123456789abcdef",
    bot_token="123456789:AAExampleToken",
)

router = Router()


@router.add(EventType.NewMessage)
async def echo(event):
    if event.message.out:
        return
    await event.answer(event.message.message)


client.run(router=router)
```

## Лицензия

Проект распространяется по Apache License 2.0, полный текст находится в файле [LICENSE](LICENSE).
