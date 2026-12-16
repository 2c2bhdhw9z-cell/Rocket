import { describe, it, expect } from 'vitest'
import { aiSdkClient, effortFor, ONEPROVIDER_ANTHROPIC, ONEPROVIDER_OPENAI } from '../src/ai/providers.js'

/** Captures the JSON body the SDK would send to OneProvider and answers like it. */
function capture(protocol: 'openai' | 'anthropic') {
  const bodies: any[] = []
  const urls: string[] = []
  const fetch = (async (url: any, init: any) => {
    const body = JSON.parse(String(init.body))
    bodies.push(body)
    urls.push(String(url))
    // GPT goes through /v1/responses, which streams named events.
    const events = /\/responses$/.test(String(url))
      ? [
          { type: 'response.created', response: { id: 'r', created_at: 0, model: 'm' } },
          { type: 'response.output_item.added', output_index: 0, item: { type: 'message', id: 'msg_1' } },
          { type: 'response.output_text.delta', item_id: 'msg_1', output_index: 0, delta: 'ok' },
          { type: 'response.output_item.done', output_index: 0, item: { type: 'message', id: 'msg_1' } },
          { type: 'response.completed', response: { usage: { input_tokens: 1, output_tokens: 1 } } },
        ].map((e) => `event: ${e.type}\ndata: ${JSON.stringify(e)}\n\n`).join('')
      : protocol === 'openai'
      ? [
          { id: 'x', object: 'chat.completion.chunk', created: 0, model: 'm', choices: [{ index: 0, delta: { role: 'assistant', content: 'ok' }, finish_reason: null }] },
          { id: 'x', object: 'chat.completion.chunk', created: 0, model: 'm', choices: [{ index: 0, delta: {}, finish_reason: 'stop' }], usage: { prompt_tokens: 1, completion_tokens: 1, total_tokens: 2 } },
        ].map((e) => `data: ${JSON.stringify(e)}\n\n`).join('') + 'data: [DONE]\n\n'
      : [
          ['message_start', { type: 'message_start', message: { id: 'x', type: 'message', role: 'assistant', model: 'm', content: [], stop_reason: null, usage: { input_tokens: 1, output_tokens: 0 } } }],
          ['content_block_start', { type: 'content_block_start', index: 0, content_block: { type: 'text', text: '' } }],
          ['content_block_delta', { type: 'content_block_delta', index: 0, delta: { type: 'text_delta', text: 'ok' } }],
          ['content_block_stop', { type: 'content_block_stop', index: 0 }],
          ['message_delta', { type: 'message_delta', delta: { stop_reason: 'end_turn' }, usage: { output_tokens: 1 } }],
          ['message_stop', { type: 'message_stop' }],
        ].map(([n, e]) => `event: ${n}\ndata: ${JSON.stringify(e)}\n\n`).join('')
    return new Response(events, { status: 200, headers: { 'content-type': 'text/event-stream' } })
  }) as typeof globalThis.fetch
  return { bodies, urls, fetch }
}

const price = { input: 1, output: 1 }
const ask = { system: 's', messages: [{ role: 'user' as const, text: 'hi' }], tools: [], maxTokens: 100 }

