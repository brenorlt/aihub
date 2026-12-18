import React, { useState, useLayoutEffect } from "react";
import { Button } from "@heroui/react";
import { Moon, Sun } from "lucide-react";

function initial() {
  try {
    const saved = localStorage.getItem("orbit.mode");
    if (saved === "dark" || saved === "light") return saved;
  } catch {}
  return matchMedia("(prefers-color-scheme: dark)").matches ? "dark" : "light";
}
export default function Themes() {
  const [mode, setMode] = useState(initial);
  useLayoutEffect(() => {
    document.documentElement.dataset.mode = mode;
  }, [mode]);
  const dark = mode === "dark";
  const label = dark ? "Ativar modo claro" : "Ativar modo escuro";
  return (
    <Button
      isIconOnly
      variant="ghost"
      className="icon mode"
      aria-label={label}
      title={label}
      onPress={() => {
        const next = dark ? "light" : "dark";
        setMode(next);
        try {
          localStorage.setItem("orbit.mode", next);
        } catch {}
      }}
    >
      {dark ? <Sun /> : <Moon />}
    </Button>
  );
}
