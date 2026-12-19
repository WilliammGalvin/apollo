import { useMemo, useState } from "react";
import { ApolloError, createApolloClient } from "@apollo/typescript";

export default function App() {
  const client = useMemo(
    () =>
      createApolloClient({
        baseUrl: import.meta.env.VITE_APOLLO_API_URL || "http://localhost:8080/api",
      }),
    [],
  );

  const [device, setDevice] = useState("lighta");
  const [isOn, setIsOn] = useState(false);
  const [brightness, setBrightness] = useState(50);
  const [hue, setHue] = useState(120);
  const [saturation, setSaturation] = useState(100);
  const [value, setValue] = useState(100);
  const [temp, setTemp] = useState(2700);
  const [busy, setBusy] = useState(false);
  const [message, setMessage] = useState<string | null>(null);
  const [error, setError] = useState<string | null>(null);

  // An empty device field falls back to the server default (`lighta`).
  const target = device.trim() === "" ? undefined : device.trim();

  async function run(label: string, action: () => Promise<void>): Promise<boolean> {
    setBusy(true);
    setError(null);
    setMessage(null);
    try {
      await action();
      setMessage(`${label} sent${target ? ` to ${target}` : ""}.`);
      return true;
    } catch (err) {
      setError(err instanceof ApolloError ? err.message : err instanceof Error ? err.message : String(err));
      return false;
    } finally {
      setBusy(false);
    }
  }

  async function toggle() {
    const next = !isOn;
    if (await run(next ? "On" : "Off", () => (next ? client.on(target) : client.off(target)))) {
      setIsOn(next);
    }
  }

  return (
    <main className="page">
      <h1>Apollo Dashboard</h1>

      <label>
        Device
        <input value={device} onChange={(event) => setDevice(event.target.value)} placeholder="lighta" />
      </label>

      <section>
        <h2>Power</h2>
        <button type="button" disabled={busy} onClick={() => void toggle()}>
          {isOn ? "Turn off" : "Turn on"}
        </button>
      </section>

      <section>
        <h2>Brightness: {brightness}</h2>
        <input
          type="range"
          min={0}
          max={100}
          value={brightness}
          onChange={(event) => setBrightness(Number(event.target.value))}
        />
        <button
          type="button"
          disabled={busy}
          onClick={() => void run("Brightness", () => client.setBrightness(target, brightness))}
        >
          Apply brightness
        </button>
      </section>

      <section>
        <h2>Colour (HSV)</h2>
        <label>
          Hue {hue}
          <input type="range" min={0} max={360} value={hue} onChange={(event) => setHue(Number(event.target.value))} />
        </label>
        <label>
          Saturation {saturation}
          <input
            type="range"
            min={0}
            max={100}
            value={saturation}
            onChange={(event) => setSaturation(Number(event.target.value))}
          />
        </label>
        <label>
          Value {value}
          <input type="range" min={0} max={100} value={value} onChange={(event) => setValue(Number(event.target.value))} />
        </label>
        <button
          type="button"
          disabled={busy}
          onClick={() =>
            void run("HSV", () => client.setHsv(target, { h: hue, s: saturation, v: value }))
          }
        >
          Apply colour
        </button>
      </section>

      <section>
        <h2>Colour temperature</h2>
        <label>
          Kelvin-ish value
          <input type="number" value={temp} onChange={(event) => setTemp(Number(event.target.value))} />
        </label>
        <button
          type="button"
          disabled={busy}
          onClick={() => void run("Temperature", () => client.setColorTemp(target, temp))}
        >
          Apply temperature
        </button>
      </section>

      {error ? (
        <p role="alert" className="error">
          {error}
        </p>
      ) : null}
      {message ? <p className="message">{message}</p> : null}
    </main>
  );
}
