import type { HMessage, ModelClient } from './harness.js'

/**
 * Replies in the owner's language. Some models (often community "uncensored" fine-tunes) answer in the
 * language they were trained on, usually Chinese, whatever they are told. When a finished reply comes back
 * in another script than the owner writes in, it is rewritten in the owner's language before anyone sees it.
 */

const NON_LATIN = /[\p{Script=Han}\p{Script=Hiragana}\p{Script=Katakana}\p{Script=Hangul}\p{Script=Cyrillic}\p{Script=Arabic}\p{Script=Hebrew}\p{Script=Thai}\p{Script=Devanagari}\p{Script=Greek}]/gu
const LATIN = /\p{Script=Latin}/gu
/** Languages that aren't written in the Latin alphabet (their owners expect non-Latin replies). */
const NON_LATIN_LANGUAGES = /^(chinese|mandarin|cantonese|japanese|korean|russian|ukrainian|bulgarian|serbian|belarusian|macedonian|kazakh|arabic|persian|farsi|urdu|hebrew|yiddish|thai|hindi|marathi|nepali|greek)\b/i
/** The owner asked for another language on purpose (a translation, a Japanese app…). */
const ASKED_FOR_LANGUAGE = /translat|chinese|mandarin|cantonese|japanese|korean|russian|arabic|hebrew|hindi|thai|greek|kanji|hanzi|hangul|cyrillic|in (another|a different) language/i

/** Only the words: code, inline code and links don't count. */
function prose(text: string): string {
  return text.replace(/```[\s\S]*?```/g, ' ').replace(/`[^`]*`/g, ' ').replace(/https?:\/\/\S+/g, ' ')
}

function letters(text: string): { latin: number; other: number } {
  const p = prose(text)
  return { latin: (p.match(LATIN) ?? []).length, other: (p.match(NON_LATIN) ?? []).length }
}

export function scriptOf(text: string): 'latin' | 'other' | 'none' {
  const { latin, other } = letters(text)
  if (other + latin < 4) return 'none'
  return other / (other + latin) > 0.3 ? 'other' : 'latin'
}

/** True when the reply is in another script than the owner uses, for example Chinese to an English owner. */
export function wrongLanguage(reply: string, ownerText: string | undefined, language = 'English'): boolean {
  if (scriptOf(reply) !== 'other') return false
  if (ownerText && ASKED_FOR_LANGUAGE.test(ownerText)) return false
  const o = letters(ownerText ?? '')
  // The owner writes in a non-Latin script themselves (even one word): their reply may be too.
  if (o.other > 0 && o.other >= o.latin * 0.3) return false
  if (o.latin >= 4) return true
  // Too short to tell ("ok"): go by the iPhone's language.
  return !NON_LATIN_LANGUAGES.test(language.trim())
}

/** "English" unless the phone sent a plain language name. */
export function cleanLanguage(v: unknown): string {
  const s = typeof v === 'string' ? v.trim() : ''
  return /^[\p{L}][\p{L} ()'-]{1,40}$/u.test(s) ? s : 'English'
}

export const rewritePrompt = (language: string) =>
  `Rewrite the reply you are given in ${language}. Keep its meaning and keep any code, file names, numbers and links exactly as they are. ` +
  'Write it as a calm, professional app builder talking to the owner: leave out pet names, family words (such as "Dad") and role-play. ' +
  'Answer with the rewritten reply only.'

function lastOwnerText(messages: HMessage[]): string | undefined {
  for (let i = messages.length - 1; i >= 0; i--) {
    const m = messages[i]
    if (m.role === 'user' && m.provenance === 'owner') return m.text
  }
  return undefined
}

/**
 * The same client, but a finished reply (no tool calls) in the wrong language is rewritten by `rewriter`
 * (the cheap model). If the rewrite fails or is still in the wrong script, the original reply is kept.
 */
export function withOwnerLanguage(client: ModelClient, rewriter: ModelClient, language = 'English'): ModelClient {
  return {
    get id() { return client.id },
    get contextWindow() { return client.contextWindow },
    get price() { return client.price },
    get replyBudget() { return client.replyBudget },
    async step(input) {
      const r = await client.step(input)
      if (r.toolCalls.length || !r.text || !wrongLanguage(r.text, lastOwnerText(input.messages), language)) return r
      try {
        const fixed = await rewriter.step({
          system: rewritePrompt(language),
          messages: [{ role: 'user', provenance: 'external', text: r.text }],
          tools: [], maxTokens: 4000, signal: input.signal,
        })
        const text = fixed.text.trim()
        if (!text || scriptOf(text) === 'other') return r
        // The rewrite's tokens are counted with this step's, so the cost shown stays on the safe side.
        return {
          ...r,
          text,
          usage: {
            input: r.usage.input + fixed.usage.input,
            output: r.usage.output + fixed.usage.output,
            cacheRead: (r.usage.cacheRead ?? 0) + (fixed.usage.cacheRead ?? 0),
            cacheWrite: (r.usage.cacheWrite ?? 0) + (fixed.usage.cacheWrite ?? 0),
          },
        }
      } catch {
        return r
      }
    },
  }
}
