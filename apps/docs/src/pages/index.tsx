import type {ReactNode} from 'react';
import Layout from '@theme/Layout';
import Link from '@docusaurus/Link';

const entries = [
  {
    numeral: '01',
    title: 'Start using Apollo',
    to: '/docs/quickstart',
    text: 'Install, build, and run the finite debug example — no physical bulb required, the debug driver prints what it would have sent.',
  },
  {
    numeral: '02',
    title: 'See a Sun scene',
    to: '/docs/sun-examples',
    text: 'Declare a device, a colour, and a group, then write one start: block. The walkthrough uses the repo\u2019s own examples; the Sun spec governs every detail.',
    specTo: '/spec/sun-language',
    specLabel: 'Read the Sun spec',
  },
  {
    numeral: '03',
    title: 'How it fits together',
    to: '/docs/architecture',
    text: 'Drivers \u2192 C interface \u2192 OCaml/TypeScript APIs \u2192 apps. One driver contract at the bottom, several friendly front doors on top.',
  },
];

export default function Home(): ReactNode {
  return (
    <Layout
      title="Apollo"
      description="Control smart lights with Sun scripts, an HTTP API, and a dashboard">
      <main>
        <header
          style={{
            textAlign: 'center',
            padding: '4rem 1rem 2.5rem',
            maxWidth: '52rem',
            margin: '0 auto',
          }}>
          <h1
            style={{
              fontFamily: "Georgia, 'Times New Roman', serif",
              fontSize: '2.75rem',
              lineHeight: 1.15,
              fontWeight: 700,
              color: 'var(--ifm-font-color-base)',
              marginBottom: '1rem',
            }}>
            One small way to describe a light
          </h1>
          <p
            style={{
              fontFamily: "Georgia, 'Times New Roman', serif",
              fontSize: '1.2rem',
              lineHeight: 1.5,
              color: 'var(--ifm-font-color-secondary)',
              margin: '0 auto 2rem',
              maxWidth: '42rem',
            }}>
            Apollo is a smart-light control project built around a C lighting
            core, pluggable drivers, a Go HTTP API, an OCaml interpreter for
            the Sun lighting script language, a sun-lsp language server, and a
            dashboard.
          </p>
          <div
            style={{
              display: 'flex',
              gap: '0.75rem',
              justifyContent: 'center',
              flexWrap: 'wrap',
            }}>
            <Link
              to="/docs/quickstart"
              style={{
                display: 'inline-block',
                backgroundColor: 'var(--ifm-font-color-base)',
                color: 'var(--ifm-background-color)',
                border: '1px solid var(--ifm-font-color-base)',
                borderRadius: '999px',
                padding: '0.65rem 1.5rem',
                fontWeight: 600,
                textDecoration: 'none',
              }}>
              Start using Apollo
            </Link>
            <Link
              to="/docs/sun-examples"
              style={{
                display: 'inline-block',
                backgroundColor: 'transparent',
                color: 'var(--ifm-font-color-base)',
                border: '1px solid var(--apollo-hairline)',
                borderRadius: '999px',
                padding: '0.65rem 1.5rem',
                fontWeight: 600,
                textDecoration: 'none',
              }}>
              See a Sun scene
            </Link>
          </div>
        </header>
        <section
          aria-label="Where to start"
          style={{maxWidth: '52rem', margin: '0 auto', padding: '0 1rem 4rem'}}>
          <ol style={{listStyle: 'none', margin: 0, padding: 0}}>
            {entries.map((entry) => (
              <li
                key={entry.numeral}
                style={{
                  display: 'flex',
                  gap: '1.25rem',
                  alignItems: 'baseline',
                  borderTop: '1px solid var(--apollo-hairline)',
                  padding: '1.25rem 0',
                }}>
                <span
                  style={{
                    fontFamily:
                      "ui-monospace, 'SF Mono', Menlo, Consolas, monospace",
                    color: 'var(--ifm-color-primary)',
                    fontSize: '0.95rem',
                    minWidth: '2rem',
                  }}>
                  {entry.numeral}
                </span>
                <div>
                  <Link
                    to={entry.to}
                    style={{
                      fontFamily: "Georgia, 'Times New Roman', serif",
                      fontSize: '1.3rem',
                      fontWeight: 700,
                      color: 'var(--ifm-font-color-base)',
                      textDecoration: 'none',
                    }}>
                    {entry.title}
                  </Link>
                  <p
                    style={{
                      margin: '0.35rem 0 0',
                      color: 'var(--ifm-font-color-secondary)',
                      lineHeight: 1.55,
                    }}>
                    {entry.text}
                    {entry.specTo ? (
                      <>
                        {' '}
                        <Link to={entry.specTo}>{entry.specLabel}</Link>.
                      </>
                    ) : null}
                  </p>
                </div>
              </li>
            ))}
          </ol>
        </section>
      </main>
    </Layout>
  );
}
