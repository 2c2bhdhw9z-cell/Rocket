import { describe, it, expect } from 'vitest'
import { searchMessages, SEARCH_MESSAGES_TOOL } from '../src/features/oldMessages.js'

describe('search_old_messages', () => {
  it('finds wording in saved messages, including ones already summed up', () => {
    const rows = [
      { role: 'owner', text: 'Use lime green for the primary button.', created_at: '2026-01-01T00:00:00Z' },
      { role: 'assistant', text: 'Done. The button is lime.', created_at: '2026-01-01T00:01:00Z' },
      { role: 'summary', text: 'Earlier: they asked for a club scores app.', created_at: '2026-01-02T00:00:00Z' },
      { role: 'owner', text: 'Something else entirely.', created_at: '2026-01-03T00:00:00Z' },
    ]
    const hit = searchMessages(rows, 'lime green')
    expect(hit).toContain('lime green for the primary button')
    expect(hit).toContain('<data source="old-messages">')
    expect(searchMessages(rows, 'club scores')).toContain('club scores app')
    expect(JSON.parse(searchMessages(rows, 'no-such-phrase').replace(/<\/?data[^>]*>/g, '').trim()).count).toBe(0)
    expect(SEARCH_MESSAGES_TOOL.name).toBe('search_old_messages')
    expect(SEARCH_MESSAGES_TOOL.write).toBe(false)
  })
})
