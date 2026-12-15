# Ncore

[RU](README.md) | **EN** | [DOCUMENTATION](DOCUMENTATION_ENG.md)

Ncore is a high performance asynchronous library for the Telegram API built on its own MTProto 2.0 implementation. Speed critical parts, TL serialization and AES-IGE-256 / AES-CTR-256 encryption, run as compiled Cython modules, while the whole library interface is built on asyncio.

## Project facts

- Version: 0.9.888
- TL schema: layer 237
- Python: 3.10 to 3.14 (including 3.14t)
- Dependencies: msgpack
- Repository: https://github.com/zovdev/Ncore
- License: Apache License 2.0

## Key features

- Command router with typed arguments `int`, `str`, `float`, `bool`: tags in a command pattern become ready keyword parameters of the handler, with required and optional arguments, custom prefixes, case-insensitive matching and async filters.
- Updates arrive in handlers as event class objects with typed properties: `event.message`, `event.pts`, `event.client`, `event.raw_update`, with no manual dict parsing.
- Free-threaded Python (`3.13t` / `3.14t` no-GIL) support: Cython TL serialization and encryption modules release the GIL and are thread-safe for parallel execution across OS threads.
- The `event.answer()` method: the reply target is resolved from the update data itself, including users, chats and forum topics, with no manual input peer construction.
- Direct access to the entire layer 237 TL schema through `client.invoke()`: a request is described by a plain dict, the response is returned as a typed object.
- Keyboard builders `InlineKeyboard` and `ReplyKeyboard` with all button types of the current schema layer and button styling.
- Connectivity: direct TCP, SOCKS5, HTTP(S) CONNECT, MTProxy (plain obfuscation, dd-padded, ee with Fake-TLS), plus the built-in WebProxy transport that disguises MTProto as browser HTTPS/WebSocket traffic.
- Session stored in a single msgpack file bound to the bot token: initial authorization and data center migration are handled automatically, and an in-memory mode without disk writes is supported.
- A single external dependency: `msgpack`.

## Installation

```bash
pip install Ncore
```

Building from source (requires Cython and a C compiler):

```bash
git clone https://github.com/zovdev/Ncore.git
cd Ncore
pip install .
```

## Minimal echo bot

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

## License

The project is distributed under the Apache License 2.0, see the [LICENSE](LICENSE) file for the full text.
