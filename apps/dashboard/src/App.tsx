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
  // Kept as text so an empty or non-integer field can be rejected here
  // instead of silently becoming 0 (Number("") === 0).
  const [temp, setTemp] = useState("2700");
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

  async function applyTemp() {
    const trimmed = temp.trim();
    if (!/^-?\d+$/.test(trimmed)) {
      setError("Enter a whole-number temperature value, then try again.");
      setMessage(null);
      return;
    }
    await run("Temperature", () => client.setColorTemp(target, Number(trimmed)));
  }

  return (
    <main className="page">
      <h1>Apollo Dashboard</h1>

      <label>
        Device
        <input
          value={device}
          onChange={(event) => setDevice(event.target.value)}
          placeholder="lighta"
          aria-describedby="device-hint"
        />
      </label>
      <p id="device-hint" className="hint">
        Leave empty to use the server default device (<code>lighta</code>).
      </p>

      <section>
        <h2>Power</h2>
        <button type="button" disabled={busy} aria-pressed={isOn} onClick={() => void toggle()}>
          {isOn ? "Turn off" : "Turn on"}
        </button>
        <p className="hint">
          The API cannot read a light&rsquo;s current state, so this button reflects the last power
          command sent from this page in this session &mdash; not verified device state.
        </p>
      </section>

      <section>
        <h2>Brightness: {brightness}</h2>
        <input
          type="range"
          aria-label="Brightness"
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
          Temperature value
          <input
            type="text"
            inputMode="numeric"
            value={temp}
            onChange={(event) => setTemp(event.target.value)}
            aria-describedby="temp-hint"
          />
        </label>
        <p id="temp-hint" className="hint">
          Whole number only. Apollo does not yet define an accepted temperature range (open
          decision Q1), so no range is enforced here.
        </p>
        <button type="button" disabled={busy} onClick={() => void applyTemp()}>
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
