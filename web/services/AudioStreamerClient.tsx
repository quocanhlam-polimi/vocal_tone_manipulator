"use client";

import { useCallback, useEffect, useRef } from "react";
import { useRecordStateStore } from "@/stores/useRecordStateStore";
import { useGlobalConfigStore } from "@/stores/useGlobalConfigStore";
import { audioVisualizationStore } from "@/stores/audioVisualizationStore";

export default function AudioStreamerClient() {
  const presetFilter = useGlobalConfigStore(
    (state) => state.config.presetFilter,
  );

  const startRequestId = useRecordStateStore((s) => s.state.startRequestId);
  const stopRequestId = useRecordStateStore((s) => s.state.stopRequestId);

  const setStatus = useRecordStateStore((s) => s.setStatus);
  const setError = useRecordStateStore((s) => s.setError);

  const audioContextRef = useRef<AudioContext | null>(null);
  const streamRef = useRef<MediaStream | null>(null);
  const wsRef = useRef<WebSocket | null>(null);
  const workletRef = useRef<AudioWorkletNode | null>(null);
  const sourceRef = useRef<MediaStreamAudioSourceNode | null>(null);

  const originalSamplesRef = useRef<Float32Array>(new Float32Array(2048));
  // const originalSamplesAnimationId = useRef(0);
  // const originalSamplesLastPublish = useRef(0);

  useEffect(() => {
    const ws = wsRef.current;

    if (!ws || ws.readyState !== WebSocket.OPEN) {
      return;
    }

    if (!presetFilter) {
      return;
    }

    ws.send(
      JSON.stringify({
        type: "filter_config",
        config: {
          presetFilter,
        },
      }),
    );
  }, [presetFilter]);

  const startRecording = useCallback(async () => {
    try {
      setError(null);
      setStatus("processing");

      // 1. Request microphone access
      const stream = await navigator.mediaDevices.getUserMedia({
        audio: {
          channelCount: 1,
          echoCancellation: false,
          noiseSuppression: false,
          autoGainControl: false,
        },
      });

      streamRef.current = stream;

      // 2. Create audio context
      const audioContext = new AudioContext();
      audioContextRef.current = audioContext;

      await audioContext.audioWorklet.addModule("/pcm-processor.js");

      // 3. Create AudioWorklet
      const worklet = new AudioWorkletNode(audioContext, "pcm-processor", {
        numberOfInputs: 1,
        numberOfOutputs: 1,
        outputChannelCount: [1],
      });

      workletRef.current = worklet;

      // 4. Connect microphone to AudioWorklet
      const source = audioContext.createMediaStreamSource(stream);
      sourceRef.current = source;

      source.connect(worklet);
      worklet.connect(audioContext.destination);

      // 5. Establish WebSocket connection
      const ws = new WebSocket("ws://localhost:8000/ws/audio");
      ws.binaryType = "arraybuffer";
      wsRef.current = ws;

      ws.onopen = () => {
        // Tell Python the audio sample rate
        ws.send(
          JSON.stringify({
            type: "init",
            sampleRate: audioContext.sampleRate,
          }),
        );

        setStatus("recording");
      };

      // 6. Send captured audio to Python
      worklet.port.onmessage = (event) => {
        const samples = event.data as Float32Array;

        originalSamplesRef.current = samples;
        audioVisualizationStore.getState().publishWaveform(samples);

        // request animation to waveform
        // const update = (timestamp: number) => {
        //   if (timestamp - originalSamplesLastPublish.current >= 33) {
        //     // Copy the data so consumers get a stable snapshot
        //     audioVisualizationStore.getState().publishWaveform(samples);

        //     originalSamplesLastPublish.current = timestamp;
        //   }

        //   originalSamplesAnimationId.current = requestAnimationFrame(update);
        // };

        // originalSamplesAnimationId.current = requestAnimationFrame(update);

        if (ws.readyState === WebSocket.OPEN) {
          ws.send(event.data.buffer);
        }
      };

      // 7. Receive processed audio from Python
      ws.onmessage = (event) => {
        const samples = new Float32Array(event.data);

        // Transfer processed samples to AudioWorklet
        worklet.port.postMessage(samples, [samples.buffer]);
      };

      ws.onerror = (error) => {
        setStatus("error");
        setError(error instanceof Error ? error.message : "Recording failed");
      };

      ws.onclose = () => {
        setStatus("idle");
      };
    } catch (error) {
      console.error(error);
      setStatus("error");
      setError(error instanceof Error ? error.message : "Recording failed");

      stop();
    }
  }, [setStatus, setError]);

  const stopRecording = useCallback(() => {
    wsRef.current?.close();
    wsRef.current = null;

    sourceRef.current?.disconnect();
    workletRef.current?.disconnect();

    streamRef.current?.getTracks().forEach((track) => track.stop());

    audioContextRef.current?.close();

    sourceRef.current = null;
    workletRef.current = null;
    streamRef.current = null;
    audioContextRef.current = null;

    setStatus("idle");
  }, [setStatus]);

  // Listen for start commands
  useEffect(() => {
    if (startRequestId > 0) {
      void startRecording();
    }
  }, [startRequestId, startRecording]);

  // Listen for stop commands
  useEffect(() => {
    if (stopRequestId > 0) {
      stopRecording();
    }
  }, [stopRequestId, stopRecording]);

  // Cleanup on unmount
  useEffect(() => {
    return () => {
      audioContextRef.current?.close();
      workletRef.current?.disconnect();
      sourceRef.current?.disconnect();

      streamRef.current?.getTracks().forEach((track) => {
        track.stop();
      });

      wsRef.current?.close();
    };
  }, []);

  return null;
}
