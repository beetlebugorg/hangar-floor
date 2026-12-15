# The next Hangar Floor (v2)

Version 1 of the page (`assets/site/`, `references/data-shapes.md`) still works. Version 2 is the plan for the next page. The Chronicler crew owns it.

## The style

- **Aviation.** The project is a hangar. Work items are aircraft. A land is a takeoff. A red `main` is a ground stop. Crews and workers are the ground crews. Use the theme in the labels, not in place of the facts: each number keeps its plain name in a tooltip or a second line.
- **8-bit.** A crisp pixel look: a small fixed palette, pixel fonts for the headings, a readable font for the text, hard edges. No glow and no gradients.
- **Metrics heavy.** Most of the page is numbers and small charts: lands per hour, time from push to land, the gate state and its history, the queue size of each session, the speed ledger (geometric mean over time), the suite pass counts, and the cloud spend of the day for each agent.
- **Learning cards.** Short cards that explain one part of the work model each: what the lander does, why a red `main` freezes, what a before/after table proves. A new reader learns the process from the page.

## The sections

1. **The tower.** The state of `main`: the gate lamp, the freeze state, the last land, the last green commit.
2. **The runway.** The `land/` branches that wait, and the lands of the last hours.
3. **The crews.** One card for each worker and crew: its persona, its current item, its next items, its last report line.
4. **The instruments.** The metrics and the charts of the list above.
5. **The radio.** The events: each land, each red and green, each decision, each question.
6. **The briefing room.** The questions for the owner, with options. The owner answers on the page when the page has a data store.
7. **The learning cards.**

## The data

- **Data files feed the page.** The tick, the lander, the gate, the speed ledger, and the spend report write data files. The page reads them. Nobody edits the page by hand to show a number.
- **One file for each source,** with a stated shape: events, queues, gate history, ledger rows, spend rows, questions.
- **Times come from the system clock.**
- **The tick writes the page data** when something changed, not on a fixed schedule.

## What the page never shows

No secret, token, account id, host name, internal path, name of a private repo, security finding, or private plan of the owner. A public copy of the page drops the cloud spend detail and the private notes.
