import { useEffect, useRef, useState } from 'react';

interface CameraAnalyzerProps {
  onSnapshot?: (dataUrl: string) => void;
}

export function CameraAnalyzer({ onSnapshot }: CameraAnalyzerProps) {
  const videoRef = useRef<HTMLVideoElement | null>(null);
  const canvasRef = useRef<HTMLCanvasElement | null>(null);
  const streamRef = useRef<MediaStream | null>(null);
  const [active, setActive] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [lastCapture, setLastCapture] = useState<string | null>(null);

  useEffect(() => {
    return () => {
      streamRef.current?.getTracks().forEach((track) => track.stop());
    };
  }, []);

  async function startCamera() {
    setError(null);
    try {
      const stream = await navigator.mediaDevices.getUserMedia({
        video: { facingMode: 'environment' },
        audio: false,
      });
      streamRef.current = stream;
      if (videoRef.current) {
        videoRef.current.srcObject = stream;
        await videoRef.current.play();
      }
      setActive(true);
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Unable to access camera.');
    }
  }

  function stopCamera() {
    streamRef.current?.getTracks().forEach((track) => track.stop());
    streamRef.current = null;
    if (videoRef.current) {
      videoRef.current.srcObject = null;
    }
    setActive(false);
  }

  function captureFrame() {
    const video = videoRef.current;
    const canvas = canvasRef.current;
    if (!video || !canvas) return;
    canvas.width = video.videoWidth || 640;
    canvas.height = video.videoHeight || 480;
    const ctx = canvas.getContext('2d');
    if (!ctx) return;
    ctx.drawImage(video, 0, 0, canvas.width, canvas.height);
    const dataUrl = canvas.toDataURL('image/jpeg', 0.85);
    setLastCapture(dataUrl);
    onSnapshot?.(dataUrl);
  }

  return (
    <div className="mt-4 rounded border border-[#2A2A2A] bg-[#121212] p-4">
      <div className="mb-3 flex flex-wrap items-center justify-between gap-2">
        <p className="text-xs font-semibold uppercase tracking-wider text-[#D4AF37]">
          Offline Board Camera (OWNER)
        </p>
        <div className="flex gap-2">
          {!active ? (
            <button
              type="button"
              onClick={startCamera}
              className="rounded bg-[#D4AF37] px-3 py-1 text-xs font-medium text-[#121212] hover:bg-[#E0BE52]"
            >
              Start Camera
            </button>
          ) : (
            <>
              <button
                type="button"
                onClick={captureFrame}
                className="rounded border border-[#D4AF37]/60 px-3 py-1 text-xs text-[#D4AF37] hover:bg-[#D4AF37]/10"
              >
                Capture Frame
              </button>
              <button
                type="button"
                onClick={stopCamera}
                className="rounded border border-red-500/60 px-3 py-1 text-xs text-red-400 hover:bg-red-900/20"
              >
                Stop
              </button>
            </>
          )}
        </div>
      </div>

      {error && <p className="mb-2 text-xs text-red-400">{error}</p>}

      <video
        ref={videoRef}
        playsInline
        muted
        className={`w-full rounded border border-[#2A2A2A] bg-black ${active ? 'block max-h-64 object-cover' : 'hidden'}`}
      />
      <canvas ref={canvasRef} className="hidden" />

      {lastCapture && (
        <p className="mt-2 text-[11px] text-[#A8A8A0]">
          Frame captured — ready for board analysis.
        </p>
      )}
    </div>
  );
}
