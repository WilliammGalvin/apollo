---
id: apis
title: APIs
slug: /apis
---

# APIs

Two clients use the same C core. The Go server exposes it over HTTP.
The TypeScript client wraps that server for web apps, which cannot
load a shared library directly.

## HTTP endpoints

The server in `apps/server` listens on `:8080` and starts with a light
named `lighta`.

| Endpoint | Success response (`200`) |
|---|---|
| `GET /api/on?name=<device>` | `{"status":"on"}` |
| `GET /api/off?name=<device>` | `{"status":"off"}` |
| `GET /api/brightness?name=<device>&v=<0-100>` | `{"status":"brightness <v>"}` |
| `GET /api/hsv?name=<device>&h=<0-360>&s=<0-100>&v=<0-100>` | `{"status":"hsv <h> <s> <v>"}` |
| `GET /api/temp?name=<device>&t=<1800-10000>` | `{"status":"temp <t>"}` |

What to expect:

- `name` is optional. Leave it out and the server uses `lighta`.
- `t` must be an integer from 1800 to 10000, the same range Sun allows
  for color temperature. See the
  [Sun language reference](./sun-language.md#decisions-q1q15).
- A missing or out-of-range number gets a `400`. The server never
  substitutes `0` for a value you did not send.
- An unknown device name gets a `404` with body
  `{"error":"unknown device"}`.
- If the device command itself fails, you get a `502` with body
  `{"error":"device command failed"}`.

No bulb handy? Run the server with the debug driver and it prints each
command instead:

```bash title="Terminal"
APOLLO_SERVER_DRIVER=debug make server
```

If a bulb does not respond, check the status code first. `404` means
the name is wrong. `502` means the command reached the server but the
device side failed. Running with the debug driver shows you the command
the server tried to send.

## TypeScript client

`@apollo/typescript` (`lib/typescript`) wraps the server for browser
code:

```ts title="TypeScript client example"
import { createApolloClient, ApolloError } from "@apollo/typescript";

const apollo = createApolloClient({ baseUrl: "http://localhost:8080/api" });

await apollo.on("lighta");
await apollo.setBrightness("lighta", 50);
await apollo.setHsv("lighta", { h: 120, s: 100, v: 100 });
await apollo.setColorTemp("lighta", 3000);
await apollo.off("lighta");
```

Create a client with `createApolloClient({ baseUrl })` (`baseUrl` is
optional and defaults to `http://localhost:8080/api`), then call:

- `on(device?)` and `off(device?)`: omit the device to use the
  server's default, `lighta`.
- `setBrightness(device, v)`: `v` is an integer from 0 to 100. Values
  outside that range throw before any request is sent.
- `setHsv(device, { h, s, v })`: `h` from 0 to 360, `s` and `v` from
  0 to 100, checked the same way.
- `setColorTemp(device, t)`: `t` is an integer from 1800 to 10000,
  checked the same way.

When a request fails, the client throws an `ApolloError`. It carries
the server's message and the HTTP `status`, when there is one.

## Dashboard configuration

The dashboard in `apps/dashboard` uses this client. It expects the API
at `http://localhost:8080/api` unless you set `VITE_APOLLO_API_URL`.
See [Quickstart](./quickstart.md) for the commands.

For how these layers fit together, read [Architecture](./architecture.md).
For the C interface both APIs sit on, and how to build your own API on
it, see [Drivers and the C interface](./drivers-and-c-interface.md).
