import { create } from "zustand";

interface GlobalConfig {
  inputMode?: "file" | "record";
  welcomeOpen: boolean;
  presetFilter?: string;
  presetStrength?: number;
}

interface GlobalConfigStore {
  config: GlobalConfig;

  setInputMode: (inputMode: "file" | "record") => void;
  setWelcomeOpen: (value: boolean) => void;

  initializeFilter: () => void;

  setPresetFilter: (value: string) => void;

  resetConfig: () => void;
}

const defaultConfig: GlobalConfig = {
  inputMode: undefined,
  welcomeOpen: true,
};

export const useGlobalConfigStore = create<GlobalConfigStore>((set) => ({
  config: defaultConfig,

  setInputMode: (inputMode) =>
    set((state) => ({
      config: {
        ...state.config,
        inputMode,
      },
    })),

  setWelcomeOpen: (value) =>
    set((state) => ({
      config: {
        ...state.config,
        welcomeOpen: value,
      },
    })),

  initializeFilter: () =>
    set((state) => ({
      config: {
        ...state.config,
        presetFilter: "baseline",
        presetStrength: 1,
      },
    })),

  setPresetFilter: (value) =>
    set((state) => ({
      config: {
        ...state.config,
        presetFilter: value,
        presetStrength: 1,
      },
    })),

  resetConfig: () => set({ config: defaultConfig }),
}));
