// `claude plugin test smart-compact`: the smart-compact auto mode of hooks/register.ts.
import { expect, mock, test } from 'claude-code/testing'

const SKILL = 'smart-compact:smart-compact'
type Answer = Record<string, unknown>

// python is stubbed: each phase answers what the test sets; the kit doubles answer what the mod reads.
function world($: any, on: any, answers: Record<string, Answer> = {}, surfaces = ['terminal']) {
  const clock = mock.clock(on)
  const ctx = { percent: 75, tokens: 750_000 }
  const seen = { runs: [] as string[][], phases: [] as string[], skill: [] as string[], compacts: 0, toasts: [] as string[], registered: [] as any[], submits: [] as string[], setText: '',
    compactAnswer: (): any => ({ messages: [{ role: 'user', text: 'summary', toolUses: [] }] }) }
  on('process.run', (_: any, e: any) => {
    const argv = [...e.argv] as string[]
    seen.runs.push(argv)
    if (argv.includes('auto-at'))
      return { value: { exitCode: 0, stdout: seen.setText, stderr: '', isStdoutTruncated: false, isStderrTruncated: false } }
    const phase = argv[argv.indexOf('--phase') + 1]!
    seen.phases.push(phase)
    const out = { hard_at: 80, ...(answers[phase] ?? { action: 'none' }) }
    return { value: { exitCode: 0, stdout: JSON.stringify(out), stderr: '', isStdoutTruncated: false, isStderrTruncated: false } }
  })
  on('session.id', () => ({ value: 's1' }))
  on('session.info', () => ({ value: { transcriptPath: '/t.jsonl', state: { status: 'idle' } } }))
  on('session.surfaces', () => ({ value: surfaces }))
  on('session.usage', () => ({ value: { context: { ...ctx, window: 1_000_000 } } }))
  on('prompt.read', () => ({ value: { text: '' } }))
  on('command.list', () => ({ value: [{ name: SKILL }] }))
  on('command.run', { command: SKILL }, (_: any, e: any) => {
    seen.skill.push(e.args)
    return { text: '' }
  })
  on('session.compact', () => {
    seen.compacts++
    return seen.compactAnswer()
  })
  on('ui.toast', (_: any, e: any) => {
    seen.toasts.push(e.text)
    return { value: undefined }
  })
  on('ui.status', () => ({ value: undefined }))
  on('prompt.submit', (_: any, e: any) => {
    seen.submits.push(e.text)
    return { text: e.text }
  })
  on('tool.call', () => ({ result: {} }))
  on('turn.start', (_: any, e: any) => ({ turnId: e.turnId }))
  on('turn.complete', (_: any, e: any) => ({ text: e.answer }))
  on('session.start', (_: any, e: any) => ({ cwd: e.cwd }))
  on('command.register', (_: any, e: any) => {
    seen.registered.push(e)
    return { value: { command: e.name } }
  })
  const start = () => $.session.start({ cwd: '/w', surface: 'terminal', isInteractive: true })
  const stop = async () => {
    await $.turn.complete({ answer: 'ok', durationMs: 1, isAborted: false, reason: 'answer' })
    await clock.advance(500)
  }
  const cmd = async (args: string): Promise<string> => {
    const r = await $.command.run({ command: 'auto-compact', args })
    await clock.advance(500)
    return r.text
  }
  const turn = async (turnId: string) => {
    await $.turn.start({ text: 'hi', turnId })
    await clock.settle()
  }
  return { clock, ctx, seen, start, stop, cmd, turn }
}

const rows = (argv: string[]) => JSON.parse(argv[argv.indexOf('--rows') + 1]!)

test('mode on: every python call carries all the rows; session start seeds python and registers the command', { options: { autoMode: 'on', autoForceAt: 75, autoIdleTokens: 300_000, autoIdleMinutes: 5 } }, async ($, on) => {
  const { seen, start, stop } = world($, on)
  await start()
  await stop()
  expect(seen.phases).toEqual(['status', 'turn-end'])
  expect(seen.runs[1]!.slice(seen.runs[1]!.indexOf('--pct'), seen.runs[1]!.indexOf('--phase'))).toEqual(['--pct', '75', '--tokens', '750000'])
  for (const argv of seen.runs)
    expect(rows(argv)).toEqual({ AUTO: 'on', AUTO_FORCE_AT: 75, AUTO_AT: 50, AUTO_HARD_AT: 80, AUTO_IDLE_MINUTES: 5, AUTO_IDLE_TOKENS: 300_000 })
  expect(seen.registered.map((c) => [c.name, c.immediate, c.isTerminalOnly])).toEqual([['auto-compact', true, true]])
})

test('mode env (the default) sends no rows, whatever the number rows say', { options: { autoForceAt: 75 } }, async ($, on) => {
  const { seen, start } = world($, on)
  await start()
  expect(seen.runs.map(rows)).toEqual([{}])
})

