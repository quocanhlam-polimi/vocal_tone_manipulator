import { create } from "zustand";

type RecordingStatus =
  | "idle"
  | "recording"
  | "stopping"
  | "processing"
  | "error";

interface RecordState {
  recording: boolean;
  loading: boolean;
  status: RecordingStatus;
  error: string | null;
  startRequestId: number;
  stopRequestId: number;
}

interface RecordStateStore {
  state: RecordState;

  setRecording: (value: boolean) => void;
  setLoading: (value: boolean) => void;

  requestStartRecording: () => void;
  requestStopRecording: () => void;

  setStatus: (status: RecordingStatus) => void;
  setError: (error: string | null) => void;

  resetConfig: () => void;
}

const defaultState: RecordState = {
  recording: false,
  loading: false,

  status: "idle",
  error: null,

  startRequestId: 0,
  stopRequestId: 0,
};

export const useRecordStateStore = create<RecordStateStore>((set) => ({
  state: defaultState,

  setRecording: (value) =>
    set((state) => ({
      state: {
        ...state.state,
        recording: value,
      },
    })),

  setLoading: (value) =>
    set((state) => ({
      state: {
        ...state.state,
        loading: value,
      },
    })),

  requestStartRecording: () =>
    set((state) => ({
      state: {
        ...state.state,
        startRequestId: state.state.startRequestId + 1,
      },
    })),

  requestStopRecording: () =>
    set((state) => ({
      state: {
        ...state.state,
        stopRequestId: state.state.stopRequestId + 1,
      },
    })),

  setStatus: (status) =>
    set((state) => ({
      state: {
        ...state.state,
        status,
      },
    })),

  setError: (error) =>
    set((state) => ({
      state: {
        ...state.state,
        error,
      },
    })),

  resetConfig: () => set({ state: defaultState }),
}));
