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
    text: "Five HTTP endpoints and the TypeScript client.",
    go: "See the endpoints",
  },
];

// The full apps/interpreter/examples/finite.sun scene (comment lines
// omitted) and the exact output of `make run` on it.
const outputLines = [
  "finite example",
  "[DEBUG] 127.0.0.1:9999 -> light on",
  "[DEBUG] 127.0.0.1:9999 -> light on",
  "[DEBUG] 127.0.0.1:9999 -> hsv 34 69 100",
  "[DEBUG] 127.0.0.1:9999 -> hsv 120 100 100",
  "[DEBUG] 127.0.0.1:9999 -> brightness 50",
  "[DEBUG] 127.0.0.1:9999 -> brightness 80",
  "[DEBUG] 127.0.0.1:9999 -> brightness 80",
  "[DEBUG] 127.0.0.1:9999 -> brightness 80",
  "[DEBUG] 127.0.0.1:9999 -> light off",
  "[DEBUG] 127.0.0.1:9999 -> light off",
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
      description="Control smart lights with Sun scripts, an HTTP API, and a dashboard"
    >
      <main className="apollo-home">
        <section
          className="apollo-home-hero"
          aria-labelledby="apollo-home-title"
        >
          <div className="apollo-home-copy">
            <h1 id="apollo-home-title">Home lighting DSL and API</h1>
            <p className="apollo-home-lede">
              Do you want to be Tony Stark? Do you want the power of the{" "}
              <i>sun</i> on your computer? Apollo is my overengineered DSL and
              API: a powerful driver system built for many device types, and a
              small C interface that lets any library connect to all of them.
              You declare your lights in the Sun language and Apollo sends each
              command through the driver to your bulbs.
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
                      <span className="tok-k">@device</span> A [{" "}
                      <span className="tok-s">&quot;127.0.0.1&quot;</span>,
                      9999, <span className="tok-s">&quot;debug&quot;</span> ]
                      {"\n"}
                      <span className="tok-k">@device</span> B [{" "}
                      <span className="tok-s">&quot;127.0.0.1&quot;</span>,
                      9999, <span className="tok-s">&quot;debug&quot;</span> ]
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
