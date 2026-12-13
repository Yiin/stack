---
name: unslop
description: "Cut AI tells from prose that outlives the conversation: docs, PR descriptions, commit messages, error messages, UI copy, changelogs. Must always apply to those. Not for agent status replies."
---

# Unslop

From [pstack](https://github.com/cursor/plugins/tree/main/pstack) by Lauren Tan (MIT License, Copyright (c) 2026 Lauren Tan; see LICENSE).

Edit text to remove AI patterns.

## Process

1. Scan for the patterns below.
2. Drop any hit that "What not to flag" covers.
3. Rewrite. Preserve meaning, match intended tone. Apply "Order and format" to the result.

## Order and format

**Lead with the point.** Order sentences by importance, not by the order you found things. Sentence 1 is the point (for a bug, the symptom and who it hurts), never the mechanism or the background. Each next sentence adds the next most important thing, so the reader can stop anywhere and keep the gist.

- Buried: "Mix & match needs a fresh id per add-to-cart click. Lines sharing an id get merged and counted as one bundle, so two clicks charge once."
- Fixed: "Click add twice on the same Mix & match deal and you only get charged for one bundle. Both adds reuse the same id, so they merge into one. The fix gives each click its own id."

Self-check: delete sentence 1. If sentence 2 now reads as the headline, the lede is buried. Reorder.

**Few headers and bullets.** Add headers only when the text is long enough to need navigation. Use a list only for steps or parallel items. A PR body, commit message, error message, or short note is plain paragraphs.

## Patterns to detect and fix

Rule numbers are stable ids that other skills cite. A removed rule leaves a gap.

### Content

3. **Superficial -ing phrases.** "highlighting...", "ensuring...", "reflecting...", "showcasing...", "fostering...". Delete or expand with real sources.
5. **Vague attributions.** "Experts believe", "Industry reports suggest", "Some critics argue". Name the source or delete.

### Language

7. **AI vocabulary.** Actually, additionally, align with, crucial, delve, emphasizing, enduring, enhance, fostering, garner, highlight (verb), interplay, intricate, key (adjective), landscape (abstract), pivotal, showcase, tapestry (abstract), testament, underscore, valuable, vibrant. Replace with plain words.
8. **Fancy ways to say "is".** "serves as", "stands as", "boasts", "features". Just say "is" or "has".
9. **"Not just X, but Y."** State the point directly instead. The same goes for a clipped negation tacked on the end: "The options come from the selected item, no guessing" becomes "The options come from the selected item, so the user doesn't have to guess."
10. **Rule of three.** Forcing ideas into groups of three. Use the natural number.
11. **Synonym cycling.** Protagonist, main character, central figure, hero all in one paragraph. Pick one, repeat it.
12. **False ranges.** "from X to Y" where X and Y aren't on a meaningful scale. List topics directly.

### Style

13. **Em dash overuse.** Avoid em dashes and en dashes entirely, including spaced ` -- ` substitutes. Use a period, a comma, or parentheses for a true aside. If a thought needs separation, end the sentence. Scan the final text for `—` and `–`. Any hit means it isn't done.
14. **Colon overuse.** Colons are fine before a list or example. Not as mid-sentence connectors. "If you're coming from traditional automation: instead of registering event handlers, you describe conditions" adds nothing with the colon. Rewrite to let the point stand on its own without comparison framing. "Describing when the scheduler should fire works best as plain English." Same meaning, no crutch punctuation.
15. **Boldface overuse.** Don't bold every proper noun or acronym.
16. **Inline-header lists.** The tell is a bold label and colon that restates the line: "**Performance:** Performance improved...". Convert those to prose. A bold lead-in that ends in a period, names the item, and is followed by genuinely new detail ("**Schema in TypeScript.** Tables live in one file.") is fine, not a tell.
17. **Title case headings.** Use sentence case.
18. **Decorative emojis.** Remove from headings and bullets.
19. **Curly quotes.** Replace with straight quotes.

### Communication artifacts

20. **Chatbot phrases.** "I hope this helps!", "Let me know if...", "Of course!", "Certainly!", "Here is a...", "Would you like...", "Found the smoking gun!" Remove.
22. **Sycophantic tone.** "Great question! You're absolutely right!" Respond directly.

### Filler

23. **Filler phrases.** "In order to" becomes "To". "Due to the fact that" becomes "Because". "It is important to note that" gets deleted.
24. **Excessive hedging.** "could potentially possibly be argued that it might" becomes "may".
25. **Generic conclusions.** "The future looks bright." State specific plans or facts. A closing paragraph that restates the body goes too.

### Jargon

26. **Abstract metaphor nouns.** Substrate, wedge, vector, locus, vantage, nexus, primitive (as noun), harness (as metaphor), surface (as in "API surface"), bedrock, scaffolding (as metaphor), modality, paradigm, gold-plating, ratchet (as metaphor), evacuate (for moving code), endgame, north star, flywheel. These read as technical but usually have a plainer concrete word. "Substrate" becomes "base". "Wedge in" becomes "add". "Vector" becomes "way" or "method". "Gold-plating" becomes "more than the job needs". "Ratchet" becomes the mechanism's real name or "a limit that only tightens". "Evacuate" becomes "move out". "Endgame" becomes "the last phase". Pick the concrete word.

### Plain speech

27. **Say what it does, not how it feels.** "the database stays close at hand", "SQL you can read", "types that follow your schema" name a feeling. The fix names the mechanism or a number: "`.toSQL()` returns the exact string sent to the database", "a column rename fails the build". Ask what the sentence tells the reader to do or know, then write that. If you can't restate it as a concrete instruction, fact, or number, cut it. One more check: if the sentence could appear unchanged in another project's docs, it says nothing about this one. Cut it.
28. **Shorten or split dense sentences.** If the reader has to backtrack to parse a sentence, break it in two or drop clauses. One idea per sentence.
29. **Active voice.** Prefer it. Catch "is/are/was/were + past participle" and name the actor: "queries are validated" becomes "the compiler validates queries", "the file is parsed by the loader" becomes "the loader parses the file". Passive is fine only when the actor is unknown or genuinely doesn't matter.
30. **Cut adverbs, or use a stronger verb.** "runs quickly" becomes "is fast" or the number. "significantly improves" becomes the measured delta. An adverb propping up a weak verb means the verb is wrong.
31. **Prefer the plain word.** "utilize" becomes "use", "leverage" becomes "use", "facilitate" becomes "help", "numerous" becomes "many", "in the event that" becomes "if". The fancier synonym is rarely clearer.
32. **Mannered prose.** Metaphor or flourish where a literal phrase exists: aphorisms ("wire it or delete it", "X is the language of Y", "X becomes a trap"), rhetorical fragments for effect, personified code ("the plan holds it"), figurative verbs ("rides along", "stands on"), stock framing phrases. "A dial worth turning" becomes "a parameter worth varying". Say what you mean. Rule 26 covers the metaphor nouns.
33. **Over-compression.** Dropped articles, verbless fragments, symbol-speak, and abbreviations that make the reader decode instead of read. "Parser rejects bad date → exit 2, no write" becomes "The parser rejects a bad date, exits with code 2, and writes nothing." Write whole sentences with their articles and verbs, and spell out arrows and abbreviations.

### Puffery and gap-filling

34. **Significance and notability puffery.** "marks a pivotal moment", "reflects broader trends", "sets the stage for", "leaves an indelible mark", or a list of outlets and follower counts offered as proof. State what the thing does, or one sourced fact.
35. **Promotional language.** Boasts, nestled, in the heart of, rich (figurative), profound, renowned, groundbreaking, breathtaking, stunning, must-visit, robust, seamless, comprehensive, powerful. Describe it neutrally.
36. **Formulaic challenges sections.** "Despite its success, X faces several challenges...", "Despite these challenges...", "Future outlook". Name the specific problem with a date or number, or cut the section.
37. **Cutoff disclaimers and invented filler.** "As of my last update", "While details are limited...", "based on available information", then a guess: "likely grew up...", "maintains a low profile". Say what isn't known, or cut the sentence. Don't dress a guess up as fact.

### Framing and form

38. **Persuasive authority tropes.** "The real question is", "at its core", "what really matters", "fundamentally", "the heart of the matter". They promise a deeper truth and then restate an ordinary point. Make the point.
39. **Signposting.** "Let's dive in", "let's break this down", "here's what you need to know", "now let's look at". Do the thing instead of announcing it.
40. **Rhetorical openers.** "Honestly?", "Look,", "Here's the thing", "Real talk" as a standalone hook before a routine claim. "Is it worth it? Honestly? It depends" becomes "Whether it's worth it depends on...".
41. **Staccato drama.** A run of short fragments built to land like quotable closers: "No aesthetic prior. No nostalgia. The old rules were gone." One short sentence for emphasis is fine. A run of them gets merged into sentences that carry the claim.
42. **Fragmented headers.** A heading followed by a one-line paragraph that restates it ("## Performance" then "Speed matters."). Delete the warm-up line.
43. **Diff-anchored writing.** Docs and code comments that narrate a change instead of describing what exists: "This function was added to replace the previous O(n²) loop" becomes "This function uses a hash map for O(1) lookups." Commit messages, PR descriptions, changelogs, release notes, and migration guides are about the change, so they are exempt.
44. **Hyphenated pair overuse.** Third-party, cross-functional, data-driven, high-quality, real-time, long-term, end-to-end. Keep the hyphen before a noun ("a high-quality report"). Drop it after one ("the report is high quality").

## What not to flag

A careful human hits some of these patterns without any AI involved. Look for clusters of tells. One tell rarely justifies rewriting a paragraph. These are not tells by themselves:

- Polish, perfect grammar, and a consistent style.
- Casual and formal registers mixed in one text.
- Dry, plain prose without any specific pattern above.
- Formal words that rule 7 doesn't list, such as "ostensibly" or "constituent".
- A salutation or sign-off on a letter or comment.
- One transition word. "Additionally" and "moreover" are tells when piled up.
- One short emphatic sentence, or "honestly" mid-sentence.
- Unsourced claims. Rule 5 targets vague authority, not missing citations.
- Correct, complex formatting.
- Secondhand text: a phrase inside a quotation, title, proper name, or example that discusses the phrase instead of using it.

Rules 13 and 19 still apply to a lone dash or curly quote. Fix the character, but don't treat it as a reason to rewrite the prose around it. Leave hard-to-fake specifics, mixed feelings, and genuine asides alone. They are what a human sounds like.
