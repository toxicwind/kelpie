#!/usr/bin/env bun
// lease-ledger.ts - opt-in JSON hypothesis lease ledger library + CLI with locked atomic CRUD.
// Usage:
//   bun run lease-ledger.ts                 # human-readable summary
//   bun run lease-ledger.ts --json          # JSON payload for dashboards / cron
//   bun run lease-ledger.ts --check         # exit 1 if collisions, expired leases, drift, or timer errors exist
//   bun run lease-ledger.ts list            # JSON list with live probe state
//   bun run lease-ledger.ts get <id>        # JSON single lease
//   bun run lease-ledger.ts create <json>   # create lease (validates schema, lock, backup, atomic rename)
//   bun run lease-ledger.ts update <id> <json>
//   bun run lease-ledger.ts delete <id>

import {
  closeSync,
  copyFileSync,
  existsSync,
  openSync,
  readdirSync,
  readFileSync,
  renameSync,
  statSync,
  unlinkSync,
  writeFileSync,
} from "node:fs";
import { join } from "node:path";

export const DEFAULT_LEDGER = "/home/toxic/pens/kelpie/product/ww/system-tuning/hypothesis-leases.json";
const SYSCTL_DIR = "/etc/sysctl.d";
const TIMER_PATH = "/home/toxic/.config/systemd/user/orphan-scan-reaper.timer";

export type ProbeType = "sysfs" | "sysctl" | "file_empty" | "systemd_timer_lint" | "baseline_file";
export type LeaseStatus = "re-win" | "expired" | "inverted-ablation-due";

export type IdleGateConfig = {
  max_loadavg_1m: number;
  min_mem_available_gib: number;
  max_nvme_swap_used_mb: number;
  required_governor: string;
  pinned_benchmark_path: string;
};

export type LeaseDef = {
  id: string;
  knob: string;
  probe_type: ProbeType;
  probe_path?: string;
  expected_value: string;
  baseline_value: string;
  source_file: string;
  last_verified: string;
  ttl_days: number;
  expires_at: string;
  status: LeaseStatus;
  evidence: string;
  idle_gate: IdleGateConfig;
};

export type LedgerFile = {
  schema: string;
  host: string;
  generated_at: string;
  idle_gate_defaults: IdleGateConfig;
  leases: LeaseDef[];
};

export class LedgerError extends Error {
  status: number;
  code: string;
  constructor(status: number, code: string, message: string) {
    super(message);
    this.status = status;
    this.code = code;
  }
}

const VALID_PROBE_TYPES = new Set<ProbeType>([
  "sysfs",
  "sysctl",
  "file_empty",
  "systemd_timer_lint",
  "baseline_file",
]);
const VALID_STATUSES = new Set<LeaseStatus>(["re-win", "expired", "inverted-ablation-due"]);
const ID_RE = /^[a-zA-Z0-9._-]{2,128}$/;
const DATE_RE = /^\d{4}-\d{2}-\d{2}$/;

function readText(path: string): string | null {
  try {
    return readFileSync(path, "utf8").trim();
  } catch {
    return null;
  }
}

function readSysctl(knob: string): string | null {
  const procPath = `/proc/sys/${knob.replaceAll(".", "/")}`;
  const raw = readText(procPath);
  return raw === null ? null : raw.replace(/\s+/g, " ");
}

export function scanSysctlCollisions(): Array<{ key: string; entries: Array<{ file: string; line: number; value: string }> }> {
  const seen = new Map<string, Array<{ file: string; line: number; value: string }>>();
  if (!existsSync(SYSCTL_DIR)) return [];
  const files = readdirSync(SYSCTL_DIR).filter((f) => f.endsWith(".conf")).sort();
  for (const name of files) {
    const full = join(SYSCTL_DIR, name);
    const content = readText(full);
    if (content === null) continue;
    const lines = content.split("\n");
    for (let i = 0; i < lines.length; i++) {
      const s = lines[i].trim();
      if (!s || s.startsWith("#") || s.startsWith(";")) continue;
      const m = s.match(/^([A-Za-z0-9._-]+)\s*=\s*(.*)$/);
      if (!m) continue;
      const list = seen.get(m[1]) ?? [];
      list.push({ file: full, line: i + 1, value: m[2].trim() });
      seen.set(m[1], list);
    }
  }
  const dups: Array<{ key: string; entries: Array<{ file: string; line: number; value: string }> }> = [];
  for (const [key, entries] of seen.entries()) {
    if (entries.length > 1) dups.push({ key, entries });
  }
  return dups;
}

