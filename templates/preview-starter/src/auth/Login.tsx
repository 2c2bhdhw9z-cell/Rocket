import { useState } from 'react'
import { supabase } from '../supabase'

/** Starter login screen for generated apps with accounts (step 6): email magic link. */
export function Login() {
  const [email, setEmail] = useState('')
  const [sent, setSent] = useState(false)
  const [error, setError] = useState('')

  async function send() {
    setError('')
    if (!supabase) { setError('Logins are not set up for this app yet.'); return }
    const { error } = await supabase.auth.signInWithOtp({ email, options: { emailRedirectTo: window.location.href.split('#')[0] } })
    if (error) setError(error.message)
    else setSent(true)
  }

  if (sent) return <p className="p-6 text-lg">Check your email for a sign-in link.</p>
  return (
    <div className="mx-auto max-w-sm p-6 space-y-4">
      <h1 className="text-2xl font-bold">Sign in</h1>
      <input className="w-full rounded-xl border p-3 text-lg" type="email" placeholder="you@example.com" value={email} onChange={(e) => setEmail(e.target.value)} />
      <button className="w-full rounded-xl bg-black p-3 text-lg text-white disabled:opacity-40" disabled={!email.includes('@')} onClick={send}>Email me a link</button>
      {error && <p className="text-red-600">{error}</p>}
    </div>
  )
}
