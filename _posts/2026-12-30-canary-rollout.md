---
layout: post
id: 2026-12-30-canary-rollout
title: 'Shrinking the blast radius of bad config changes: How Grab built canary rollouts'
date: 2026-12-23 00:00:00
authors: [ram.pradhan,feng.cheng]
categories: [Engineering]
tags: [Engineering, AI, Machine Learning, Speech Recognition, Accessibility, Performance]
comments: true
cover_photo: /img/canary-rollout/banner-img.png
excerpt: "How Grab built a canary rollout system for configuration changes, using stable user cohorts, health checks, and exact snapshots to control exposure and support rollback."
---

## Introduction

A product configuration change can be as impactful as a code deployment, and at Grab we make a lot of them. GrabX, our central product configuration management platform, serves 24,027 active configurations and processes roughly 634 changes per day.

The appeal is obvious: a team can change live product behaviour in minutes without shipping code. The asymmetry is the problem. Code goes through Continuous Integration (CI), staging, and a Canary deployment before it reaches everyone; a configuration change goes through schema validation and an approval, and then it is live for every matching user at once. Our past incident reviews show what that costs. A change reaches full exposure, a business metric degrades, someone notices manually, often through a customer report rather than an alert, and engineers then have to work out which change caused it before they can safely reverse anything. Across a half-yearly incident review, the median time from onset to full recovery for configuration-implicated incidents was measured in days, not minutes, and the dominant term was detection and attribution rather than the fix itself.

This blog is about the system we built to close that gap: **Canary Rollout**, a progressive exposure engine that sits between config change approval and full rollout. It exposes an approved change to a small, deterministic slice of users, watches the health signals the owner nominated, and gates every increase in exposure on a recorded decision while keeping rollback to the exact pre-change configuration just one click away.

## Challenges of configuration rollouts and rollbacks

Four properties of configuration changes make them resistant to the safety practices we apply to code.

**Exposure is immediate and total.** After approval the change applies to every request matching its rollout targets; there is no observation window by construction. A value that is schema-valid but semantically wrong, a threshold in the wrong unit, reaches the entire eligible population before impact is observed. *In practice, the percentage rollout itself was widely misunderstood: owners who configured a small percentage often didn't realise how users were bucketed, so a change they believed was reaching a few users actually reached everyone.*

**Monitoring is discretionary.** Whether an owner watches the impact, on which dashboard, and for how long varied by team and by individual. Nothing on the platform said "stop here, look at these signals, then decide," so regressions in lagging metrics could survive for days. *In practice, owners often told us no metric would visibly move for their change. As an example, a change affecting one booking option might leave total order volume unchanged if users choose another. This is why canary rollouts need health signals specific to the change, alongside broader metrics.*

**Attribution is expensive under pressure.** Configuration changes, deployments, experiments, and organic traffic shifts all overlap during an incident. Nothing bound one approved change to its exposure timeline and health evidence, so engineers reconstructed causality from changelogs and timestamps racing against time to resolve. *In practice, finding the cause meant lining up rollout timestamps against error graphs by hand. For example, a flag could be applied to a wider audience than intended. A Canary phase would limit initial exposure, while the rollout record would help engineers investigate any resulting regression.*

**Rollback meant reconstruction.** Reversing a change meant locating the prior state in a changelog and rebuilding it, mid-incident. Because that is slow and error-prone, teams waited for root-cause confirmation before reverting which is exactly backwards. Every minute spent confirming causality is a minute at full blast radius. *In practice, even an emergency rollback was just another configuration change: someone had to find the last good version, re-enter it by hand and wait for approval while the incident continued. That manual editing was itself risky.*

To address these challenges, the Canary rollout engine focuses on three core principles: minimizing the exposed population, requiring mandatory and traceable health evidence, and ensuring reversal is a single, deterministic action.

## Canary strategy

The central design choice was determining the appropriate layer at which to implement progressive canary delivery. Splitting traffic at the infrastructure layer functions effectively for code deployments; however, it is unsuited for configuration changes. Without user session stickiness, values visible to end users fluctuate across individual requests, and low instance counts render low-percentage canary stages unviable.

To resolve this, Facet Level Canary strategy leverages GrabX's existing infrastructure. Under this approach, rollout targets incorporate a percentage constraint that evaluates a **deterministic hash derived from the user's identity facet** (such as Passenger ID, Driver ID, or Merchant ID):

1. The user identity (e.g., a Passenger ID) is hashed into a stable integer bounded between 1 and 100.  
2. If the resulting hash is less than or equal to the target's configured percentage, the user falls within the target and receives its value.

Since the hash function is deterministic, an individual user consistently maps to the same bucket across all requests and sessions. This renders cohorts sticky by design, providing the exact stability required for Canary deployments using proven production capabilities.

