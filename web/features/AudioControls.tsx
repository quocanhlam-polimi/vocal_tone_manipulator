import { Led } from "@/components/audio-ui/led";
import { Button } from "@/components/ui/button";
import { Card, CardContent } from "@/components/ui/card";
import { useGlobalConfigStore } from "@/stores/useGlobalConfigStore";
import { useRecordStateStore } from "@/stores/useRecordStateStore";
import { useMemo } from "react";

export const AudioControls = () => {
  const inputMode = useGlobalConfigStore((state) => state.config.inputMode);
  const initializeFilter = useGlobalConfigStore(
    (state) => state.initializeFilter,
  );

  const loading = useRecordStateStore((state) => state.state.loading);

  const status = useRecordStateStore((s) => s.state.status);
  const { requestStartRecording, requestStopRecording } = useRecordStateStore(
    (s) => s,
  );

  const recording = useMemo(() => status === "recording", [status]);

  const handleRecording = () => {
    if (recording) {
      requestStopRecording();
    } else {
      initializeFilter();
      requestStartRecording();
    }
  };

  if (!inputMode) {
    return null;
  }

  if (inputMode === "record") {
    return (
      <Card>
        <CardContent>
          <Button
            disabled={loading}
            aria-pressed={recording}
            onClick={handleRecording}
            size="sm"
            variant="outline"
          >
            <Led blink label="Recording" on={recording} tone="destructive" />
            {recording ? "Stop" : "Start"}
          </Button>
        </CardContent>
      </Card>
    );
  }

  return (
    <Card>
      <CardContent>Audio Controls</CardContent>
    </Card>
  );
};