test('mode off sends the rows too (a session turned on with its own dial uses those thresholds)', { options: { autoMode: 'off', autoForceAt: 75 } }, async ($, on) => {
  const { seen, start } = world($, on)
  await start()
  expect(seen.runs.map(rows)).toEqual([{ AUTO: 'off', AUTO_FORCE_AT: 75, AUTO_AT: 50, AUTO_HARD_AT: 80, AUTO_IDLE_MINUTES: 0, AUTO_IDLE_TOKENS: 0 }])
})

test('a session without a terminal never calls python (it must not look module-driven)', { options: { autoMode: 'on' } }, async ($, on) => {
  const { seen, start, stop } = world($, on, {}, [])
  await start()
  await stop()
  expect(seen.runs).toEqual([])
})

test('idle minutes come with the idle answer: the prep waits that long; a turn start cancels the wait', async ($, on) => {
  const { clock, seen, stop, turn } = world($, on, { 'turn-end': { action: 'idle', pct: 55, idle_min: 5 }, idle: { action: 'prep', pct: 55, args: 'minimize mid-work by-plugin auto-continue' } })
  await stop()
  await clock.advance(5 * 60_000 - 1_000)
  expect(seen.skill).toEqual([])
  await turn('t1')
  await clock.advance(10 * 60_000)
  expect(seen.skill).toEqual([])
  await stop()
  await clock.advance(5 * 60_000)
  expect(seen.skill).toEqual(['minimize mid-work by-plugin auto-continue'])
  expect(seen.toasts.some((t) => t.includes('/auto-compact cancel'))).toBe(true)
})

test('a compact answer compacts at once, with no wait', async ($, on) => {
  const { clock, seen, stop } = world($, on, { 'turn-end': { action: 'compact' } })
  await stop()
  expect(seen.compacts).toBe(1)
  await clock.advance(60_000)
  expect(seen.compacts).toBe(1)
})

test('a compaction that fails while idle says so and starts the cooldown', async ($, on) => {
  const { seen, stop } = world($, on, { 'turn-end': { action: 'compact' } })
  seen.compactAnswer = () => {
    throw new Error('usage limit reached')
  }
  await stop()
  expect(seen.phases).toContain('vetoed')
  // the kit rewrites a hook's throw into its own message: check the toast, not the text
  expect(seen.toasts.some((t) => t.startsWith('Auto-compact failed:') && t.includes('/auto-compact now'))).toBe(true)
})

test('a vetoed compaction toasts the reason', async ($, on) => {
  const { seen, stop } = world($, on, { 'turn-end': { action: 'compact' } })
  seen.compactAnswer = () => ({ skip: 'blocked by a hook' })
  await stop()
  expect(seen.phases).toContain('vetoed')
  expect(seen.toasts.some((t) => t.includes('Auto-compact skipped: blocked by a hook'))).toBe(true)
})

test('cancel stops the idle wait and tells python, which starts the cooldown', async ($, on) => {
  const { clock, seen, stop, cmd } = world($, on, { 'turn-end': { action: 'idle', pct: 55 }, idle: { action: 'prep', pct: 55, args: 'x' }, cancel: { action: 'none', why: 'cancel', cooldown_min: 30, pause_min: 10 } })
  await stop()
  const text = await cmd('CANCEL')
  expect(text).toContain('tries again in 30 min (the mid-turn pause in 10)')
  expect(text).toContain('/auto-compact now compacts anyway')
  expect(seen.phases).toContain('cancel')
  await clock.advance(10 * 60_000)
  expect(seen.skill).toEqual([])
  expect(seen.phases).not.toContain('idle')
})

test('on / off / env write the autoMode row and tell python at once; a deny comes back; a throw points to /config', { options: { autoForceAt: 75 } }, async ($, on) => {
  const { seen, cmd } = world($, on)
  const sets: unknown[] = []
  let deny: string | undefined
  let fail = false
  on('config.set', (_: any, e: any) => {
    if (fail) throw new Error('no /config row')
    sets.push([e.key, e.value])
    return deny === undefined ? { value: e.value } : { deny }
  })
  expect(await cmd('on')).toContain('Auto-compact: on, with the thresholds of /config')
  expect(rows(seen.runs.at(-1)!)).toEqual({ AUTO: 'on', AUTO_FORCE_AT: 75, AUTO_AT: 50, AUTO_HARD_AT: 80, AUTO_IDLE_MINUTES: 0, AUTO_IDLE_TOKENS: 0 })
  expect(await cmd('off')).toContain('Auto-compact: off (the /config row')
  expect(rows(seen.runs.at(-1)!).AUTO).toBe('off')
  expect(await cmd('env')).toContain('follows the SMART_COMPACT_AUTO env vars again')
  expect(rows(seen.runs.at(-1)!)).toEqual({})
  expect(seen.phases).toEqual(['status', 'status', 'status'])
  expect(sets).toEqual([
    ['smart-compact.autoMode', 'on'],
    ['smart-compact.autoMode', 'off'],
    ['smart-compact.autoMode', 'env'],
  ])
  deny = 'locked by policy'
  expect(await cmd('on')).toBe('locked by policy')
  fail = true
  expect(await cmd('on')).toContain('Set it in /config')
  expect(seen.runs.length).toBe(3) // neither told python
})

