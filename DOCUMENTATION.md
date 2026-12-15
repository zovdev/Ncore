# Ncore: документация

**RU** | [EN](DOCUMENTATION_ENG.md) | [README](README.md)

## Содержание

- [Быстрый старт](#быстрый-старт)
- [Клиент](#клиент)
  - [Конструктор](#конструктор)
  - [run, start, idle, stop](#run-start-idle-stop)
  - [invoke](#invoke)
  - [send_message](#send_message)
  - [chat_join_approved](#chat_join_approved)
  - [Сессии](#сессии)
  - [Прокси](#прокси)
  - [Middleware](#middleware)
  - [Обработка апдейтов](#обработка-апдейтов)
  - [Логирование](#логирование)
- [Роутер](#роутер)
  - [Конструктор роутера](#конструктор-роутера)
  - [Регистрация обработчиков](#регистрация-обработчиков)
  - [Шаблоны команд](#шаблоны-команд)
  - [Фильтры](#фильтры)
  - [Приоритет обработчиков](#приоритет-обработчиков)
- [События](#события)
  - [EventType и связка с классами](#eventtype-и-связка-с-классами)
  - [NcoreUpdateNewMessage](#ncoreupdatenewmessage)
  - [Message](#message)
  - [NcoreUpdateBotChatInviteRequester](#ncoreupdatebotchatinviterequester)
  - [NcoreRawUpdate](#ncorerawupdate)
- [Клавиатуры](#клавиатуры)
  - [InlineKeyboard](#inlinekeyboard)
  - [ReplyKeyboard](#replykeyboard)
  - [Стили кнопок](#стили-кнопок)
- [Экспорты пакета](#экспорты-пакета)

## Быстрый старт

Предполагается, что библиотека установлена (см. README), а `api_id` и `api_hash` получены на my.telegram.org, токен бота у @BotFather.

Пример ниже: полный работающий бот. `Client` хранит параметры подключения, `Router` собирает обработчики, обработчик без шаблона команды вызывается для каждого нового сообщения, `client.run()` подключается к Telegram и блокирует поток до остановки по Ctrl+C. При первом запуске библиотека сама получает auth_key и авторизует бота по токену.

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

Две точки входа:

- `client.run(...)`: блокирующий запуск для обычных скриптов
- `client.start(...)`: асинхронный запуск, применяется в паре с `await client.idle()`

Обработка команд с типизированными аргументами описана в разделе [Роутер](#роутер).

## Клиент

### Конструктор

```python
from Ncore import Client

client = Client(
    api_id,
    api_hash,
    bot_token,
    loop=None,
    connection=Connect(),
    storagename="storage",
    device_model="Ncore python",
    system_version="10.0",
    app_version="4.0",
    system_lang_code="ru",
    lang_pack="tdesktop",
    lang_code="ru",
)
```

| Параметр | Тип | По умолчанию | Описание |
|---|---|---|---|
| `api_id` | `int` | обязателен | идентификатор приложения |
| `api_hash` | `str` | обязателен | хеш приложения |
| `bot_token` | `str` | обязателен | токен бота |
| `loop` | `AbstractEventLoop` | `None` | собственный event loop, иначе создаётся при запуске |
| `connection` | `Connect` | `Connect()` | транспортное соединение, `Connect(("host", port))` задаёт адрес дата-центра |
| `storagename` | `str` | `"storage"` | путь к файлу сессии, `":memory:"` или пустая строка отключают запись на диск |
| `device_model` | `str` | `"Ncore python"` | модель устройства для initConnection |
| `system_version` | `str` | `"10.0"` | версия системы для initConnection |
| `app_version` | `str` | `"4.0"` | версия приложения для initConnection |
| `system_lang_code` | `str` | `"ru"` | код языка системы |
| `lang_pack` | `str` | `"tdesktop"` | языковой пакет |
| `lang_code` | `str` | `"ru"` | код языка клиента |

### run, start, idle, stop

```python
client.run(
    router=None,
    handle_updates=None,
    proxy=None,
    load_updates=False,
)
```

Блокирующий запуск: создаёт event loop (если не был передан), вызывает `start()` и работает до остановки по Ctrl+C, после чего корректно закрывает сессию.

```python
await client.start(
    router=None,
    handle_updates=None,
    proxy=None,
    load_updates=False,
)
```

Асинхронный запуск: подключение, авторизация при первом старте, отправка `updates.getState`. Применяется в паре с `idle()`.

Параметры `run` и `start`:

| Параметр | Тип | По умолчанию | Описание |
|---|---|---|---|
| `router` | `Router` | `None` | роутер с зарегистрированными обработчиками; без него входящие апдейты не обрабатываются |
| `handle_updates` | `callable` | `None` | замена стандартной обработки апдейтов, см. [Обработка апдейтов](#обработка-апдейтов) |
| `proxy` | `str` | `None` | URL прокси, форматы см. [Прокси](#прокси) |
| `load_updates` | `bool` | `False` | параметр принят сигнатурой, в текущей версии не используется |

`await client.idle()` приостанавливает корутину до вызова `stop()`.
`await client.stop()` останавливает сессию, отменяет фоновые задачи и закрывает соединение.

Асинхронный вариант запуска целиком:

```python
import asyncio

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
    await event.answer(event.message.message)


async def main():
    await client.start(router=router)
    await client.idle()


asyncio.run(main())
```

### invoke

```python
result = await client.invoke(
    query,
    timeout=15,
    retrying=3,
    retry_delay=1.5,
)
```

Отправляет произвольный метод TL-схемы layer 223. Ключ `"_"` словаря содержит имя метода, остальные ключи являются параметрами метода.

| Параметр | Тип | По умолчанию | Описание |
|---|---|---|---|
| `query` | `dict` | обязателен | описание метода TL |
| `timeout` | `int` | `15` | принят сигнатурой, в текущей версии не используется |
| `retrying` | `int` | `3` | число попыток отправки |
| `retry_delay` | `float` | `1.5` | пауза между попытками в секундах |

Поведение:

- параллельные вызовы `invoke` автоматически объединяются в один msgContainer и уходят одним сетевым пакетом
- `rpcError` превращается в исключение вида `RpcError [код] - сообщение (by метод)`
- ошибка 420 `FLOOD_WAIT_X` переводит вызов в ожидание на X секунд с автоматическим повтором
- `badServerSalt` обновляет серверную соль, и запрос повторяется автоматически
- если конструктор ответа известен схеме, результат возвращается типизированным объектом с доступом по свойствам, иначе исходным словарём

Ограничение текущей версии: методы, результатом которых является вектор верхнего уровня (например `users.getUsers`), не поддерживаются, десериализатор рассчитан на одиночные конструкторы. Используйте методы с одиночным конструктором в ответе, например `messages.getDialogs`.

```python
state = await client.invoke({"_": "updates.getState"})
print(state.pts, state.qts, state.date, state.seq)

dialogs = await client.invoke({
    "_": "messages.getDialogs",
    "offset_date": 0,
    "offset_id": 0,
    "offset_peer": {"_": "inputPeerEmpty"},
    "limit": 10,
    "hash": 0,
})
print(dialogs.dialogs)
```

### send_message

```python
result = await client.send_message(
    message,
    peer,
    random_id,
    **params,
)
```

Метод `messages.sendMessage`.

| Параметр | Тип | По умолчанию | Описание |
|---|---|---|---|
| `message` | `str` | обязателен | текст сообщения |
| `peer` | `dict` | обязателен | адресат, например `{"_": "inputPeerUser", "user_id": 123, "access_hash": 456}` |
| `random_id` | `int` | обязателен | уникальный идентификатор отправки, генерируется как `getrandbits(60)` |

Через `**params` передаются необязательные параметры `messages.sendMessage`:

| Параметр | Тип | Описание |
|---|---|---|
| `entities` | `list` | форматирование текста, объекты messageEntity |
| `reply_to` | `dict` | ответ на сообщение, например `{"_": "inputReplyToMessage", "reply_to_msg_id": 42}` |
| `reply_markup` | клавиатура или `dict` | объект `InlineKeyboard`, `ReplyKeyboard` или словарь |
| `no_webpage` | `bool` | отключить превью ссылок |
| `silent` | `bool` | отправить без звука |
| `background` | `bool` | фоновая отправка |
| `clear_draft` | `bool` | очистить черновик в чате |
| `noforwards` | `bool` | запретить пересылку |
| `update_stickersets_order` | `bool` | обновить порядок стикерпаков |
| `invert_media` | `bool` | медиа под текстом |
| `allow_paid_floodskip` | `bool` | платный обход лимитов |
| `schedule_date` | `int` | время отложенной отправки, unix time |
| `send_as` | `dict` | отправка от имени другого пира |
| `quick_reply_shortcut` | `dict` | быстрый ответ |
| `effect` | `int` | идентификатор эффекта |
| `allow_paid_stars` | `int` | оплата в Stars |
| `suggested_post` | `dict` | предлагаемый пост |

Возвращается типизированный объект конструктора Updates, обычно `updates` или `updatesCombined`.

```python
from random import getrandbits

await client.send_message(
    message="Привет",
    peer={"_": "inputPeerUser", "user_id": 123456789, "access_hash": 1111111111111111111},
    random_id=getrandbits(60),
)
```

В обработчиках событий удобнее `event.answer()`: он строит peer автоматически.

### chat_join_approved

```python
result = await client.chat_join_approved(
    peer,
    user_id,
    approved=True,
    **params,
)
```

Метод `messages.hideChatJoinRequest`. Обрабатывает заявку на вступление: `approved=True` одобряет заявку, `approved=False` отклоняет. Формат `user_id`: inputUser, например `{"_": "inputUser", "user_id": 123, "access_hash": 456}`. Для события `EventType.ChatInviteRequest` проще использовать методы `event.approved()` и `event.declined()`.

### Сессии

- Состояние клиента хранится в одном файле (параметр `storagename`, формат msgpack): идентификатор и имя бота, номер дата-центра, auth_key, контрольный хеш токена.
- Файл привязан к токену: если хеш токена не совпал, прежняя сессия игнорируется и создаётся новая.
- Первичная авторизация (`auth.importBotAuthorization`) выполняется автоматически, когда auth_key отсутствует. При ответе `USER_MIGRATE_X` библиотека обновляет номер дата-центра, сбрасывает ключ и переподключается к нужному DC.
- `":memory:"` или пустая строка вместо имени файла включают сессию в памяти без записи на диск.
- `await client.save_storage()` сохраняет сессию принудительно.

### Прокси

Параметр `proxy` методов `run` и `start`.

| Схема | Формат | Описание |
|---|---|---|
| `socks5` | `socks5://login:password@host:port` | SOCKS5, авторизация опциональна |
| `http`, `https` | `http://login:password@host:port` | HTTP CONNECT, авторизация опциональна |
| `mtproxy` | `mtproxy://SECRET@host:port` | MTProxy, секрет передаётся в позиции пользователя |
| `webproxy` | `webproxy://SECRET:PASSWORD@host:port` | встроенный WebProxy-транспорт |

Секреты MTProxy, hex:

- простая обфускация: 16 байт, 32 символа
- dd-padded: `dd` + 16 байт ключа
- ee, Fake-TLS: `ee` + 16 байт ключа + домен прокси в hex

WebProxy-транспорт упаковывает MTProto в HTTPS/WebSocket трафик, имитирующий поведение браузера, и предназначен для прокси, работающих по протоколу tdesktop-web-proxy-bridge.

```python
client.run(router=router, proxy="socks5://user:pass@127.0.0.1:1080")

client.run(router=router, proxy="mtproxy://ee00112233445566778899aabbccddeeff6578616d706c652e6f7267@example.com:443")
```

### Middleware

`client.set_pre_middleware(obj)` сохраняет произвольный объект, доступный в любом обработчике через свойство `event.middle`. Вызывается до `run` или `start`.

```python
from Ncore import Client, Router
from Ncore.types import EventType

client = Client(
    api_id=123456,
    api_hash="0123456789abcdef0123456789abcdef",
    bot_token="123456789:AAExampleToken",
)

router = Router()


class Counter:
    def __init__(self):
        self.messages = 0


counter = Counter()
client.set_pre_middleware(counter)


@router.add(EventType.NewMessage)
async def handler(event):
    event.middle.messages += 1
    await event.answer(f"Сообщение номер {event.middle.messages}")


client.run(router=router)
```

### Обработка апдейтов

Стандартная цепочка `BaseClient.handle_updates`:

1. разворачиваются контейнеры `updates`, `updatesCombined`, `updateShort` и одиночные апдейты
2. апдейт передаётся в роутер, только если для его типа зарегистрирован хотя бы один обработчик
3. обработчик получает объект класса события, см. [События](#события)

Стандартную цепочку можно подменить параметром `handle_updates` методов `run` и `start`. Функция получает исходный словарь апдейтов целиком.

```python
async def my_updates(message: dict):
    print(message)


client.run(router=router, handle_updates=my_updates)
```

### Логирование

Методы клиента `info(txt)`, `warn(txt)`, `error(txt)` пишут в stdout с ANSI-подсветкой и именем вызвавшей функции.

## Роутер

### Конструктор роутера

```python
from Ncore import Router

router = Router(prefixes=["/"])
```

`prefixes` задаёт допустимые префиксы команд. При сопоставлении префиксы проверяются от более длинных к коротким, сами команды указываются в обработчиках без префикса.

### Регистрация обработчиков

`router.add` применяется как декоратор.

Обработчик событий, без команды. Вызывается для каждого апдейта указанного типа:

```python
@router.add(EventType.NewMessage)
async def on_message(event):
    ...
```

Обработчик команды:

```python
@router.add("start")
async def start(event):
    ...
```

Команда и тип события:

```python
@router.add("kick", EventType.NewMessage)
async def kick(event):
    ...
```

Команда и асинхронный фильтр:

```python
@router.add("admin", filter=admins_only)
async def admin(event):
    ...
```

Без указания типа события команда регистрируется для `EventType.NewMessage`.

### Шаблоны команд

Шаблон состоит из литерального текста и тегов аргументов:

```text
ban <!user_id:int> <days:int>
```

Формы тега:

- `<имя:тип>`: необязательный аргумент, при отсутствии приходит `None`
- `<!имя:тип>`: обязательный аргумент

Типы аргументов:

| Тип | Допустимые значения | Приведение |
|---|---|---|
| `int` | цифры | `int` |
| `float` | цифры с точкой | `float` |
| `str` | любые символы | `str` |
| `bool` | `1`, `0`, `true`, `false`, `on`, `off`, `yes`, `no`, `да`, `нет`, регистр не важен | к `True` приводятся `1`, `true`, `on`, `yes`, `enable`, остальные дают `False` |

Значения тегов передаются в обработчик как именованные параметры:

```python
@router.add("ban <!user_id:int> <days:int>")
async def ban(event, user_id: int, days: int | None):
    if days is None:
        days = 1
    await event.answer(f"Пользователь {user_id} заблокирован на {days} дней")
```

Правила сопоставления:

- префикс подставляется из `prefixes` роутера, сам шаблон пишется без префикса
- регистр текста команды не важен
- сообщение должно совпасть с шаблоном целиком
- шаблоны всех команд одного типа события компилируются в одно регулярное выражение
- при совпадении нескольких шаблонов выбирается команда с более длинной литеральной частью

### Фильтры

`filter` принимает асинхронную функцию, которой передаётся полный контейнер апдейта: словарь с ключами `"_"`, `updates`, `users`, `chats`. Ложное возвращаемое значение исключает вызов обработчика.

```python
async def admins_only(context: dict) -> bool:
    return any(u.get("id") == 123456789 for u in context.get("users", []))


@router.add("admin", filter=admins_only)
async def admin(event):
    await event.answer("Панель администратора")
```

### Приоритет обработчиков

Обработчики без команды имеют приоритет над командами в рамках одного типа события: если для типа зарегистрирован хотя бы один обработчик без команды, вызываются только такие обработчики, а шаблоны команд этого же типа не применяются. Не смешивайте два стиля в рамках одного типа события. Командные обработчики разных команд сосуществуют без ограничений.

## События

Импорт:

```python
from Ncore.types import (
    EventType,
    NcoreUpdateNewMessage,
    NcoreUpdateBotChatInviteRequester,
    NcoreRawUpdate,
)
```

### EventType и связка с классами

| Поле | Типы апдейтов |
|---|---|
| `EventType.NewMessage` | `updateNewMessage`, `updateNewChannelMessage` |
| `EventType.EditMessage` | `updateEditMessage`, `updateEditChannelMessage` |
| `EventType.ChatInviteRequest` | `updateBotChatInviteRequester` |

Тип апдейта определяет класс события в обработчике:

| Тип апдейта | Класс события |
|---|---|
| `updateNewMessage` | `NcoreUpdateNewMessage` |
| `updateNewChannelMessage` | `NcoreUpdateNewMessage` |
| `updateEditMessage` | `NcoreUpdateNewMessage` |
| `updateEditChannelMessage` | `NcoreUpdateNewMessage` |
| `updateBotChatInviteRequester` | `NcoreUpdateBotChatInviteRequester` |
| прочие типы | `NcoreRawUpdate` |

### NcoreUpdateNewMessage

Класс событий новых и отредактированных сообщений. Наследует сгенерированный класс конструктора `updateNewMessage`, поэтому доступ по ключам словаря тоже работает, но рекомендованный способ: свойства.

Свойства:

| Свойство | Тип | Описание |
|---|---|---|
| `message` | `Message` | сообщение, типизированный объект |
| `pts` | `int` | номер состояния |
| `pts_count` | `int` | количество изменений состояния |
| `client` | `Client` | клиент, обрабатывающий апдейт |
| `raw_update` | `dict` | полный контейнер апдейтов, включая списки `users` и `chats`, по нему `answer()` вычисляет адресата |
| `middle` | любой | объект pre-middleware |

Метод:

```python
result = await event.answer(
    message,
    **params,
)
```

Отправляет сообщение адресату события. Алгоритм:

- по `message.peer_id` и данным `raw_update` строится input peer: `inputPeerUser`, `inputPeerChannel` или `inputPeerChat`
- для сообщений форум-топика подставляется `reply_to` на топик
- `message` и `**params` пробрасываются в `messages.sendMessage`, набор параметров совпадает с [send_message](#send_message)

```python
@router.add(EventType.NewMessage)
async def handler(event):
    text = event.message.message
    if event.message.reply_to is not None:
        ...
    await event.answer(f"Вы написали: {text}")
```

### Message

Основные свойства объекта `event.message`, соответствуют конструктору `message` TL-схемы layer 223:

| Свойство | Тип | Описание |
|---|---|---|
| `id` | `int` | идентификатор сообщения |
| `message` | `str` | текст |
| `date` | `int` | дата, unix time |
| `out` | `bool` | исходящее сообщение |
| `peer_id` | `Peer` | диалог: `peerUser`, `peerChat` или `peerChannel` |
| `from_id` | `Peer` | отправитель |
| `reply_to` | `MessageReplyHeader` | ответ на сообщение |
| `media` | `MessageMedia` | вложение |
| `entities` | `list` | форматирование текста |
| `reply_markup` | `ReplyMarkup` | клавиатура сообщения |
| `views` | `int` | просмотры |
| `forwards` | `int` | пересылки |
| `edit_date` | `int` | дата редактирования |
| `grouped_id` | `int` | идентификатор альбома |
| `reactions` | `MessageReactions` | реакции |

Отсутствующие необязательные поля TL приходят как `None`.

### NcoreUpdateBotChatInviteRequester

Класс события заявки на вступление в чат или канал.

Свойства:

| Свойство | Тип | Описание |
|---|---|---|
| `peer` | `Peer` | чат или канал |
| `date` | `int` | дата заявки, unix time |
| `user_id` | `int` | пользователь, подавший заявку |
| `about` | `str` | сопроводительный текст |
| `invite` | `ExportedChatInvite` | пригласительная ссылка |
| `qts` | `int` | номер состояния |
| `client` | `Client` | клиент, обрабатывающий апдейт |
| `raw_update` | `dict` | полный контейнер апдейтов |
| `middle` | любой | объект pre-middleware |

Методы:

- `await event.answer(message, **params)`: написать пользователю, подавшему заявку, набор параметров совпадает с [send_message](#send_message)
- `await event.approved()`: одобрить заявку
- `await event.declined()`: отклонить заявку

```python
@router.add(EventType.ChatInviteRequest)
async def join_request(event):
    await event.answer(f"Заявка от {event.user_id} получена")
    await event.approved()
```

### NcoreRawUpdate

Событие для типов апдейтов без собственного класса.

| Свойство | Тип | Описание |
|---|---|---|
| `update` | `dict` | исходный словарь апдейта |
| `client` | `Client` | клиент, обрабатывающий апдейт |
| `raw_update` | `dict` | полный контейнер апдейтов |
| `middle` | любой | объект pre-middleware |

Регистрация на произвольный тип апдейта, строковое имя конструктора передаётся множеством:

```python
@router.add({"updateUserTyping"})
async def typing(event):
    print(event.update)
```

## Клавиатуры

Импорт:

```python
from Ncore.keyboard import InlineKeyboard, ReplyKeyboard
```

Оба класса являются словарями TL-схемы и передаются в `reply_markup` методов `answer` и `send_message`.

### InlineKeyboard

```python
InlineKeyboard(rows=None)
```

Без аргументов создаётся клавиатура с одной пустой строкой. Методы добавления кнопок возвращают саму клавиатуру, кнопка попадает в текущую строку.

| Метод | Описание |
|---|---|
| `row(current_row: int = None)` | начать новую строку или перейти к существующей строке |
| `url(text: str, url: str, style=None)` | кнопка-ссылка |
| `callback(text: str, data: bytes, requires_password: bool = None, style=None)` | callback-кнопка с данными |
| `switch_inline(text: str, query: str, same_peer: bool = None, style=None, peer_types=None)` | инлайн-переключение |
| `game(text: str, style=None)` | игровая кнопка |
| `buy(text: str, style=None)` | кнопка оплаты |
| `url_auth(text: str, url: str, bot: dict, request_write_access: bool = None, style=None, fwd_text: str = None)` | авторизация через бота |
| `web_view(text: str, url: str, style=None)` | кнопка Mini App |
| `copy_button(text: str, copy_text: str, style=None)` | копирование текста |
| `user_profile(text: str, user_id: dict, style=None)` | кнопка профиля пользователя |

```python
from Ncore.keyboard import InlineKeyboard

kb = (
    InlineKeyboard()
    .url("Репозиторий", "https://github.com/zovdev/Ncore")
    .row()
    .callback("Обновить", b"refresh")
)

await event.answer("Меню", reply_markup=kb)
```

### ReplyKeyboard

```python
ReplyKeyboard(
    rows=None,
    resize=None,
    single_use=None,
    selective=None,
    persistent=None,
    placeholder=None,
)
```

| Метод | Описание |
|---|---|
| `row(current_row: int = None)` | начать новую строку или перейти к существующей строке |
| `button(text: str, style=None)` | обычная кнопка |
| `request_phone(text: str, style=None)` | запрос номера телефона |
| `request_geo_location(text: str, style=None)` | запрос геолокации |
| `request_poll(text: str, style=None, quiz: bool = None)` | запрос опроса |
| `request_peer(text: str, button_id: int, peer_type: dict, max_quantity: int, name_requested: bool = None, username_requested: bool = None, photo_requested: bool = None, style=None)` | запрос пользователя или чата |
| `simple_web_view(text: str, url: str, style=None)` | кнопка с сайтом |

```python
from Ncore.keyboard import ReplyKeyboard

kb = (
    ReplyKeyboard(resize=True, placeholder="Выберите действие")
    .button("Один")
    .row()
    .button("Два")
)

await event.answer("Выберите", reply_markup=kb)
```

### Стили кнопок

Параметр `style` принимает словарь `{"_": "keyboardButtonStyle", ...}` либо класс `KeyboardButtonStyle` (импорт `from Ncore.base import KeyboardButtonStyle`). Поля: `bg_primary`, `bg_danger`, `bg_success` типа `bool` и `icon` типа `int`.

```python
from Ncore.base import KeyboardButtonStyle
from Ncore.keyboard import InlineKeyboard

kb = InlineKeyboard().callback(
    "Удалить",
    b"delete",
    style=KeyboardButtonStyle(bg_danger=True),
)

await event.answer("Подтвердите удаление", reply_markup=kb)
```

## Экспорты пакета

| Имя | Описание |
|---|---|
| `Ncore.Client` | клиент, объединяет BaseClient и методы API |
| `Ncore.Router` | роутер обработчиков |
| `Ncore.__version__` | версия библиотеки, строка |

Дополнительно импортируются классы событий и `EventType` из `Ncore.types`, клавиатуры из `Ncore.keyboard`.

Объект `Ncore.parser` выполняет сериализацию TL перед отправкой в сеть и разбор ответов после получения. Это внутренний механизм библиотеки, не часть публичного API, и в документации не описывается.
