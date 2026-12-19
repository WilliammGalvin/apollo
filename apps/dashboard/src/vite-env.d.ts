/// <reference types="vite/client" />

interface ImportMetaEnv {
  readonly VITE_APOLLO_API_URL?: string;
}

interface ImportMeta {
  readonly env: ImportMetaEnv;
}
