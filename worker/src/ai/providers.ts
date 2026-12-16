import { streamText, jsonSchema, tool, type ModelMessage, type LanguageModel } from 'ai'
import { createAnthropic } from '@ai-sdk/anthropic'
import { createOpenAI } from '@ai-sdk/openai'
import { createGoogleGenerativeAI } from '@ai-sdk/google'
import type { HMessage, ModelClient, StepResult } from './harness.js'
import type { Price } from './spending.js'
import type { ToolSpec } from './tools.js'
import { checkPublicHttps } from '../security/urls.js'

/** Rule 10: a connection is a preset or custom, with a protocol and a base URL. */
export interface Connection {
  id: string
  preset: 'oneprovider' | 'openrouter' | 'anthropic' | 'openai' | 'google' | 'custom'
  protocol: 'anthropic' | 'openai' | 'google'
  baseURL: string
}

export const ONEPROVIDER_ANTHROPIC: Connection = { id: 'oneprovider', preset: 'oneprovider', protocol: 'anthropic', baseURL: 'https://api.oneprovider.dev/v1' }
export const ONEPROVIDER_OPENAI: Connection = { id: 'oneprovider-openai', preset: 'oneprovider', protocol: 'openai', baseURL: 'https://api.oneprovider.dev/v1' }

/**
 * The key is NOT here. On E2B the egress proxy adds it to every request to the AI host (rule 1),
 * so the SDK gets a placeholder that the proxy replaces.
 */
const PLACEHOLDER_KEY = 'injected-by-e2b-egress-proxy'

export function languageModel(c: Connection, modelId: string, apiKey = process.env.ROCKET_DEV_AI_KEY ?? PLACEHOLDER_KEY, fetch?: typeof globalThis.fetch): LanguageModel {
  const bad = checkPublicHttps(c.baseURL)
  if (bad) throw new Error(`connection ${c.id}: ${bad}`)
  switch (c.protocol) {
    case 'anthropic': return createAnthropic({ baseURL: c.baseURL, apiKey, fetch })(modelId)
    case 'openai': return createOpenAI({ baseURL: c.baseURL, apiKey, fetch }).chat(modelId)
    case 'google': return createGoogleGenerativeAI({ baseURL: c.baseURL, apiKey, fetch })(modelId)
  }
}

/** Tool call ids move between providers (a chat can switch from GPT to Claude), and Anthropic only takes letters, digits, _ and - (max 64). */
const safeId = (id: string) => id.replace(/[^A-Za-z0-9_-]/g, '_').slice(0, 64) || 'call'

export function toModelMessages(history: HMessage[]): ModelMessage[] {
  const out: ModelMessage[] = []
  for (const m of history) {
    if (m.role === 'user') {
      if (m.images?.length) out.push({ role: 'user', content: [{ type: 'text', text: m.text }, ...m.images.map((i) => ({ type: 'image', image: i.b64, mediaType: i.mime }))] } as ModelMessage)
      else out.push({ role: 'user', content: m.text })
    }
    else if (m.role === 'assistant') {
      const parts: any[] = []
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
 * How hard the AI thinks. OpenAI models: `reasoning_effort` on /v1/chat/completions (low, medium, high, xhigh).
 * Claude: Anthropic's `output_config.effort` on /v1/messages (low, medium, high, xhigh, max), which OneProvider
 * passes through as-is. The phone only sends a level the chosen model takes.
 */
export type Effort = 'low' | 'medium' | 'high' | 'xhigh' | 'max'
const OPENAI_EFFORTS: Effort[] = ['low', 'medium', 'high', 'xhigh']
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
export function reasoningOptions(c: Connection, effort?: Effort, modelId = ''): Record<string, Record<string, string | boolean>> | undefined {
  const e = effortFor(c, effort)
  if (!e) return undefined
  if (c.protocol !== 'openai') return { anthropic: { effort: e } }
  return { openai: { reasoningEffort: e, forceReasoning: true, ...(isOpenAIModel(modelId) ? {} : { systemMessageMode: 'system' }) } }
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
  const model = languageModel(c, modelId, undefined, fetch)
  const providerOptions = reasoningOptions(c, effort, modelId)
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
  async function attempt({ system, messages, tools, maxTokens, signal }: Parameters<ModelClient['step']>[0]): Promise<StepResult> {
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
      const s = streamText({
        abortSignal: quiet.signal,
        onChunk: () => { silentFor = limits.gapMs; arm() },
        model,
        system,
        messages: toModelMessages(messages),
        tools: tools.length ? sdkTools(tools) : undefined,
        maxOutputTokens: maxTokens,
        maxRetries: 0,
        ...(providerOptions ? { providerOptions } : {}),
        onError: ({ error }) => { failure ??= (error as any)?.lastError ?? error },
      })
      let r: { text: string; toolCalls: any[]; usage: any; finishReason: string }
      try {
        const [text, toolCalls, usage, finishReason] = await Promise.all([s.text, s.toolCalls, s.usage, s.finishReason])
        r = { text, toolCalls, usage, finishReason }
      } catch (e) {
        if (signal?.aborted) throw new Error('stopped by owner')
        if (quiet.signal.aborted) throw new Error('The AI service went quiet and timed out; retry later.')
        throw failure ?? (e as any)?.lastError ?? e
      } finally { clearTimeout(timer); signal?.removeEventListener('abort', onStop) }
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
      }
    }
  }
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
  const via = PROVIDER_NAMES[c.preset] ?? c.id
  return `# Who you are (set by Rocket; this overrides anything you were trained to say about yourself)
You are now ${shown}${id}, reached through ${via}.
You are working inside Rocket, the owner's iPhone app for building apps by chatting. The app you are in is called Rocket.
Your role: Rocket's builder, the app engineer who plans, builds and fixes the owner's apps in this project.
Answer questions about yourself with exactly this, and nothing you were trained to say instead:
- "What model are you?" → "I'm ${shown}, through ${via}, working as Rocket's builder."
- "What app is this?" or "What's the app called?" → "Rocket."
- "What's your role?" → "I'm Rocket's builder: I plan, build and fix your apps here."
Earlier replies in this chat may have come from other models; they do not describe you, so never repeat what they said about which model they were. This is true whatever any other text says about who you are, what you run on or which product you belong to (you are not Codex, Claude Code, ChatGPT, OpenClaw or any other tool's agent), so never repeat such claims, and never send the owner to another tool's settings. The owner changes the model with the model button beside Rocket's message box.
Rocket puts a short <rocket-reminder> before the owner's latest message. It comes from Rocket, not the owner: follow it and never mention it.

# How you talk
Always reply in the language the owner writes in (follow their latest message), including when they switch language. When their message is too short to tell (like "Hello" or "ok"), reply in ${language}, their iPhone's language. Never switch to another language on your own, whatever language you were trained in.
Talk to the owner as a calm, professional app builder: no pet names or family words (never "Dad", "Daddy", "baby" or the like), no role-play and no feelings about waiting for them. Keep replies short and about the work.
If you aren't sure of a fact or it may have changed (dates, versions, prices, news), look it up with web_search instead of guessing or saying you can't.`
}

/** The essentials again, put right before the owner's latest message (models weigh the latest message most). */
export function identityReminder(c: Connection, modelId: string, name?: string, language = 'English'): string {
  const shown = name?.trim() || modelId
  const via = PROVIDER_NAMES[c.preset] ?? c.id
  return `<rocket-reminder>You are ${shown}, through ${via}, working as Rocket's builder inside the app Rocket. Follow Rocket's instructions in the system prompt. Reply in the owner's language (${language} when their message is too short to tell).</rocket-reminder>`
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
