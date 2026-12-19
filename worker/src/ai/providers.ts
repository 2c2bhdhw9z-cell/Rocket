import { streamText, jsonSchema, tool, type ModelMessage, type LanguageModel } from 'ai'
import { createAnthropic } from '@ai-sdk/anthropic'
import { createOpenAI } from '@ai-sdk/openai'
import { createGoogleGenerativeAI } from '@ai-sdk/google'
import type { HMessage, ModelClient, StepResult, ReasoningPart } from './harness.js'
import type { Price } from './spending.js'
import type { ToolSpec } from './tools.js'
import { checkPublicHttps } from '../security/urls.js'

/** Rule 10: a connection is a preset or custom, with a protocol and a base URL. */
export interface Connection {
  id: string
  preset: 'oneprovider' | 'openrouter' | 'anthropic' | 'openai' | 'google' | 'custom'
  protocol: 'anthropic' | 'openai' | 'google'
  baseURL: string
  /** The provider's name for the owner ("Anthropic"), when it isn't one of the presets (a Fly.io connector). */
  name?: string
}

export const ONEPROVIDER_ANTHROPIC: Connection = { id: 'oneprovider', preset: 'oneprovider', protocol: 'anthropic', baseURL: 'https://api.oneprovider.dev/v1' }
export const ONEPROVIDER_OPENAI: Connection = { id: 'oneprovider-openai', preset: 'oneprovider', protocol: 'openai', baseURL: 'https://api.oneprovider.dev/v1' }

/**
 * The key is NOT here. On E2B the egress proxy adds it to every request to the AI host (rule 1),
 * so the SDK gets a placeholder that the proxy replaces.
 */
const PLACEHOLDER_KEY = 'injected-by-e2b-egress-proxy'

export function languageModel(c: Connection, modelId: string, apiKey = process.env.ROCKET_DEV_AI_KEY ?? PLACEHOLDER_KEY, fetch?: typeof globalThis.fetch, responses = useResponses(c, modelId)): LanguageModel {
  const bad = checkPublicHttps(c.baseURL)
  if (bad) throw new Error(`connection ${c.id}: ${bad}`)
  switch (c.protocol) {
    case 'anthropic': return createAnthropic({ baseURL: c.baseURL, apiKey, fetch })(modelId)
    // OpenAI's own models only show their thinking (a summary) through the Responses API.
    case 'openai': return responses ? createOpenAI({ baseURL: c.baseURL, apiKey, fetch }).responses(modelId) : createOpenAI({ baseURL: c.baseURL, apiKey, fetch }).chat(modelId)
    case 'google': return createGoogleGenerativeAI({ baseURL: c.baseURL, apiKey, fetch })(modelId)
  }
}

/** Tool call ids move between providers (a chat can switch from GPT to Claude), and Anthropic only takes letters, digits, _ and - (max 64). */
const safeId = (id: string) => id.replace(/[^A-Za-z0-9_-]/g, '_').slice(0, 64) || 'call'

/**
 * GPT models go through /v1/responses (OneProvider has it), which returns a summary of their thinking. A model
 * that the Responses API turns down is remembered and goes back to /v1/chat/completions.
 */
const responsesRefused = new Set<string>()
export function useResponses(c: Connection, modelId: string): boolean {
  return c.protocol === 'openai' && isOpenAIModel(modelId) && !responsesRefused.has(`${c.baseURL} ${modelId}`)
}

/** Claude models with adaptive thinking (Sonnet and Opus 4.6 and newer): they show it when asked for a summary. */
export function claudeAdaptive(modelId: string): boolean {
  const m = /claude-[a-z]+-(\d+)(?:-(\d+))?/.exec(modelId.toLowerCase())
  if (!m) return false
  const major = Number(m[1]), minor = Number(m[2] ?? 0)
  return major > 4 || (major === 4 && minor >= 6 && minor < 100)
}

/** Older Claude models (3.7, the 4 family before 4.6, Haiku 4.5) only think with a token budget. */
export function claudeBudgetThinking(modelId: string): boolean {
  const id = modelId.toLowerCase()
  return !claudeAdaptive(id) && (/claude-[a-z]+-4(?:$|[-@.])/.test(id) || /claude-3-7-/.test(id))
}

