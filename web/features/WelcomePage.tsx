"use client";

import { Card } from "@/components/ui/card";
import {
  Dialog,
  DialogClose,
  DialogContent,
  DialogHeader,
} from "@/components/ui/dialog";
import { useGlobalConfigStore } from "@/stores/useGlobalConfigStore";

export const WelcomePage = () => {
  const { setInputMode, setWelcomeOpen } = useGlobalConfigStore(
    (state) => state,
  );

  const { welcomeOpen } = useGlobalConfigStore((state) => state.config);

  const handleSetInputMode = (mode: "record" | "file") => {
    setInputMode(mode);
    setWelcomeOpen(false);
  };

  return (
    <Dialog open={welcomeOpen}>
      <DialogClose className="hidden" />
      <DialogContent>
        <DialogHeader>Start using with one of the options below:</DialogHeader>
        <div className="grid grid-cols-2 gap-4 h-full">
          <Card
            className="w-full h-full flex items-center justify-center"
            onClick={() => handleSetInputMode("file")}
          >
            Import audio file
          </Card>
          <Card
            className="w-full h-full flex items-center justify-center"
            onClick={() => handleSetInputMode("record")}
          >
            Record
          </Card>
        </div>
      </DialogContent>
    </Dialog>
  );
};
