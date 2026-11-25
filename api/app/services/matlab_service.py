from pathlib import Path
import threading

import matlab
import matlab.engine
import numpy as np
import copy

def apply_preset(base, preset):
    result = copy.deepcopy(base)

    for section, parameters in preset.items():
        result.setdefault(section, {}).update(parameters)

    return result

BASELINE = {
    "audio": {
        "mode": "glottis_pressure",
        "length": 1.42,
        "ug_scale": 350.0,
        "ag_scale": 0.08,
        "ag0": 0.05,
        "p_scale": 9000.0,
        "env_ag": 0.0,
        "env_tau": 0.015,
        "normalize": True,
    },
    "lungs": {
        "mode": "letalker",
        "pressure": 7840.0,
        "shimmer_pct": 0.0,
        "flutter_pct": 0.0,
        "bw_hz": 40.0,
    },
    "vt": {
        "vowel": "ii",
        "atten": 0.2,
        "area_scale": 1.0,
    },
    "lips": {
        "mode": "rl",
    },
    "noise": {
        "mode": "klatt",
        "REc": 1200.0,
        "psd_level": (4e-6)**2 / 12,
        "alpha": 0.2,
        "band_hz": [300, 3000],
        "filter_order": 2,
        "dist": "uniform",
    },
}

CHESTY = {
    "audio": {
        "mode": "glottis_pressure",
        "ag0": 0.035,
        "p_scale": 11000.0,
        "env_ag": 0.0,
    },
    "lungs": {
        "pressure": 9500.0,
    },
    "vt": {
        "vowel": "aa",
        "atten": 0.08,
    },
    "noise": {
        "mode": "none",
    },
}

HEADY = {
    "audio": {
        "mode": "glottis_pressure",
        "ag0": 0.075,
        "p_scale": 5500.0,
        "env_ag": 0.0,
    },
    "lungs": {
        "pressure": 5000.0,
    },
    "vt": {
        "vowel": "ii",
        "atten": 0.12,
    },
    "noise": {
        "mode": "none",
    },
}

BREATHY = {
    "audio": {
        "mode": "glottis_pressure",
        "ag0": 0.09,
        "p_scale": 6500.0,
        "env_ag": 0.0,
    },
    "lungs": {
        "pressure": 7000.0,
    },
    "noise": {
        "mode": "klatt",
        "psd_level": (1.2e-5)**2 / 12,
        "alpha": 0.5,
        "band_hz": [500, 10000],
        "filter_order": 2,
        "dist": "gaussian",
    },
    "vt": {
        "atten": 0.15,
    },
}

NASAL = {
    "audio": {
        "mode": "glottis_pressure",
        "ag0": 0.05,
        "p_scale": 9000.0,
    },
    "vt": {
        "vowel": "ih",
        "atten": 0.04,
        "area_scale": 0.85,
    },
    "noise": {
        "mode": "none",
    },
}

RASPY = {
    "audio": {
        "mode": "glottis_pressure",
        "ag0": 0.04,
        "p_scale": 11000.0,
    },
    "lungs": {
        "pressure": 9000.0,
        "shimmer_pct": 2.0,
        "flutter_pct": 1.5,
    },
    "noise": {
        "mode": "klatt",
        "psd_level": (8e-6)**2 / 12,
        "alpha": 0.35,
        "band_hz": [100, 6000],
        "filter_order": 2,
        "dist": "gaussian",
    },
    "vt": {
        "atten": 0.1,
    },
}

CLASSICAL = {
    "audio": {
        "mode": "glottis_pressure",
        "ag0": 0.045,
        "p_scale": 8500.0,
    },
    "lungs": {
        "pressure": 8000.0,
        "shimmer_pct": 0.0,
        "flutter_pct": 0.0,
    },
    "vt": {
        "vowel": "oo",
        "atten": 0.06,
        "area_scale": 1.0,
    },
    "noise": {
        "mode": "none",
    },
}

