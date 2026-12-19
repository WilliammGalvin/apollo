import * as vscode from "vscode";
import {
  LanguageClient,
  LanguageClientOptions,
  ServerOptions,
  TransportKind,
} from "vscode-languageclient/node";

// Thin LSP client for Sun (plan Task 11): spawns the `sun-lsp` binary
// over stdio and lets the server provide diagnostics, hover, completion,
// definition and document symbols. All Sun logic stays in the OCaml
// server; this extension only wires the client to it.

function serverPath(): string {
  const configured = vscode.workspace
    .getConfiguration("sun")
    .get<string>("lsp.path", "sun-lsp");
  return configured && configured.trim() !== "" ? configured : "sun-lsp";
}

function createClient(): LanguageClient {
  const serverOptions: ServerOptions = {
    command: serverPath(),
    transport: TransportKind.stdio,
  };
  const clientOptions: LanguageClientOptions = {
    documentSelector: [
      { scheme: "file", language: "sun" },
      { scheme: "untitled", language: "sun" },
    ],
    synchronize: {
      fileEvents: vscode.workspace.createFileSystemWatcher("**/*.sun"),
    },
  };
  return new LanguageClient(
    "sun-lsp",
    "Sun Language Server",
    serverOptions,
    clientOptions,
  );
}

let client: LanguageClient | undefined;

async function startClient(): Promise<void> {
  client = createClient();
  await client.start();
}

export function activate(context: vscode.ExtensionContext): void {
  void startClient().catch((error: unknown) => {
    const message = error instanceof Error ? error.message : String(error);
    void vscode.window.showErrorMessage(
      `Sun language server failed to start (${serverPath()}): ${message}. ` +
        "Set sun.lsp.path to the sun-lsp binary.",
    );
  });

  // The server binary path is read when the client is created, so
  // restart the client when the setting changes.
  context.subscriptions.push(
    vscode.workspace.onDidChangeConfiguration(async (event) => {
      if (!event.affectsConfiguration("sun.lsp.path")) {
        return;
      }
      const old = client;
      client = undefined;
      if (old) {
        await old.stop().catch(() => undefined);
      }
      await startClient().catch(() => undefined);
    }),
  );
}

export function deactivate(): Thenable<void> | undefined {
  if (!client) {
    return undefined;
  }
  const current = client;
  client = undefined;
  return current.stop();
}
