import type {ReactNode} from 'react';
import Layout from '@theme/Layout';
import Link from '@docusaurus/Link';

export default function Home(): ReactNode {
  return (
    <Layout title="Apollo" description="Apollo documentation">
      <main>
        <div className="container" style={{padding: '2rem 1rem'}}>
          <h1>Apollo</h1>
          <p>Apollo documentation — content lands in follow-up tasks.</p>
          <p>
            <Link to="/docs/intro">Read the documentation</Link>
          </p>
        </div>
      </main>
    </Layout>
  );
}