In this initial phase, Canary functionality is scoped to the Passenger, Driver, and Merchant facets, which collectively account for approximately 84% of the active configuration population.

## Architecture

The system separates cleanly into three planes, and the separation is the point: the request-serving path is completely unmodified.

<div class="post-image-section"><figure>
  <img src="/img/canary-rollout/figure-1.png" alt="" style="width:100%"><figcaption align="middle">Figure 1. Canary rollout architecture.</figcaption>
  </figure>
</div>

### Control plane: decides what should be served

The GrabX web portal is where owners configure phases and health signals, watch live metric evidence, and make decisions.

**An approval interceptor** sits at diff approval and routes the change to either the direct path or the Canary path. It fails closed: if a Canary-enabled change cannot be safely planned, approval does not proceed, so a change never escapes the safety mechanism because the mechanism itself was unavailable.

**The Canary Engine** is the domain authority for the whole lifecycle: it validates eligibility, enforces the single-active-run guard, captures immutable snapshots, classifies what changed, materialises phases, derives intermediate rollouts, interprets health evidence, applies decisions, promotes, and restores.

**A monitor cron** runs every minute, finds in-progress phases, queries Datadog, persists the observation, and invokes engine evaluation. It is deliberately a thin scheduler: it may not advance exposure or duplicate the engine's transition rules. Keeping the state machine in exactly one place matters more than the plumbing.

### Persistence and notification plane

**The database is the authority for workflow state.** The runs table holds run identity, the immutable pre-Canary and intended snapshots, the frozen configuration, the canonical change set, the active-run guard, and terminal state; the phases table holds percentage, duration, status, metric evidence, breach counters, and decision audit fields.

**The GrabX config publisher holds what is actually being served.** The division is worth stating precisely: the database answers "what does the engine believe is active, and why"; the publisher answers "what is being served." Keeping them distinct is what makes reconciliation after a partial failure tractable.

**Slack notifications** reach the owner and any configured team channels on phase completion and on breach. Delivery is non-blocking by design: a lost notification can never alter a durable safety state. Alerting accelerates human decisions and reduces time to detect & time to resolve any incident.

### Data plane: entirely unchanged

The GrabX SDK continues to use first-match-wins evaluation and deterministic percentage assignment. Consumers pass the same identity facets, and each canary phase or rollback reaches them as a configuration update. This keeps Canary-specific logic out of the SDK’s request-serving path; the rollout engine handles phase planning, publishing, and monitoring separately.

Seven invariants hold the design together:

1. Only the Canary Engine may transition an active run or derive an intermediate rollout.
2. At most one active run per tenant, environment, and configuration, enforced by a database uniqueness constraint rather than application logic.
3. The database owns the workflow state; the publisher owns the served state.
4. Snapshots and phase configuration are immutable for a run's lifetime.
5. Unknown health never increases exposure.
6. Promote writes the exact intended snapshot; rollback writes the exact pre-canary snapshot.
7. SDK consumers remain unaware of runs, phases, metrics, and decisions.

## The transformation model

This is the core of the Canary engine. The engine keeps three things strictly separate:

* **Pre-Canary snapshot**: the exact rollout serving before the run. The rollback source of truth.  

* **Intended snapshot**: the exact approved rollout expected after promotion. The promotion source of truth.  

* **Intermediate rollout**: a temporary state derived for a given phase percentage.

Every phase is recomputed from those immutable inputs. A pure function of the pre-Canary snapshot, the intended snapshot, the change set, and the phase percentage, never from the previous phase and never from what happens to be in the publisher. Three properties follow: advance retries are **idempotent**, rounding and ordering cannot **drift**, and promotion and rollback **restore exact snapshots** rather than approximations.

### Change detection and classification

Change detection is **identity-based, not text-diff-based**. The engine indexes both snapshots by stable rollout ID, retaining positions, then walks the intended list in final order.

* An ID present only in the intended snapshot was **added**, and gets a percentage-gated target inserted at its intended position.

* An ID in both, with differing value or constraint, was **modified** — the engine places a gated copy of the intended target above the original, which stays in place as control.  

* An ID only in the pre-Canary snapshot was **removed**, and the original's eligibility shrinks so excluded traffic falls through to the next rollout target.

* An ID in both whose effective order changed was **moved**, and is phased into its new precedence and out of the old position.

* A differing default is handled separately with a gated synthetic default appended last, the old default remaining control.

### How a configuration change moves through canary phases

<div class="post-image-section"><figure>
  <img src="/img/canary-rollout/figure-2.png" alt="" style="width:100%"><figcaption align="middle">Figure 2. Illustrative rollout showing a configuration change reaching 20%, 50%, and then 100% of eligible users.</figcaption>
  </figure>
</div>

## Lifecycle and the decision model

