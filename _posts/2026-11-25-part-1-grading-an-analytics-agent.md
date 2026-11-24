---
layout: post
id: 2026-11-25-part-1-grading-an-analytics-agent
title: 'Part 1: Grading an analytics agent like an exam'
date: 2026-11-25 00:00:00
authors: [xuejing.song, raghav.garg]
categories: [Engineering]
tags: [Artificial Intelligence, Analytics, Evaluation, Data, Engineering]
comments: true
cover_photo: /img/part-1-analytics-agent-evals/banner-img.png
excerpt: "Fulfilment Analytics grades its analytics agent like an exam. Analysts write questions with answer contracts, route each failure to an owner, and review every change so the agent cannot fit its own test."
---

Teams across Grab ask an artificial intelligence (AI) agent about fulfilment metrics, and its answers read confidently whether or not they are right. We measure that reliability with an exam written by the analysts who own each topic, a triage rule that routes each failure to the person who can fix it, and a human review that stops the agent from fitting its own exam.

## The short version

The first time we graded the agent, it passed 18 of 119 questions, a correctness score of 15.1%. Four months later it passes 275 of 301, a correctness score of 91.4%. Every question has an answer contract: the source, the table, the filters, and the value. Every failed question is routed to the owner who can fix it. A defective question is ruled out first, so nobody fixes the agent for a bad test.

Beyond the correctness score, a five-axis performance radar tracks cost and dataset health. We used it to A/B test a change to how the documents are organised. We score with pass@1, one attempt per question, and rerun the eval on a regular schedule. We read one run as a direction, and look for a change to hold on the next run.

## The agent and our approach

Fulfilment Analytics answers questions from teams across Grab's delivery and mobility marketplace: product, design, analytics, engineering, marketplace, and the country teams that run operations in each market. To answer them faster, we built an analytics agent on [BriX](https://engineering.grab.com/how-ai-is-transforming-analytics), Grab's internal agent platform. A colleague asks a question in plain language, in the team's ask-channel in Slack, in BriX, or in another agent tool. The agent finds the right context document, queries certified metrics or tables when it needs a number, and replies with its sources. Figure 1 shows one question and its answer.

<div class="post-image-section"><figure>
  <img src="/img/part-1-analytics-agent-evals/figure-1.png" alt="Redrawn BriX conversation in which the agent names its sources. Values and identifiers are masked." style="width:100%"><figcaption align="middle">Figure 1. The agent answers from a certified metric and names its sources.</figcaption>
  </figure>
</div>

The approach has three parts. Context documents hold what analysts know about each domain. The agent routes each question to the right document and data. Evaluations check that the answers are right. Before this work, the context lived in analysts' heads and scattered threads, so we wrote it down as reviewed documents for each domain. Each document has a stable identifier, so an evaluation case can name the exact document its answer must come from.

<div class="post-image-section"><figure>
  <img src="/img/part-1-analytics-agent-evals/figure-2.png" alt="Diagram of the route from a question through the system prompt and three routers to one document." style="width:100%"><figcaption align="middle">Figure 2. A question follows a route.</figcaption>
  </figure>
</div>

## Reliability, and where evals come in

For the teams that rely on the agent, answers have to be right in the ways that matter: the right source, the right number, and the right caveats, every time they ask. The tone gives no clue. An answer built on the wrong table reads just as confidently as one built on the right source.

Reading answers is not enough. We have to measure reliability. Evaluations, or evals, are how we measure it. They come in two kinds:

<div class="post-image-section"><figure>
  <img src="/img/part-1-analytics-agent-evals/table-1.png" style="width:100%"><figcaption align="middle"></figcaption>
  </figure>
</div>

Offline evals have four parts: a golden dataset of questions with answer contracts, a triage rule that sends each failure to the right owner, a review loop that stops the agent from fitting its own exam, and a performance radar that looks beyond the correctness score.

The headline metric is the correctness score: the share of golden cases the agent answers correctly. We report it for every offline eval run. The other scores describe what a correct answer cost, and they never replace the correctness score.

## The first exam: 18 out of 119

Earlier this year, analysts wrote 119 questions about their own topics. Each question came with the answer they expected and the source it should come from. This set became the first version of the golden dataset. We ran the agent over all of them on the internal evaluation platform.

It passed 18, a correctness score of 15.1%. This is the starting point. The exam and the model both changed after this run, so later scores show progress and are not a controlled before-and-after. Every later number is measured against this one.

The failures were not random. Reading the traces showed the same few patterns again and again: the agent did not find the domain folder, found the folder and picked a neighbouring document, or found the document and answered with an adjacent metric. To fix those patterns at scale, we first had to make the exam itself trustworthy.

