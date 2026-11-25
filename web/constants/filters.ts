type Filter = {
  type: string;
  title: string;
  configurations: FilterConfiguration[];
};

type FilterConfiguration = {
  parameter: string;
  title: string;
  defaultValue: any;
  type: string;
  values?: {
    value: string;
    label: string;
  }[];
};

export const PRESET_FILTERS: {
  value: string;
  label: string;
}[] = [
  {
    label: "Baseline",
    value: "baseline",
  },
  {
    label: "Chesty",
    value: "chesty",
  },
  {
    label: "Heady",
    value: "heady",
  },
  {
    label: "Nasal",
    value: "nasal",
  },
  {
    label: "Breathy",
    value: "breathy",
  },
  {
    label: "Raspy",
    value: "raspy",
  },
  {
    label: "Classical",
    value: "classical",
  },
];

export const FILTERS: Filter[] = [
  {
    type: "peaking",
    title: "Peaking",
    configurations: [
      {
        parameter: "frequency",
        title: "Frequency (Hz)",
        defaultValue: 100,
        type: "number",
      },
      {
        parameter: "gainDb",
        title: "Gain (dB)",
        defaultValue: 0,
        type: "number",
      },
      {
        parameter: "q",
        title: "Q",
        defaultValue: 100,
        type: "number",
      },
    ],
  },
  {
    type: "lowpass",
    title: "Low-pass filter",
    configurations: [
      {
        parameter: "frequency",
        title: "Cut-off Frequency (Hz)",
        defaultValue: 100,
        type: "number",
      },
    ],
  },
  {
    type: "lowpass_matlab",
    title: "Low-pass filter (MATLAB)",
    configurations: [
      {
        parameter: "frequency",
        title: "Cut-off Frequency (Hz)",
        defaultValue: 100,
        type: "number",
      },
    ],
  },
  {
    type: "letalker_matlab",
    title: "LeTalker filter (MATLAB)",
    configurations: [
      {
        parameter: "effect_type",
        title: "Effect type",
        type: "select",
        defaultValue: "baseline",
        values: [],
      },
    ],
  },
  {
    type: "highpass",
    title: "High-pass filter",
    configurations: [
      {
        parameter: "frequency",
        title: "Cut-off Frequency (Hz)",
        defaultValue: 100,
        type: "number",
      },
    ],
  },
];