base_cfg = {
    "audio": {
        "mode": "glottis_pressure",
        "length": 1.42,
        "ug_scale": 350.0,
        "ag_scale": 0.08,
        "ag0": 0.05,
        "p_scale": 9000.0,
        "env_ag": 0.0,
        "env_tau": 0.015,
        "normalize": True,
    },
    "lungs": {
        "mode": "letalker",
        "pressure": 7840.0,
        "shimmer_pct": 0.0,
        "flutter_pct": 0.0,
        "bw_hz": 40.0,
        "taper_enable": True,
        "t_on": 0.02,
        "t_off": -0.05,
        "tau_on": 0.01,
        "tau_off": 0.025,
        "transition_type": "raised_cos",
    },
    "vt": {
        "vowel": "ii",
        "atten": 0.002,
        "area_scale": 1.0,
        "resample_enable": False,
        "target": 13.5,
        "resample_method": "pchip",
        "target_type": "length",
        "dynamic": False,
        "vowels": ["aa", "ii", "uu"],
        "t_trans": matlab.double([[0.50, 1.10]]),
        "transition_type": "raised_cos",
        "tau": 0.15,
    },
    "lips": {
        "mode": "rl",
    },
    "noise": {
        "mode": "klatt",
        "REc": 1200.0,
        "psd_level": (4e-6)**2 / 12,
        "alpha": 0.2,
        "band_hz": matlab.double([[300, 3000]]),
        "filter_order": 2,
        "dist": "uniform",
    },
    "input": {
        "fs_sim": 44100.0,
    },
    "trachea": {
        "areas": "trach",
    },
    "output": {
        "log_sections": False,
    },
}

def get_preset(type):
    if type == 'chesty':
        return CHESTY
    if type == 'heady':
        return HEADY
    if type == 'nasal':
        return NASAL
    if type == 'breathy':
        return BREATHY
    if type == 'raspy':
        return RASPY
    if type == 'classical':
        return CLASSICAL
    return BASELINE


class MatlabService:
    def __init__(self):
        self.engine = None
        self.lock = threading.Lock()

        # Resolve the MATLAB folder relative to the project
        self.matlab_dir = (
            Path(__file__).resolve().parents[2] / "matlab"
        )

    def start(self):
        if self.engine is not None:
            return

        self.engine = matlab.engine.start_matlab(
            "-nodesktop -nosplash"
        )

        # Add the folder containing your .m files
        self.engine.addpath(
            str(self.matlab_dir),
            nargout=0,
        )

        print("MATLAB Engine started")

    def process_audio(
        self,
        audio: np.ndarray,
        zi: np.ndarray,
        cutoff: float,
        sample_rate: int,
    ) -> np.ndarray:

        if self.engine is None:
            raise RuntimeError("MATLAB Engine is not running")

        # Convert NumPy array to a MATLAB column vector
        audio = np.asarray(audio, dtype=np.float64).reshape(-1, 1)
        matlab_audio = matlab.double(audio.tolist())
        if zi is None:
            matlab_zi = matlab.double([])
        else:
            matlab_zi = matlab.double(
                np.asarray(zi).reshape(-1, 1).tolist()
            )

        # Call lowpass_audio.m
        with self.lock:
            result, updated_zi = self.engine.lowpass_audio(
                matlab_audio,
                matlab_zi,
                cutoff,
                float(sample_rate),
                nargout=2,
            )

        # Convert MATLAB result back to NumPy
        processed_audio = np.asarray(result, dtype=np.float32).reshape(-1)
        updated_zi = np.asarray(updated_zi, dtype=np.float64).reshape(-1)

        return processed_audio, updated_zi

    def process_letalker(
        self,
        audio: np.ndarray,
        zi: np.ndarray,
        preset_filter,
        sample_rate: int,
    ) -> np.ndarray:
        if self.engine is None:
            raise RuntimeError("MATLAB Engine is not running")

        # Convert NumPy array to a MATLAB column vector
        audio = np.asarray(audio, dtype=np.float64).reshape(-1, 1)
        matlab_audio = matlab.double(audio.tolist())
        if zi is None:
            matlab_zi = matlab.double([])
        else:
            matlab_zi = matlab.double(
                np.asarray(zi).reshape(-1, 1).tolist()
            )

        preset = get_preset(preset_filter)
        cfg = apply_preset(base_cfg, preset)

        # Call lowpass_audio.m
        with self.lock:
            result = self.engine.lt_main(
                matlab_audio,
                float(sample_rate),
                cfg,
                nargout=1,
            )

        # Convert MATLAB result back to NumPy
        processed_audio = np.asarray(result, dtype=np.float32).reshape(-1)

        return processed_audio

    def stop(self):
        if self.engine is not None:
            self.engine.quit()
            self.engine = None
            print("MATLAB Engine stopped")