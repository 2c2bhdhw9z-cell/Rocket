import { asData, type ModelClient } from '../ai/harness.js'
import { type Budget, cost, reservation } from '../ai/spending.js'
import { estimateTokens } from '../ai/compaction.js'
import { scrub } from '../security/scrub.js'

/**
 * Names for what the owner makes: apps, chats, saved versions and pasted notes. The AI writes them from what was
 * asked. A name is never the opening words of a request, and never a catchy one that hides what the thing is
 * (the owner's rules, 25 Dec: "Sunset Ride" still doesn't say it's a pelican on a bike, and a chat that began "Get up
 * to date with the whole repo" is "Get up to speed on Continuum": what was asked, with the real thing named).
 */

const PLAIN = `A good name says what the thing actually is. The owner sees it in a list weeks later and must know from the name alone which one it is.
- Be literal. Name the real subject, and what it does when that matters: "Pelican Riding a Bike", "Grocery List", "Soccer Score Tracker", "Tip Calculator".
- Never catchy, poetic, vague or brand-like: not "Sunset Ride" for a pelican on a bike, not "ScoreUp", not "FreshCart".
- Don't just repeat the first words of the message, and leave out how it is made (single file, self-contained, HTML, simple, prototype).
- 2 to 5 words, 40 characters at most, in the language the owner writes in. No quotes, emoji, full stop, or words like "App" and "Project" that add nothing.`

export const NAME_SYSTEM = `You write names for the apps and chats in a tool that builds apps. You get the start of a chat between the owner and the builder. Only name it: don't answer it and don't do what it asks.

${PLAIN}

Answer with exactly these three lines and nothing else:
IDEA: yes if the owner has said what app to make or bring in, otherwise no
APP: the name of the app, Like This. When IDEA is no, name what the owner is asking about instead
CHAT: what the owner wants done or answered in this chat, summed up in 3 to 7 plain words, Like this. Start with the verb of what they want, and name the specific app, repository, feature or thing instead of "the app", "the repo", "it" or "this". In an app called Continuum, "get up to date with the whole repo." is "Get up to speed on Continuum"; "the save button does nothing when i tap it??" is "Fix the save button in Continuum"`

export const VERSION_SYSTEM = `You write one line for an app's history. You get what the owner asked for and what the builder says it did. Say what changed in the app, literally and in plain words, so the owner can find this version again: "Added a dark mode switch", "Fixed the timer stopping early", "Made the pelican's bike red".
Start with a verb in the past tense. 3 to 9 words, 60 characters at most, in the language the owner writes in. Don't copy the owner's first words, and no file names, quotes, emoji or full stop. Answer with that line only.`

export const NOTE_NAME_LINE = `\nThe item has no name yet. Put this on a line of its own before the summary: NAME: 2 to 6 plain words, Like This, that say literally what the item is. It must not be the item's first words.`

export interface NameMessage { role: 'user' | 'assistant'; text: string }
export interface Names { app: string | null; chat: string | null; idea: boolean }

