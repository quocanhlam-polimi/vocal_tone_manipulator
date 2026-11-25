"use client";

import AudioStreamerClient from "@/services/AudioStreamerClient";
import { FilterPresets } from "./FilterPresets";
import { AudioControls } from "./AudioControls";
import { FeedbackGraphs } from "./FeedbackGraphs";
import { ControlPanel } from "./ControlPanel";

export const VocalManipulatorRoot = () => {
  return (
    <div className="p-4 flex flex-col gap-4 overflow-hidden">
      {/* control panel */}
      <ControlPanel />

      <div className="grid grid-cols-[1fr_3fr] gap-4">
        {/* Filter presets */}
        <FilterPresets />
        <div className="flex flex-col gap-4">
          {/* Audio controls */}
          <AudioControls />

          {/* Feedback graphs */}
          <FeedbackGraphs />
        </div>
      </div>

      <AudioStreamerClient />
    </div>
  );
};