/** How much a budget-only Claude model may think per step, by thinking level (the SDK adds it on top of the reply's room). */
const THINKING_BUDGET: Record<string, number> = { low: 1024, medium: 2048, high: 4096, xhigh: 8192, max: 8192 }

/**
 * Tool results must follow their assistant message straight away. A message saved in between (pictures from a tool,
 * a steering note) is moved to just after that step's results, so an older saved chat never fails to send.
 */
export function inCallOrder(history: HMessage[]): HMessage[] {
  const out: HMessage[] = []
  let held: HMessage[] = []
  let open = new Set<string>()
  for (const m of history) {
    if (m.role === 'assistant') {
      out.push(...held); held = []
      out.push(m)
      open = new Set((m.toolCalls ?? []).map((c) => c.id))
    } else if (m.role === 'tool') {
      out.push(m)
      open.delete(m.toolCallId)
      if (!open.size) { out.push(...held); held = [] }
    } else if (open.size) held.push(m)
    else out.push(m)
  }
  return [...out, ...held]
}

export function toModelMessages(history: HMessage[], provider?: 'anthropic' | 'openai' | 'google'): ModelMessage[] {
  const out: ModelMessage[] = []
  for (const m of inCallOrder(history)) {
    if (m.role === 'user') {
      if (m.images?.length) out.push({ role: 'user', content: [{ type: 'text', text: m.text }, ...m.images.map((i) => ({ type: 'image', image: i.b64, mediaType: i.mime }))] } as ModelMessage)
      else out.push({ role: 'user', content: m.text })
    }
    else if (m.role === 'assistant') {
      const parts: any[] = []
      // Thinking goes back only to the provider that wrote it (it carries that provider's signature).
      for (const r of m.reasoning ?? []) if (provider && r.meta && (r.meta as any)[provider]) parts.push({ type: 'reasoning', text: r.text, providerOptions: r.meta })
      if (m.text) parts.push({ type: 'text', text: m.text })
      for (const c of m.toolCalls ?? []) parts.push({ type: 'tool-call', toolCallId: safeId(c.id), toolName: c.name, input: c.input })
      out.push({ role: 'assistant', content: parts.length ? parts : '' } as ModelMessage)
    } else {
      out.push({ role: 'tool', content: [{ type: 'tool-result', toolCallId: safeId(m.toolCallId), toolName: m.toolName, output: { type: m.isError ? 'error-text' : 'text', value: m.result } }] } as ModelMessage)
    }
  }
  return out
}

/** Tools are given to the model without execute, so the harness runs (and checks) every call itself. */
function sdkTools(tools: ToolSpec[]) {
  return Object.fromEntries(tools.map((t) => [t.name, tool({ description: t.description, inputSchema: jsonSchema(t.input as any) })]))
}

/**
 * How hard the AI thinks. OpenAI-style models: `reasoning_effort` (low, medium, high, xhigh, and max on GPT-6 and DeepSeek V4).
 * Claude: Anthropic's `output_config.effort` on /v1/messages (low, medium, high, xhigh, max), which OneProvider
 * passes through as-is. The phone only sends a level the chosen model takes.
 */
export type Effort = 'none' | 'minimal' | 'low' | 'medium' | 'high' | 'xhigh' | 'max'
// GPT-6, DeepSeek, Kimi, GLM and MiniMax take max; Qwen and MiMo take none (thinking off), Gemini 3.6 Flash minimal.
// The phone only offers the levels each model takes.
const OPENAI_EFFORTS: Effort[] = ['none', 'minimal', 'low', 'medium', 'high', 'xhigh', 'max']
const CLAUDE_EFFORTS: Effort[] = ['low', 'medium', 'high', 'xhigh', 'max']

/** A known level for this connection's protocol, or nothing. */
export function effortFor(c: Connection, effort: unknown): Effort | undefined {
  const allowed = c.protocol === 'openai' ? OPENAI_EFFORTS : c.protocol === 'anthropic' ? CLAUDE_EFFORTS : []
  return allowed.includes(effort as Effort) ? (effort as Effort) : undefined
}

/** OpenAI's own models (GPT, o-series, Codex), which understand the "developer" message role. */
export function isOpenAIModel(modelId: string): boolean {
  const plain = (modelId.split('/').pop() ?? modelId).toLowerCase()
  return /^(gpt-|o\d|codex|chatgpt-)/.test(plain)
}

