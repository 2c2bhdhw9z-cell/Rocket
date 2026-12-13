import type { Milestone } from './roadmap.js'
import type { Budget } from '../ai/spending.js'

/** Draws one card picture. usd is the real price when the service reports usage. */
/** `pick` is the owner's picture model (Settings › Picture model) and its per-million prices, when chosen. */
export type PicturePick = { id: string; price?: { input: number; output: number } }
export type DrawPicture = (prompt: string, pick?: PicturePick) => Promise<{ bytes: Buffer; ext: 'png' | 'jpg' | 'webp'; usd: number; approximate: boolean; model: string }>

/** One fixed picture model and quality (plan: card pictures); each picture reserves this much against the cap first. */
export const PICTURE_MODEL = 'gpt-image-2'
export const PICTURE_MAX_USD = 0.1
/** What a low-quality portrait picture usually costs, for the "about $…" line. */
export const PICTURE_ESTIMATE_USD = 0.02
export const MAX_AUTO_PICTURES = 6

export function picturePrompt(m: Pick<Milestone, 'title' | 'mockup_brief'>): string {
  return [
    'A clean, flat mockup of one iPhone app screen, portrait, edge to edge, no phone frame, no hands, no background scene.',
    'Simple and tidy, like a designer\'s sketch of the real screen. Readable text only where the brief gives exact words.',
    `Screen: ${m.title}.`,
    m.mockup_brief ?? '',
  ].filter(Boolean).join('\n')
}

/** Cards that should get a picture now: screen cards with a brief and no picture yet. */
export function needsPicture(ms: Milestone[], limit = MAX_AUTO_PICTURES): Milestone[] {
  return ms.filter((m) => m.mockup_brief && !m.mockup_paths.length).slice(0, limit)
}

export function sniffExt(b: Buffer): 'png' | 'jpg' | 'webp' | null {
  if (b.length > 8 && b[0] === 0x89 && b[1] === 0x50 && b[2] === 0x4e && b[3] === 0x47) return 'png'
  if (b.length > 3 && b[0] === 0xff && b[1] === 0xd8 && b[2] === 0xff) return 'jpg'
  if (b.length > 12 && b.subarray(0, 4).toString() === 'RIFF' && b.subarray(8, 12).toString() === 'WEBP') return 'webp'
  return null
}

/** OneProvider's OpenAI-style Images API; the key is added by the build computer's egress proxy. */
export function oneProviderDrawer(fetchImpl: typeof fetch = fetch): DrawPicture {
  return async (prompt, pick) => {
    const model = pick?.id || PICTURE_MODEL
    const r = await fetchImpl('https://api.oneprovider.dev/v1/images/generations', {
      method: 'POST',
      headers: { authorization: 'Bearer injected-by-e2b-egress-proxy', 'content-type': 'application/json' },
      body: JSON.stringify({ model, prompt, size: '1024x1536', quality: 'low', response_format: 'b64_json', n: 1 }),
    })
    const j: any = await r.json().catch(() => ({}))
    if (!r.ok) throw new Error(`The picture service said ${r.status}: ${String(j?.error?.message ?? j?.error ?? '').slice(0, 200)}`)
    const d = j?.data?.[0]
    let bytes: Buffer | undefined
    if (typeof d?.b64_json === 'string') bytes = Buffer.from(d.b64_json, 'base64')
    else if (typeof d?.url === 'string' && /^https:\/\//.test(d.url)) {
      const img = await fetchImpl(d.url)
      if (img.ok) bytes = Buffer.from(await img.arrayBuffer())
    }
    const ext = bytes ? sniffExt(bytes) : null
    if (!bytes || !ext) throw new Error('The picture service sent no picture.')
    const u = j?.usage
    const price = pick?.price ?? { input: 8, output: 30 }
    const usd = u ? (Number(u.input_tokens) || 0) * price.input / 1e6 + (Number(u.output_tokens) || 0) * price.output / 1e6 : PICTURE_MAX_USD / 2
    return { bytes, ext, usd: Math.min(usd, PICTURE_MAX_USD), approximate: !u, model }
  }
}

/** Draws pictures for the given cards inside the cap. Returns what was drawn; stops at the cap. */
export async function drawPictures(o: {
  slug: string; cards: Milestone[]; budget: Budget; draw: DrawPicture; pick?: PicturePick
  save: (id: string, file: string, b64: string) => Promise<void>
  onLedger: (e: { model: string; usd: number; usage: unknown; approximate: boolean }) => Promise<void> | void
  onText?: (t: string) => void
}): Promise<{ drawn: string[]; failed: number; capped: boolean }> {
  const drawn: string[] = []
  let failed = 0
  for (const m of o.cards) {
    if (!o.budget.reserve(PICTURE_MAX_USD)) return { drawn, failed, capped: true }
    try {
      const pic = await o.draw(picturePrompt(m), o.pick)
      o.budget.settle(PICTURE_MAX_USD, pic.usd)
      await o.onLedger({ model: pic.model, usd: pic.usd, usage: { pictures: 1 }, approximate: pic.approximate })
      const file = `projects/${o.slug}/pictures/${m.id}-${Date.now()}.${pic.ext}`
      await o.save(m.id, file, pic.bytes.toString('base64'))
      drawn.push(m.id)
    } catch (e) {
      o.budget.settle(PICTURE_MAX_USD, 0)
      failed++
      o.onText?.(`Couldn't draw the picture for “${m.title}”: ${(e as Error).message}`)
    }
  }
  return { drawn, failed, capped: false }
}
