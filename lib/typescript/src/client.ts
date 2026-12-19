import type { ApolloClient, ApolloClientOptions, Hsv } from "./types.js";

export class ApolloError extends Error {
  readonly status?: number;

  constructor(message: string, status?: number) {
    super(message);
    this.name = "ApolloError";
    this.status = status;
    Object.setPrototypeOf(this, new.target.prototype);
  }
}

const DEFAULT_BASE_URL = "http://localhost:8080/api";

function assertIntegerInRange(name: string, value: number, min: number, max: number): void {
  if (!Number.isInteger(value) || value < min || value > max) {
    throw new ApolloError(`${name} must be an integer between ${min} and ${max}`);
  }
}

function assertInteger(name: string, value: number): void {
  if (!Number.isInteger(value)) {
    throw new ApolloError(`${name} must be an integer`);
  }
}

export function createApolloClient(opts: ApolloClientOptions = {}): ApolloClient {
  const baseUrl = (opts.baseUrl ?? DEFAULT_BASE_URL).replace(/\/+$/, "");
  const fetchImpl = opts.fetch ?? globalThis.fetch;

  async function request(path: string, params: Record<string, string>): Promise<void> {
    const query = new URLSearchParams(params).toString();
    const url = query ? `${baseUrl}${path}?${query}` : `${baseUrl}${path}`;

    let response: Response;
    try {
      response = await fetchImpl(url, { method: "GET" });
    } catch (cause) {
      const detail = cause instanceof Error ? cause.message : String(cause);
      throw new ApolloError(`request to ${path} failed: ${detail}`);
    }

    if (!response.ok) {
      let message = response.statusText || `HTTP ${response.status}`;
      try {
        const body = (await response.json()) as { error?: unknown };
        if (typeof body?.error === "string" && body.error !== "") {
          message = body.error;
        }
      } catch {
        // Keep the status-text fallback when the body is not JSON.
      }
      throw new ApolloError(message, response.status);
    }
  }

  function withDevice(
    device: string | undefined,
    params: Record<string, string>,
  ): Record<string, string> {
    return device === undefined ? params : { name: device, ...params };
  }

  // Validation runs before any fetch and throws synchronously, so an
  // out-of-range call never reaches the server (mirroring the server's
  // 400 contract for brightness/HSV). Colour temperature is checked for
  // integerness only: its numeric range is still open decision Q1.
  return {
    on(device?: string): Promise<void> {
      return request("/on", withDevice(device, {}));
    },
    off(device?: string): Promise<void> {
      return request("/off", withDevice(device, {}));
    },
    setBrightness(device: string | undefined, v: number): Promise<void> {
      assertIntegerInRange("brightness", v, 0, 100);
      return request("/brightness", withDevice(device, { v: String(v) }));
    },
    setHsv(device: string | undefined, hsv: Hsv): Promise<void> {
      assertIntegerInRange("h", hsv.h, 0, 360);
      assertIntegerInRange("s", hsv.s, 0, 100);
      assertIntegerInRange("v", hsv.v, 0, 100);
      return request(
        "/hsv",
        withDevice(device, {
          h: String(hsv.h),
          s: String(hsv.s),
          v: String(hsv.v),
        }),
      );
    },
    setColorTemp(device: string | undefined, t: number): Promise<void> {
      assertInteger("temp", t);
      return request("/temp", withDevice(device, { t: String(t) }));
    },
  };
}