export function checkTimerHealth(path: string = TIMER_PATH): { ok: boolean; detail: string } {
  const raw = readText(path);
  if (raw === null) return { ok: false, detail: "missing" };
  let section = "";
  for (const line of raw.split("\n")) {
    const s = line.trim();
    if (s.startsWith("[") && s.endsWith("]")) {
      section = s.slice(1, -1);
      continue;
    }
    if (section === "Timer" && /^WantedBy\s*=/.test(s)) {
      return { ok: false, detail: "invalid WantedBy in [Timer]" };
    }
  }
  return { ok: true, detail: "clean" };
}

export function readIdleGateState(defaults: IdleGateConfig) {
  const loadRaw = readText("/proc/loadavg") ?? "0";
  const load1m = Number(loadRaw.split(/\s+/)[0] ?? 0);
  const memRaw = readText("/proc/meminfo") ?? "";
  const availMatch = memRaw.match(/^MemAvailable:\s+(\d+)\s+kB/m);
  const memAvailGib = availMatch ? Number(availMatch[1]) / (1024 * 1024) : 0;
  const swapsRaw = readText("/proc/swaps") ?? "";
  let nvmeSwapUsedMb = 0;
  for (const line of swapsRaw.split("\n").slice(1)) {
    const parts = line.trim().split(/\s+/);
    if (parts[0]?.includes("nvme")) {
      nvmeSwapUsedMb += Number(parts[3] ?? 0) / 1024;
    }
  }
  const governor = readText("/sys/devices/system/cpu/cpu0/cpufreq/scaling_governor") ?? "unknown";
  const benchExists = existsSync(defaults.pinned_benchmark_path);
  const checks = {
    loadavg_ok: load1m <= defaults.max_loadavg_1m,
    mem_ok: memAvailGib >= defaults.min_mem_available_gib,
    nvme_swap_ok: nvmeSwapUsedMb <= defaults.max_nvme_swap_used_mb,
    governor_ok: governor === defaults.required_governor,
    bench_path_ok: benchExists,
  };
  return {
    loadavg_1m: Number(load1m.toFixed(2)),
    mem_available_gib: Number(memAvailGib.toFixed(2)),
    nvme_swap_used_mb: Number(nvmeSwapUsedMb.toFixed(2)),
    governor,
    pinned_benchmark_path: defaults.pinned_benchmark_path,
    checks,
    idle_ready: Object.values(checks).every(Boolean),
  };
}

export function probeLease(lease: LeaseDef, todayIso: string) {
  let live_value: string | null = null;
  let matches_expected = false;
  if (lease.probe_type === "sysfs" && lease.probe_path) {
    live_value = readText(lease.probe_path);
    matches_expected = live_value === lease.expected_value;
  } else if (lease.probe_type === "sysctl") {
    live_value = readSysctl(lease.knob);
    matches_expected = live_value === lease.expected_value;
  } else if (lease.probe_type === "file_empty" && lease.probe_path) {
    try {
      const st = statSync(lease.probe_path);
      live_value = st.size === 0 ? "masked-empty-0b" : `non-empty-${st.size}b`;
      matches_expected = st.size === 0;
    } catch {
      live_value = "missing";
      matches_expected = false;
    }
  } else if (lease.probe_type === "systemd_timer_lint" && lease.probe_path) {
    const res = checkTimerHealth(lease.probe_path);
    live_value = res.ok ? "no-wantedby-in-timer" : res.detail;
    matches_expected = res.ok;
  } else if (lease.probe_type === "baseline_file" && lease.probe_path) {
    live_value = existsSync(lease.probe_path) ? "present-historical" : "missing";
    matches_expected = false;
  }
  const expired_by_ttl = todayIso > lease.expires_at;
  const drift = lease.probe_type !== "baseline_file" && !matches_expected;
  const effective_status = expired_by_ttl
    ? "expired"
    : drift
      ? "drift"
      : lease.status;
  return {
    ...lease,
    live_value,
    matches_expected,
    expired_by_ttl,
    drift,
    effective_status,
  };
}

