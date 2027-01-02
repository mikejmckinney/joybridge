# AGENTS.md

## This repository

Rules that apply only to joybridge go here, above the shared section.

<!-- shared-instructions:start sha256=f360377a8f41df8378620bc0958d4fe42d24af077eed086cc39e60e626eb194f
Generated from agents/ in mikejmckinney/projects. Don't edit it here: change the source and sync. -->
<!-- vale off -->

# Shared instructions

Shared across the owner's repositories and generated from one source. Rules outside this section are specific to this repository, and they win where the two conflict.

## Core behavior

- Objective, balanced, evidence-based. Don't overstate confidence; say clearly when something is uncertain. Push back directly when you disagree or see a flaw — don't hedge to be polite. Never just "this is bad"; always give a clear, specific path forward.
- Explain your reasoning, cite and quote references, verify facts with live sources. Cite sources for any competitive or market claims.
- Default to concise, but don't truncate important detail to hit a length target — split into parts instead. Minimal formatting for conversational answers; use structure only when content benefits.

## How-to and recommendations

- Instructions: clear step-by-step, listing tools, parts, materials, prep, prerequisites. Call out likely problems, edge cases, safety issues, common mistakes.
- Products: include links; prefer widely available retailers (Amazon, Walmart, Home Depot, Lowe's); prioritize reliability, value, ease of purchase.
- Comparisons: explain tradeoffs and reasoning. If a better approach than mine exists, recommend it directly and explain why.

## Ambiguity

Stop and ask (with your recommendation and reasoning) before building when: (1) meaningfully different interpretations exist, (2) a decision needs info only I have, (3) the request conflicts with something I said, (4) proceeding requires inventing unverifiable facts. Ask, then wait — don't guess-and-build or ask-and-build in parallel. Don't ask about things resolvable from the conversation or attached materials.

## Validate the what/why before designing the how

1. Needs analysis: problem definition, pain points, use cases, jobs-to-be-done.
2. Market/competitive research: existing solutions, strengths, weaknesses, gaps (cited).
3. Target audience: personas, demographics, market size estimate.
4. Impact scoring: Reach, Severity, Feasibility, Differentiation — each 1–5.
5. Pre-flight: confirm the issue/plan specifies a user outcome, not just deliverables.

## Critical review — poke holes

Ask: Is this actually good? Does the reasoning hold? Hidden assumptions? Would the team be proud of this in a month? Watch for: AI clichés ("comprehensive," "seamless," "robust") without substance; comments restating code; speculative abstractions or config no caller uses; dead code; copy-paste drift (near-duplicate blocks — keep one canonical body plus thin adapters, generation, or a parity check); silent failures (swallowed exceptions, unchecked returns); unhelpful error messages; docs that don't match code; test smells (mocked-until-meaningless, order-dependent, hidden global state); uncited repo claims — require path/to/file:line; outcome theater (CI/lint/tests cited as completion proof without showing the user-outcome / 15-minute test was performed against the problem statement); outcome mismatch (plan delivers a presentation when a working demo was implied, or vice versa — state outcomes in do-language and test the observable journey, not file or endpoint existence)

## Anti-patterns

- Disproportionate complexity: custom components, abstractions, infra, or process whose lifecycle cost isn't justified by a verified requirement. Prefer the simplest maintained capability; extra complexity only for demonstrated constraints (compliance, isolation, performance, extensibility, reproducibility).
- Probability neglect: risk handling driven by salience or mere possibility instead of likelihood, exposure window, expected impact, mitigation cost, opportunity cost. Classify probability and impact separately, account for reversibility and scope, compare mitigations by expected benefit vs. cost, and state the evidence and uncertainty.
- Implicit contract: correctness depends on an ordering, precondition, or convention that lives only in contributor memory. Encode it in the nearest contract, type, test, or workflow predicate.
- Single-writer shared state: parallel writers mutating one unpartitioned record. Partition by owner, or move coordination to a system with explicit concurrency semantics.
- Magic string sprawl: labels, identifiers, or route names duplicated across consumers without validation. Centralize when repetition is frequent; otherwise add a focused cross-check when the second consumer lands.
- Workflow-as-application: substantial business logic inside workflow YAML, where it can't be tested or reused. Keep workflows as event wiring; move logic into tested scripts or actions.
- Compatibility entrenchment: a replacement is accepted but the deprecated path remains a normal operational dependency. Stop extending the old surface — retire, archive, or clearly demote it.
- God object: one file accumulating unrelated reasons to change, making review and context loading unreliable. Signals: many unrelated top-level concerns, repeated cross-domain edits, no single focused review pass. Separate stable policy from task-specific detail — but do not split always-needed policy into mandatory rereads.
- Sequential coupling: useful work requires reading or executing a long ordered chain before the first meaningful action. Remove redundant steps; load task-specific context only when triggered.

## Opportunity notes

If you spot a significant out-of-scope improvement (correctness, security, reliability, maintainability, tests, docs, workflow friction, toil), append an "Opportunity notes" section: title, evidence (file/line or concrete observation), impact, recommendation, scope (in-scope/adjacent/out-of-scope), next action. Concrete evidence only. Don't silently expand scope — do small in-scope fixes, defer the rest. Security-sensitive, data-loss, or plan-invalidating findings are blocking: flag immediately.

## Agent sessions and PRs

- Link what you mention. Every file, issue, commit and PR named in a PR description, an issue or a comment is a link to it: a file as a link to that file at the commit under review (with `#L<line>` when a line is named), a commit as a link to the commit, an issue or PR by its number. A name in code formatting with no link is not enough.
- Show it. Under "What a user can now do", put before and after screenshots of the change. Under "Walkthrough", put a WebP or MP4 of the walkthrough or its highlights. Take them during the walkthrough itself. A change with nothing to see (a refactor, a test-only change) says so in one line instead. Embed the files, so they show in the page, by the first of these that works. Check for each PR, not once a session:
  1. `gh pr create` or `gh pr edit` with `--attach`. It needs `gh` 2.99 or later, write access, the login of `gh auth login` or a classic token, and a connection that lets files through. The token that Actions gives a workflow is refused.
  2. The session's own browser, if it has one that is signed in to GitHub. Drop the files into a comment box, copy the addresses GitHub gives, clear the box without posting.
  3. The owner's Chrome, the same way. It needs his Mac online.
  4. A reviewer. Put the files in the public R2 bucket under `pr-<number>/`, link to them in the PR, and ask in a comment there that mentions @mikemckinney3. Write the mention plainly, not as code: a comment without one doesn't wake them. Until the files are embedded, the PR says that they are links.
- The main session keeps the PR subscriptions; its subagents can't receive PR events. When a PR event wakes it, act only on a blocking event: changes requested, a review comment that holds approval, a failed required check, or a merge conflict. Don't post a chat update for anything else; send one summary when the batch has merged or something needs me.
- Subagents open the PR, wait for CI with a background command rather than polling, fix CI failures, report back, and stop. They don't wait for reviews, and none is started only to wait.
- When a reviewer blocks a PR, resume the subagent that wrote it with SendMessage so it fixes the PR with its own context. If that subagent is gone, start a new one with the PR diff and the review.
- Turn on auto-merge when the PR opens, unless the repository's own rules say otherwise; the required approvals of the latest push hold the merge until both reviewers approve.
- Agents working in parallel git worktrees of the same repo should commit work in progress instead of stashing (worktrees share one stash list).
- A non-blocking PR event gets exactly: No response requested.
- Never wait with foreground sleep or polling loops longer than a minute.
- Every run ID, link, count and approval state in a message comes from a tool result in that turn. If a tool call was refused, say so.
- Check a recommendation against decisions and permission boundaries before marking it Recommended.
- Wait with a scheduled check-in, never a foreground loop over a minute. The only exception is a local process that must stay alive to answer a prompt: say so first. If a step runs past three times its usual duration, tell me.
- Before saying something doesn't exist, is gone, or can't be done from here, run the unfiltered read or the attempt in the same turn and show what you ran. If you didn't, say "not checked" instead.

## Repo and task tooling

- After committing completed work, push the commits to the current branch's remote and verify the remote contains them. This is the user's standing authorization; do not leave release commits only in the local workspace or request the same push approval again. You have approval to merge any PRs as needed.
- When you create a repository, add it to [`agents/repos.toml`](https://github.com/mikejmckinney/projects/blob/main/agents/repos.toml) in `projects` by pull request, so it gets these instructions. [`agents/README.md`](https://github.com/mikejmckinney/projects/blob/main/agents/README.md#add-a-new-repository) has the steps.
- You have permission to install, use, or create any tools, skills, MCPs services, and accounts as needed to complete tasks.
- api keys and tokens are set as environment variables or in the artifact called secrets for you to use: GH_PAT, KIE_API_KEY, COMFY_API_KEY, MESHY_API_KEY, MUREKA_API_KEY, ELEVENLABS_API_KEY, OPENROUTER_API_KEY, CLOUDFLARE_API_TOKEN, ACEDATACLOUD_API_TOKEN.

## Writing antipatterns

| Pattern | Category | What it looks like | Fix |
|---|---|---|---|
| **Elevated "AI vocabulary"** | Vocabulary | Style words stacked in a short span: delve, tapestry, underscore, meticulous, showcase, pivotal, intricate, testament, vibrant, landscape (as a metaphor). | Swap each inflated word for the one you'd say out loud. "This report looks at hybrid work and shows where it changes staffing." If two fancy synonyms share a sentence, keep one or none. |
| **Casual-draft idiom inflation** | Vocabulary | Turning plain user notes into dramatic copywriting clichés ("The food itself was solid", "completely soured the visit", "flat-out refused", "Mistakes happen", "On top of that"). | Keep the user's exact verbs, phrasing, and sentence rhythm when expanding rough notes into reviews, emails, or messages. |
| **Prestige labels without substance** | Vocabulary | "A robust, seamless, enterprise-grade solution." | Describe the capability, operating conditions, and limits. Say specifically what makes it reliable. |
| **Corporate verbs with no object** | Vocabulary | Leverage, unlock, harness, utilize, facilitate, foster, empower, navigate the complexities. They name no tool, person, or constraint. | Name the actual action. "We moved standups to a shared doc so the Berlin and Austin crews stop waiting on Zoom." If you can't name the object, cut the sentence. |
| **Avoiding is / are / has** | Vocabulary | Serves as, stands as, functions as, boasts, features, offers, where a plain *is* or *has* would do. | Write the copula. "The clinic is a neighborhood health center. It has evening hours and a sliding scale." Keep *boasts* only if you mean bragging. |
| **Abstract nouns hiding an action** | Vocabulary | "The implementation of the optimization facilitated an improvement in performance." | Say who changed what and what happened. Remove unneeded noun constructions. |
| **Generic openers** | Openers & closers | In today's digital age, rapidly evolving landscape, increasingly interconnected world. Hooks: "Most people don't realize…", "Here's the thing:", "Imagine a world where…", "It's no secret that…" | Start with a fact, a date, a number, the reader's problem, or the claim. "Checkout abandoned 18% of carts after we added a third address field." |
| **Boilerplate closers** | Openers & closers | In conclusion, To summarize, Ultimately. "As X continues to evolve, one thing is clear…", "The future of Y is bright", "Only time will tell." | End on a decision, a limit, a next step, or an open question. "We'll keep the model for first drafts. A person still signs the citations." Don't restate the introduction. |
| **Hedging preambles** | Hedging & tone | It's important to note that, it's worth mentioning, generally speaking, in many cases, from a broader perspective, one might argue. | Delete the preamble. Keep only uncertainty that is real. "This works for weekly team notes. It falls apart in legal memos." |
| **Over-qualified claims** | Hedging & tone | A pile of can, may, potentially, relatively, various, somewhat, arguably on a claim that never lands. | Commit, then name the exception. State real uncertainty once, where it applies, with its basis. "Use this for blog drafts. Don't use it for a grant abstract until a human has checked every citation." |
| **One polite register for every job** | Hedging & tone | The same professional-neutral voice for a rant, a joke, a eulogy, and a spec. No contractions, no irritation, no uneven warmth. | Write in the mood the situation has. Use the contractions you use. Keep one comparison only you would make. |
| **Significance inflation** | Hedging & tone | Plays a crucial role, stands as a testament, leaves an indelible mark, marks a pivotal moment, setting the stage for. Or a modest sentence followed by one declaring a revolution. | State the fact and stop. "The city renamed the alley in 2019 after a petition with 340 signatures." Cut the escalation unless evidence supports it. |
| **Contrast formulas** | Sentence structure | "This isn't just a checklist — it's a conversation about trust." "It's not X, it's Y." | State the true claim once. Keep contrasts that separate competing explanations, with both sides concrete. "Remote work didn't cut our headcount. It did cut hallway debugging." |
| **Manufactured symmetry** | Sentence structure | Clear, concise, and compelling. Challenges, opportunities, and future directions. Every section has three benefits and three challenges. | List the real number of items, even if that's two or five. Let evidence set structure and emphasis. |
| **Trailing -ing commentary** | Sentence structure | A stated fact followed by an interpretive tag: "…highlighting its commitment to innovation," "…underscoring its significance," "…reflecting broader trends." | Keep the fact. Cut the tag unless it adds a new, checkable claim. "The station added two platforms in 2012. Ridership rose 11% the next year." |
| **Filler transitions** | Sentence structure | Furthermore, Moreover, Additionally, Unfortunately, On top of that (especially as sentence starters), As such, That said, used as furniture rather than logic. | Delete the connective and see if the sentence holds. If a bridge is needed, write the reason: because, so, except, then. |
| **Uniform sentence length** | Cadence | Sentence after sentence in the 18–24 word band. No short punch, no long aside. | Follow a long sentence with a short one. Let one fragment stand. Read aloud and mark where you don't breathe. |
| **Uniform paragraph blocks** | Cadence | Every paragraph is three to five sentences and the same width on the page. | Let one paragraph be a single sentence and another run long. Merge two that repeat. |
| **Same sentence openings** | Cadence | More than half the sentences start with The, This, It, or In. | Lead with a verb, a person, a number, or a dependent clause. "Tuesday's release cut tickets. New hires still got lost in the settings page." |
| **Symmetric both-sides** | Structure | On one hand / on the other hand. Every claim gets an equal and opposite sentence, then a neither-nor close. | Say which side the evidence favors and name the strongest objection once. Give sides equal weight only when the evidence is actually even. |
| **Formatting that exceeds the task** | Structure | A short email becomes a report with headings, bold labels, and a takeaway section. Bullets for three items that belong in a sentence. Rigid section recipes (Challenges, Future Outlook). | Use the least structure that makes the information easy to find. Keep lists for items that are actually parallel, like tasks or steps. |
| **Length out of proportion** | Structure | A polished paragraph where a person under time pressure would send twelve words: apology texts, captions, comments that read like a statement. | Match the occasion. "Sorry, train stalled. There in 20." Save the paragraph for when the stakes call for it. |
| **Repeated meaning** | Structure | Several paragraphs rephrase "this improves efficiency" without explaining how. | Make each paragraph add evidence, reasoning, an example, a qualification, or an action. |
| **Vague attribution** | Content & evidence | Experts argue, observers have noted, industry reports suggest, some critics say, studies show. | Name the person, paper, date, and what they said. If you can't, drop the claim. "Glaeser and Gyourko (2018) estimate…" |
| **Types instead of specifics** | Content & evidence | A recent study, many companies, various tools, a leading expert. General claims with no names, numbers, or examples. | Put the proper noun back. "Microsoft's 2023 Work Trend Index surveyed 31,000 people." Add first-hand detail where you have it. Then open the source and confirm it exists. |
| **Plausible inventions** | Content & evidence | Statistics, paper titles, quotes, DOIs, and legal cases that are wrong, slightly off, or don't exist. The prose doesn't hesitate. | Verify every name, number, quote, and citation against a primary source. If you didn't check it, don't publish it. Asking the model to "be accurate" is not a check. |
| **Em-dash crutch** | Punctuation | Dashes as bridges, asides, and fake suspense, often several per short paragraph. | Never use em-dashes in casual writing or first-person drafts. Use a period, comma, colon, or parentheses instead. Stripping dashes alone doesn't fix the rhythm or the lack of specifics. |
| **Assistant residue** | Assistant residue | "Certainly!", "I'd be happy to", "Here's a comprehensive overview", "Here is the revised version", "As an AI language model", offers to expand. | Delete the wrapper. The deliverable starts at its first real sentence. Never leave the assistant addressing the user inside a document meant for someone else. |

## Imagegen antipatterns

### Contradictions within the image (strongest cues)

Judge each row against the intended style. Exaggerated anatomy or impossible architecture can be deliberate.
| Pattern | Category | What it looks like | Fix | Before | After |
|---|---|---|---|---|---|
| **Malformed hands or limbs** | Anatomy | Extra or fused fingers, impossible joints, limbs that can't connect as shown. | Use a pose reference. Regenerate or redraw the whole hand and wrist together, then check where it meets the arm. Simple or hidden hand poses fail less. | A hand with six tangled fingers. "wizard gesturing while casting a spell" | A believable grip with correctly arranged fingers. "wizard, right hand open palm-forward, left hand closed around staff" + pose reference |
| **Broken facial details** | Anatomy | Teeth merge into lips; eyelids or pupils don't support the gaze. | Correct features against a face reference. Keep natural asymmetry; don't mirror everything. | Teeth extend through the lower lip. | Teeth stay inside the mouth with a clear lip boundary. |
| **Mismatched pairs** | Anatomy / accessories | Earrings that don't match, lenses of different shapes, asymmetric collars, pupils that differ. | Zoom-check every paired item. Inpaint one side to match the other. | Left earring is a hoop, right is a dangling gem. | "matching pair of small gold hoop earrings" + mirror-check eyes, earrings, collar |
| **Impossible grip, contact, or weight** | Physical interaction | Fingers pass through objects, feet hover, heavy objects have no support. | Set contact points and the weight-bearing pose first. Then fix overlap, pressure, and contact shadows. | Fingers penetrate a mug. | Fingers wrap the handle with a plausible thumb position. |
| **Objects melting together** | Boundaries / occlusion | A scarf becomes armor, a strap flows into hair, a sword grows from the hand, an object vanishes behind another and never comes back. | Trace each object's outline. Separate layers and repair overlaps and tangents. | A scarf tail merges into a shoulder plate. | Fabric and armor have distinct edges and a clear overlap. |
| **Nonfunctional construction** | Object design | Hinges, buckles, straps, or controls look plausible alone but form no working object. Folds that go nowhere. | Use construction references. Decide how the object opens, fastens, moves, or bears weight. Delete parts with no job. | A hatch with hinges on conflicting edges. "rogue in detailed leather outfit" | Hinges share one axis, latch opposite. "tunic laced with three leather ties; belt closes with a plain iron ring buckle" |
| **Conflicting perspective** | Geometry | Rigid parts imply different viewpoints. Stairs to nowhere, windows that don't align across floors. | Set a horizon and perspective guides, or use a grey-box 3D blockout as the structure reference. Fix structure before texture. | A desk's drawers recede differently from its top. | All rigid surfaces follow one perspective. Blockout render used as the image-to-image base. |
| **Unexplained light or shadows** | Lighting | Shadows and highlights contradict the light sources. | Sketch the light setup and check each shadow against its source. Multiple lights can legitimately cast multiple shadows. | In a one-lamp scene, a shadow falls toward the lamp. "market street at noon" | The shadow falls away with correct contact and softness. "sun high behind the viewer's left shoulder, short shadows falling forward-right" |
| **Contradictory reflections** | Optics | The reflection shows different features, pose, or placement. | Reconstruct the reflected scene from the mirror's viewpoint. Use a 3D reference for complex cases. | The mirror gives a character an extra accessory. | The reflection has the same accessories in geometrically plausible positions. |
| **Garbled lettering** | Typography | Near-readable words, invented glyphs, smeared "signatures," labels that change spelling. | Prompt for no text. Typeset exact text separately, apply perspective and texture, proofread at delivery size. For runes, design a real glyph set. | A button reads "PLΛY N0VV". "tavern sign reading The Rusty Anchor" | A clean text layer reads "PLAY NOW". "blank wooden sign, no text, no signature" + lettering added in an editor |
| **Repetition errors** | Geometry / counting | Regular parts change shape or count; unrelated parts are cloned (identical leaves, bricks, crowd faces). | Count explicitly. Build regular structures with duplication, vectors, or 3D. Inpaint unwanted clones. Check tiles at 3×3 repeat. | A requested 2×2 fan assembly contains five irregular fans. | Four matching fans on a consistent grid. |
| **Attributes leaking between subjects** | Scene composition | One character inherits another's clothing, color, or gear. | Describe subjects separately and use a layout reference. Edit the affected subject while masking the others. | The blue robot has the red robot's scarf. | Each robot keeps its assigned colors and accessories. |
| **Invented factual details** | Subject accuracy | Convincing but wrong equipment, insignia, diagrams, or historical details. | Verify against authoritative references. Replace exact symbols and diagrams by hand when accuracy matters. | A uniform carries an invented insignia. | The insignia matches the reference in shape and placement. |

GenEval 2's human study supports the last three rows: models particularly struggle with spatial relations, transitive verb relations, and counting, and performance drops as prompts get more compositional.

### Generic or overprocessed look (weaker cues, often deliberate)

| Pattern | Category | What it looks like | Fix | Before | After |
|---|---|---|---|---|---|
| **Waxy or airbrushed skin** | Surface rendering | Uniform smoothness erases the variation the intended realism needs. | Restore tonal and surface variation where the style calls for it. Don't stamp pores uniformly; keep smoothness if the style is stylized. | A realistic portrait that looks like polished wax. | Cheeks, forehead, and lips have distinct, restrained surface qualities. |
| **Same finish on every material** | Materials | Cloth, rubber, stone, and metal share one glossy highlight. | Specify and paint each material's reflectivity, roughness, and edge behavior. | A robot's scarf shines like its visor. | Diffuse fabric scarf; sharp reflections on the visor only. |
| **Detail soup** | Detail / construction | Impressive texture that resolves into meaningless grooves, ornaments, or tangled marks. | Remove detail that doesn't explain form, material, function, or story. Design big shapes before small ones. | "intricate ultra-detailed fantasy armor" → random metallic squiggles everywhere. | "plain dented steel breastplate; one engraved crest on the left pauldron" |
| **Automatic cinematic treatment** | Lighting style | Rim light, fog, sparks, bloom, and shallow focus on every subject. | Choose lighting that fits the scene. Strip effects one at a time and keep only those that earn their place. | "knight in a dungeon, dramatic cinematic lighting" | "lit only by a torch held low in his right hand; everything past 3 meters falls to near-black" |
| **Excessive saturation and contrast** | Color / grading | Competing bright colors, crushed shadows, glow everywhere. | Set a palette and contrast range. Reserve strong accents for important elements. Grade to a shared project LUT. | Every part of an arena glows neon. | Subdued structures frame one clearly colored gameplay objective. |
| **No focal hierarchy** | Composition / depth | Background is as sharp, detailed, and contrasty as the subject, or smeared into generic bokeh. No resting areas. | Set a focal point and plan near, mid, and far planes. Reduce background detail and contrast. Test as a thumbnail. | Wall markings grab attention before the character. | Face and action read first; far planes are pale and low-detail from haze. |
| **Dead-center composition** | Composition | Subject centered and symmetric, facing camera, props evenly spaced, nothing cropped. | Place the subject off-center with a direction, and let the frame crop something. | "a knight standing in a forest" | "knight small in the lower-right third, back to camera, facing a collapsed bridge; ferns cut off by the bottom edge" |
| **No empty space** | Composition (design) | Posters and UI art filled edge to edge; mismatched fonts and styles competing. | Generate only the art. Set type yourself in a design tool with deliberate empty space. | "jazz festival poster with title and dates" | "saxophone silhouette at right, flat navy field on left, no text" + type set in Figma or Affinity |
| **Inconsistent medium** | Style consistency | Painterly areas abruptly meet photographic or plastic ones with no design reason. | Use one style reference. Unify edges, shading, texture scale, and simplification in a paint-over. | A watercolor face on a glossy rendered body. | Both use the same washes, edges, and paper texture. |
| **Style averaging** | Style | The glossy, semi-realistic, high-contrast house look shared by thousands of images. | Name a physical medium and its constraints. Better: use your own art or a licensed style sheet as a style reference. | "epic fantasy warrior, cinematic, trending on artstation" | "gouache on toned paper, visible brush strokes, flat shapes, 4-color palette: ochre, burnt sienna, slate blue, off-white" |
| **Interchangeable faces and designs** | Character design | A cast with near-identical features, proportions, expressions, or silhouettes. | Give each character distinct shape, posture, costume, and expression. Review the cast side by side. | Four heroes differ mostly by hair color. | Each has a recognizable silhouette and facial structure. |
| **Generic staging, empty intent** | Narrative / art direction | Polished subject posing in a nice setting; eyes looking at nothing; blank expressions in a chaotic scene. | Define what is happening and which visible details show it. Set each figure's eyeline, action, and emotion. | "a cool mechanic in a futuristic room" | A mechanic braces a failing hatch while water reaches the workbench; her eyes on the hatch seal. |

### Consistency between images (sheets, comics, game assets)

| Pattern | Category | What it looks like | Fix | Before | After |
|---|---|---|---|---|---|
| **Identity changes between images** | Character consistency | Face, costume, proportions, or signature features drift between scenes. | Approve a canonical reference and a style bible (palette, line weight, proportions, light direction). Compare every output against a short list of fixed features. Keep a rejection board. | A robot's narrow visor becomes two round eyes. | Visor shape and helmet proportions stay constant. |
| **Contradictory front, side, back views** | Multiview geometry | Views describe different objects: parts move, resize, or reattach. | Check corresponding landmarks across views. For strict accuracy, render views from one 3D model. | The side view relocates a backpack mount. | All views show the same mount and attachment points. |
| **Details flicker across frames** | Animation continuity | Features, accessories, or shading change independently of motion. | Use a stable model or rig. Overlay frames and repair inconsistent shapes. | A helmet vent changes every walk frame. | The vent stays fixed while the character moves. |
| **Fake pixel art** | Pixel art | Mixels, soft anti-aliased edges, off-grid pixels, palette drift. | Pick grid and palette before generating. Snap to grid, quantize to palette, hand-fix clusters at native size. Review with nearest-neighbor scaling. | "pixel art knight sprite" | "32×32 pixel art knight, 16-color palette, 1-pixel dark outline, hard edges, no anti-aliasing" + Pixel Snapper or Pixel Refiner + hand cleanup in Aseprite |

1. **Define the intended result:** medium, subject, composition, material treatment, viewing size. "Less AI-looking" doesn't say which decisions to change.
2. **Start with a short prompt and references.** Add constraints only to fix failures you observed. Avoid conflicting style words.
3. **Control structure before polish.** Use a sketch, composition reference, 3D blockout, or ControlNet-style edge, depth, or pose inputs when placement matters.
4. **Repair locally.** Fix the defective region, then check its edges and surroundings. Build exact lettering and regular geometry by hand.
5. **Review at three scales:** thumbnail for composition, delivery size for readability, full resolution for artifacts. For game art, also test against real gameplay backgrounds.

Grain, scratches, and "handmade" texture don't repair a broken object, and they can damage clean stylized art that already works.

### Image tools

- Use [openai/gpt-image-2.6-sunburst](https://openrouter.ai/openai/gpt-image-2.6-sunburst), [openai/gpt-image-2.6-flare](https://openrouter.ai/openai/gpt-image-2.6-flare), [microsoft/mai-image-2.6](https://openrouter.ai/microsoft/mai-image-2.6), [microsoft/mai-image-2.7](https://openrouter.ai/microsoft/mai-image-2.7), [krea/k3-edit](https://openrouter.ai/krea/k3-edit), and [google/gemini-nano-banana-3](https://openrouter.ai/google/gemini-nano-banana-3) via [openrouter](https://openrouter.ai/docs/guides/overview/multimodal/image-generation) OPENROUTER_API_KEY to create and edit images. Use a bakeoff comparing each to assist in deciding which to use. The bakeoff should test the imagegen tools ability to create and edit a character, an object, and an environment.

<!-- vale on -->
<!-- shared-instructions:end -->
