import { randomUUID } from 'node:crypto'
import type { DataRepo } from './store/dataRepo.js'

/**
 * Rules 4 and 41: every job is a file in rocket-data with an owner sandbox and an epoch.
 * Steps are saved before the next one starts, so a restarted computer resumes from the last saved step.
 */
export type JobStatus = 'queued' | 'running' | 'waiting_approval' | 'paused' | 'done' | 'failed' | 'stopped'

export interface JobStep { n: number; name: string; status: 'done' | 'failed'; at: string; commitSha?: string; costUsd?: number }

export interface Job {
  id: string
  projectSlug: string
  threadId: string
  kind: 'quick_build' | 'plan' | 'build_all' | 'run_next_step' | 'compaction'
  status: JobStatus
  ownerSandboxId: string
  epoch: number
  steps: JobStep[]
  pausedReason?: string
  createdAt: string
  updatedAt: string
}

export class EpochChanged extends Error {
  constructor() { super('another build computer took over this job') }
}

export class Jobs {
  private leaseUntil = 0

  constructor(private readonly data: DataRepo, private readonly sandboxId: string, private readonly now: () => number = Date.now) {}

  file(id: string) { return `jobs/${id}.json` }

  async create(input: Pick<Job, 'projectSlug' | 'threadId' | 'kind'>): Promise<Job> {
    const t = new Date(this.now()).toISOString()
    const job: Job = { id: randomUUID(), ...input, status: 'queued', ownerSandboxId: this.sandboxId, epoch: 1, steps: [], createdAt: t, updatedAt: t }
    await this.data.apply({ kind: 'write_json', file: this.file(job.id), value: job })
    return job
  }

  async read(id: string): Promise<Job | null> { return this.data.readJson<Job | null>(this.file(id), null) }

  /** One build job per project at a time (rule 24): the rest queue. */
  async active(projectSlug: string, all: Job[]): Promise<Job | undefined> {
    return all.find((j) => j.projectSlug === projectSlug && (j.status === 'running' || j.status === 'waiting_approval'))
  }

  /** The 30-second lease lives in memory; a computer whose lease ran out stops writing. */
  renewLease() { this.leaseUntil = this.now() + 30_000 }
  get holdsLease() { return this.now() < this.leaseUntil }

  /** Writers check the epoch first. */
  async guard(job: Job): Promise<void> {
    const onDisk = await this.read(job.id)
    if (!onDisk || onDisk.epoch !== job.epoch || onDisk.ownerSandboxId !== this.sandboxId) throw new EpochChanged()
    if (!this.holdsLease) throw new EpochChanged()
  }

  async saveStep(job: Job, step: Omit<JobStep, 'n' | 'at'>): Promise<Job> {
    await this.guard(job)
    const next: Job = {
      ...job,
      steps: [...job.steps, { ...step, n: job.steps.length + 1, at: new Date(this.now()).toISOString() }],
      updatedAt: new Date(this.now()).toISOString(),
    }
    await this.data.apply({ kind: 'write_json', file: this.file(job.id), value: next })
    await this.data.save(`job ${job.id}: step ${next.steps.length} ${step.name}`, { force: true })
    return next
  }

  async setStatus(job: Job, status: JobStatus, pausedReason?: string): Promise<Job> {
    await this.guard(job)
    const next = { ...job, status, pausedReason, updatedAt: new Date(this.now()).toISOString() }
    await this.data.apply({ kind: 'write_json', file: this.file(job.id), value: next })
    await this.data.save(`job ${job.id}: ${status}`, { force: true })
    return next
  }

  /** Crash recovery only: bump the epoch so the old computer stops writing. */
  async takeOver(id: string): Promise<Job> {
    const job = await this.read(id)
    if (!job) throw new Error('no such job')
    const next = { ...job, ownerSandboxId: this.sandboxId, epoch: job.epoch + 1, updatedAt: new Date(this.now()).toISOString() }
    await this.data.apply({ kind: 'write_json', file: this.file(id), value: next })
    await this.data.save(`job ${id}: handover to ${this.sandboxId}`, { force: true })
    this.renewLease()
    return next
  }

  /** Before 55 minutes of continuous runtime, pause and resume at a step boundary (rule 4). */
  static needsPlannedPause(runningSinceMs: number, now: number): boolean {
    return now - runningSinceMs >= 55 * 60_000 - 60_000
  }
}
