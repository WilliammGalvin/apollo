---
id: apis
title: APIs
slug: /apis
---

# APIs

Two front doors, one C core underneath: a Go HTTP server for anything that speaks HTTP (including browsers, which can't call a shared library directly), and a small TypeScript client wrapping it for web apps. This page mirrors the HTTP contract and the client's real surface, exactly as the sources state them.

Source note: the endpoint table below mirrors the [README's API section](https://github.com/WilliammGalvin/apollo/blob/main/README.md#api), which remains the HTTP truth. If they ever drift, the README wins — tell us, don't squint.

## HTTP endpoints

The Go server in `apps/server` exposes these endpoints. The paths, query contract, success shapes, and default device are preserved; validation is enforced (`400` on missing/non-integer/out-of-range numeric params, `404` on an unknown device, `502` when the native device command fails):

| Endpoint | Success (`200`) |
|---|---|
| `GET /api/on?name=<device>` | `{"status":"on"}` |
| `GET /api/off?name=<device>` | `{"status":"off"}` |
| `GET /api/brightness?name=<device>&v=<0-100>` | `{"status":"brightness <v>"}` |
| `GET /api/hsv?name=<device>&h=<0-360>&s=<0-100>&v=<0-100>` | `{"status":"hsv <h> <s> <v>"}` |
| `GET /api/temp?name=<device>&t=<kelvin-ish value>` | `{"status":"temp <t>"}` |

Details that matter:

- `t` for `/api/temp` must be an integer; its numeric range is still open decision **Q1** — shown here as open, never as a fixed range. (The [Decisions](./decisions.md) page has the full status.)
- Error bodies are `{"error":"…"}` — `unknown device` for `404`, `device command failed` for `502`.
- If `name` is omitted, the server defaults to `lighta`.
- For hardware-free testing, `APOLLO_SERVER_DRIVER=debug make server` selects the debug driver instead of the default Kasa driver for `lighta`. The [Quickstart](./quickstart.md) uses this path.
- A caller passing missing or garbage numeric params gets `400` — never a command with value 0.

## TypeScript client

`@apollo/typescript` (`lib/typescript`) is the browser-safe HTTP client over the Go server. Create a client, then call its methods:

```ts
import { createApolloClient, ApolloError } from "@apollo/typescript";

const apollo = createApolloClient({ baseUrl: "http://localhost:8080/api" });

await apollo.on("lighta");
await apollo.setBrightness("lighta", 50);
await apollo.setHsv("lighta", { h: 120, s: 100, v: 100 });
await apollo.setColorTemp("lighta", 3000);
await apollo.off("lighta");
```

The client's surface, from `lib/typescript/src/types.ts` and `client.ts`:

- `createApolloClient({ baseUrl })` — `baseUrl` is optional and defaults to `http://localhost:8080/api`.
- `on(device?)` and `off(device?)` — the device argument is optional; omit it to use the server's default.
- `setBrightness(device, v)` — `v` must be an integer 0–100; out-of-range values throw before any request is sent.
- `setHsv(device, { h, s, v })` — `h` 0–360, `s` and `v` 0–100, likewise checked client-side first.
- `setColorTemp(device, t)` — `t` must be an integer. Its numeric range is open decision Q1, so the client checks integerness only and invents no bounds.
- `ApolloError` — thrown on HTTP failure, carrying the server's error message and the response `status` when there is one.

That bulb isn't answering? The error carries a status: `404` for an unknown device, `502` when the native device command failed. Check the device name first, then try the debug driver — `APOLLO_SERVER_DRIVER=debug make server` — to see whether the command itself is well-formed.

## Dashboard configuration

The dashboard (`apps/dashboard`) consumes this client. By default it expects the API at `http://localhost:8080/api`; set `VITE_APOLLO_API_URL` to override it (recorded decision Q13). The [Quickstart](./quickstart.md) shows the exact commands.

## Go deeper

- HTTP contract, verbatim: the [README's API section](https://github.com/WilliammGalvin/apollo/blob/main/README.md#api)
- Client source: [`lib/typescript/src/types.ts`](https://github.com/WilliammGalvin/apollo/blob/main/lib/typescript/src/types.ts) and [`lib/typescript/src/client.ts`](https://github.com/WilliammGalvin/apollo/blob/main/lib/typescript/src/client.ts)
- How the APIs sit in the layers: [Architecture](./architecture.md)
