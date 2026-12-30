import { useCallback, useEffect, useState } from 'react';
import { getStoredToken } from '../lib/api';

type Channel = 'stable' | 'beta' | 'developer';

type AppRelease = {
  id: string;
  version: string;
  buildNumber: number;
  patchNumber: number;
  platform: string;
  channel: string;
  releaseType: string;
  mandatory: boolean;
  minSupportedVersion: string;
  rolloutPercent: number;
  status: string;
  releaseNotes: string;
  artifactUrl?: string | null;
  sha256Checksum: string;
  shorebirdPatchId?: string | null;
  publishedAtUtc: string;
};

type RemoteConfigItem = {
  id: string;
  version: number;
  channel: string;
  configJson: string;
  sha256Checksum: string;
  status: string;
  notes: string;
  publishedAtUtc: string;
};

type AuditLogItem = {
  id: string;
  actorId: string;
  action: string;
  targetType: string;
  targetId: string;
  detailJson: string;
  createdAtUtc: string;
};

type Analytics = {
  totalChecks: number;
  downloadsSucceeded: number;
  appliesSucceeded: number;
  appliesFailed: number;
  rollbacks: number;
  successRatePercent: number;
  activeClientVersions: Record<string, number>;
  eventsByChannel: Record<string, number>;
};

type Dashboard = {
  channel: Channel;
  latestVersion: string | null;
  latestPatchNumber: number;
  minSupportedVersion: string;
  activeConfigVersion: number;
  activeConfigJson: string;
  releases: AppRelease[];
  configHistory: RemoteConfigItem[];
  auditLogs: AuditLogItem[];
  analytics: Analytics;
};

const EMERGENCY_FEATURES = [
  'onlineArena',
  'friendlyMatches',
  'chessAcademy',
  'stockfishCoach',
  'dailyRewards',
  'leaderboards',
  'cameraAnalysis',
] as const;

