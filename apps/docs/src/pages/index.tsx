import type { ReactNode } from "react";
import Layout from "@theme/Layout";
import Link from "@docusaurus/Link";

const entries = [
  {
    title: "Quickstart",
    to: "/docs/quickstart",
    text: "Install, build, and run your first scene — no bulb required.",
    go: "Start building",
  },
  {
    title: "Write Sun scenes",
    to: "/docs/sun-examples",
    text: "Declare devices and colors, then run one block of commands.",
    go: "Learn by example",
  },
  {
    title: "Drivers & devices",
    to: "/docs/drivers-and-devices",
    text: "The drivers Apollo ships with, and how to register a device.",
    go: "Meet the drivers",
  },
  {
    title: "Parallel scenes",
    to: "/docs/parallel-scenes",
    text: "Branches run at the same time and join when the slowest finishes.",
    go: "See concurrency",
  },
];

// The full apps/interpreter/examples/finite.sun scene (comment lines
// omitted) and the output of `make run` on it. Debug lines carry
// elapsed milliseconds from the first command, so the scene's
// 500ms wait shows as the jump to +506ms. Exact millisecond values
// can differ by a few ms between runs.
const outputLines = [
  "finite example",
  "[DEBUG +0ms] :0 -> light on",
  "[DEBUG +1ms] :0 -> light on",
  "[DEBUG +2ms] :0 -> hsv 34 69 100",
  "[DEBUG +3ms] :0 -> hsv 120 100 100",
  "[DEBUG +4ms] :0 -> brightness 50",
  "[DEBUG +506ms] :0 -> brightness 80",
  "[DEBUG +507ms] :0 -> brightness 80",
  "[DEBUG +508ms] :0 -> brightness 80",
  "[DEBUG +509ms] :0 -> light off",
  "[DEBUG +510ms] :0 -> light off",
];

function renderOutputLine(line: string): ReactNode {
  const close = line.indexOf("] ");
  if (!line.startsWith("[DEBUG") || close === -1) {
    return <span className="apollo-home-out-log">{line}</span>;
  }
  const stamp = line.slice(0, close + 1);
  const [address, command] = line.slice(close + 2).split(" -> ");
  return (
    <>
      <span className="apollo-home-out-dim">
        {stamp} {address} -&gt;
      </span>{" "}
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
            <h1 id="apollo-home-title">
              Control devices with the{" "}
              <span className="apollo-home-sun">Sun</span>.
            </h1>
            <p className="apollo-home-lede">
              Do you want to be <i>Tony Stark</i>, with the power of the sun on
              your computer?
              Apollo is a driver system for Sun scripts. Declare your
              devices, write commands in order, and plugin drivers translate
              each command into its device's own protocol, checked against
              what they declare before anything runs.
            </p>
            <div className="apollo-home-actions">
              <Link className="apollo-home-primary" to="/docs/quickstart">
                Run your first scene
              </Link>
              <Link className="apollo-home-secondary" to="/docs/sun-examples">
                See an example scene
              </Link>
            </div>
          </div>
          <figure
            className="apollo-home-figure"
            aria-label="Finite Sun scene and the debug driver output"
          >
            <div className="apollo-home-window">
              <div className="apollo-home-window-bar">
                <span
                  className="apollo-home-dot apollo-home-dot-on"
                  aria-hidden="true"
                />
                <span className="apollo-home-dot" aria-hidden="true" />
                <span className="apollo-home-dot" aria-hidden="true" />
                <span className="apollo-home-window-name">finite.sun</span>
                <span className="apollo-home-window-lang">Sun</span>
              </div>
              <div className="apollo-home-window-body">
                <div className="apollo-home-pane">
                  <p className="apollo-home-pane-title">Scene</p>
                  <pre
                    tabIndex={0}
                    role="region"
                    aria-label="Sun scene"
                    className="apollo-home-pane-pre"
                  >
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
                  <p className="apollo-home-pane-title">
                    What the debug driver prints
                  </p>
                  <pre
                    tabIndex={0}
                    role="region"
                    aria-label="Debug driver output"
                    className="apollo-home-pane-pre apollo-home-pane-pre--wrap"
                  >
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
