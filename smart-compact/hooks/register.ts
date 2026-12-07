import type { Register } from 'claude-code'

// smart-compact auto mode, the hand: smart_compact.py `auto-decide` is the brain (depth,
// thresholds, off marker, cooldown, prep state, claim between two installed copies). Interactive
// main thread only; everything fails soft.
//   turn end, fill >= AUTO_FORCE_AT (70)        -> prep turn now (+ auto-continue), then compact
//   turn end, AUTO_AT (50) <= fill < FORCE_AT    -> idle timer; still idle when it fires -> prep, compact
//   prep turn ended with a fresh saved prompt    -> $.session.compact() (PreCompact adds the prompt)
//   mid-turn, after a tool call, fill >= AUTO_HARD_AT (80) -> a message into the running turn: finish
//   the atomic step, run the command (by-plugin auto-continue), end the turn -> compact -> resume
const CMD = 'smart-compact'
const IDLE_FALLBACK_MS = 4 * 60_000

let idleTimer: { cancel: () => void } | undefined
let ticker: { cancel: () => void } | undefined // the idle countdown in the status line
let hardAt = 80 // refreshed from every auto-decide answer
let pausing = false
let midQuietUntil = 0 // backoff after a mid-turn check that did not pause
let prepActive = false // a prep/compaction of ours is under way (keeps its status line)

function cancelIdle() {
  idleTimer?.cancel()
  idleTimer = undefined
  ticker?.cancel()
  ticker = undefined
}

function mmss(ms: number) {
  const s = Math.max(0, Math.round(ms / 1000))
  return `${Math.floor(s / 60)}:${String(s % 60).padStart(2, '0')}`
}

async function interactive($: any) {
  try {
    return (await $.session.surfaces()).includes('terminal')
  } catch {
    return false
  }
}

async function decide($: any, phase: 'turn-end' | 'idle' | 'mid-turn' | 'giveup' | 'vetoed', pct = 0) {
  const sid = await $.session.id()
  const info = await $.session.info()
  const r = await $.process.run([
    'python3', `${$.plugin.root}/scripts/smart_compact.py`, 'auto-decide',
    '--session-id', sid, '--transcript', info.transcriptPath || '', '--pct', String(pct), '--phase', phase,
  ])
  try {
    const d = JSON.parse(String(r.stdout).trim().split('\n').pop() || '{}')
    if (typeof d.hard_at === 'number') hardAt = d.hard_at
    return d
  } catch {
    return { action: 'none' }
  }
}

function pctOr(raw: string | undefined, dflt: number) {
  const v = Number(raw)
  return v > 0 && v <= 100 ? v : dflt
}

async function initHardAt($: any) {
  const hard = pctOr(await $.env.get('SMART_COMPACT_AUTO_HARD_AT'), 80)
  const force = pctOr(await $.env.get('SMART_COMPACT_AUTO_FORCE_AT'), 70)
  hardAt = Math.max(hard, force)
}

async function afterTool($: any) {
  if (pausing) return
  pausing = true
  try {
    const pct = (await $.session.usage()).context?.percent ?? 0
    if (pct < hardAt || (await $.clock.now()) < midQuietUntil || !(await interactive($))) return
    const d = await decide($, 'mid-turn', pct)
    if (d.action === 'pause' && d.message) {
      prepActive = true
      $.ui.status(`🗜 auto-compact: pausing the agent at ${Math.round(pct)}%`)
      // not awaited: it may only resolve when a turn starts
      void $.prompt.submit({ text: d.message, wait: false }).catch(() => {})
    } else {
      midQuietUntil = (await $.clock.now()) + 60_000 // no python spawn per tool call
    }
  } catch {
    // never break the session
  } finally {
    pausing = false
  }
}

async function isIdle($: any) {
  const info = await $.session.info()
  const draft = await $.prompt.read()
  return info.state?.status === 'idle' && draft.text.trim() === ''
}

async function onIdleTimer($: any) {
  idleTimer = undefined
  ticker?.cancel()
  ticker = undefined
  $.ui.status(undefined)
  try {
    if (!(await isIdle($))) return
    const pct = (await $.session.usage()).context?.percent ?? 0
    await act($, await decide($, 'idle', pct))
  } catch {
    // never break the session
  }
}