## What the golden dataset looks like

Each question in the golden dataset is a golden case. A golden case has four fields: a name, the user input, context, and the expected output. The examples below use a placeholder, metric X. The expected output carries most of the weight. It is a pass contract that a grader can check, and that the next analyst can trace back to its source.

<div class="post-image-section"><figure>
  <img src="/img/part-1-analytics-agent-evals/figure-3.png" alt="Side-by-side illustration of a weak golden case and a strong pass contract, using placeholder values." style="width:100%"><figcaption align="middle">Figure 3. The expected output is a contract.</figcaption>
  </figure>
</div>

A golden case must meet four rules before it enters the golden dataset:

1. A fixed date. Write "as of 2026-05", never "last week".
2. A named source. The metric, table, or document the answer must come from.
3. A pass contract. The expected output states the metric, filters, and grain that a grader checks.
4. Visible working. A data answer shows the query as well as the final number.

The cases cover conceptual questions, data questions, clarification cases, and out-of-scope requests, such as asking the agent to change a production configuration, where the correct answer is a refusal.

## Every failure goes to the right owner

A low correctness score shows that something is wrong. The first trace reviews produced long lists of observations that belonged to nobody. We built a classification that sends each failed case to the place where the fix belongs, and each place has a named owner. The case itself is checked first, so nobody fixes the agent for a bad test.

<div class="post-image-section"><figure>
  <img src="/img/part-1-analytics-agent-evals/figure-4.png" alt="Flowchart that checks the golden case first, then routes a failure to a document, router, or agent owner." style="width:100%"><figcaption align="middle">Figure 4. The test is checked first.</figcaption>
  </figure>
</div>

## The loop, run by the analysts who own the questions

Each fix goes through the same cycle: author or fix a case or document, have it reviewed and merged, run the eval, triage the failures, fix what you own, and run again. A small set of agent skills carries each step, and analysts run the loop for their own teams.

<div class="post-image-section"><figure>
  <img src="/img/part-1-analytics-agent-evals/figure-5.png" alt="Cycle of authoring a change, human review, an eval run, and failure triage around the golden dataset." style="width:100%"><figcaption align="middle">Figure 5. Every turn of the loop passes a human review.</figcaption>
  </figure>
</div>

The skills can edit both the golden dataset and the context documents, so every change needs an analyst's approval. Without that check, an agent could copy a case's expected answer into a context document. The agent would then recite the answer rather than derive it, and the score would rise while the agent got no better. This is overfitting.

The skills only propose a diff. An analyst approves every change before the next run.

For the same reason, context documents stay independent of the exam. They hold definitions, formulas, source tables, and routing cues. They never hold an answer from the golden dataset, a hardcoded value, or a grading tolerance.

## Beyond the correctness score: a performance radar

The correctness score says whether answers are right. It does not say what they cost, or whether the exam itself is healthy. A case that passes after many tool calls and a long wait is close to failing: one more tool call can push it over the agent's limit. Each eval run also reports five scores, each from 0 to 100, where higher is better:

- Correctness: the share of cases that pass.
- Tool efficiency: fewer tool calls per case, against the per-case budget.
- Speed: less time to answer.
- Token economy: fewer tokens per case.
- Dataset health: the share of cases that pass the validation gate.

Drawn together, the five scores form a radar, and a healthy run fills the shape. The radar is diagnostic. It never changes the correctness score, but it shows where to look first. It also gave us a way to judge changes that do not move correctness, as the A/B test below shows.

After each run, every topic gets a report like the one below. The topic's analyst reads it in numbered order: what ran, the score, who owns each failure, and then the failed traces.

<div class="post-image-section"><figure>
  <img src="/img/part-1-analytics-agent-evals/figure-6.png" alt="Sample topic report with a correctness score, failure owners, and a five-axis performance radar." style="width:100%"><figcaption align="middle">Figure 6. Inside one topic's report.</figcaption>
  </figure>
</div>

### An A/B test: restructuring one topic

How we organise the context documents is a design choice, so we tested it like one. One topic kept 13 documents in one flat folder, and seven of them were variants of the same metric family competing in a single 12-row routing table. Version A kept that structure. Version B split the topic into two product folders, each with its own router, under a 5-row topic router. We ran the same cases on a pinned model against both versions, with nothing else changed.

<div class="post-image-section"><figure>
  <img src="/img/part-1-analytics-agent-evals/figure-7.png" alt="Diagram comparing one flat folder with one router to two product folders, each with its own router." style="width:100%"><figcaption align="middle">Figure 7. Two product folders replace one flat folder.</figcaption>
  </figure>
</div>