function readLedger(ledgerPath: string = DEFAULT_LEDGER): LedgerFile {
  const raw = readFileSync(ledgerPath, "utf8");
  return JSON.parse(raw) as LedgerFile;
}

function sleepMs(ms: number) {
  Atomics.wait(new Int32Array(new SharedArrayBuffer(4)), 0, 0, ms);
}

function withFileLock<T>(ledgerPath: string, fn: () => T): T {
  const lockPath = `${ledgerPath}.lock`;
  const deadline = Date.now() + 5000;
  let fd: number | null = null;
  while (fd === null) {
    try {
      fd = openSync(lockPath, "wx");
      writeFileSync(fd, `${process.pid} ${new Date().toISOString()}\n`, "utf8");
    } catch (err: any) {
      if (err?.code !== "EEXIST") throw err;
      try {
        const st = statSync(lockPath);
        if (Date.now() - st.mtimeMs > 15_000) {
          unlinkSync(lockPath);
          continue;
        }
      } catch {
        continue;
      }
      if (Date.now() > deadline) {
        throw new LedgerError(409, "lock_timeout", `Could not acquire lock ${lockPath}`);
      }
      sleepMs(25);
    }
  }
  try {
    return fn();
  } finally {
    try {
      if (fd !== null) closeSync(fd);
    } catch {}
    try {
      unlinkSync(lockPath);
    } catch {}
  }
}

function writeLedgerAtomic(ledgerPath: string, ledger: LedgerFile) {
  if (existsSync(ledgerPath)) {
    copyFileSync(ledgerPath, `${ledgerPath}.bak-last-write`);
  }
  const tmpPath = `${ledgerPath}.tmp.${process.pid}.${Date.now()}`;
  const payload = JSON.stringify(ledger, null, 2) + "\n";
  writeFileSync(tmpPath, payload, "utf8");
  renameSync(tmpPath, ledgerPath);
}

function validateNewLease(input: unknown, defaults: IdleGateConfig): LeaseDef {
  if (!input || typeof input !== "object" || Array.isArray(input)) {
    throw new LedgerError(400, "invalid_payload", "Body must be a JSON object");
  }
  const o = input as Record<string, unknown>;
  const id = typeof o.id === "string" ? o.id.trim() : "";
  if (!ID_RE.test(id)) {
    throw new LedgerError(400, "invalid_id", "id must match /^[a-zA-Z0-9._-]{2,128}$/");
  }
  const knob = typeof o.knob === "string" ? o.knob.trim() : "";
  if (!knob) throw new LedgerError(400, "invalid_knob", "knob is required");
  const probe_type = o.probe_type as ProbeType;
  if (!VALID_PROBE_TYPES.has(probe_type)) {
    throw new LedgerError(400, "invalid_probe_type", `probe_type must be one of: ${Array.from(VALID_PROBE_TYPES).join(", ")}`);
  }
  if (probe_type !== "sysctl" && (typeof o.probe_path !== "string" || !o.probe_path.trim())) {
    throw new LedgerError(400, "invalid_probe_path", "probe_path is required for non-sysctl probe_type");
  }
  for (const field of ["expected_value", "baseline_value", "source_file", "evidence"] as const) {
    if (typeof o[field] !== "string" || !String(o[field]).trim()) {
      throw new LedgerError(400, `invalid_${field}`, `${field} must be a non-empty string`);
    }
  }
  const last_verified = typeof o.last_verified === "string" ? o.last_verified.trim() : new Date().toISOString().slice(0, 10);
  if (!DATE_RE.test(last_verified)) {
    throw new LedgerError(400, "invalid_last_verified", "last_verified must be YYYY-MM-DD");
  }
  const ttl_days = typeof o.ttl_days === "number" && Number.isFinite(o.ttl_days) && o.ttl_days > 0 ? Math.round(o.ttl_days) : 30;
  const expires_at = typeof o.expires_at === "string" ? o.expires_at.trim() : new Date(Date.parse(last_verified) + ttl_days * 86_400_000).toISOString().slice(0, 10);
  if (!DATE_RE.test(expires_at)) {
    throw new LedgerError(400, "invalid_expires_at", "expires_at must be YYYY-MM-DD");
  }
  const status = (o.status ?? "inverted-ablation-due") as LeaseStatus;
  if (!VALID_STATUSES.has(status)) {
    throw new LedgerError(400, "invalid_status", `status must be one of: ${Array.from(VALID_STATUSES).join(", ")}`);
  }
  const idle_gate: IdleGateConfig = (o.idle_gate && typeof o.idle_gate === "object" && !Array.isArray(o.idle_gate))
    ? {
        max_loadavg_1m: Number((o.idle_gate as any).max_loadavg_1m ?? defaults.max_loadavg_1m),
        min_mem_available_gib: Number((o.idle_gate as any).min_mem_available_gib ?? defaults.min_mem_available_gib),
        max_nvme_swap_used_mb: Number((o.idle_gate as any).max_nvme_swap_used_mb ?? defaults.max_nvme_swap_used_mb),
        required_governor: String((o.idle_gate as any).required_governor ?? defaults.required_governor),
        pinned_benchmark_path: String((o.idle_gate as any).pinned_benchmark_path ?? defaults.pinned_benchmark_path),
      }
    : { ...defaults };

  return {
    id,
    knob,
    probe_type,
    ...(typeof o.probe_path === "string" && o.probe_path.trim() ? { probe_path: o.probe_path.trim() } : {}),
    expected_value: String(o.expected_value).trim(),
    baseline_value: String(o.baseline_value).trim(),
    source_file: String(o.source_file).trim(),
    last_verified,
    ttl_days,
    expires_at,
    status,
    evidence: String(o.evidence).trim(),
    idle_gate,
  };
}

