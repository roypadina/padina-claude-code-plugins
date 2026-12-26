import type { Register } from 'claude-code'

// smart-compact auto mode, the hand: smart_compact.py `auto-decide` is the brain (depth,
// thresholds, off marker, cooldown, prep state, claim between two installed copies). Interactive
// main thread only; everything fails soft.
//   turn end, fill >= AUTO_FORCE_AT (70)        -> prep turn now (+ auto-continue), then compact
//   turn end, AUTO_AT (50) <= fill < FORCE_AT    -> idle timer; still idle when it fires -> prep, compact
//   prep turn ended with a fresh saved prompt    -> $.session.compact() (PreCompact adds the prompt)
//   mid-turn, after a tool call, fill >= AUTO_HARD_AT (80) -> a message into the running turn: finish
//   the atomic step, run the command (by-plugin auto-continue), end the turn -> compact -> resume
// /config rows (userConfig): `autoMode` picks the source. env (the default, or no such row): the env
// vars, as before. on / off: on or off, with the number rows as the thresholds. Every python call
// carries the rows (--rows); python keeps them for the hooks and the other installed copy.
// /auto-compact on|off|env|status|now|cancel|set. `set` (this session's own three percents) lives
// in python's `<sid>.auto-at`, so it survives a reload, and both installed copies read it.
const CMD = 'smart-compact'
const IDLE_FALLBACK_MS = 4 * 60_000
const USAGE =
  '/auto-compact on | off | env | status | now | cancel | set <idle> <turn-end> <mid-turn> | set default ' +
  '— thresholds: /config, or set for this session only'
const ROW = 'the /config row "Smart compact auto mode"'
const SCOPE =
  'It holds for this session and for new ones; sessions that are already open follow when they reload or restart. ' +
  'A session that set its own /smart-compact auto keeps that.'
const SET: Record<string, string> = {
  on: `Auto-compact: on, with the thresholds of /config (${ROW}). ${SCOPE}`,
  off: `Auto-compact: off (${ROW}). ${SCOPE}`,
  env: `Auto-compact: follows the SMART_COMPACT_AUTO env vars again (${ROW} is back on env). ${SCOPE}`,
}

let rows = '{}' // toRows(options): sent with every python call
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

async function fill($: any): Promise<[number, number]> {
  const c = (await $.session.usage()).context
  return [c?.percent ?? 0, c?.tokens ?? 0]
}

