import { create } from "zustand";

interface GlobalConfig {
  inputMode?: "file" | "record";
  presetFilter?: string;
  presetStrength?: number;
}

interface GlobalConfigStore {
  config: GlobalConfig;

  setInputMode: (inputMode: "file" | "record") => void;
  initializeFilter: () => void;

  setPresetFilter: (value: string) => void;

  resetConfig: () => void;
}

const defaultConfig: GlobalConfig = {
  inputMode: undefined,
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