test('now runs the now phase and the prep skill, and ends a pending idle wait', async ($, on) => {
  const { clock, seen, stop, cmd } = world($, on, {
    'turn-end': { action: 'idle', pct: 55 },
    now: { action: 'prep', path: 'manual', pct: 55, args: 'minimize mid-work by-plugin' },
  })
  await stop()
  expect(await cmd('now')).toContain('preparing now')
  expect(seen.skill).toEqual(['minimize mid-work by-plugin'])
  await clock.advance(10 * 60_000)
  expect(seen.phases).toEqual(['turn-end', 'now']) // the idle timer never asked python
})

test('now while a prep runs says so', async ($, on) => {
  const { seen, cmd } = world($, on, { now: { action: 'none', why: 'prep running' } })
  expect(await cmd('now')).toContain('prep running')
  expect(seen.skill).toEqual([])
})

test('status shows the mode, who set it, the thresholds, their source, a prep and the cooldown', async ($, on) => {
  const { cmd } = world($, on, { status: { action: 'none', depth: 'mid-work', source: 'config', thresholds: 'config', force_at: 70, idle_at: 50, hard_at: 80, idle_tokens: 300_000, idle_min: 5, prep: true, cooldown_min: 12 } })
  const text = await cmd('') // no word: status
  expect(text).toContain('auto-compact: mid-work (set by /config)')
  expect(text).toContain('thresholds (/config): turn end ≥ 70%, idle ≥ 50% or ≥ 300,000 tokens after 5 min, mid-turn pause ≥ 80%')
  expect(text).toContain('now: a prep is under way; cooldown, 12 min left')
})

test('status with the mode on env says the number rows are not used; an idle wait shows', async ($, on) => {
  const { stop, cmd } = world($, on, { 'turn-end': { action: 'idle', pct: 55 }, status: { action: 'none', depth: 'off', source: 'session', thresholds: 'env', force_at: 70, idle_at: 70, hard_at: 80, idle_tokens: 0, idle_min: 0, prep: false, cooldown_min: 0 } })
  await stop()
  const text = await cmd('status')
  expect(text).toContain('auto-compact: off (set by /smart-compact auto, this session only)')
  expect(text).toContain('thresholds (env; the /config number rows are not used while the mode there is env)')
  expect(text).toContain('after a cache-aware wait')
  expect(text).toContain('now: waiting for the session to be idle')
})

test('set hands the values and rows to python, shows its line, and refreshes the mid-turn percent', { options: { autoMode: 'on' } }, async ($, on) => {
  const answers: Record<string, Answer> = { status: { action: 'none', hard_at: 60 }, 'mid-turn': { action: 'none' } }
  const { seen, cmd, clock } = world($, on, answers)
  seen.setText = 'Auto-compact: this session now uses idle ≥ 40%.'
  expect(await cmd('set 40 50 60')).toBe('Auto-compact: this session now uses idle ≥ 40%.')
  const argv = seen.runs[0]!
  expect(argv).toContain('auto-at')
  expect(argv).toContain('--values=40 50 60')
  expect(argv[argv.indexOf('--session-id') + 1]).toBe('s1')
  expect(rows(argv).AUTO).toBe('on')
  expect(seen.phases).toEqual(['status'])
  await $.tool.call({ tool: 'Bash', input: {} }) // 75 % is over the new 60, under the old 80
  await clock.advance(1)
  expect(seen.phases).toEqual(['status', 'mid-turn'])
})

test('set with no answer from python says nothing changed', async ($, on) => {
  const { cmd } = world($, on)
  expect(await cmd('set default')).toBe('Auto-compact: that failed; nothing changed.')
})

test('status says the thresholds are set for this session', async ($, on) => {
  const { cmd } = world($, on, { status: { action: 'none', depth: 'mid-work', source: 'env', thresholds: 'set', force_at: 75, idle_at: 60, hard_at: 85 } })
  expect(await cmd('status')).toContain('thresholds (set for this session only: /auto-compact set): turn end ≥ 75%, idle ≥ 60%')
})

test('an unknown word answers the usage', async ($, on) => {
  const { cmd } = world($, on)
  expect(await cmd('later')).toContain('/auto-compact on | off | env | status | now | cancel')
})
