import asyncio
import numpy as np
from app.services.matlab_service import MatlabService

class AudioFilter:
    def __init__(self, sample_rate: int, matlab_service: MatlabService):
        self.sample_rate = sample_rate
        self.sos = None
        self.zi = None
        self.preset_filter = None
        self.matlab_service = matlab_service

    def configure(self, config: dict):
        self.preset_filter = config.get("presetFilter")
        self.zi = None

    async def process(self, audio: np.ndarray) -> np.ndarray:
        output = await asyncio.to_thread(
            self.matlab_service.process_letalker,
            audio,
            self.zi,
            self.preset_filter,
            self.sample_rate,
        )
        return output

        # if self.sos is None:
        #     return audio
        #
        # if self.zi is None:
        #     self.zi = np.zeros(
        #         (self.sos.shape[0], 2),
        #         dtype=np.float64,
        #     )
        #
        # output, self.zi = sosfilt(
        #     self.sos,
        #     audio,
        #     zi=self.zi,
        # )
        #
        # return output.astype(np.float32)