/** A name as the AI wrote it, made safe to show: one line, no quotes or markdown. Null when it isn't a name at all. */
export function cleanName(raw: string | undefined, max = 48): string | null {
  let s = scrub(String(raw ?? '')).split('\n')[0].replace(/[\u0000-\u001f\u007f]/g, ' ')
  s = s.replace(/[*_`#]+/g, '').replace(/\s+/g, ' ').trim()
  for (let was = ''; was !== s;) { was = s; s = s.replace(/^["'“”‘«<([]+(?=.)/, '').replace(/["”»>\])]+$/, '').replace(/[.,:;!]+$/, '').trim() }
  if (!/[\p{L}\p{N}]/u.test(s) || /^(none|null|n\/a|unknown|untitled|unnamed|name|yes|no)$/i.test(s)) return null
  // A sentence instead of a name: the AI answered the message, or explained itself.
  if ([...s].length > max * 1.6 || s.split(' ').length > 12) return null
  return clip(s, max)
}

/** At most `max` characters, cut between words. */
export function clip(s: string, max: number): string {
  const c = [...s]
  if (c.length <= max) return s
  const cut = c.slice(0, max + 1).join('')
  const at = cut.lastIndexOf(' ')
  return (at > max * 0.5 ? cut.slice(0, at) : c.slice(0, max).join('')).replace(/[\s,;:–—-]+$/, '')
}

export function parseNames(text: string): Names {
  const line = (k: string) => new RegExp(`^[\\s*_>-]*${k}[\\s*_]*:[\\s*_]*(.+)$`, 'im').exec(text)?.[1]
  return { app: cleanName(line('APP')), chat: cleanName(line('CHAT')), idea: /^\W*yes/i.test(line('IDEA') ?? '') }
}

/** The first sentence of the builder's reply, for a version the AI couldn't name. */
export function firstSentence(text: string, max = 72): string | null {
  for (const raw of text.replace(/```[\s\S]*?```/g, '\n').split('\n')) {
    const line = raw.replace(/^[\s>#*•-]+|^\s*\d+[.)]\s+/g, '').replace(/[*_`]+/g, '').trim()
    for (const s of line.split(/(?<=[.!?])\s+/)) {
      const one = s.replace(/[.!?:\s]+$/, '')
      // "Done!", "All set", "Here you go" say nothing about the change.
      if (one.split(/\s+/).length >= 3 && !/^(here (you|it)|all (set|done)|it'?s (done|ready)|that'?s (done|it))\b/i.test(one)) return clip(scrub(one), max)
    }
  }
  return null
}

/** One short question to the AI, inside the spending limit. Undefined when it can't be asked or didn't answer. */
export async function ask(model: ModelClient, budget: Budget, system: string, text: string, signal?: AbortSignal): Promise<{ text: string; usd: number; usage: unknown } | undefined> {
  const maxTokens = 2000
  const res = reservation(estimateTokens(system) + estimateTokens(text) + 50, maxTokens, model.price)
  if (!budget.reserve(res)) return undefined
  try {
    const r = await model.step({ system, messages: [{ role: 'user', provenance: 'external', text }], tools: [], maxTokens, signal })
    const usd = cost(r.usage, model.price)
    budget.settle(res, usd)
    return { text: r.text, usd, usage: r.usage }
  } catch {
    budget.settle(res, 0)
    return undefined
  }
}

/** The start of the chat as the AI sees it for naming: enough to know what it's about, never the whole thing. */
export function namingText(messages: NameMessage[], taken: string[] = [], app?: string): string {
  const said = messages.slice(0, 12).map((m) => `${m.role === 'user' ? 'Owner' : 'Builder'}: ${m.text.trim().slice(0, m.role === 'user' ? 3000 : 600)}`).join('\n\n')
  const used = taken.map((n) => cleanName(n)).filter((n): n is string => !!n).slice(0, 60)
  // The app already has its name: the chat's name can say it.
  const inApp = cleanName(app)
  return (inApp ? `${asData('app-this-chat-is-in', inApp)}\n\n` : '') + asData('chat-to-name', said) + (used.length ? `\n\n${asData('names-already-used', used.join('\n'))}\nIf one of those would fit, say what makes this one different.` : '')
}

export const versionText = (asked: string, did: string) =>
  asData('version-to-name', `Owner asked: ${asked.trim().slice(0, 2000)}\n\nBuilder says: ${did.trim().slice(0, 2000)}`)

/** Splits "NAME: …" off a Canvas summary. */
export function splitNote(text: string): { name: string | null; summary: string } {
  const m = /^[\s*_>-]*NAME[\s*_]*:[\s*_]*(.+)$/im.exec(text)
  return { name: cleanName(m?.[1]), summary: (m ? text.replace(m[0], '') : text).trim() }
}

/** How a checkpoint reads in History: Rocket's own notes to itself ("rocket: start what-s-your") in plain words. */
export function versionLabel(subject: string): string {
  const own = /^rocket: (.+)$/.exec(subject)?.[1]
  if (!own) return subject
  if (/^start\b/.test(own)) return 'Started the app'
  return own.replace(/^save\b/, 'saved').replace(/^\p{Ll}/u, (c) => c.toUpperCase())
}
