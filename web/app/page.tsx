"use client";

import { VocalManipulatorRoot } from "@/features/VocalManipulatorRoot";
import { WelcomePage } from "@/features/WelcomePage";
import { useTheme } from "next-themes";
import { useEffect } from "react";

export default function Home() {
  const { setTheme } = useTheme();

  useEffect(() => {
    setTheme("dark");
  }, [setTheme]);

  return (
    <div className="w-full h-screen overflow-hidden">
      <WelcomePage />
      <VocalManipulatorRoot />
    </div>
  );
}
