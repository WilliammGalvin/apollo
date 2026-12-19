export interface ApolloClientOptions {
  /** Base URL of the Apollo HTTP API, including the `/api` prefix. */
  baseUrl?: string;
  /** Injectable fetch implementation (defaults to `globalThis.fetch`). */
  fetch?: typeof fetch;
}

export interface Hsv {
  h: number;
  s: number;
  v: number;
}

export interface ApolloClient {
  on(device?: string): Promise<void>;
  off(device?: string): Promise<void>;
  setBrightness(device: string | undefined, v: number): Promise<void>;
  setHsv(device: string | undefined, hsv: Hsv): Promise<void>;
  setColorTemp(device: string | undefined, t: number): Promise<void>;
}