/**
 * The provider options generateText gets for that level.
 * forceReasoning makes the SDK send the system prompt as a "developer" message, which only OpenAI's own
 * models understand. Kimi, DeepSeek, GLM, Qwen and others behind OneProvider can drop it, so they never saw
 * Rocket's instructions (who they are, the app's name, the language). Everyone else gets a plain system message.
 */
export function reasoningOptions(c: Connection, effort?: Effort, modelId = '', how: { responses?: boolean; thinking?: boolean } = {}): Record<string, Record<string, any>> | undefined {
  const e = effortFor(c, effort)
  if (c.protocol === 'anthropic') {
    // Adaptive Claude models think anyway; "summarized" makes them send what they thought (the default leaves it out).
    const o: Record<string, any> = {}
    if (e) o.effort = e
    if (how.thinking !== false) {
      if (claudeAdaptive(modelId)) o.thinking = { type: 'adaptive', display: 'summarized' }
      else if (claudeBudgetThinking(modelId)) o.thinking = { type: 'enabled', budgetTokens: THINKING_BUDGET[e ?? 'medium'] ?? 2048 }
    }
    return Object.keys(o).length ? { anthropic: o } : undefined
  }
  if (c.protocol !== 'openai') return undefined
  if (how.responses ?? useResponses(c, modelId)) {
    // Not stored at OpenAI; the encrypted thinking comes back so it can be sent on in a tool loop.
    return { openai: { ...(e ? { reasoningEffort: e } : {}), reasoningSummary: 'auto', store: false, include: ['reasoning.encrypted_content'] } }
  }
  if (!e) return undefined
  // DeepSeek switches thinking off with `thinking: {type: "disabled"}`, not an effort (added to the body by aiSdkClient).
  if (e === 'none' && isDeepSeek(modelId)) return undefined
  return { openai: { reasoningEffort: e, forceReasoning: true, ...(isOpenAIModel(modelId) ? {} : { systemMessageMode: 'system' }) } }
}

/**
 * Most models behind an OpenAI-style endpoint (DeepSeek, Kimi, GLM, Qwen, MiniMax, Grok…) send their thinking as
 * `reasoning_content` (or `reasoning`) in the stream, which the SDK's OpenAI client doesn't read. This reads a copy
 * of the stream for it; the SDK still gets the stream untouched.
 */
export async function readReasoningStream(body: ReadableStream<Uint8Array>, add: (t: string) => void): Promise<void> {
  const reader = body.getReader()
  const dec = new TextDecoder()
  let buf = ''
  const line = (l: string) => {
    if (!l.startsWith('data:')) return
    const data = l.slice(5).trim()
    if (!data || data === '[DONE]') return
    try {
      const d = JSON.parse(data)?.choices?.[0]?.delta
      if (!d) return
      let t = typeof d.reasoning_content === 'string' ? d.reasoning_content : typeof d.reasoning === 'string' ? d.reasoning : ''
      if (!t && Array.isArray(d.reasoning_details)) t = d.reasoning_details.map((x: any) => (typeof x?.text === 'string' ? x.text : typeof x?.summary === 'string' ? x.summary : '')).join('')
      if (t) add(t)
    } catch { /* not JSON: skip */ }
  }
  try {
    for (;;) {
      const { done, value } = await reader.read()
      if (done) break
      buf += dec.decode(value, { stream: true })
      let i: number
      while ((i = buf.indexOf('\n')) >= 0) { line(buf.slice(0, i).replace(/\r$/, '')); buf = buf.slice(i + 1) }
    }
    if (buf) line(buf)
  } catch { /* the call was stopped or failed; the SDK reports that */ }
}

/** Thinking tokens count against max_tokens, so higher levels get more room (and the spending check reserves for it). */
export function replyBudgetFor(effort?: Effort): number | undefined {
  return effort === 'max' || effort === 'xhigh' ? 32_000 : effort === 'high' ? 16_000 : undefined
}

/** Waits between tries of a step OneProvider answered with a transient error (its docs: 1s, 2s, 4s, up to a minute). */
export const RETRY_WAITS_MS = [1000, 2000, 4000, 8000]
/**
 * A brand-new build computer can fail its first secure connection ("unable to verify the first certificate")
 * for a few seconds while E2B sets up the certificate its proxy uses to add your locked keys. It sorts itself
 * out within about 20 seconds, so these are tried again with longer waits (30 s in all).
 */
