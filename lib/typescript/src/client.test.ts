import { describe, expect, it, vi } from "vitest";
import { ApolloError, createApolloClient } from "./index.js";

function okResponse(): Response {
  return {
    ok: true,
    status: 200,
    statusText: "OK",
    json: async () => ({}),
  } as Response;
}

function errorResponse(status: number, body: unknown): Response {
  return {
    ok: false,
    status,
    statusText: status === 404 ? "Not Found" : "",
    json: async () => body,
  } as Response;
}

function recordingFetch(response: () => Response = okResponse) {
  const calls: string[] = [];
  const fetchMock = vi.fn(async (url: string) => {
    calls.push(url);
    return response();
  });
  return { calls, fetchMock };
}

describe("createApolloClient URLs", () => {
  it("setBrightness builds the documented URL with a device", async () => {
    const { calls, fetchMock } = recordingFetch();
    const client = createApolloClient({ baseUrl: "http://x/api", fetch: fetchMock as never });
    await client.setBrightness("lighta", 42);
    expect(calls).toEqual(["http://x/api/brightness?name=lighta&v=42"]);
  });

  it("setBrightness omits name when device is undefined (server default)", async () => {
    const { calls, fetchMock } = recordingFetch();
    const client = createApolloClient({ baseUrl: "http://x/api/", fetch: fetchMock as never });
    await client.setBrightness(undefined, 0);
    expect(calls[0]).toContain("/api/brightness");
    expect(calls).toEqual(["http://x/api/brightness?v=0"]);
  });

  it("on/off build the documented URLs", async () => {
    const { calls, fetchMock } = recordingFetch();
    const client = createApolloClient({ baseUrl: "http://x/api", fetch: fetchMock as never });
    await client.on("lighta");
    await client.off();
    expect(calls).toEqual(["http://x/api/on?name=lighta", "http://x/api/off"]);
  });

  it("setHsv builds the documented URL", async () => {
    const { calls, fetchMock } = recordingFetch();
    const client = createApolloClient({ baseUrl: "http://x/api", fetch: fetchMock as never });
    await client.setHsv("lighta", { h: 120, s: 100, v: 50 });
    expect(calls).toEqual(["http://x/api/hsv?name=lighta&h=120&s=100&v=50"]);
  });

  it("setColorTemp builds the documented URL", async () => {
    const { calls, fetchMock } = recordingFetch();
    const client = createApolloClient({ baseUrl: "http://x/api", fetch: fetchMock as never });
    await client.setColorTemp(undefined, 2700);
    expect(calls).toEqual(["http://x/api/temp?t=2700"]);
  });

  it("defaults the base URL to http://localhost:8080/api", async () => {
    const { calls, fetchMock } = recordingFetch();
    const client = createApolloClient({ fetch: fetchMock as never });
    await client.on();
    expect(calls).toEqual(["http://localhost:8080/api/on"]);
  });
});

describe("client-side validation (before fetch)", () => {
  it("setBrightness throws synchronously for out-of-range values and never fetches", () => {
    const { calls, fetchMock } = recordingFetch();
    const client = createApolloClient({ baseUrl: "http://x/api", fetch: fetchMock as never });
    expect(() => client.setBrightness(undefined, 101)).toThrow(ApolloError);
    expect(() => client.setBrightness(undefined, -1)).toThrow(/brightness/);
    expect(() => client.setBrightness(undefined, 50.5)).toThrow(/brightness/);
    expect(calls).toEqual([]);
    expect(fetchMock).not.toHaveBeenCalled();
  });

  it("setHsv throws synchronously for out-of-range channels and never fetches", () => {
    const { calls, fetchMock } = recordingFetch();
    const client = createApolloClient({ baseUrl: "http://x/api", fetch: fetchMock as never });
    expect(() => client.setHsv(undefined, { h: 361, s: 0, v: 0 })).toThrow(/h must be/);
    expect(() => client.setHsv(undefined, { h: 0, s: 101, v: 0 })).toThrow(/s must be/);
    expect(() => client.setHsv(undefined, { h: 0, s: 0, v: -1 })).toThrow(/v must be/);
    expect(calls).toEqual([]);
  });

  it("setColorTemp rejects non-integers and out-of-range values (Q1: 1800-10000)", async () => {
    const { calls, fetchMock } = recordingFetch();
    const client = createApolloClient({ baseUrl: "http://x/api", fetch: fetchMock as never });
    expect(() => client.setColorTemp(undefined, 2700.5)).toThrow(/temp must be an integer/);
    expect(() => client.setColorTemp(undefined, 1799)).toThrow(/temp must be an integer between 1800 and 10000/);
    expect(() => client.setColorTemp(undefined, 10001)).toThrow(/temp must be an integer between 1800 and 10000/);
    expect(calls).toEqual([]);
    await client.setColorTemp(undefined, 1800);
    await client.setColorTemp(undefined, 10000);
    expect(calls).toEqual(["http://x/api/temp?t=1800", "http://x/api/temp?t=10000"]);
  });
});

describe("error handling", () => {
  it("rejects with ApolloError carrying status and server error text", async () => {
    const { fetchMock } = recordingFetch(() => errorResponse(404, { error: "unknown device" }));
    const client = createApolloClient({ baseUrl: "http://x/api", fetch: fetchMock as never });
    await expect(client.on("nope")).rejects.toMatchObject({
      name: "ApolloError",
      message: "unknown device",
      status: 404,
    });
    await expect(client.on("nope")).rejects.toBeInstanceOf(ApolloError);
  });

  it("falls back to the status text when the error body is not JSON", async () => {
    const { fetchMock } = recordingFetch(
      () =>
        ({
          ok: false,
          status: 502,
          statusText: "Bad Gateway",
          json: async () => {
            throw new Error("not json");
          },
        }) as Response,
    );
    const client = createApolloClient({ baseUrl: "http://x/api", fetch: fetchMock as never });
    await expect(client.off()).rejects.toMatchObject({ message: "Bad Gateway", status: 502 });
  });
});