async function act($: any, d: any) {
  if (d.action === 'prep') {
    const names = ((await $.command.list()) as { name: string }[]).map((c) => c.name)
    const own = `${$.plugin.name}:${CMD}`
    const name = names.includes(own) ? own : names.includes(CMD) ? CMD : own
    prepActive = true
    $.ui.status(`🗜 auto-compact: preparing (${Math.round(d.pct ?? 0)}%)`)
    $.ui.toast(`Auto-compact: preparing at ${Math.round(d.pct ?? 0)}%`)
    try {
      await $.command.run({ command: name, args: d.args })
    } catch {
      prepActive = false
      $.ui.status(undefined)
      await decide($, 'giveup') // the prep never started: free auto mode at once
    }
  } else if (d.action === 'compact') {
    let c: any
    $.ui.status('🗜 auto-compact: compacting…')
    try {
      c = await $.session.compact()
    } catch {
      $.ui.status(undefined)
      return // a turn started meanwhile: the prep stays, the next turn end compacts
    }
    prepActive = false
    $.ui.status(undefined)
    if (c && 'skip' in c && c.skip) {
      await decide($, 'vetoed') // a veto: cooldown, no re-prep
      return
    }
    const k = (n?: number) => (n ? `${Math.round(n / 1000)}K` : '?')
    $.ui.toast(`Auto-compact done: ${k(c?.tokensBefore)} → ${k(c?.tokensAfter)} tokens`)
  } else if (d.action === 'idle') {
    cancelIdle()
    const exp = (await $.session.usage()).promptCache?.expiresAt
    const now = await $.clock.now()
    const ms = exp ? Math.min(Math.max(exp - now - 60_000, 30_000), IDLE_FALLBACK_MS) : IDLE_FALLBACK_MS
    const due = now + ms
    idleTimer = $.clock.after(ms, () => onIdleTimer($))
    const show = async () => {
      const left = due - (await $.clock.now())
      if (idleTimer) $.ui.status(`⏳ auto-compact: when idle, in ${mmss(left)} (${Math.round(d.pct ?? 0)}%)`)
    }
    ticker = $.clock.every(15_000, () => show())
    await show()
  }
}

async function afterStop($: any, bg: number) {
  try {
    if (!(await interactive($))) return
    const pct = (await $.session.usage()).context?.percent ?? 0
    const d = await decide($, 'turn-end', pct)
    if (d.action === 'none' && d.why !== 'prep running') {
      prepActive = false
      $.ui.status(undefined) // no stale line
    }
    if (d.action === 'idle' && bg > 0) return // not idle: background work will wake it
    await act($, d)
  } catch {
    // never break the session
  }
}

export const register: Register = (on) => {
  // The 80 % threshold before the first decision refreshes it (python stays the judge).
  on('session.start', async ($, e, next) => {
    const r = await next(e)
    try {
      await initHardAt($)
    } catch {
      // keep the default
    }
    return r
  })

  // A new main-thread turn (a prompt, a task notification, a cron, a peer message) ends idleness.
  on('turn.start', async ($, e, next) => {
    if (!(e as any).agentId) {
      if (idleTimer) cancelIdle()
      if (!prepActive) $.ui.status(undefined)
    }
    return next(e)
  })

  // After each main-thread tool call: the 80 % pause (off the tool's own path, so no added latency).
  on('tool.call', async ($, e: any, next) => {
    const result = await next(e)
    try {
      if (!e.agentId) $.clock.after(0, () => afterTool($))
    } catch {
      // never affect the tool call
    }
    return result
  })

  // classic.Stop: main thread only, and it says whether background work or crons are pending.
  on('classic.Stop', async ($, e: any, next) => {
    const result = await next(e)
    try {
      if (!e.stop_hook_active) {
        const bg = (e.background_tasks?.length ?? 0) + (e.session_crons?.length ?? 0)
        // after this dispatch settles: compact/command calls are refused inside a Stop hook
        $.clock.after(500, () => afterStop($, bg))
      }
    } catch {
      // never affect the Stop
    }
    return result
  })
}