describe('thinking effort', () => {
  it('sends GPT its effort on /v1/responses and asks for a summary of its thinking', async () => {
    const c = capture('openai')
    await aiSdkClient(ONEPROVIDER_OPENAI, 'gpt-5.6-terra', price, undefined, 'high', c.fetch).step(ask as any)
    expect(c.urls[0]).toMatch(/\/v1\/responses$/)
    expect(c.bodies[0].model).toBe('gpt-5.6-terra')
    expect(c.bodies[0].reasoning).toEqual({ effort: 'high', summary: 'auto' })
    expect(c.bodies[0].store).toBe(false)
  })

  it('sends Max as xhigh', async () => {
    const c = capture('openai')
    await aiSdkClient(ONEPROVIDER_OPENAI, 'gpt-6-sol', price, undefined, 'xhigh', c.fetch).step(ask as any)
    expect(c.bodies[0].reasoning.effort).toBe('xhigh')
  })

  it('sends nothing extra when no effort is chosen', async () => {
    const c = capture('openai')
    await aiSdkClient(ONEPROVIDER_OPENAI, 'gpt-5.6-terra', price, undefined, undefined, c.fetch).step(ask as any)
    expect(c.bodies[0].reasoning.effort).toBeUndefined()
    expect(c.bodies[0].reasoning_effort).toBeUndefined()
  })

  it('sends Claude its effort as output_config.effort on /v1/messages', async () => {
    const c = capture('anthropic')
    await aiSdkClient(ONEPROVIDER_ANTHROPIC, 'claude-sonnet-5', price, undefined, 'max', c.fetch).step(ask as any)
    expect(c.bodies[0].model).toBe('claude-sonnet-5')
    expect(c.bodies[0].output_config).toEqual({ effort: 'max' })
    expect(c.bodies[0].reasoning_effort).toBeUndefined()
  })

  it('sends Claude low too, and nothing when no level is chosen', async () => {
    const c = capture('anthropic')
    await aiSdkClient(ONEPROVIDER_ANTHROPIC, 'claude-opus-4-6', price, undefined, 'low', c.fetch).step(ask as any)
    expect(c.bodies[0].output_config).toEqual({ effort: 'low' })
    const d = capture('anthropic')
    await aiSdkClient(ONEPROVIDER_ANTHROPIC, 'claude-opus-4-6', price, undefined, undefined, d.fetch).step(ask as any)
    expect(d.bodies[0].output_config).toBeUndefined()
  })

  it('passes max on to OpenAI-style models too (GPT-6, DeepSeek V4 take it)', () => {
    expect(effortFor(ONEPROVIDER_OPENAI, 'max')).toBe('max')
    expect(effortFor(ONEPROVIDER_ANTHROPIC, 'max')).toBe('max')
  })

  it('gives higher levels more room for the reply, since thinking counts against it', () => {
    expect(aiSdkClient(ONEPROVIDER_ANTHROPIC, 'claude-sonnet-5', price, undefined, 'max').replyBudget).toBe(32_000)
    expect(aiSdkClient(ONEPROVIDER_OPENAI, 'gpt-6-sol', price, undefined, 'high').replyBudget).toBe(16_000)
    expect(aiSdkClient(ONEPROVIDER_OPENAI, 'gpt-6-sol', price, undefined, 'low').replyBudget).toBeUndefined()
  })

  it('streams, so a long think is not cut off, and gets the reply', async () => {
    const c = capture('anthropic')
    const r = await aiSdkClient(ONEPROVIDER_ANTHROPIC, 'claude-sonnet-5', price, undefined, 'high', c.fetch).step(ask as any)
    expect(c.bodies[0].stream).toBe(true)
    expect(r.text).toBe('ok')
    const o = capture('openai')
    const r2 = await aiSdkClient(ONEPROVIDER_OPENAI, 'gpt-6-sol', price, undefined, 'high', o.fetch).step(ask as any)
    expect(o.bodies[0].stream).toBe(true)
    expect(r2.text).toBe('ok')
  })

  it('keeps the HTTP status of a refusal (so an empty balance is told apart)', async () => {
    const fetch = (async () => new Response(JSON.stringify({ type: 'error', error: { type: 'insufficient_balance', code: 'insufficient_quota', message: 'Insufficient balance' } }),
      { status: 429, headers: { 'content-type': 'application/json', 'x-should-retry': 'false' } })) as typeof globalThis.fetch
    const e: any = await aiSdkClient(ONEPROVIDER_ANTHROPIC, 'claude-sonnet-5', price, undefined, undefined, fetch).step(ask as any).catch((x) => x)
    expect(e?.statusCode).toBe(429)
  })

  it('drops anything that is not a known level', () => {
    expect(effortFor(ONEPROVIDER_OPENAI, 'ultra')).toBeUndefined()
    expect(effortFor(ONEPROVIDER_OPENAI, 'low')).toBe('low')
  })
})