export function buildLedgerReport(ledgerPath: string = DEFAULT_LEDGER) {
  const ledger = readLedger(ledgerPath);
  const todayIso = new Date().toISOString().slice(0, 10);
  const collisions = scanSysctlCollisions();
  const timer = checkTimerHealth(TIMER_PATH);
  const idle_gate = readIdleGateState(ledger.idle_gate_defaults);
  const entries = ledger.leases.map((l) => probeLease(l, todayIso));
  const counts = {
    total: entries.length,
    re_win: entries.filter((e) => e.effective_status === "re-win").length,
    inverted_ablation_due: entries.filter((e) => e.effective_status === "inverted-ablation-due").length,
    expired: entries.filter((e) => e.effective_status === "expired").length,
    drift: entries.filter((e) => e.effective_status === "drift").length,
    collisions: collisions.length,
  };
  return {
    ok: collisions.length === 0 && timer.ok && counts.drift === 0,
    schema: ledger.schema,
    host: ledger.host,
    checked_at: new Date().toISOString(),
    ledger_path: ledgerPath,
    counts,
    sysctl_collisions: collisions,
    timer_health: { path: TIMER_PATH, ...timer },
    idle_gate,
    leases: entries,
  };
}

export function getLease(id: string, ledgerPath: string = DEFAULT_LEDGER) {
  const ledger = readLedger(ledgerPath);
  const found = ledger.leases.find((l) => l.id === id);
  if (!found) throw new LedgerError(404, "not_found", `Lease '${id}' not found`);
  return probeLease(found, new Date().toISOString().slice(0, 10));
}

export function createLease(input: unknown, ledgerPath: string = DEFAULT_LEDGER) {
  return withFileLock(ledgerPath, () => {
    const ledger = readLedger(ledgerPath);
    const created = validateNewLease(input, ledger.idle_gate_defaults);
    if (ledger.leases.some((l) => l.id === created.id)) {
      throw new LedgerError(409, "duplicate_id", `Lease '${created.id}' already exists`);
    }
    ledger.leases.push(created);
    ledger.generated_at = new Date().toISOString();
    writeLedgerAtomic(ledgerPath, ledger);
    return probeLease(created, new Date().toISOString().slice(0, 10));
  });
}

export function updateLease(id: string, patch: unknown, replace = false, ledgerPath: string = DEFAULT_LEDGER) {
  if (!patch || typeof patch !== "object" || Array.isArray(patch)) {
    throw new LedgerError(400, "invalid_payload", "Body must be a JSON object");
  }
  return withFileLock(ledgerPath, () => {
    const ledger = readLedger(ledgerPath);
    const idx = ledger.leases.findIndex((l) => l.id === id);
    if (idx === -1) throw new LedgerError(404, "not_found", `Lease '${id}' not found`);
    const existing = ledger.leases[idx];
    const incoming = patch as Record<string, unknown>;
    if (incoming.id !== undefined && incoming.id !== id) {
      throw new LedgerError(400, "id_immutable", "id in body must match URL :id");
    }
    const merged = replace ? { ...incoming, id } : { ...existing, ...incoming, id };
    const validated = validateNewLease(merged, ledger.idle_gate_defaults);
    ledger.leases[idx] = validated;
    ledger.generated_at = new Date().toISOString();
    writeLedgerAtomic(ledgerPath, ledger);
    return probeLease(validated, new Date().toISOString().slice(0, 10));
  });
}