Each run initiates in the `starting` state, during which phase records, classifications, and snapshots are established prior to exposing any traffic. Subsequent phases remain in `yet_to_start`. Active phases transition to `in_progress`, where the intermediate rollout is actively served under continuous observation. Following evaluation, the run moves to either `awaiting_decision` (if the phase completed with healthy signals) or `decision_required` (if an unknown health status or breach occurred). Finally, the run concludes in one of three terminal states: `completed` upon successfully promoting the intended rollout, `rolled_back` after restoring the pre-Canary state, or `cancelled` if terminated before initial traffic exposure.

<div class="post-image-section"><figure>
  <img src="/img/canary-rollout/figure-3.png" alt="" style="width:100%"><figcaption align="middle">Figure 3. Canary rollout lifecycle.</figcaption>
  </figure>
</div>

## Evaluating health

Every minute during an active phase, the engine checks metrics against set thresholds and monitors Datadog status. Only monitors in ALERT count as breaches.

**Escalation requires three consecutive breached polls.** A brief spike resets the counter without interrupting the rollout. Using three polls avoids false alarms caused by overlapping Datadog query windows.

**Unknown health status is treated as a breach.** Query failures, auth errors, or missing data trigger an escalation after three polls to ensure missing evidence is never mistaken for safety.

Note: The engine currently tracks overall metric health rather than an isolated Canary-vs-control diff, meaning regressions at low exposure levels may be masked by aggregate traffic noise.

## Decisions

From `awaiting_decision`, owners can **Advance**, **Hold**, or **Rollback**. From `decision_required`, advancing requires **Override and Advance** with a recorded reason.

* **Auto-advance** and **auto-rollback** can be configured independently per configuration to automate progression or safety responses.  
* **Emergency Rollback** is available at any active state, requiring a mandatory reason.  
* Every run must define a final phase at **100%** to prevent indefinitely parked partial rollouts.

## Adoption and learnings

Canary rollout adoption increased 4 times in the first two months, but the key highlight was the regression is detected at lower blast radius.

Owners disabled Canary rollout on approximately 92% of eligible changes. Mandatory feedback revealed key reasons: 52% cited low risk, 19% lacked suitable metrics to monitor, 17% found Canary rollouts inapplicable and 11% covering urgent changes, rollbacks, or existing full rollouts.

Backend service teams used short phase durations (minutes to hours) as their metrics react quickly. Conversely, mobile app teams require multi-days phases because client-side caching and app update cycles delay rollout propagation to users.

These extremes in Canary phase duration created user experience challenges: short phases led to repetitive manual clicks on Advance, whereas long-duration runs delayed timely responses to metric breaches.

To address this, we introduced three opt-in capabilities configured per configuration: **auto-advance**, **auto-rollback**, and **skip Canary**.

* **Auto-advance** progresses or promotes a phase when its observation window ends with healthy metrics. If metrics are unknown or reads fail, automation halts for manual review.

* **Auto-rollback** triggers an immediate rollback upon three consecutive metric breaches, writing the stored pre-Canary snapshot.

* **Skip Canary** allows a single urgent change or hotfix to bypass Canary evaluation via a mandatory, audited reason without disabling Canary for the configuration.

## What’s next

Metric integration, driven by the 19% "no suitable metric" opt-out: rather than recommending signals at configuration time, Canary should integrate with the key health metrics each service defines as its baseline during operational excellence reviews, so every configuration change that service consumes is watched against them by default. Where a change needs business-level insight, owners customize from a shared set of common KPI metrics instead of writing bespoke queries.

Also, statistical comparison like exposure counting, sample-size gates, and canary-versus-control deltas to address the dilution limitation honestly rather than by tightening thresholds.

## Closing thoughts

Configuration progressive delivery shares goals with code delivery, but requires distinct handling: cohort stickiness is essential for user-visible values, reversal must be exact, and decision rules matter deeply.

Three key design choices stood out: leveraging existing deterministic bucketing enabled immediate 84% eligibility without consumer migration; deriving states from immutable snapshots ensured idempotent retries and exact restores; and treating missing health data as unhealthy prevented blind progression.

This framework—progressive exposure using stable bucketing, snapshot-based restores, and failing closed on missing data—provides a robust, highly generalisable pattern.

## Join us

Grab is Southeast Asia's leading superapp, serving over 900 cities across eight countries (Cambodia, Indonesia, Malaysia, Myanmar, the Philippines, Singapore, Thailand, and Vietnam). Through a single platform, millions of users access mobility, delivery, and digital financial services, including ride-hailing, food delivery, payments, lending, and digital banking via GXS Bank and GXBank. Founded in 2012, Grab's mission is to drive Southeast Asia forward by creating economic empowerment for everyone while delivering sustainable financial performance and positive social impact.

Powered by technology and driven by heart, our mission is to drive Southeast Asia forward by creating economic empowerment for everyone. If this mission speaks to you, [join our team](https://www.grab.careers/en/) today!