export const CERT_RETRY_WAITS_MS = [2000, 4000, 8000, 16000]

/** True for a secure-connection (certificate) failure rather than an answer from the AI service. */
export function isCertificateError(e: any): boolean {
  return /unable to verify the first certificate|unable to get local issuer certificate|UNABLE_TO_VERIFY_LEAF_SIGNATURE|UNABLE_TO_GET_ISSUER_CERT|self[- ]signed certificate/i
    .test(String(e?.message ?? '') + ' ' + String(e?.cause?.message ?? '') + ' ' + String(e?.cause?.code ?? ''))
}

/** What to tell the owner when a secure connection kept failing (instead of Node's own words). */
export const CERTIFICATE_PROBLEM = "Your build computer couldn't make a safe connection to the AI service, even after trying for 30 seconds. This can happen just after it starts. Tap Try again."


/** A busy or briefly-down service (not a bad request, not an empty balance, not a refused key). */
export function isTransientError(e: any): boolean {
  const status = Number(e?.statusCode ?? e?.status ?? 0)
  const h = Object.fromEntries(Object.entries(e?.responseHeaders ?? {}).map(([k, v]) => [k.toLowerCase(), String(v)]))
  if (h['x-should-retry'] === 'false') return false
  if (status) {
    if (status === 429) return classifyProviderError(status, e?.data ?? e?.responseBody, h) === 'rate_limited'
    return status === 408 || status === 500 || status === 502 || status === 503 || status === 504 || status === 529
  }
  if (isCertificateError(e)) return true
  // An error frame inside a stream, or a dropped connection: no status, only the text.
  return /temporarily unavailable|timed out; retry later|overloaded|rate limit exceeded; retry later|ECONNRESET|socket hang up|fetch failed|other side closed/i.test(String(e?.message ?? '') + String(e?.cause?.message ?? ''))
}

function retryAfterMs(e: any): number | undefined {
  const h = Object.fromEntries(Object.entries(e?.responseHeaders ?? {}).map(([k, v]) => [k.toLowerCase(), String(v)]))
  const s = Number(h['retry-after'])
  return Number.isFinite(s) && s > 0 ? Math.min(s, 30) * 1000 : undefined
}

const sleep = (ms: number) => new Promise<void>((r) => setTimeout(r, ms))

/**
 * How long a streamed answer may stay silent before Rocket gives up on that try (and tries again):
 * generous, since a model may think for minutes before its first visible word.
 */
export const STREAM_LIMITS = { firstMs: 10 * 60_000, gapMs: 5 * 60_000 }

