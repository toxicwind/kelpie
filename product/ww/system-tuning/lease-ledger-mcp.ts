#!/usr/bin/env bun
// lease-ledger-mcp.ts - zero-dependency JSON-RPC 2.0 stdio MCP server for kelpie hypothesis lease ledger.
// Exposes: lease_list, lease_get, lease_create, lease_update, lease_delete, lease_check.

import {
  buildLedgerReport,
  createLease,
  DEFAULT_LEDGER,
  deleteLease,
  getLease,
  LedgerError,
  updateLease,
} from "./lease-ledger.ts";

const TOOLS = [
  {
    name: "lease_list",
    description: "List all kelpie hypothesis leases with live probe values, idle-gate status, sysctl collisions, and timer health.",
    inputSchema: { type: "object", properties: {} },
  },
  {
    name: "lease_get",
    description: "Get a single hypothesis lease by id with its live probe status.",
    inputSchema: {
      type: "object",
      required: ["id"],
      properties: { id: { type: "string" } },
    },
  },
  {
    name: "lease_create",
    description: "Create a new hypothesis lease entry with schema validation, file locking, backup, and atomic write.",
    inputSchema: {
      type: "object",
      required: ["id", "knob", "probe_type", "expected_value", "baseline_value", "source_file", "evidence"],
      properties: {
        id: { type: "string" },
        knob: { type: "string" },
        probe_type: { type: "string", enum: ["sysfs", "sysctl", "file_empty", "systemd_timer_lint", "baseline_file"] },
        probe_path: { type: "string" },
        expected_value: { type: "string" },
        baseline_value: { type: "string" },
        source_file: { type: "string" },
        last_verified: { type: "string" },
        ttl_days: { type: "number" },
        expires_at: { type: "string" },
        status: { type: "string", enum: ["re-win", "expired", "inverted-ablation-due"] },
        evidence: { type: "string" },
      },
    },
  },
  {
    name: "lease_update",
    description: "Update an existing hypothesis lease by id (patch merge or full replace).",
    inputSchema: {
      type: "object",
      required: ["id", "patch"],
      properties: {
        id: { type: "string" },
        patch: { type: "object" },
        replace: { type: "boolean" },
      },
    },
  },
  {
    name: "lease_delete",
    description: "Delete a hypothesis lease by id with file locking, backup, and atomic write.",
    inputSchema: {
      type: "object",
      required: ["id"],
      properties: { id: { type: "string" } },
    },
  },
  {
    name: "lease_check",
    description: "Run health check across all leases, sysctl.d collisions, orphan-scan-reaper.timer, and idle-gate thresholds.",
    inputSchema: { type: "object", properties: {} },
  },
];

function respond(id: unknown, result: unknown) {
  process.stdout.write(JSON.stringify({ jsonrpc: "2.0", id, result }) + "\n");
}

function respondError(id: unknown, code: number, message: string, data?: unknown) {
  process.stdout.write(JSON.stringify({ jsonrpc: "2.0", id, error: { code, message, ...(data ? { data } : {}) } }) + "\n");
}

function handleCall(name: string, args: Record<string, unknown>) {
  switch (name) {
    case "lease_list":
      return buildLedgerReport(DEFAULT_LEDGER);
    case "lease_get":
      return getLease(String(args.id ?? ""), DEFAULT_LEDGER);
    case "lease_create":
      return createLease(args, DEFAULT_LEDGER);
    case "lease_update":
      return updateLease(String(args.id ?? ""), args.patch, Boolean(args.replace), DEFAULT_LEDGER);
    case "lease_delete":
      return deleteLease(String(args.id ?? ""), DEFAULT_LEDGER);
    case "lease_check": {
      const report = buildLedgerReport(DEFAULT_LEDGER);
      const passed = report.counts.collisions === 0 && report.timer_health.ok && report.counts.expired === 0 && report.counts.drift === 0;
      return { passed, ...report };
    }
    default:
      throw new LedgerError(404, "unknown_tool", `Unknown tool: ${name}`);
  }
}

let buf = "";
process.stdin.setEncoding("utf8");
process.stdin.on("data", (chunk: string) => {
  buf += chunk;
  const lines = buf.split("\n");
  buf = lines.pop() ?? "";
  for (const line of lines) {
    const trimmed = line.trim();
    if (!trimmed) continue;
    let msg: any;
    try {
      msg = JSON.parse(trimmed);
    } catch {
      respondError(null, -32700, "Parse error");
      continue;
    }
    const { id, method, params } = msg;
    if (method === "initialize") {
      respond(id, {
        protocolVersion: "2024-11-05",
        capabilities: { tools: {} },
        serverInfo: { name: "kelpie-lease-ledger", version: "1.0.0" },
      });
    } else if (method === "notifications/initialized") {
      continue;
    } else if (method === "tools/list") {
      respond(id, { tools: TOOLS });
    } else if (method === "tools/call") {
      try {
        const out = handleCall(String(params?.name ?? ""), (params?.arguments ?? {}) as Record<string, unknown>);
        respond(id, { content: [{ type: "text", text: JSON.stringify(out, null, 2) }] });
      } catch (e: any) {
        const text = JSON.stringify({
          ok: false,
          code: e?.code ?? "error",
          status: e?.status ?? 500,
          error: e instanceof Error ? e.message : String(e),
        });
        respond(id, { isError: true, content: [{ type: "text", text }] });
      }
    } else if (id !== undefined) {
      respondError(id, -32601, `Method not found: ${method}`);
    }
  }
});
