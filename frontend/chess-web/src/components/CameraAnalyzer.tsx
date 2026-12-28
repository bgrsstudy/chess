import { useEffect, useRef, useState } from 'react';
import { Link } from 'react-router-dom';
import { CameraCoach } from './CameraCoach';

interface CameraAnalyzerProps {
  onSnapshot?: (dataUrl: string) => void;
  remoteFrame?: string | null;
  fullPage?: boolean;
}

export function CameraAnalyzer({ onSnapshot, remoteFrame = null, fullPage = false }: CameraAnalyzerProps) {
  const videoRef = useRef<HTMLVideoElement | null>(null);
  const canvasRef = useRef<HTMLCanvasElement | null>(null);
  const prevFrameRef = useRef<Uint8ClampedArray | null>(null);
  const streamRef = useRef<MediaStream | null>(null);

  const [active, setActive] = useState(false);
  const [autoCapture, setAutoCapture] = useState(true);
  const [myColor, setMyColor] = useState<'w' | 'b'>('w');
  const [error, setError] = useState<string | null>(null);
  const [captures, setCaptures] = useState<{ url: string; time: string }[]>([]);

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
      prevFrameRef.current = null;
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

  function captureFrame(force = false) {
    const video = videoRef.current;
    const canvas = canvasRef.current;
    if (!video || !canvas || video.videoWidth === 0) return;

    canvas.width = 320;
    canvas.height = 240;
    const ctx = canvas.getContext('2d', { willReadFrequently: true });
    if (!ctx) return;

    ctx.drawImage(video, 0, 0, canvas.width, canvas.height);
    const frame = ctx.getImageData(0, 0, canvas.width, canvas.height).data;

    if (!force && prevFrameRef.current) {
      let diff = 0;
      const step = 32; // sample every 8th pixel (RGBA)
      for (let i = 0; i < frame.length; i += step) {
        diff += Math.abs(frame[i] - prevFrameRef.current[i]);
      }
      const avgDiff = diff / (frame.length / step);
      // A pawn move changes only a small part of the image.
      if (avgDiff < 12) {
        let changed = 0;
        for (let i = 0; i < frame.length; i += step) {
          if (Math.abs(frame[i] - prevFrameRef.current[i]) > 45) changed++;
        }
        if (changed < 24) return;
      }
    }

    prevFrameRef.current = new Uint8ClampedArray(frame);
    const dataUrl = canvas.toDataURL('image/jpeg', 0.8);
    const time = new Date().toLocaleTimeString();
    setCaptures((prev) => [{ url: dataUrl, time }, ...prev.slice(0, 5)]);
    onSnapshot?.(dataUrl);
  }

  useEffect(() => {
    if (!active || !autoCapture) return;
    const id = window.setInterval(() => captureFrame(false), 2500);
    return () => window.clearInterval(id);
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [active, autoCapture]);

  return (
    <div className="mt-4 rounded border border-[#2A2A2A] bg-[#121212] p-4">
      <div className="mb-3 flex flex-wrap items-center justify-between gap-2">
        <p className="text-xs font-semibold uppercase tracking-wider text-[#D4AF37]">
          Offline Board Camera — My Side: {myColor === 'w' ? 'White' : 'Black'} (Opponent: {myColor === 'w' ? 'Black' : 'White'})
        </p>
        <div className="flex flex-wrap items-center gap-2">
          <select
            aria-label="Select my side"
            value={myColor}
            onChange={(e) => setMyColor(e.target.value as 'w' | 'b')}
            className="rounded border border-[#2A2A2A] bg-[#181818] px-2 py-1 text-xs text-[#F5F5F0] focus:border-[#D4AF37] focus:outline-none"
          >
            <option value="w">My side: White</option>
            <option value="b">My side: Black</option>
          </select>
          {!fullPage && (
            <Link
              to="/camera"
              className="rounded border border-[#D4AF37]/60 px-3 py-1 text-xs text-[#D4AF37] hover:bg-[#D4AF37]/10"
            >
              Open Full Camera Page →
            </Link>
          )}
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
                onClick={() => captureFrame(true)}
                className="rounded border border-[#D4AF37]/60 px-3 py-1 text-xs text-[#D4AF37] hover:bg-[#D4AF37]/10"
              >
                Capture Now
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

      <label className="mb-3 flex cursor-pointer items-center gap-2 text-xs text-[#C8C8C0]">
        <input
          type="checkbox"
          checked={autoCapture}
          onChange={(e) => setAutoCapture(e.target.checked)}
          className="accent-[#D4AF37]"
        />
        Auto-capture whenever the board changes
      </label>

      {error && <p className="mb-2 text-xs text-red-400">{error}</p>}

      <video
        ref={videoRef}
        playsInline
        muted
        className={`w-full rounded border border-[#2A2A2A] bg-black ${
          active ? (fullPage ? 'block max-h-[420px] object-contain' : 'block max-h-64 object-cover') : 'hidden'
        }`}
      />
      <canvas ref={canvasRef} className="hidden" />

      {remoteFrame && !active && (
        <div className="mt-3 rounded border border-[#D4AF37]/40 bg-[#181818] p-2">
          <p className="mb-1 text-[10px] uppercase tracking-wider text-[#D4AF37]">
            Live Frame from Paired Device
          </p>
          <img
            src={remoteFrame}
            alt="Remote camera feed"
            className={`w-full rounded ${fullPage ? 'max-h-[420px] object-contain' : 'max-h-64 object-cover'}`}
          />
        </div>
      )}

      {(active ? captures[0]?.url : remoteFrame || captures[0]?.url) && (
        <CameraCoach key={myColor} side={myColor}
          frame={active ? captures[0].url : remoteFrame || captures[0].url} />
      )}

      {captures.length > 0 && (
        <div className="mt-3">
          <p className="mb-2 text-[11px] uppercase tracking-wider text-[#A8A8A0]">
            Captured Board Steps ({captures.length})
          </p>
          <div className="grid grid-cols-3 gap-2 sm:grid-cols-6">
            {captures.map((cap, idx) => (
              <div key={idx} className="overflow-hidden rounded border border-[#2A2A2A] bg-[#181818]">
                <img src={cap.url} alt={`Capture ${cap.time}`} className="h-14 w-full object-cover" />
                <p className="truncate px-1 py-0.5 text-center text-[9px] text-[#A8A8A0]">{cap.time}</p>
              </div>
            ))}
          </div>
        </div>
      )}
    </div>
  );
}
