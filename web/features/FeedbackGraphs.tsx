import { Waveform } from "@/components/base/Waveform";
import { Card, CardContent } from "@/components/ui/card";
import { audioVisualizationStore } from "@/stores/audioVisualizationStore";
import { useEffect, useRef } from "react";

export const FeedbackGraphs = () => {
  const waveform = useRef<Float32Array>(new Float32Array(2048));
  useEffect(() => {
    // Subscribe to waveform updates
    const unsubscribe = audioVisualizationStore.subscribe(
      (state, previousState) => {
        if (state.waveform !== previousState.waveform && state.waveform) {
          waveform.current = state.waveform;
        }
      },
    );

    // Draw initial state if available
    const initialWaveform = audioVisualizationStore.getState().waveform;

    if (initialWaveform) {
      waveform.current = initialWaveform;
    }

    return unsubscribe;
  }, []);

  return (
    <Card>
      <CardContent>
        <Waveform
          title="Microphone input"
          color="#3b82f6"
          getSamples={() => waveform.current}
        />
      </CardContent>
    </Card>
  );
};
