# Ncore: Documentation

[RU](DOCUMENTATION.md) | **EN** | [README](README_ENG.md)

## Contents

- [Quick start](#quick-start)
- [Client](#client)
  - [Constructor](#constructor)
  - [run, start, idle, stop](#run-start-idle-stop)
  - [invoke](#invoke)
  - [send_message](#send_message)
  - [chat_join_approved](#chat_join_approved)
  - [Sessions](#sessions)
  - [Proxy](#proxy)
  - [Middleware](#middleware)
  - [Update handling](#update-handling)
  - [Logging](#logging)
- [Router](#router)
  - [Router constructor](#router-constructor)
  - [Registering handlers](#registering-handlers)
  - [Command patterns](#command-patterns)
  - [Filters](#filters)
  - [Handler priority](#handler-priority)
- [Events](#events)
  - [EventType and class mapping](#eventtype-and-class-mapping)
  - [NcoreUpdateNewMessage](#ncoreupdatenewmessage)
  - [Message](#message)
  - [NcoreUpdateBotChatInviteRequester](#ncoreupdatebotchatinviterequester)
  - [NcoreRawUpdate](#ncorerawupdate)
- [Keyboards](#keyboards)
  - [InlineKeyboard](#inlinekeyboard)
  - [ReplyKeyboard](#replykeyboard)
  - [Button styles](#button-styles)
- [Package exports](#package-exports)

## Quick start

The library is assumed to be installed (see README), with `api_id` and `api_hash` obtained at my.telegram.org and a bot token from @BotFather.

The example below is a complete working bot. `Client` keeps the connection parameters, `Router` collects handlers, a handler without a command pattern is called for every new message, and `client.run()` connects to Telegram and blocks the thread until Ctrl+C. On the first start the library obtains the auth_key and authorizes the bot with its token automatically.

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

Two entry points:

- `client.run(...)`: blocking start for plain scripts
- `client.start(...)`: asynchronous start, used together with `await client.idle()`

Command handling with typed arguments is described in the [Router](#router) section.

## Client

### Constructor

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

| Parameter | Type | Default | Description |
|---|---|---|---|
| `api_id` | `int` | required | application id |
| `api_hash` | `str` | required | application hash |
| `bot_token` | `str` | required | bot token |
| `loop` | `AbstractEventLoop` | `None` | custom event loop, otherwise one is created on start |
| `connection` | `Connect` | `Connect()` | transport connection, `Connect(("host", port))` sets a custom data center address |
| `storagename` | `str` | `"storage"` | session file path, `":memory:"` or an empty string disable disk writes |
| `device_model` | `str` | `"Ncore python"` | device model for initConnection |
| `system_version` | `str` | `"10.0"` | system version for initConnection |
| `app_version` | `str` | `"4.0"` | app version for initConnection |
| `system_lang_code` | `str` | `"ru"` | system language code |
| `lang_pack` | `str` | `"tdesktop"` | language pack |
| `lang_code` | `str` | `"ru"` | client language code |

### run, start, idle, stop

```python
client.run(
    router=None,
    handle_updates=None,
    proxy=None,
    load_updates=False,
)
```

Blocking start: creates an event loop (if none was provided), calls `start()` and works until stopped with Ctrl+C, then closes the session cleanly.

```python
await client.start(
    router=None,
    handle_updates=None,
    proxy=None,
    load_updates=False,
)
```

Asynchronous start: connection, authorization on the first start, and an `updates.getState` call. Used together with `idle()`.

Parameters of `run` and `start`:

| Parameter | Type | Default | Description |
|---|---|---|---|
| `router` | `Router` | `None` | router with registered handlers, without it incoming updates are not processed |
| `handle_updates` | `callable` | `None` | replacement for the default update handling, see [Update handling](#update-handling) |
| `proxy` | `str` | `None` | proxy URL, formats in [Proxy](#proxy) |
| `load_updates` | `bool` | `False` | accepted by the signature, not used in the current version |

`await client.idle()` suspends the coroutine until `stop()` is called.
`await client.stop()` stops the session, cancels background tasks and closes the connection.

Full asynchronous start:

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

Sends an arbitrary method of the layer 237 TL schema. The `"_"` key holds the method name, the remaining keys are the method parameters.

| Parameter | Type | Default | Description |
|---|---|---|---|
| `query` | `dict` | required | TL method description |
| `timeout` | `int` | `15` | accepted by the signature, not used in the current version |
| `retrying` | `int` | `3` | number of send attempts |
| `retry_delay` | `float` | `1.5` | pause between attempts, seconds |

Behavior:

- parallel `invoke` calls are automatically combined into a single msgContainer and leave in one network packet
- `rpcError` turns into an exception like `RpcError [code] - message (by method)`
- a 420 `FLOOD_WAIT_X` error puts the call on hold for X seconds with an automatic retry
- `badServerSalt` updates the server salt and the request is retried automatically
- if the response constructor is known to the schema, the result is returned as a typed object with property access, otherwise as the original dict

Limitation of the current version: methods whose result is a top-level vector (for example `users.getUsers`) are not supported, the deserializer expects single constructors. Use methods that answer with a single constructor, for example `messages.getDialogs`.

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

The `messages.sendMessage` method.

| Parameter | Type | Default | Description |
|---|---|---|---|
| `message` | `str` | required | message text |
| `peer` | `dict` | required | target, for example `{"_": "inputPeerUser", "user_id": 123, "access_hash": 456}` |
| `random_id` | `int` | required | unique send identifier, generated with `getrandbits(60)` |

Optional `messages.sendMessage` parameters passed through `**params`:

| Parameter | Type | Description |
|---|---|---|
| `entities` | `list` | text formatting, messageEntity objects |
| `reply_to` | `dict` | reply to a message, for example `{"_": "inputReplyToMessage", "reply_to_msg_id": 42}` |
| `reply_markup` | keyboard or `dict` | an `InlineKeyboard`, `ReplyKeyboard` object or a dict |
| `no_webpage` | `bool` | disable link preview |
| `silent` | `bool` | send without sound |
| `background` | `bool` | background send |
| `clear_draft` | `bool` | clear the draft in the chat |
| `noforwards` | `bool` | disable forwarding |
| `update_stickersets_order` | `bool` | update sticker set order |
| `invert_media` | `bool` | media below the text |
| `allow_paid_floodskip` | `bool` | paid flood limit bypass |
| `schedule_date` | `int` | scheduled send time, unix time |
| `send_as` | `dict` | send on behalf of another peer |
| `quick_reply_shortcut` | `dict` | quick reply |
| `effect` | `int` | effect identifier |
| `allow_paid_stars` | `int` | payment in Stars |
| `suggested_post` | `dict` | suggested post |

A typed object of the Updates constructor is returned, usually `updates` or `updatesCombined`.

```python
from random import getrandbits

await client.send_message(
    message="Hello",
    peer={"_": "inputPeerUser", "user_id": 123456789, "access_hash": 1111111111111111111},
    random_id=getrandbits(60),
)
```

Inside event handlers `event.answer()` is more convenient, it builds the peer automatically.

### chat_join_approved

```python
result = await client.chat_join_approved(
    peer,
    user_id,
    approved=True,
    **params,
)
```

The `messages.hideChatJoinRequest` method. Handles a join request: `approved=True` accepts it, `approved=False` declines it. The `user_id` format is inputUser, for example `{"_": "inputUser", "user_id": 123, "access_hash": 456}`. For the `EventType.ChatInviteRequest` event the methods `event.approved()` and `event.declined()` are simpler.

### Sessions

- Client state is kept in a single file (the `storagename` parameter, msgpack format): bot id and name, data center number, auth_key, token control hash.
- The file is bound to the token: if the token hash does not match, the old session is discarded and a new one is created.
- Initial authorization (`auth.importBotAuthorization`) runs automatically whenever auth_key is missing. On a `USER_MIGRATE_X` response the library updates the data center number, resets the key and reconnects to the right DC.
- `":memory:"` or an empty string instead of a file name enables an in-memory session without disk writes.
- `await client.save_storage()` saves the session on demand.

### Proxy

The `proxy` parameter of `run` and `start`.

| Scheme | Format | Description |
|---|---|---|
| `socks5` | `socks5://login:password@host:port` | SOCKS5, authentication optional |
| `http`, `https` | `http://login:password@host:port` | HTTP CONNECT, authentication optional |
| `mtproxy` | `mtproxy://SECRET@host:port` | MTProxy, the secret is passed in the username position |
| `webproxy` | `webproxy://SECRET:PASSWORD@host:port` | built-in WebProxy transport |

MTProxy secrets, hex:

- plain obfuscation: 16 bytes, 32 characters
- dd-padded: `dd` + 16 key bytes
- ee, Fake-TLS: `ee` + 16 key bytes + the proxy domain in hex

The WebProxy transport wraps MTProto into HTTPS/WebSocket traffic that imitates browser behavior and is meant for proxies speaking the tdesktop-web-proxy-bridge protocol.

```python
client.run(router=router, proxy="socks5://user:pass@127.0.0.1:1080")

client.run(router=router, proxy="mtproxy://ee00112233445566778899aabbccddeeff6578616d706c652e6f7267@example.com:443")
```

### Middleware

`client.set_pre_middleware(obj)` stores an arbitrary object available in every handler through the `event.middle` property. Call it before `run` or `start`.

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
    await event.answer(f"Message number {event.middle.messages}")


client.run(router=router)
```

### Update handling

The default `BaseClient.handle_updates` chain:

1. the `updates`, `updatesCombined`, `updateShort` containers and single updates are unwrapped
2. an update is passed to the router only if at least one handler is registered for its type
3. the handler receives an event class object, see [Events](#events)

The default chain can be replaced with the `handle_updates` parameter of `run` and `start`. The function receives the raw update dict as a whole.

```python
async def my_updates(message: dict):
    print(message)


client.run(router=router, handle_updates=my_updates)
```

### Logging

The client methods `info(txt)`, `warn(txt)`, `error(txt)` write to stdout with ANSI colors and the name of the calling function.

## Router

### Router constructor

```python
from Ncore import Router

router = Router(prefixes=["/"])
```

`prefixes` sets the allowed command prefixes. Matching tries longer prefixes first, and commands themselves are registered without a prefix.

### Registering handlers

`router.add` is used as a decorator.

Event handler, without a command. Called for every update of the given type:

```python
@router.add(EventType.NewMessage)
async def on_message(event):
    ...
```

Command handler:

```python
@router.add("start")
async def start(event):
    ...
```

Command and event type:

```python
@router.add("kick", EventType.NewMessage)
async def kick(event):
    ...
```

Command with an async filter:

```python
@router.add("admin", filter=admins_only)
async def admin(event):
    ...
```

Without an event type a command is registered for `EventType.NewMessage`.

### Command patterns

A pattern consists of literal text and argument tags:

```text
ban <!user_id:int> <days:int>
```

Tag forms:

- `<name:type>`: optional argument, arrives as `None` when missing
- `<!name:type>`: required argument

Argument types:

| Type | Allowed values | Conversion |
|---|---|---|
| `int` | digits | `int` |
| `float` | digits with a dot | `float` |
| `str` | any characters | `str` |
| `bool` | `1`, `0`, `true`, `false`, `on`, `off`, `yes`, `no`, `да`, `нет`, case insensitive | `1`, `true`, `on`, `yes`, `enable` convert to `True`, the rest give `False` |

Tag values are passed to the handler as keyword parameters:

```python
@router.add("ban <!user_id:int> <days:int>")
async def ban(event, user_id: int, days: int | None):
    if days is None:
        days = 1
    await event.answer(f"User {user_id} banned for {days} days")
```

Matching rules:

- the prefix comes from the router `prefixes`, the pattern itself is written without a prefix
- the case of the command text does not matter
- the message must match the pattern as a whole
- patterns of all commands of one event type compile into a single regular expression
- when several patterns match, the command with the longer literal part wins

### Filters

`filter` accepts an async function that receives the full update container: a dict with the `"_"`, `updates`, `users`, `chats` keys. A falsy return value skips the handler.

```python
async def admins_only(context: dict) -> bool:
    return any(u.get("id") == 123456789 for u in context.get("users", []))


@router.add("admin", filter=admins_only)
async def admin(event):
    await event.answer("Admin panel")
```

### Handler priority

Handlers without a command take priority over command handlers within one event type: if at least one commandless handler is registered for a type, only such handlers are called and the command patterns of the same type are not applied. Do not mix the two styles within one event type. Command handlers of different commands coexist without restrictions.

## Events

Import:

```python
from Ncore.types import (
    EventType,
    NcoreUpdateNewMessage,
    NcoreUpdateBotChatInviteRequester,
    NcoreRawUpdate,
)
```

### EventType and class mapping

| Field | Update types |
|---|---|
| `EventType.NewMessage` | `updateNewMessage`, `updateNewChannelMessage` |
| `EventType.EditMessage` | `updateEditMessage`, `updateEditChannelMessage` |
| `EventType.ChatInviteRequest` | `updateBotChatInviteRequester` |

The update type determines the event class received by a handler:

| Update type | Event class |
|---|---|
| `updateNewMessage` | `NcoreUpdateNewMessage` |
| `updateNewChannelMessage` | `NcoreUpdateNewMessage` |
| `updateEditMessage` | `NcoreUpdateNewMessage` |
| `updateEditChannelMessage` | `NcoreUpdateNewMessage` |
| `updateBotChatInviteRequester` | `NcoreUpdateBotChatInviteRequester` |
| other types | `NcoreRawUpdate` |

### NcoreUpdateNewMessage

Event class for new and edited messages. It inherits the generated `updateNewMessage` constructor class, so dict key access works too, but the recommended way is properties.

Properties:

| Property | Type | Description |
|---|---|---|
| `message` | `Message` | the message, a typed object |
| `pts` | `int` | state number |
| `pts_count` | `int` | number of state changes |
| `client` | `Client` | the client processing the update |
| `raw_update` | `dict` | the full update container including the `users` and `chats` lists, `answer()` uses it to resolve the target |
| `middle` | any | the pre-middleware object |

Method:

```python
result = await event.answer(
    message,
    **params,
)
```

Sends a message to the target of the event. Algorithm:

- an input peer is built from `message.peer_id` and the `raw_update` data: `inputPeerUser`, `inputPeerChannel` or `inputPeerChat`
- for messages in a forum topic a `reply_to` targeting the topic is inserted
- `message` and `**params` are passed through to `messages.sendMessage`, the parameter set matches [send_message](#send_message)

```python
@router.add(EventType.NewMessage)
async def handler(event):
    text = event.message.message
    if event.message.reply_to is not None:
        ...
    await event.answer(f"You wrote: {text}")
```

### Message

Main properties of the `event.message` object, matching the `message` constructor of the layer 237 TL schema:

| Property | Type | Description |
|---|---|---|
| `id` | `int` | message identifier |
| `message` | `str` | text |
| `date` | `int` | date, unix time |
| `out` | `bool` | outgoing message |
| `peer_id` | `Peer` | dialog: `peerUser`, `peerChat` or `peerChannel` |
| `from_id` | `Peer` | sender |
| `reply_to` | `MessageReplyHeader` | reply to a message |
| `media` | `MessageMedia` | attachment |
| `entities` | `list` | text formatting |
| `reply_markup` | `ReplyMarkup` | message keyboard |
| `views` | `int` | views |
| `forwards` | `int` | forwards |
| `edit_date` | `int` | edit date |
| `grouped_id` | `int` | album identifier |
| `reactions` | `MessageReactions` | reactions |

Missing optional TL fields arrive as `None`.

### NcoreUpdateBotChatInviteRequester

Event class for join requests to a chat or channel.

Properties:

| Property | Type | Description |
|---|---|---|
| `peer` | `Peer` | chat or channel |
| `date` | `int` | request date, unix time |
| `user_id` | `int` | the user who sent the request |
| `about` | `str` | accompanying text |
| `invite` | `ExportedChatInvite` | invite link |
| `qts` | `int` | state number |
| `client` | `Client` | the client processing the update |
| `raw_update` | `dict` | the full update container |
| `middle` | any | the pre-middleware object |

Methods:

- `await event.answer(message, **params)`: write to the user who sent the request, the parameter set matches [send_message](#send_message)
- `await event.approved()`: accept the request
- `await event.declined()`: decline the request

```python
@router.add(EventType.ChatInviteRequest)
async def join_request(event):
    await event.answer(f"Request from {event.user_id} received")
    await event.approved()
```

### NcoreRawUpdate

Event for update types without a dedicated class.

| Property | Type | Description |
|---|---|---|
| `update` | `dict` | the raw update dict |
| `client` | `Client` | the client processing the update |
| `raw_update` | `dict` | the full update container |
| `middle` | any | the pre-middleware object |

Registering for an arbitrary update type, the constructor name is passed as a set:

```python
@router.add({"updateUserTyping"})
async def typing(event):
    print(event.update)
```

## Keyboards

Import:

```python
from Ncore.keyboard import InlineKeyboard, ReplyKeyboard
```

Both classes are TL schema dicts and are passed into the `reply_markup` argument of `answer` and `send_message`.

### InlineKeyboard

```python
InlineKeyboard(rows=None)
```

Without arguments a keyboard with a single empty row is created. Button methods return the keyboard itself, a button lands in the current row.

| Method | Description |
|---|---|
| `row(current_row: int = None)` | start a new row or switch to an existing row |
| `url(text: str, url: str, style=None)` | link button |
| `callback(text: str, data: bytes, requires_password: bool = None, style=None)` | callback button with data |
| `switch_inline(text: str, query: str, same_peer: bool = None, style=None, peer_types=None)` | inline switch button |
| `game(text: str, style=None)` | game button |
| `buy(text: str, style=None)` | payment button |
| `url_auth(text: str, url: str, bot: dict, request_write_access: bool = None, style=None, fwd_text: str = None)` | authorization through a bot |
| `web_view(text: str, url: str, style=None)` | Mini App button |
| `copy_button(text: str, copy_text: str, style=None)` | copy text button |
| `user_profile(text: str, user_id: dict, style=None)` | user profile button |

```python
from Ncore.keyboard import InlineKeyboard

kb = (
    InlineKeyboard()
    .url("Repository", "https://github.com/zovdev/Ncore")
    .row()
    .callback("Refresh", b"refresh")
)

await event.answer("Menu", reply_markup=kb)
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

| Method | Description |
|---|---|
| `row(current_row: int = None)` | start a new row or switch to an existing row |
| `button(text: str, style=None)` | plain button |
| `request_phone(text: str, style=None)` | phone number request |
| `request_geo_location(text: str, style=None)` | location request |
| `request_poll(text: str, style=None, quiz: bool = None)` | poll request |
| `request_peer(text: str, button_id: int, peer_type: dict, max_quantity: int, name_requested: bool = None, username_requested: bool = None, photo_requested: bool = None, style=None)` | user or chat request |
| `simple_web_view(text: str, url: str, style=None)` | button with a website |

```python
from Ncore.keyboard import ReplyKeyboard

kb = (
    ReplyKeyboard(resize=True, placeholder="Choose an action")
    .button("One")
    .row()
    .button("Two")
)

await event.answer("Choose", reply_markup=kb)
```

### Button styles

The `style` parameter accepts a dict `{"_": "keyboardButtonStyle", ...}` or the `KeyboardButtonStyle` class (import with `from Ncore.base import KeyboardButtonStyle`). Fields: `bg_primary`, `bg_danger`, `bg_success` of type `bool` and `icon` of type `int`.

```python
from Ncore.base import KeyboardButtonStyle
from Ncore.keyboard import InlineKeyboard

kb = InlineKeyboard().callback(
    "Delete",
    b"delete",
    style=KeyboardButtonStyle(bg_danger=True),
)

await event.answer("Confirm deletion", reply_markup=kb)
```

## Package exports

| Name | Description |
|---|---|
| `Ncore.Client` | client, combines BaseClient and API methods |
| `Ncore.Router` | handler router |
| `Ncore.__version__` | library version, string |

Event classes and `EventType` are additionally imported from `Ncore.types`, keyboards from `Ncore.keyboard`.

The `Ncore.parser` object performs TL serialization before sending to the network and response parsing after receiving. It is an internal library mechanism, not part of the public API, and is not described in this documentation.