export function UpdateManagementPanel({ apiBase }: { apiBase: string }) {
  const [channel, setChannel] = useState<Channel>('stable');
  const [data, setData] = useState<Dashboard | null>(null);
  const [statusMsg, setStatusMsg] = useState('');
  const [errorMsg, setErrorMsg] = useState('');
  const [loading, setLoading] = useState(false);

  // Release form state
  const [version, setVersion] = useState('1.0.0');
  const [buildNumber, setBuildNumber] = useState(1);
  const [patchNumber, setPatchNumber] = useState(1);
  const [platform, setPlatform] = useState<'android' | 'ios' | 'web' | 'all'>('android');
  const [releaseType, setReleaseType] = useState<'patch' | 'release'>('patch');
  const [mandatory, setMandatory] = useState(false);
  const [minSupportedVersion, setMinSupportedVersion] = useState('1.0.0');
  const [rolloutPercent, setRolloutPercent] = useState(100);
  const [releaseNotes, setReleaseNotes] = useState('');
  const [artifactUrl, setArtifactUrl] = useState('');
  const [shorebirdPatchId, setShorebirdPatchId] = useState('');

  // Remote config editor state
  const [configDraft, setConfigDraft] = useState('');
  const [configNotes, setConfigNotes] = useState('');

  const authedFetch = useCallback(async (path: string, init: RequestInit = {}) => {
    const token = getStoredToken();
    const res = await fetch(`${apiBase}${path}`, {
      ...init,
      headers: {
        'Content-Type': 'application/json',
        ...(token ? { Authorization: `Bearer ${token}` } : {}),
        ...(init.headers ?? {}),
      },
    });
    if (!res.ok) {
      const body = await res.json().catch(() => ({}));
      throw new Error(body.error ?? `Request failed (${res.status})`);
    }
    return res.json();
  }, [apiBase]);

  const load = useCallback(async () => {
    setLoading(true);
    setErrorMsg('');
    try {
      const next = (await authedFetch(`/api/admin/updates/dashboard?channel=${channel}`)) as Dashboard;
      setData(next);
      setConfigDraft(JSON.stringify(JSON.parse(next.activeConfigJson), null, 2));
    } catch (err) {
      setErrorMsg(err instanceof Error ? err.message : 'Could not load update dashboard.');
    } finally {
      setLoading(false);
    }
  }, [authedFetch, channel]);

  useEffect(() => {
    void load();
  }, [load]);

  async function publishRelease(e: React.FormEvent) {
    e.preventDefault();
    setStatusMsg('');
    setErrorMsg('');
    try {
      await authedFetch('/api/admin/updates/releases', {
        method: 'POST',
        body: JSON.stringify({
          version,
          buildNumber: Number(buildNumber),
          patchNumber: Number(patchNumber),
          platform,
          channel,
          releaseType,
          mandatory,
          minSupportedVersion,
          rolloutPercent: Number(rolloutPercent),
          releaseNotes,
          artifactUrl: artifactUrl.trim() || null,
          sha256Checksum: null,
          shorebirdPatchId: shorebirdPatchId.trim() || null,
        }),
      });
      setStatusMsg(`Published ${releaseType} ${version} (patch ${patchNumber}) to ${channel}.`);
      setReleaseNotes('');
      await load();
    } catch (err) {
      setErrorMsg(err instanceof Error ? err.message : 'Publish failed.');
    }
  }

  async function rollbackRelease(id: string) {
    setStatusMsg('');
    setErrorMsg('');
    try {
      await authedFetch(`/api/admin/updates/releases/${id}/rollback`, { method: 'POST' });
      setStatusMsg('Release rolled back and clients notified.');
      await load();
    } catch (err) {
      setErrorMsg(err instanceof Error ? err.message : 'Rollback failed.');
    }
  }

  async function updateRollout(r: AppRelease, nextPct: number) {
    setStatusMsg('');
    setErrorMsg('');
    try {
      await authedFetch(`/api/admin/updates/releases/${r.id}/rollout`, {
        method: 'PUT',
        body: JSON.stringify({ rolloutPercent: nextPct }),
      });
      setStatusMsg(`Updated rollout for ${r.version} (p${r.patchNumber}) to ${nextPct}%.`);
      await load();
    } catch (err) {
      setErrorMsg(err instanceof Error ? err.message : 'Rollout update failed.');
    }
  }

  async function publishConfig(e: React.FormEvent) {
    e.preventDefault();
    setStatusMsg('');
    setErrorMsg('');
    try {
      JSON.parse(configDraft);
      await authedFetch('/api/admin/updates/config', {
        method: 'POST',
        body: JSON.stringify({ channel, configJson: configDraft, notes: configNotes }),
      });
      setStatusMsg(`Published new remote config to ${channel}.`);
      setConfigNotes('');
      await load();
    } catch (err) {
      setErrorMsg(err instanceof Error ? err.message : 'Config publish failed.');
    }
  }

  async function rollbackConfig(targetVersion: number) {
    setStatusMsg('');
    setErrorMsg('');
    try {
      await authedFetch('/api/admin/updates/config/rollback', {
        method: 'POST',
        body: JSON.stringify({ channel, targetVersion }),
      });
      setStatusMsg(`Rolled back config to snapshot v${targetVersion}.`);
      await load();
    } catch (err) {
      setErrorMsg(err instanceof Error ? err.message : 'Config rollback failed.');
    }
  }

  async function toggleFeature(featureKey: string, enabled: boolean) {
    setStatusMsg('');
    setErrorMsg('');
    try {
      await authedFetch('/api/admin/updates/features/toggle', {
        method: 'POST',
        body: JSON.stringify({
          channel,
          featureKey,
          enabled,
          reason: enabled ? 'Re-enabled via admin dashboard' : 'Emergency disable via admin dashboard',
        }),
      });
      setStatusMsg(`${featureKey} set to ${enabled ? 'ENABLED' : 'DISABLED'} on ${channel}.`);
      await load();
    } catch (err) {
      setErrorMsg(err instanceof Error ? err.message : 'Feature toggle failed.');
    }
  }

  const parsedFeatures: Record<string, boolean> = (() => {
    try {
      return JSON.parse(data?.activeConfigJson ?? '{}').features ?? {};
    } catch {
      return {};
    }
  })();

  return (
    <section className="rounded-lg border border-[#D4AF37]/40 bg-[#181818] p-5 text-sm text-[#F5F5F0] space-y-5">
      <div className="flex flex-wrap items-center justify-between gap-3">
        <div>
          <h2 className="text-lg font-semibold text-[#D4AF37]">Update Management (OWNER Only)</h2>
          <p className="text-xs text-[#A8A8A0]">
            Smart Auto-Update, Shorebird patches, Server-Driven UI configs &amp; emergency controls.
          </p>
        </div>
        <div className="flex items-center gap-2">
          {(['stable', 'beta', 'developer'] as const).map((c) => (
            <button
              key={c}
              type="button"
              onClick={() => setChannel(c)}
              className={`rounded-full px-3 py-1 text-xs font-semibold capitalize ${
                channel === c
                  ? 'bg-[#D4AF37] text-[#121212]'
                  : 'border border-[#3A3A3A] text-[#C8C8C0] hover:border-[#D4AF37]/60'
              }`}
            >
              {c}
            </button>
          ))}
          <button
            type="button"
            onClick={() => void load()}
            disabled={loading}
            className="rounded border border-[#D4AF37]/50 px-3 py-1 text-xs text-[#D4AF37] hover:bg-[#D4AF37]/10 disabled:opacity-50"
          >
            {loading ? 'Loading…' : 'Refresh'}
          </button>
        </div>
      </div>

      {statusMsg && <p className="rounded border border-emerald-500/40 bg-emerald-950/50 px-3 py-2 text-xs text-emerald-300">{statusMsg}</p>}
      {errorMsg && <p className="rounded border border-red-500/40 bg-red-950/50 px-3 py-2 text-xs text-red-300">{errorMsg}</p>}

      {data && (
        <>
          {/* Summary cards */}
          <div className="grid grid-cols-2 gap-3 sm:grid-cols-4">
            <div className="rounded border border-[#2A2A2A] bg-[#121212] p-3">
              <p className="text-[10px] uppercase text-[#8A8A80]">Latest Version</p>
              <p className="mt-1 text-base font-semibold text-[#D4AF37]">
                {data.latestVersion ?? '1.0.0'} <span className="text-xs text-[#A8A8A0]">p{data.latestPatchNumber}</span>
              </p>
            </div>
            <div className="rounded border border-[#2A2A2A] bg-[#121212] p-3">
              <p className="text-[10px] uppercase text-[#8A8A80]">Min Supported</p>
              <p className="mt-1 text-base font-semibold">{data.minSupportedVersion}</p>
            </div>
            <div className="rounded border border-[#2A2A2A] bg-[#121212] p-3">
              <p className="text-[10px] uppercase text-[#8A8A80]">Active Config</p>
              <p className="mt-1 text-base font-semibold">v{data.activeConfigVersion}</p>
            </div>
            <div className="rounded border border-[#2A2A2A] bg-[#121212] p-3">
              <p className="text-[10px] uppercase text-[#8A8A80]">Apply Success Rate</p>
              <p className="mt-1 text-base font-semibold text-emerald-300">
                {data.analytics.successRatePercent}%{' '}
                <span className="text-[11px] font-normal text-[#A8A8A0]">
                  ({data.analytics.appliesSucceeded}/{data.analytics.appliesSucceeded + data.analytics.appliesFailed})
                </span>
              </p>
            </div>
          </div>

          {/* Active client versions */}
          <div className="rounded border border-[#2A2A2A] bg-[#121212] p-3 text-xs">
            <p className="mb-1.5 font-semibold text-[#D4AF37]">Active Client Versions (30d)</p>
            <div className="flex flex-wrap gap-2">
              {Object.entries(data.analytics.activeClientVersions).length === 0 ? (
                <span className="text-[#8A8A80]">No client telemetry recorded yet.</span>
              ) : (
                Object.entries(data.analytics.activeClientVersions).map(([ver, count]) => (
                  <span key={ver} className="rounded bg-[#222] px-2 py-0.5 text-[#E5E5E0]">
                    v{ver}: <strong>{count}</strong> devices
                  </span>
                ))
              )}
            </div>
          </div>

          {/* Emergency feature kill switches */}
          <div className="rounded border border-[#2A2A2A] bg-[#121212] p-3">
            <p className="mb-2 text-xs font-semibold text-[#D4AF37]">Emergency Feature Controls ({channel})</p>
            <div className="flex flex-wrap gap-2">
              {EMERGENCY_FEATURES.map((key) => {
                const enabled = parsedFeatures[key] !== false;
                return (
                  <button
                    key={key}
                    type="button"
                    onClick={() => void toggleFeature(key, !enabled)}
                    className={`rounded px-2.5 py-1 text-[11px] font-medium border ${
                      enabled
                        ? 'border-emerald-500/50 bg-emerald-950/40 text-emerald-300 hover:bg-red-950/50'
                        : 'border-red-500/60 bg-red-950/50 text-red-300 hover:bg-emerald-950/40'
                    }`}
                  >
                    {key}: {enabled ? 'ON' : 'OFF'}
                  </button>
                );
              })}
            </div>
          </div>

          {/* Publish release / patch form */}
          <form onSubmit={publishRelease} className="grid gap-2 rounded border border-[#2A2A2A] bg-[#121212] p-3 text-xs sm:grid-cols-4">
            <p className="sm:col-span-4 font-semibold text-[#D4AF37]">Publish Release / Shorebird Patch ({channel})</p>
            <input value={version} onChange={(e) => setVersion(e.target.value)} placeholder="Version (1.0.0)" className="rounded border border-[#3A3A3A] bg-[#181818] px-2 py-1.5" required />
            <input type="number" min={1} value={buildNumber} onChange={(e) => setBuildNumber(Number(e.target.value))} placeholder="Build #" className="rounded border border-[#3A3A3A] bg-[#181818] px-2 py-1.5" required />
            <input type="number" min={0} value={patchNumber} onChange={(e) => setPatchNumber(Number(e.target.value))} placeholder="Patch #" className="rounded border border-[#3A3A3A] bg-[#181818] px-2 py-1.5" required />
            <select value={platform} onChange={(e) => setPlatform(e.target.value as typeof platform)} className="rounded border border-[#3A3A3A] bg-[#181818] px-2 py-1.5">
              <option value="android">android</option>
              <option value="ios">ios</option>
              <option value="web">web</option>
              <option value="all">all</option>
            </select>
            <select value={releaseType} onChange={(e) => setReleaseType(e.target.value as typeof releaseType)} className="rounded border border-[#3A3A3A] bg-[#181818] px-2 py-1.5">
              <option value="patch">patch (OTA)</option>
              <option value="release">release (full)</option>
            </select>
            <input value={minSupportedVersion} onChange={(e) => setMinSupportedVersion(e.target.value)} placeholder="Min version" className="rounded border border-[#3A3A3A] bg-[#181818] px-2 py-1.5" required />
            <input type="number" min={1} max={100} value={rolloutPercent} onChange={(e) => setRolloutPercent(Number(e.target.value))} placeholder="Rollout %" className="rounded border border-[#3A3A3A] bg-[#181818] px-2 py-1.5" required />
            <label className="flex items-center gap-2 px-2">
              <input type="checkbox" checked={mandatory} onChange={(e) => setMandatory(e.target.checked)} className="accent-[#D4AF37]" />
              Mandatory
            </label>
            <input value={artifactUrl} onChange={(e) => setArtifactUrl(e.target.value)} placeholder="HTTPS artifact URL (optional)" className="rounded border border-[#3A3A3A] bg-[#181818] px-2 py-1.5 sm:col-span-2" />
            <input value={shorebirdPatchId} onChange={(e) => setShorebirdPatchId(e.target.value)} placeholder="Shorebird patch ID (optional)" className="rounded border border-[#3A3A3A] bg-[#181818] px-2 py-1.5 sm:col-span-2" />
            <textarea value={releaseNotes} onChange={(e) => setReleaseNotes(e.target.value)} placeholder="Release notes…" rows={2} className="rounded border border-[#3A3A3A] bg-[#181818] px-2 py-1.5 sm:col-span-3" />
            <button type="submit" className="rounded bg-[#D4AF37] px-3 py-1.5 font-semibold text-[#121212] hover:bg-[#E0BE52]">
              Publish
            </button>
          </form>

          {/* Release history */}
          <div className="rounded border border-[#2A2A2A] bg-[#121212] p-3 text-xs">
            <p className="mb-2 font-semibold text-[#D4AF37]">Release &amp; Patch History</p>
            {data.releases.length === 0 ? (
              <p className="text-[#8A8A80]">No releases published on {channel} yet.</p>
            ) : (
              <div className="space-y-2 max-h-56 overflow-auto">
                {data.releases.map((r) => (
                  <div key={r.id} className="flex flex-wrap items-center justify-between gap-2 rounded border border-[#2A2A2A] p-2">
                    <div>
                      <strong>{r.version}</strong> b{r.buildNumber} p{r.patchNumber} · {r.platform} · {r.releaseType} ·{' '}
                      <span className={r.status === 'active' ? 'text-emerald-300' : 'text-red-300'}>{r.status}</span>
                      {r.mandatory && <span className="ml-1 rounded bg-amber-900/60 px-1.5 py-0.5 text-[10px] text-amber-200">MANDATORY</span>}
                      <p className="text-[11px] text-[#A8A8A0]">{r.releaseNotes || 'No notes'} · min {r.minSupportedVersion} · rollout {r.rolloutPercent}%</p>
                    </div>
                    {r.status === 'active' && (
                      <div className="flex items-center gap-1.5">
                        {[10, 50, 100].map((pct) => (
                          <button
                            key={pct}
                            type="button"
                            onClick={() => void updateRollout(r, pct)}
                            className="rounded border border-[#3A3A3A] px-2 py-0.5 hover:border-[#D4AF37]"
                          >
                            {pct}%
                          </button>
                        ))}
                        <button
                          type="button"
                          onClick={() => void rollbackRelease(r.id)}
                          className="rounded border border-red-500/60 px-2 py-0.5 text-red-300 hover:bg-red-950/50"
                        >
                          Rollback
                        </button>
                      </div>
                    )}
                  </div>
                ))}
              </div>
            )}
          </div>

          {/* Server-Driven UI Config JSON editor */}
          <form onSubmit={publishConfig} className="space-y-2 rounded border border-[#2A2A2A] bg-[#121212] p-3 text-xs">
            <p className="font-semibold text-[#D4AF37]">Remote Config (Server-Driven UI / Themes / Academy / Rewards / Maintenance)</p>
            <textarea
              value={configDraft}
              onChange={(e) => setConfigDraft(e.target.value)}
              rows={10}
              className="w-full rounded border border-[#3A3A3A] bg-[#181818] p-2 font-mono text-[11px]"
            />
            <div className="flex flex-wrap gap-2">
              <input value={configNotes} onChange={(e) => setConfigNotes(e.target.value)} placeholder="Change notes…" className="flex-1 rounded border border-[#3A3A3A] bg-[#181818] px-2 py-1.5" />
              <button type="submit" className="rounded bg-[#D4AF37] px-3 py-1.5 font-semibold text-[#121212] hover:bg-[#E0BE52]">
                Publish Signed Config
              </button>
            </div>
            {data.configHistory.length > 0 && (
              <div className="pt-2 space-y-1 max-h-36 overflow-auto">
                {data.configHistory.map((c) => (
                  <div key={c.id} className="flex items-center justify-between gap-2 text-[11px] text-[#C8C8C0]">
                    <span>v{c.version} · {c.notes || 'No notes'} · sha256:{c.sha256Checksum.slice(0, 8)}</span>
                    <button type="button" onClick={() => void rollbackConfig(c.version)} className="rounded border border-[#3A3A3A] px-2 py-0.5 hover:border-[#D4AF37]">
                      Restore
                    </button>
                  </div>
                ))}
              </div>
            )}
          </form>

          {/* Audit logs */}
          <details className="rounded border border-[#2A2A2A] bg-[#121212] p-3 text-xs">
            <summary className="cursor-pointer font-semibold text-[#D4AF37]">Audit Log ({data.auditLogs.length})</summary>
            <div className="mt-2 max-h-40 overflow-auto space-y-1 text-[11px] text-[#A8A8A0]">
              {data.auditLogs.map((a) => (
                <p key={a.id}>{a.createdAtUtc} · <strong className="text-[#F5F5F0]">{a.action}</strong> · {a.targetType}:{a.targetId} · {a.detailJson}</p>
              ))}
            </div>
          </details>
        </>
      )}
    </section>
  );
}
