// Small form controls shared by the library and reader sheets. They are
// themed entirely through CSS variables, so the same control picks up the
// reader's paper colours when it is shown inside the reader.

export function Segmented({ value, options, onChange, label }) {
  const index = Math.max(
    0,
    options.findIndex((option) => option.value === value)
  );
  return (
    <div
      className="seg"
      role="radiogroup"
      aria-label={label}
      style={{ "--n": options.length, "--i": index }}
    >
      <span className="seg-thumb" aria-hidden="true" />
      {options.map((option) => (
        <button
          key={option.value}
          type="button"
          role="radio"
          aria-checked={option.value === value}
          disabled={option.disabled}
          className="seg-item"
          onClick={() => onChange(option.value)}
        >
          {option.label}
        </button>
      ))}
    </div>
  );
}

export function Switch({ checked, onChange, label, hint }) {
  return (
    <button
      type="button"
      role="switch"
      aria-checked={checked}
      className="row row-switch"
      onClick={() => onChange(!checked)}
    >
      <span className="row-text">
        <span className="row-label">{label}</span>
        {hint && <span className="row-hint">{hint}</span>}
      </span>
      <span className={"switch" + (checked ? " on" : "")} aria-hidden="true">
        <span className="knob" />
      </span>
    </button>
  );
}

export function Range({ value, min, max, step, onChange, label, ...rest }) {
  const fraction = (value - min) / (max - min || 1);
  return (
    <input
      type="range"
      className="range"
      aria-label={label}
      min={min}
      max={max}
      step={step}
      value={value}
      style={{ "--p": Math.min(100, Math.max(0, fraction * 100)) + "%" }}
      onChange={(event) => onChange(Number(event.target.value))}
      {...rest}
    />
  );
}

export function SliderRow({ label, value, min, max, step, onChange, format }) {
  return (
    <label className="row row-slider">
      <span className="row-label">{label}</span>
      <Range
        label={label}
        value={value}
        min={min}
        max={max}
        step={step}
        onChange={onChange}
      />
      <output className="row-value">{format ? format(value) : value}</output>
    </label>
  );
}

export function Field({ label, children }) {
  return (
    <div className="field">
      <span className="field-label">{label}</span>
      {children}
    </div>
  );
}