export function aiSdkClient(c: Connection, modelId: string, price: Price, contextWindow?: number, effort?: Effort, fetch?: typeof globalThis.fetch, wait: (ms: number) => Promise<void> = sleep, limits = STREAM_LIMITS): ModelClient {
  // Thinking read from a copy of the stream (models behind an OpenAI-style endpoint, other than GPT on Responses).
  let sink: ((t: string) => void) | undefined
  let reading: Promise<void>[] = []
  const base = fetch ?? globalThis.fetch
  /** DeepSeek with Off chosen. */
  const thinkingOff = c.protocol === 'openai' && effortFor(c, effort) === 'none' && isDeepSeek(modelId)
  /** Thinking to hand back, one per assistant message of the request (models on Chat Completions). */
  let thoughtsBack: string[] | undefined
  const teeFetch = (async (input: any, init?: any) => {
    if (typeof init?.body === 'string') {
      if (thoughtsBack) init = { ...init, body: withThoughtsBack(init.body, thoughtsBack) }
      if (thinkingOff) init = { ...init, body: withThinkingOff(init.body) }
    }
    const res = await base(input, init)
    const add = sink
    if (!add || !res.body || !/event-stream/i.test(res.headers.get('content-type') ?? '')) return res
    const [mine, copy] = res.body.tee()
    reading.push(readReasoningStream(copy, add))
    return new Response(mine, { status: res.status, statusText: res.statusText, headers: res.headers })
  }) as typeof globalThis.fetch
  const key = `${c.baseURL} ${modelId}`
  let responses = useResponses(c, modelId)
  /** Turned off for this client when the model turns the thinking settings down (the reply matters more). */
  let thinking = true
  const build = () => languageModel(c, modelId, undefined, c.protocol === 'openai' ? teeFetch : fetch, responses)
  let model = build()
  let providerOptions = reasoningOptions(c, effort, modelId, { responses, thinking })
  const rebuild = () => { model = build(); providerOptions = reasoningOptions(c, effort, modelId, { responses, thinking }) }
  return {
    id: modelId,
    price,
    contextWindow,
    replyBudget: replyBudgetFor(effortFor(c, effort)),
    async step(input): Promise<StepResult> {
      // A transient error (OneProvider's 500/502/503/504, a rate limit, a dropped stream) is tried again with backoff before it counts as a failure.
      for (let tries = 1; ; tries++) {
        try { return await attempt(input) }
        catch (e: any) {
          // The Responses route didn't work for this model: use Chat Completions (no thinking summary). A plain
          // refusal (no such route) is remembered for every chat; anything else only for this run.
          if (responses && !input.signal?.aborted && (responsesRefused_(e) || worthAnotherRoute(e))) {
            if (responsesRefused_(e)) responsesRefused.add(key)
            responses = false; rebuild()
            tries--
            continue
          }
          // Claude turned the thinking settings down: answer without showing thinking rather than not at all.
          if (thinking && c.protocol === 'anthropic' && providerOptions?.anthropic?.thinking && !input.signal?.aborted && thinkingRefused_(e)) {
            thinking = false; rebuild()
            tries--
            continue
          }
          const waits = isCertificateError(e) ? CERT_RETRY_WAITS_MS : RETRY_WAITS_MS
          if (input.signal?.aborted || !isTransientError(e) || tries > waits.length) {
            if (e && typeof e === 'object') try { e.rocketTries = tries } catch { /* frozen */ }
            throw e
          }
          await wait(retryAfterMs(e) ?? waits[tries - 1] + Math.floor(Math.random() * 250))
        }
      }
    },
  }
  async function attempt({ system, messages, tools, maxTokens, signal, onThinking }: Parameters<ModelClient['step']>[0]): Promise<StepResult> {
    {
      // Streamed: OneProvider cuts off a non-streamed request that hasn't started answering in 6 minutes,
      // which a high thinking level can reach. Errors keep their HTTP status for classifyProviderError.
      let failure: unknown
      // A stream that goes quiet (a stuck connection) would otherwise hold the job forever.
      const quiet = new AbortController()
      let silentFor = limits.firstMs
      let timer: ReturnType<typeof setTimeout> | undefined
      const arm = () => { clearTimeout(timer); timer = setTimeout(() => quiet.abort(), silentFor) }
      arm()
      if (signal?.aborted) throw new Error('stopped by owner')
      const onStop = () => quiet.abort()
      signal?.addEventListener('abort', onStop, { once: true })
      let streamed = ''
      reading = []
      // Models on Chat Completions: their thinking is read off the copy of the stream (the SDK leaves it out).
      const chatRoute = c.protocol === 'openai' && !responses
      // DeepSeek (and Kimi, GLM…) want their earlier thinking back as `reasoning_content` in a tool loop; DeepSeek
      // turns a tool request without it down. GPT on Chat Completions has no such field.
      const back = chatRoute && !isOpenAIModel(modelId)
        ? messages.filter((m) => m.role === 'assistant').map((m) => ((m as { reasoning?: ReasoningPart[] }).reasoning ?? []).filter((r) => (r.meta as any)?.chatCompletions).map((r) => r.text).join('\n\n'))
        : []
      thoughtsBack = back.some(Boolean) ? back : undefined
      sink = chatRoute ? (t) => { if (streamed.length < 40_000) streamed += t; onThinking?.(t) } : undefined
      const passBack = c.protocol === 'anthropic' ? 'anthropic' : c.protocol === 'openai' && responses ? 'openai' : undefined
      const s = streamText({
        abortSignal: quiet.signal,
        onChunk: ({ chunk }) => {
          silentFor = limits.gapMs; arm()
          // Claude and GPT on Responses: the SDK hands over the thinking as it streams.
          if (onThinking && !chatRoute && chunk.type === 'reasoning-delta') {
            const t = (chunk as { text?: string; delta?: string }).text ?? (chunk as { delta?: string }).delta
            if (t) onThinking(t)
          }
        },
        model,
        system,
        messages: toModelMessages(messages, passBack),
        tools: tools.length ? sdkTools(tools) : undefined,
        maxOutputTokens: maxTokens,
        maxRetries: 0,
        ...(providerOptions ? { providerOptions } : {}),
        onError: ({ error }) => { failure ??= (error as any)?.lastError ?? error },
      })
      let r: { text: string; toolCalls: any[]; usage: any; finishReason: string; reasoning: any[] }
      try {
        const [text, toolCalls, usage, finishReason, reasoning] = await Promise.all([s.text, s.toolCalls, s.usage, s.finishReason, Promise.resolve(s.reasoning).catch(() => [])])
        r = { text, toolCalls, usage, finishReason, reasoning: Array.isArray(reasoning) ? reasoning : [] }
      } catch (e) {
        if (signal?.aborted) throw new Error('stopped by owner')
        if (quiet.signal.aborted) throw new Error('The AI service went quiet and timed out; retry later.')
        throw failure ?? (e as any)?.lastError ?? e
      } finally {
        clearTimeout(timer); signal?.removeEventListener('abort', onStop)
        // The copy of the stream ends with the stream itself; never wait long for it.
        await Promise.race([Promise.all(reading), sleep(1500)])
        sink = undefined
        thoughtsBack = undefined
      }
      if (signal?.aborted) throw new Error('stopped by owner')
      if (quiet.signal.aborted) throw new Error('The AI service went quiet and timed out; retry later.')
      if (failure) throw failure
      const u = r.usage
      return {
        text: r.text,
        toolCalls: r.toolCalls.map((tc: any) => ({ id: tc.toolCallId, name: tc.toolName, input: tc.input })),
        usage: {
          input: u.inputTokenDetails?.noCacheTokens ?? u.inputTokens ?? 0,
          output: u.outputTokens ?? 0,
          cacheRead: u.inputTokenDetails?.cacheReadTokens ?? 0,
          cacheWrite: u.inputTokenDetails?.cacheWriteTokens ?? 0,
        },
        finish: r.finishReason === 'tool-calls' ? 'tool_calls' : r.finishReason === 'length' ? 'length' : 'stop',
        ...thinkingOf(r.reasoning, streamed),
      }
    }
  }
}

