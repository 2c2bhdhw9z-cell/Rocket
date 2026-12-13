import { createClient } from '@supabase/supabase-js'

// Filled in by Rocket when the app first needs logins (rule 20): only the rocket-apps URL,
// the publishable key and this app's schema. Unused until then.
export const SUPABASE_URL = import.meta.env.VITE_SUPABASE_URL ?? ''
export const SUPABASE_KEY = import.meta.env.VITE_SUPABASE_PUBLISHABLE_KEY ?? ''
export const SUPABASE_SCHEMA = import.meta.env.VITE_SUPABASE_SCHEMA ?? 'public'

export const supabase = SUPABASE_URL && SUPABASE_KEY
  ? createClient(SUPABASE_URL, SUPABASE_KEY, { db: { schema: SUPABASE_SCHEMA } })
  : null