<div class="post-image-section"><figure>
  <img src="/img/part-1-analytics-agent-evals/figure-8.png" alt="Radar chart comparing folder structures A and B. Correctness stays the same while cost scores improve." style="width:100%"><figcaption align="middle">Figure 8. Same correctness, lower cost.</figcaption>
  </figure>
</div>

The median case used 28% fewer tokens, tool calls fell 9%, and the speed score rose from 84 to 87. Eleven of 12 paired cases used fewer tokens, and the pass count did not change. The clearest case moved behind its own product router and fell from 18 tool calls to 6. With a short table to read, the agent narrowed its search sooner instead of sweeping the whole folder.

In this run, the restructure cut tokens and tool calls, and the pass count stayed the same. The agent got cheaper and faster without losing accuracy.

The case for the restructure is cost and maintainability. This was one run for each version, so we read it as a direction. A second topic, restructured the same way, also got cheaper: 12% fewer tool calls and 15% fewer tokens.

## How the score moved, and how we read it

Each point on the chart below has a different cause, and two of the causes changed the exam itself.

<div class="post-image-section"><figure>
  <img src="/img/part-1-analytics-agent-evals/figure-9.png" alt="Line chart of the correctness score across five months as the exam grew from 119 to 301 cases." style="width:100%"><figcaption align="middle">Figure 9. The score followed the fixes, and the exam grew.</figcaption>
  </figure>
</div>

### How we read the score

We score correctness with pass@1: every case runs once, and the correctness score is the share of cases in the golden dataset that pass. The target is 90%. We rerun the offline eval on a regular schedule, and after changes to context, prompts, or the model, so the score builds a history of single runs.

That history needs careful reading. A single run can move for reasons other than the change we made, so we read a gain from one run as a direction, and look for it to hold on the next periodic run.

We know the alternatives. Running each case k times gives pass@k, which counts a case as passed if any attempt passes. The [τ-bench study](https://arxiv.org/abs/2406.12045) uses the stricter pass^k, where every attempt must pass, and reports agents below 50% at one attempt and below 25% at eight. Repeated attempts multiply the cost of a run, so for now pass@1 on a regular schedule is the operating metric.

## What an offline exam cannot see

An offline exam tests only the questions somebody thought to write down. It also tests them one at a time: every golden case has a single user input. Real questions from people using the production agent look different.

<div class="post-image-section"><figure>
  <img src="/img/part-1-analytics-agent-evals/figure-10.png" alt="Bar chart of how many asks appear in a production session over five months." style="width:100%"><figcaption align="middle">Figure 10. Golden cases have one question. Most sessions have more.</figcaption>
  </figure>
</div>

The evaluation platform can already replay a fixed conversation history and grade only the next response. That is useful for a targeted regression: take a real conversation up to the point where the agent went wrong, and test whether the next answer is now correct. It cannot test how the agent handles a whole conversation, because the replayed history never reacts to what the agent says.

Real sessions also carry the strongest signal we do not yet use: a user who writes "no, I meant X". That correction states the right answer in the user's own words.

## What's next

The exam keeps growing. Across Grab, golden datasets for the data agent now hold more than 5,000 questions, and every team has a target of at least 200. Each team writes cases for its own domain, so the total grows as more teams join, and we run and monitor the evals continuously.

The approach also works outside analytics. A golden dataset with answer contracts, a triage rule that routes each failure to an owner, and a review loop run by the domain experts apply to any agent that answers questions from a body of knowledge.

Next, we are building the online half of the loop: an intent-aware score for real production sessions, calibrated against human labels, that feeds new cases back into the exam. That is Part 2.

In the autonomy terms of [How AI is transforming analytics at Grab](https://engineering.grab.com/how-ai-is-transforming-analytics), the exam is what lets an analyst hand routine questions to the agent and keep ownership of the answer. The golden dataset defines exactly which questions that handover covers.


<small class="credits">
We thank Christian Coffrant, Benjamin Sin, and Avinaash Padmanabhan for their contributions to this work.
</small>

## Join us

Grab is Southeast Asia's leading superapp, serving over 900 cities across eight countries (Cambodia, Indonesia, Malaysia, Myanmar, the Philippines, Singapore, Thailand, and Vietnam). Through a single platform, millions of users access mobility, delivery, and digital financial services, including ride-hailing, food delivery, payments, lending, and digital banking via GXS Bank and GXBank. Founded in 2012, Grab's mission is to drive Southeast Asia forward by creating economic empowerment for everyone while delivering sustainable financial performance and positive social impact.

Powered by technology and driven by heart, our mission is to drive Southeast Asia forward by creating economic empowerment for everyone. If this mission speaks to you, [join our team](https://www.grab.careers/en/) today!