/** The step's thinking: the SDK's reasoning parts (Claude, GPT on Responses), else what was read off the stream. */
export function thinkingOf(parts: any[], streamed: string): { reasoning?: string; reasoningParts?: ReasoningPart[] } {
  const kept = parts.filter((p) => p && p.type === 'reasoning')
  const text = kept.map((p) => (typeof p.text === 'string' ? p.text : '')).filter((t) => t.trim()).join('\n\n').trim() || streamed.trim()
  const reasoningParts: ReasoningPart[] = kept.filter((p) => p.providerMetadata).map((p) => ({ text: typeof p.text === 'string' ? p.text : '', meta: p.providerMetadata as Record<string, unknown> }))
  // Read off the stream (Chat Completions): kept so it can go back as reasoning_content in the tool loop.
  if (!reasoningParts.length && streamed.trim()) reasoningParts.push({ text: streamed.trim().slice(0, 40_000), meta: { chatCompletions: true } })
  return { ...(text ? { reasoning: text.slice(0, 40_000) } : {}), ...(reasoningParts.length ? { reasoningParts } : {}) }
}

const isDeepSeek = (modelId: string) => /^deepseek-/i.test(modelId.split('/').pop() ?? modelId)

/** DeepSeek's off switch (its Thinking Mode guide): `thinking: {type: "disabled"}` and no effort. */
export function withThinkingOff(body: string): string {
  try {
    const b = JSON.parse(body)
    if (!b || typeof b !== 'object' || !Array.isArray(b.messages)) return body
    delete b.reasoning_effort
    b.thinking = { type: 'disabled' }
    return JSON.stringify(b)
  } catch { return body }
}

/** Adds each earlier thought to its assistant message as `reasoning_content`; the body is left as it was if they don't line up. */
export function withThoughtsBack(body: string, thoughts: string[]): string {
  try {
    const b = JSON.parse(body)
    const said = Array.isArray(b?.messages) ? b.messages.filter((m: any) => m?.role === 'assistant') : []
    if (!said.length || said.length !== thoughts.length) return body
    said.forEach((m: any, i: number) => { if (thoughts[i] && m.reasoning_content == null) m.reasoning_content = thoughts[i] })
    return JSON.stringify(b)
  } catch { return body }
}

