import type { ReactNode } from "react";
import Layout from "@theme/Layout";
import Link from "@docusaurus/Link";

const entries = [
  {
    title: "Quickstart",
    to: "/docs/quickstart",
    text: "Install, build, and run your first scene.",
    go: "Start building",
  },
  {
    title: "Sun language reference",
    to: "/docs/sun-language",
    text: "Grammar, tokens, ranges, and execution rules.",
    go: "Look up the rules",
  },
  {
    title: "APIs",
    to: "/docs/apis",
    text: "The OCaml API over the C core.",
    go: "See the API",
  },
];

// The full apps/interpreter/examples/finite.sun scene (comment lines
// omitted) and the exact output of `make run` on it.
const outputLines = [
  "finite example",
  "[DEBUG] :0 -> light on",
  "[DEBUG] :0 -> light on",
  "[DEBUG] :0 -> hsv 34 69 100",
  "[DEBUG] :0 -> hsv 120 100 100",
  "[DEBUG] :0 -> brightness 50",
  "[DEBUG] :0 -> brightness 80",
  "[DEBUG] :0 -> brightness 80",
  "[DEBUG] :0 -> brightness 80",
  "[DEBUG] :0 -> light off",
  "[DEBUG] :0 -> light off",
];

function renderOutputLine(line: string): ReactNode {
  const marker = "[DEBUG] ";
  if (!line.startsWith(marker)) {
    return <span className="apollo-home-out-log">{line}</span>;
  }
  const [address, command] = line.slice(marker.length).split(" -> ");
  return (
    <>
      <span className="apollo-home-out-dim">[DEBUG] {address} -&gt;</span>{" "}
      {command}
    </>
  );
}

export default function Home(): ReactNode {
  return (
    <Layout
      title="Apollo"
      description="Control devices with Sun scripts and pluggable drivers"
    >
      <main className="apollo-home">
        <section
          className="apollo-home-hero"
          aria-labelledby="apollo-home-title"
        >
          <div className="apollo-home-copy">
            <h1 id="apollo-home-title">Device Control with Sun Scenes and Drivers</h1>
            <p className="apollo-home-lede">
              Do you want the power of the <i>sun</i> on your computer?
              Apollo is a driver platform: you declare devices in a Sun
              scene, and a driver — bundled or published by anyone —
              translates each capability command into that device's own
              protocol. Clone a driver into your plugins directory,
              verify it, register your device, and run the scene. No
              need to recompile Apollo. Lights are the flagship device
              class; anything that declares capabilities is first-class.
            </p>
            <div className="apollo-home-actions">
              <Link className="apollo-home-primary" to="/docs/quickstart">
                Run the example
              </Link>
              <Link className="apollo-home-secondary" to="/docs/sun-examples">
                Read a scene line by line
              </Link>
            </div>
          </div>
          <figure className="apollo-home-figure">
            <div className="apollo-home-window">
              <div className="apollo-home-window-bar" aria-hidden="true">
                <span className="apollo-home-dot apollo-home-dot-on" />
                <span className="apollo-home-dot" />
                <span className="apollo-home-dot" />
                <span className="apollo-home-window-name">finite.sun</span>
                <span className="apollo-home-window-lang">Sun</span>
              </div>
              <div className="apollo-home-window-body">
                <div className="apollo-home-pane">
                  <h2>Scene</h2>
                  <pre>
                    <code>
                      <span className="tok-k">@device</span> A{" "}
                      <span className="tok-k">using</span>{" "}
                      <span className="tok-s">&quot;debug&quot;</span>
                      {"\n"}
                      <span className="tok-k">@device</span> B{" "}
                      <span className="tok-k">using</span>{" "}
                      <span className="tok-s">&quot;debug&quot;</span>
                      {"\n"}
                      <span className="tok-k">@color</span> warm ={" "}
                      <span className="tok-k">rgb</span> 255 180 80{"\n"}
                      <span className="tok-k">@group</span> all = [A, B]{"\n"}
                      <span className="tok-k">start:</span>
                      {"\n"}
                      {"  "}
                      <span className="tok-k">log</span>{" "}
                      <span className="tok-s">&quot;finite example&quot;</span>
                      {"\n"}
                      {"  "}all <span className="tok-k">on</span>
                      {"\n"}
                      {"  "}A <span className="tok-k">hsv</span> warm{"\n"}
                      {"  "}B <span className="tok-k">hsv</span> 120 100 100
                      {"\n"}
                      {"  "}A <span className="tok-k">brightness</span> 50
                      {"\n"}
                      {"  "}
                      <span className="tok-k">wait</span> 500ms{"\n"}
                      {"  "}
                      <span className="tok-k">loop</span> 3:{"\n"}
                      {"    "}A <span className="tok-k">brightness</span> 80
                      {"\n"}
                      {"    "}
                      <span className="tok-k">wait</span> 0s{"\n"}
                      {"  "}all <span className="tok-k">off</span>
                    </code>
                  </pre>
                </div>
                <div className="apollo-home-pane">
                  <h2>What the debug driver prints</h2>
                  <pre>
                    <code>
                      {outputLines.map((line, index) => (
                        <span key={index}>
                          {renderOutputLine(line)}
                          {"\n"}
                        </span>
                      ))}
                    </code>
                  </pre>
                </div>
              </div>
            </div>
          </figure>
        </section>
        <section
          className="apollo-home-paths"
          aria-labelledby="apollo-home-paths-title"
        >
          <h2 id="apollo-home-paths-title">Pick a starting point</h2>
          <ol className="apollo-home-rows">
            {entries.map((entry) => (
              <li key={entry.title}>
                <Link className="apollo-home-row" to={entry.to}>
                  <strong>{entry.title}</strong>
                  <span className="apollo-home-row-text">{entry.text}</span>
                  <span className="apollo-home-row-go">{entry.go}</span>
                </Link>
              </li>
            ))}
          </ol>
        </section>
      </main>
    </Layout>
  );
}
