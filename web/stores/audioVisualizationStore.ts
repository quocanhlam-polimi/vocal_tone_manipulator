import { create } from "zustand";

interface AudioVisualizationState {
  waveform: Float32Array | null;
  publishWaveform: (data: Float32Array) => void;
}

export const useAudioVisualizationStore = create<AudioVisualizationState>(
  (set) => ({
    waveform: null,

    publishWaveform: (data) => set({ waveform: data }),
  }),
);

// Convenient non-hook access
export const audioVisualizationStore = useAudioVisualizationStore;