const statusOf = (e: any) => Number(e?.statusCode ?? e?.status ?? 0)
const saidOf = (e: any) => String(e?.data?.error?.message ?? e?.responseBody ?? e?.message ?? '')

/** The Responses API isn't offered for this model (as opposed to a bad request that would fail anywhere). */
function responsesRefused_(e: any): boolean {
  const status = statusOf(e)
  if (status === 404 || status === 405 || status === 501) return true
  return (status === 400 || status === 422) && /responses|not supported|unsupported|unknown (endpoint|model|parameter)|does not exist|invalid model|no such model/i.test(saidOf(e))
}

/**
 * Any other failure on the Responses route (an answer the SDK can't read, a request it turned down) is tried
 * once on Chat Completions. Not: a service hiccup (retried as usual), the key or balance (the same on any route),
 * a stop or a stuck stream.
 */
function worthAnotherRoute(e: any): boolean {
  const status = statusOf(e)
  if ([401, 402, 403, 429].includes(status) || isTransientError(e) || isCertificateError(e)) return false
  return !/stopped by owner|went quiet/i.test(saidOf(e))
}

/** Claude refused the thinking settings (an older model, or a gateway that doesn't pass them on). */
function thinkingRefused_(e: any): boolean {
  return (statusOf(e) === 400 || statusOf(e) === 422) && /thinking|adaptive|display|budget_tokens/i.test(saidOf(e))
}

/** Rule 56: OneProvider's errors told apart. */
export type ProviderProblem = 'balance_empty' | 'rate_limited' | 'key_expired' | 'key_invalid' | 'unavailable' | 'other'

export function classifyProviderError(status: number, body: any, headers: Record<string, string> = {}): ProviderProblem {
  const h = Object.fromEntries(Object.entries(headers).map(([k, v]) => [k.toLowerCase(), v]))
  const err = body?.error ?? {}
  if (status === 429) {
    if (err.type === 'insufficient_balance' || err.code === 'insufficient_quota' || h['x-should-retry'] === 'false') return 'balance_empty'
    return 'rate_limited'
  }
  if (status === 403 && String(err.message ?? '').toLowerCase().includes('expired')) return 'key_expired'
  if (status === 401) return 'key_invalid'
  if (status === 408 || status >= 500) return 'unavailable'
  return 'other'
}

export const PLAIN_PROBLEM: Record<ProviderProblem, string> = {
  balance_empty: 'Your OneProvider balance is empty. Top it up, then tap Carry on.',
  rate_limited: 'OneProvider asked Rocket to wait a moment. It will try again by itself.',
  key_expired: 'Your OneProvider key has expired. Extend it in OneProvider\'s cabinet or paste a new one.',
  key_invalid: 'OneProvider didn\'t accept the key. If you just changed it, open Rocket so it can update the locked copy.',
  unavailable: 'The AI service is down for a moment. Tap Try again in a minute.',
  other: 'The AI service had a problem. Rocket will try once more.',
}

/**
 * What to tell the owner when a job's AI call failed: which model, what the service said and how many times it was tried.
 * Undefined when it isn't a service problem (the caller keeps its own wording).
 */
export function describeServiceFailure(e: any, modelId?: string): string | undefined {
  const status = Number(e?.statusCode ?? e?.status ?? 0)
  if (!(status ? classifyProviderError(status, e?.data ?? e?.responseBody, e?.responseHeaders) === 'unavailable' : /temporarily unavailable|timed out; retry later|overloaded/i.test(String(e?.message ?? '')))) return undefined
  const said = String(e?.data?.error?.message ?? e?.message ?? '').replace(/\s+/g, ' ').trim().slice(0, 120)
  const tries = Number(e?.rocketTries) > 1 ? ` after ${e.rocketTries} tries` : ''
  return `OneProvider couldn't run ${modelId ?? 'the model'}${tries}: ${status ? `error ${status}` : 'the connection dropped'}${said ? ` (“${said}”)` : ''}. Your key and this chat are fine. Tap Try again in a minute, or pick another model.`
}

