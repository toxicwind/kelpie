#!/usr/bin/env bun

/**
 * kernel-profiles-widget.ts
 * Bun CLI around limine kernel profiles. Thin wrapper over
 * kernel-profiles-cli.sh / kernel-profiles-monitor.sh — the scripts own
 * the logic; this exposes it to Bun/TS consumers (bar widgets, hotkeys).
 *
 *   status | monitor | list | switch <slug> | cycle | edit <slug>
 *
 * Path derivation: KERNEL_PROFILES_ROOT env wins, else the live tree.
 * ui/ is a SIBLING of profiles/, never a child.
 */

import { $ } from 'bun'
import path from 'path'

const KP_ROOT = process.env.KERNEL_PROFILES_ROOT
<<<<<<< HEAD
  ?? '/home/toxic/pens-scripts/projects/shell/ww/system-tuning/limine/kernel-profiles'
=======
  ?? '/home/toxic/pens/ranch/shell/ww/system-tuning/limine/kernel-profiles'
>>>>>>> origin/main

const PATHS = {
  root: KP_ROOT,
  profilesDir: path.join(KP_ROOT, 'profiles'),
  uiDir: path.join(KP_ROOT, 'ui'), // sibling of profiles/
  globalConf: path.join(KP_ROOT, 'global.conf'),
  orderFile: path.join(KP_ROOT, 'order.txt'),
  renderScript: path.join(KP_ROOT, 'render.sh'),
  detectScript: path.join(KP_ROOT, 'detect.sh'),
  cliScript: path.join(KP_ROOT, 'ui', 'kernel-profiles-cli.sh'),
  monitorScript: path.join(KP_ROOT, 'ui', 'kernel-profiles-monitor.sh'),
}

const DEFAULT_HOTKEY = process.env.KERNEL_PROFILES_HOTKEY ?? 'SUPER+k'

async function runCli(...args: string[]): Promise<void> {
  await $`bash ${PATHS.cliScript} ${args}`.nothrow()
}

async function monitorFields(): Promise<Record<string, string>> {
  const out = await $`bash ${PATHS.monitorScript}`.text()
  const fields: Record<string, string> = {}
  for (const line of out.split('\n')) {
    const i = line.indexOf('=')
    if (i > 0) fields[line.slice(0, i)] = line.slice(i + 1)
  }
  return fields
}

async function status(): Promise<void> {
  const f = await monitorFields()
  console.log(`booted profile : ${f.booted_profile ?? 'unknown'} (${f.match_pct ?? '?'}% token match, ${f.running_kernel ?? '?'})`)
  console.log(`boot drift     : ${f.boot_state === 'DRIFT' ? `YES — differs from '${f.booted_profile}'` : 'no'}`)
  if (f.boot_state === 'DRIFT' && f.booted_only) console.log(`  booted-only  : ${f.booted_only}`)
  if (f.boot_state === 'DRIFT' && f.profile_only) console.log(`  profile-only : ${f.profile_only}`)
  console.log(`on-disk config : ${f.config_drift ?? 'unknown'}`)
}

async function main(): Promise<void> {
  const [cmd, ...args] = process.argv.slice(2)
  switch (cmd) {
    case 'status':
      await status()
      break
    case 'monitor':
    case 'list':
    case 'switch':
    case 'cycle':
    case 'edit':
      await runCli(cmd, ...args)
      break
    case undefined:
    case 'help':
    case '--help':
    case '-h':
      console.log(`kernel-profiles-widget.ts — Bun CLI for limine kernel profiles\n`)
      console.log(`KP_ROOT: ${PATHS.root} (override: KERNEL_PROFILES_ROOT)`)
      console.log(`Hotkey : ${DEFAULT_HOTKEY} (override: KERNEL_PROFILES_HOTKEY)\n`)
      console.log('Commands: status | monitor | list | switch <slug> | cycle | edit <slug>')
      break
    default:
      console.error(`unknown command: ${cmd}`)
      process.exit(1)
  }
}

main()