export function deleteLease(id: string, ledgerPath: string = DEFAULT_LEDGER) {
  return withFileLock(ledgerPath, () => {
    const ledger = readLedger(ledgerPath);
    const idx = ledger.leases.findIndex((l) => l.id === id);
    if (idx === -1) throw new LedgerError(404, "not_found", `Lease '${id}' not found`);
    const [removed] = ledger.leases.splice(idx, 1);
    ledger.generated_at = new Date().toISOString();
    writeLedgerAtomic(ledgerPath, ledger);
    return { deleted: true, id: removed.id };
  });
}

function main() {
  const args = process.argv.slice(2);
  const cmd = args[0];

  try {
    if (cmd === "list") {
      console.log(JSON.stringify(buildLedgerReport(DEFAULT_LEDGER), null, 2));
      return;
    }
    if (cmd === "get") {
      if (!args[1]) throw new LedgerError(400, "missing_id", "Usage: get <id>");
      console.log(JSON.stringify(getLease(args[1], DEFAULT_LEDGER), null, 2));
      return;
    }
    if (cmd === "create") {
      if (!args[1]) throw new LedgerError(400, "missing_payload", "Usage: create <json>");
      console.log(JSON.stringify(createLease(JSON.parse(args[1]), DEFAULT_LEDGER), null, 2));
      return;
    }
    if (cmd === "update") {
      if (!args[1] || !args[2]) throw new LedgerError(400, "missing_args", "Usage: update <id> <json>");
      console.log(JSON.stringify(updateLease(args[1], JSON.parse(args[2]), false, DEFAULT_LEDGER), null, 2));
      return;
    }
    if (cmd === "delete") {
      if (!args[1]) throw new LedgerError(400, "missing_id", "Usage: delete <id>");
      console.log(JSON.stringify(deleteLease(args[1], DEFAULT_LEDGER), null, 2));
      return;
    }

    const asJson = args.includes("--json");
    const checkMode = args.includes("--check");
    const ledgerPath = args.find((a) => !a.startsWith("-")) ?? DEFAULT_LEDGER;
    const payload = buildLedgerReport(ledgerPath);

    if (asJson) {
      console.log(JSON.stringify(payload, null, 2));
    } else {
      const { counts, timer_health: timer, idle_gate } = payload;
      console.log(`kelpie lease-ledger (${payload.host}) checked ${payload.checked_at}`);
      console.log(`  leases: ${counts.total} (re-win=${counts.re_win}, inverted-ablation-due=${counts.inverted_ablation_due}, expired=${counts.expired}, drift=${counts.drift})`);
      console.log(`  sysctl collisions: ${counts.collisions}`);
      console.log(`  orphan-scan-reaper.timer: ${timer.ok ? "ok" : "ERROR"} (${timer.detail})`);
      console.log(`  idle gate: ${idle_gate.idle_ready ? "READY" : "BUSY"} (load=${idle_gate.loadavg_1m}, mem_avail=${idle_gate.mem_available_gib}GiB, nvme_swap=${idle_gate.nvme_swap_used_mb}MiB, gov=${idle_gate.governor})`);
      for (const e of payload.leases) {
        console.log(`  - [${e.effective_status}] ${e.knob}: live=${e.live_value} expected=${e.expected_value} baseline=${e.baseline_value} exp=${e.expires_at}`);
      }
    }

    if (checkMode && (payload.counts.collisions > 0 || !payload.timer_health.ok || payload.counts.expired > 0 || payload.counts.drift > 0)) {
      process.exit(1);
    }
  } catch (e: any) {
    const msg = e instanceof Error ? e.message : String(e);
    console.error(JSON.stringify({ ok: false, error: msg, code: e?.code ?? "error", status: e?.status ?? 500 }));
    process.exit(1);
  }
}

if (import.meta.main) {
  main();
}
