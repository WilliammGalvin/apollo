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
  const [pending, setPending] = useState<string | null>(null);
  const [message, setMessage] = useState<string | null>(null);
  const [error, setError] = useState<string | null>(null);
  const [tempError, setTempError] = useState<string | null>(null);

  // An empty device field falls back to the server default (`lighta`).
  const target = device.trim() === "" ? undefined : device.trim();

  // Turn client/server failures into what to do next, not a raw message.
  function describeError(err: unknown): string {
    if (err instanceof ApolloError) {
      if (err.status === undefined) {
        return "Could not reach the Apollo server. Check that it is running (`make server`), then try again.";
      }
      if (err.status === 404) {
        return `Unknown device${target ? ` \u201c${target}\u201d` : ""}. Check the device name and try again.`;
      }
      if (err.status === 502) {
        return "The light did not accept the command. Check the device and driver, then try again.";
      }
      if (err.status === 400) {
        return `The server rejected the value: ${err.message}. Check the value and try again.`;
      }
      return err.message;
    }
    return err instanceof Error ? err.message : String(err);
  }

  async function run(label: string, action: () => Promise<void>): Promise<boolean> {
    setBusy(true);
    setPending(label);
    setError(null);
    setMessage(null);
    try {
      await action();
      setMessage(`${label} sent${target ? ` to ${target}` : ""}.`);
      return true;
    } catch (err) {
      setError(describeError(err));
      return false;
    } finally {
      setBusy(false);
      setPending(null);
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
    const parsed = /^-?\d+$/.test(trimmed) ? Number(trimmed) : NaN;
    if (!/^-?\d+$/.test(trimmed) || parsed < 1800 || parsed > 10000) {
      setTempError("Enter a whole-number temperature from 1800 to 10000, then try again.");
      setMessage(null);
      return;
    }
    setTempError(null);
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
          {pending === "On" || pending === "Off" ? "Sending\u2026" : isOn ? "Turn off" : "Turn on"}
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
          {pending === "Brightness" ? "Sending\u2026" : "Apply brightness"}
        </button>
      </section>

      <section>
        <h2>Colour (HSV)</h2>
        <label>
          Hue {hue}
          <input type="range" aria-label="Hue" min={0} max={360} value={hue} onChange={(event) => setHue(Number(event.target.value))} />
        </label>
        <label>
          Saturation {saturation}
          <input
            type="range"
            aria-label="Saturation"
            min={0}
            max={100}
            value={saturation}
            onChange={(event) => setSaturation(Number(event.target.value))}
          />
        </label>
        <label>
          Value {value}
          <input type="range" aria-label="Value" min={0} max={100} value={value} onChange={(event) => setValue(Number(event.target.value))} />
        </label>
        <button
          type="button"
          disabled={busy}
          onClick={() =>
            void run("HSV", () => client.setHsv(target, { h: hue, s: saturation, v: value }))
          }
        >
          {pending === "HSV" ? "Sending\u2026" : "Apply colour"}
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
            onChange={(event) => {
              setTemp(event.target.value);
              setTempError(null);
            }}
            aria-invalid={tempError !== null || undefined}
            aria-describedby={tempError ? "temp-hint temp-error" : "temp-hint"}
          />
        </label>
        <p id="temp-hint" className="hint">
          Whole number from 1800 to 10000.
        </p>
        {tempError ? (
          <p id="temp-error" className="error">
            {tempError}
          </p>
        ) : null}
        <button type="button" disabled={busy} onClick={() => void applyTemp()}>
          {pending === "Temperature" ? "Sending\u2026" : "Apply temperature"}
        </button>
      </section>

      {error ? (
        <p role="alert" className="error">
          {error}
        </p>
      ) : null}
      {message ? (
        <p role="status" className="message">
          {message}
        </p>
      ) : null}
    </main>
  );
}