async function decide(
  $: any,
  phase: 'turn-end' | 'idle' | 'mid-turn' | 'now' | 'giveup' | 'vetoed' | 'cancel' | 'status',
  pct = 0,
  tokens = 0,
) {
  const sid = await $.session.id()
  const info = await $.session.info()
  const r = await $.process.run([
    'python3', `${$.plugin.root}/scripts/smart_compact.py`, 'auto-decide',
    '--session-id', sid, '--transcript', info.transcriptPath || '', '--pct', String(pct),
    '--tokens', String(tokens), '--phase', phase, '--rows', rows,
  ])
  try {
    const d = JSON.parse(String(r.stdout).trim().split('\n').pop() || '{}')
    if (typeof d.hard_at === 'number') hardAt = d.hard_at
    return d
  } catch {
    return { action: 'none' }
  }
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
    const [pct, tokens] = await fill($)
    await act($, await decide($, 'idle', pct, tokens))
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
    $.ui.toast(`Auto-compact: preparing at ${Math.round(d.pct ?? 0)}% — /auto-compact cancel stops it`)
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
    } catch (err) {
      $.ui.status(undefined)
      let busy = false
      try {
        busy = (await $.session.info()).state?.status === 'busy'
      } catch {
        // unknown: treat as a failure
      }
      if (busy) return // a turn started meanwhile: the prep stays, the next turn end compacts
      // a real failure (e.g. the account's usage limit): say so, cooldown, no re-prep loop
      prepActive = false
      await decide($, 'vetoed')
      const why = String((err as any)?.message ?? err).slice(0, 120)
      $.ui.toast(`Auto-compact failed: ${why} — retry: /auto-compact now`)
      return
    }
    prepActive = false
    $.ui.status(undefined)
    if (c && 'skip' in c && c.skip) {
      await decide($, 'vetoed') // a veto: cooldown, no re-prep
      $.ui.toast(`Auto-compact skipped: ${String(c.skip).slice(0, 120)} — retry: /auto-compact now`)
      return
    }
    const k = (n?: number) => (n ? `${Math.round(n / 1000)}K` : '?')
    $.ui.toast(`Auto-compact done: ${k(c?.tokensBefore)} → ${k(c?.tokensAfter)} tokens`)
  } else if (d.action === 'idle') {
    cancelIdle()
    const exp = (await $.session.usage()).promptCache?.expiresAt
    const now = await $.clock.now()
    const ms =
      d.idle_min > 0 ? d.idle_min * 60_000 // the autoIdleMinutes row
      : exp ? Math.min(Math.max(exp - now - 60_000, 30_000), IDLE_FALLBACK_MS)
      : IDLE_FALLBACK_MS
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

async function afterStop($: any) {
  try {
    if (!(await interactive($))) return
    const [pct, tokens] = await fill($)
    const d = await decide($, 'turn-end', pct, tokens)
    if (d.action === 'none' && d.why !== 'prep running') {
      prepActive = false
      $.ui.status(undefined) // no stale line
    }
    await act($, d)
  } catch {
    // never break the session
  }
}

// What `status` prints: python's view (mode, who set it, thresholds, prep, cooldown) + our idle timer.
async function status($: any) {
  const s = await decide($, 'status')
  const by =
    s.source === 'session' ? '/smart-compact auto, this session only'
    : s.source === 'config' ? '/config'
    : 'env'
  const from =
    s.thresholds === 'set' ? 'set for this session only: /auto-compact set'
    : s.thresholds === 'session' ? 'turn end: this session; the rest: env or /config'
    : s.thresholds === 'config' ? '/config' : 'env; the /config number rows are not used while the mode there is env'
  const tokens = s.idle_tokens ? ` or ≥ ${Number(s.idle_tokens).toLocaleString('en-US')} tokens` : ''
  const wait = s.idle_min ? `${s.idle_min} min` : 'a cache-aware wait'
  const now = s.prep ? 'a prep is under way' : idleTimer ? 'waiting for the session to be idle' : 'nothing pending'
  const left = s.cooldown_min ? `; cooldown, ${s.cooldown_min} min left (/auto-compact now still compacts)` : ''
  return (
    `auto-compact: ${s.depth ?? '?'} (set by ${by})\n` +
    `thresholds (${from}): turn end ≥ ${s.force_at ?? '?'}%, idle ≥ ${s.idle_at ?? '?'}%${tokens} after ${wait}, ` +
    `mid-turn pause ≥ ${s.hard_at ?? '?'}%\n` +
    `now: ${now}${left}`
  )
}

// `set`: python validates, stores and words the answer.
async function setAt($: any, values: string): Promise<string> {
  const r = await $.process.run([
    'python3', `${$.plugin.root}/scripts/smart_compact.py`, 'auto-at',
    '--session-id', await $.session.id(), `--values=${values}`, '--rows', rows,
  ])
  const text = String(r.stdout).trim()
  if (!text) throw new Error('no answer')
  await decide($, 'status').catch(() => {}) // the new mid-turn percent, before the next tool call
  return text
}

// The rows as python takes them: none while `autoMode` is env (python then reads the env vars).
function toRows(o: Record<string, unknown>) {
  if (o.autoMode !== 'on' && o.autoMode !== 'off') return '{}'
  return JSON.stringify({
    AUTO: o.autoMode,
    AUTO_FORCE_AT: o.autoForceAt,
    AUTO_AT: o.autoAt,
    AUTO_HARD_AT: o.autoHardAt,
    AUTO_IDLE_MINUTES: o.autoIdleMinutes,
    AUTO_IDLE_TOKENS: o.autoIdleTokens,
  })
}

export const register: Register = (on, options) => {
  const o = (options ?? {}) as Record<string, unknown>
  rows = toRows(o)

  // Each load (a /config change reloads the module): the command, then one python call that gives
  // the 80 % threshold before the first decision and puts the rows on disk before it.
  on('session.start', async ($, e, next) => {
    const r = await next(e)
    try {
      await $.command.register({
        name: 'auto-compact',
        immediate: true,
        isTerminalOnly: true,
        argumentHint: 'on|off|env|status|now|cancel|set <idle> <turn-end> <mid-turn>|set default',
        description: 'smart-compact auto mode: on, off, env, status, now, cancel, set (this session)',
      })
    } catch {
      // no command; auto mode itself still runs
    }
    try {
      if (await interactive($)) await decide($, 'status') // interactive only: it marks the session as module-driven
    } catch {
      // keep the default
    }
    return r
  })

  on('command.run', { command: 'auto-compact' }, async ($, e: any) => {
    const [word, ...words] = String(e.args ?? '').trim().split(/\s+/)
    const verb = word?.toLowerCase() || 'status'
    try {
      if (verb === 'set') return { text: await setAt($, words.join(' ')) }
      if (verb === 'on' || verb === 'off' || verb === 'env') {
        let deny: string | undefined
        try {
          deny = (await $.config.set({ key: `${$.plugin.name}.autoMode`, value: verb })).deny
        } catch {
          return { text: `Could not change the setting here. Set it in /config: ${ROW}.` }
        }
        if (deny) return { text: deny }
        rows = toRows({ ...o, autoMode: verb }) // in force at once, whenever the module reloads
        await decide($, 'status').catch(() => {}) // and on disk, for the hooks and the other copy
        return { text: SET[verb] }
      }
      if (verb === 'cancel') {
        cancelIdle()
        prepActive = false
        $.ui.status(undefined)
        const d = await decide($, 'cancel') // always: the pending run may be the other installed copy's
        return {
          text:
            `Auto-compact cancelled. Auto mode tries again in ${d.cooldown_min ?? 30} min ` +
            `(the mid-turn pause in ${d.pause_min ?? 10}). /auto-compact now compacts anyway; ` +
            '/smart-compact auto off turns it off for this session. A prep turn that already started ' +
            'still ends, and nothing compacts; if the agent stopped to compact, tell it to continue.',
        }
      }
      if (verb === 'now') {
        const [pct] = await fill($)
        const d = await decide($, 'now', pct)
        if (d.action !== 'prep') return { text: `Auto-compact not started: ${d.why ?? 'no answer'}.` }
        cancelIdle()
        $.clock.after(500, () => act($, d).catch(() => {})) // off this dispatch, as after a Stop
        return {
          text:
            'Auto-compact: preparing now (after the running turn, if there is one); ' +
            'it compacts when the prep turn ends.',
        }
      }
      if (verb === 'status') return { text: `${await status($)}\n${USAGE}` }
    } catch {
      return { text: 'Auto-compact: that failed; nothing changed.' }
    }
    return { text: USAGE }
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

  // turn.complete, not classic.Stop: on managed (Team/Enterprise) machines cc-plugin-sec-default
  // skips every classic.* hook, so a Stop hook never runs. Background work: the idle timer re-checks.
  on('turn.complete', async ($, e: any, next) => {
    const result = await next(e)
    try {
      // main loop only; after this dispatch settles: compact/command calls are refused inside it
      if (!e.agentId) $.clock.after(500, () => afterStop($))
    } catch {
      // never affect the turn end
    }
    return result
  })
}