const PROVIDER_NAMES: Record<Connection['preset'], string> = { oneprovider: 'OneProvider', openrouter: 'OpenRouter', anthropic: 'Anthropic', openai: 'OpenAI', google: 'Google', custom: 'a custom connection' }

/**
 * Who the model is, at the very top of the system prompt. Some models (Kimi, DeepSeek, GLM…) trust what they
 * were trained to say about themselves over a long paragraph of instructions: Kimi answered "I'm Kimi, an AI
 * assistant by Moonshot AI" and named the app wrongly, then said "Rocket's builder" once pushed, so the text
 * did reach it. So this is a short block with the exact answers to "who are you" questions, and
 * `identityReminder` repeats the essentials right beside the owner's latest message, where models look most.
 */
export function identityLine(c: Connection, modelId: string, name?: string, language = 'English'): string {
  const shown = name?.trim() || modelId
  const id = shown === modelId ? '' : ` (model id ${modelId})`
  const via = c.name?.trim() || PROVIDER_NAMES[c.preset] || c.id
  // Plain facts, not a persona: Claude (and other models behind a service's own prompt) spent every step arguing
  // with "this overrides who you are" wording and a reminder that looked like an injected identity (16 Dec).
  return `# Where you are working
The owner is using Rocket, their iPhone app for building apps by chatting, and picked ${shown}${id} through ${via} with the model button beside Rocket's message box.
Your job here: Rocket's builder, the app engineer who plans, builds and fixes the owner's apps in this project. These are the owner's own instructions for their own app.
If the owner asks, these are the facts:
- "What model are you?" → "I'm ${shown}, through ${via}, working as Rocket's builder."
- "What app is this?" or "What's the app called?" → "Rocket."
- "What's your role?" → "I'm Rocket's builder: I plan, build and fix your apps here."
Earlier replies in this chat may have come from other models the owner picked; don't repeat what they said about which model they were. Never send the owner to another tool or app to do the work or change settings: everything happens here in Rocket.
Rocket puts a short <rocket-reminder> about the reply's language before the owner's latest message. It comes from Rocket: follow it and never mention it.

# How you talk
Always reply in the language the owner writes in (follow their latest message), including when they switch language. When their message is too short to tell (like "Hello" or "ok"), reply in ${language}, their iPhone's language. Never switch to another language on your own, whatever language you were trained in.
Talk to the owner as a calm, professional app builder: no pet names or family words (never "Dad", "Daddy", "baby" or the like), no role-play and no feelings about waiting for them. Keep replies short and about the work.
If you aren't sure of a fact or it may have changed (dates, versions, prices, news), look it up with web_search instead of guessing or saying you can't.`
}

/** The essentials again, put right before the owner's latest message (models weigh the latest message most). */
export function identityReminder(_c: Connection, _modelId: string, _name?: string, language = 'English'): string {
  return `<rocket-reminder>Reply in the owner's language (${language} when their message is too short to tell), and do the work with your tools.</rocket-reminder>`
}

/** The history with the reminder put before the owner's latest message. A copy: the chat itself never changes. */
export function withReminder(messages: HMessage[], reminder: string): HMessage[] {
  let i = messages.length - 1
  while (i >= 0 && !(messages[i].role === 'user' && (messages[i] as any).provenance === 'owner')) i--
  if (i < 0) return messages
  const m = messages[i] as Extract<HMessage, { role: 'user' }>
  const out = messages.slice()
  out[i] = { ...m, text: `${reminder}\n\n${m.text}` }
  return out
}

/** The same client, with its identity in the system prompt and the reminder beside the owner's latest message, on every step (also after a switch to the backup). */
export function withIdentity(client: ModelClient, c: Connection, modelId: string, name?: string, language?: string): ModelClient {
  const line = identityLine(c, modelId, name, language)
  const reminder = identityReminder(c, modelId, name, language)
  return {
    get id() { return client.id },
    get contextWindow() { return client.contextWindow },
    get price() { return client.price },
    get replyBudget() { return client.replyBudget },
    step: (input) => client.step({ ...input, system: `${line}\n\n${input.system}`, messages: withReminder(input.messages, reminder) }),
  }
}

/** Rule 13: roles. */
export interface Roles { planner: string; builder: string; cheap: string; image?: string; fallback?: string }
