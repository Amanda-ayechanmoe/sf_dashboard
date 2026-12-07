import { useEffect, useState } from "react";

// Recharts needs concrete colors, so read the CSS custom properties (which
// switch with prefers-color-scheme) and re-read when the scheme changes.
const VARS = ["--series-1", "--grid", "--axis", "--text-muted", "--surface-1", "--text-primary"];

function read() {
  const cs = getComputedStyle(document.documentElement);
  return Object.fromEntries(VARS.map((v) => [v.slice(2), cs.getPropertyValue(v).trim()]));
}

export function useThemeColors() {
  const [colors, setColors] = useState(read);
  useEffect(() => {
    const mq = window.matchMedia("(prefers-color-scheme: dark)");
    const on = () => setColors(read());
    mq.addEventListener("change", on);
    return () => mq.removeEventListener("change", on);
  }, []);
  return colors;
}
