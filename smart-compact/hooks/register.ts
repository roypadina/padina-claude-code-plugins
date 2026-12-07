import type { Register } from 'claude-code'

// smart-compact auto mode, the hand: smart_compact.py `auto-decide` is the brain (depth,
// thresholds, off marker, cooldown, prep state, claim between two installed copies). Interactive
// main thread only; everything fails soft.
//   turn end, fill >= AUTO_FORCE_AT (70)        -> prep turn now (+ auto-continue), then compact
//   turn end, AUTO_AT (50) <= fill < FORCE_AT    -> idle timer; still idle when it fires -> prep, compact
//   prep turn ended with a fresh saved prompt    -> $.session.compact() (PreCompact adds the prompt)
const CMD = 'smart-compact'
const IDLE_FALLBACK_MS = 4 * 60_000

let idleTimer: { cancel: () => void } | undefined

function cancelIdle() {
  idleTimer?.cancel()
  idleTimer = undefined
}

async function interactive($: any) {
  try {
    return (await $.session.surfaces()).includes('terminal')
  } catch {
    return false
  }
}

async function decide($: any, phase: 'turn-end' | 'idle' | 'giveup' | 'vetoed', pct = 0) {
  const sid = await $.session.id()
  const info = await $.session.info()
  const r = await $.process.run([
    'python3', `${$.plugin.root}/scripts/smart_compact.py`, 'auto-decide',
    '--session-id', sid, '--transcript', info.transcriptPath || '', '--pct', String(pct), '--phase', phase,
  ])
  try {
    return JSON.parse(String(r.stdout).trim().split('\n').pop() || '{}')
  } catch {
    return { action: 'none' }
  }
}

async function isIdle($: any) {
  const info = await $.session.info()
  const draft = await $.prompt.read()
  return info.state?.status === 'idle' && draft.text.trim() === ''
}

async function onIdleTimer($: any) {
  idleTimer = undefined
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
    try {
      await $.command.run({ command: name, args: d.args })
    } catch {
      await decide($, 'giveup') // the prep never started: free auto mode at once
    }
  } else if (d.action === 'compact') {
    let c: any
    try {
      c = await $.session.compact()
    } catch {
      return // a turn started meanwhile: the prep stays, the next turn end compacts
    }
    if (c && 'skip' in c && c.skip) await decide($, 'vetoed') // a veto: cooldown, no re-prep
  } else if (d.action === 'idle') {
    cancelIdle()
    const exp = (await $.session.usage()).promptCache?.expiresAt
    const now = await $.clock.now()
    const ms = exp ? Math.min(Math.max(exp - now - 60_000, 30_000), IDLE_FALLBACK_MS) : IDLE_FALLBACK_MS
    idleTimer = $.clock.after(ms, () => onIdleTimer($))
  }
}

async function afterStop($: any, bg: number) {
  try {
    if (!(await interactive($))) return
    const pct = (await $.session.usage()).context?.percent ?? 0
    const d = await decide($, 'turn-end', pct)
    if (d.action === 'idle' && bg > 0) return // not idle: background work will wake it
    await act($, d)
  } catch {
    // never break the session
  }
}

export const register: Register = (on) => {
  // A new main-thread turn (a prompt, a task notification, a cron, a peer message) ends idleness.
  on('turn.start', async ($, e, next) => {
    if (!(e as any).agentId) cancelIdle()
    return next(e)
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
