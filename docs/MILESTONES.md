# Development milestones

Build a complete playable game with representative content before producing the full catalog. By the end of Phase IV, routine additions should need definitions, writing and assets, with their integration handled by existing systems.

Choose independent work from [feature dependencies](FEATURES.md). The IDs below group features for integration. Check each scenario only after it works end to end. Keep pending owner reviews open while other work continues. [Dev Ideas](DEV_IDEAS.md) links describe candidate extensions. Their specific examples and unresolved rules remain owner decisions.

## Phase I — Technical foundations

### M00 Prototype foundation
[World foundations](FEATURES.md#world-and-character-foundations) · BASE-01 through BASE-10
- [x] `BASE-11` Playtest foundation in Godot and record defects or acceptance

### M01 Technical character foundation
TECH-01 · CHAR-02 · CHAR-04 · CHAR-05
- [ ] Explore the village, switch visuals and traverse slopes, stairs, walls, water and ledges. Review movement and camera feel with the owner.

## Phase II — Ordinary village gameplay

### M02 Meet someone
[Interaction](FEATURES.md#interaction-and-persistent-state) · UI-01 · INT-01 · SLICE-01/02 · TEXT-01/02/05/06
- [ ] Approach one of two placeholder elk, respond, leave and return. Only that elk recalls the choice. Cancel with either input scheme and regain control.
- Try [praise](DEV_IDEAS.md#characters-and-village-life) and a [skippable gesture](DEV_IDEAS.md#character-expressiveness) with sample text. Author bulk dialogue after the conditions and presentation work.

### M03 Build a lasting relationship
SOC-01 · SOC-03 · TECH-02 · WORLD-07 · HOME-01
- [ ] Save, reload, move a resident out and invite them back. A remembered grievance, relationship and dialogue history survive. Upgrade a starter home while occupied.
- Use two members of one species to test [individuality](DEV_IDEAS.md#villager-collectibility). Keep ordinary invitations independent of cult recruitment.

### M04 Live in a village
VILL-01/02/03/05 · SOC-02 · ITEM-01 · FURN-01 · ECON-01 · REQUEST-01/02
- [ ] `VILL-04` Playtest 3–5 residents following routines, gathering, trading, reacting to gifts and maintaining relationships. Change clothes and furnish a home.
- [ ] Have a neighbor [initiate a request](DEV_IDEAS.md#villager-depth-and-agency). Compare refusal with acceptance and later fulfillment across a reload. Try a deadline only after clock rules exist.
- Show an item without gifting it. This supports the [fish reaction](DEV_IDEAS.md#characters-and-village-life) without requiring a fishing system. Test one incidental reaction with no progression reward.

## Phase III — Systemic integration

### M05 Recruit, pray and repay
[Cult systems](FEATURES.md#cult-and-social-systems) · PATRON-01/02/03 · SLICE-03/04/05/06 · QUAL-01
- [ ] `SLICE-07` Playtest a complete talk → recruit → pray → repay loop with the pond, quota and patron response. Verify the resulting save.
- [ ] WISH-01 · After direct repayment works, test [shared prayer and an item wish](DEV_IDEAS.md#shared-and-answered-prayers). Ordinary gifting can earn separate credit exactly once. Leave presentation and reward values adjustable.

### M06 Manage a cult
SOC-04/05/08 · PATRON-06 · CULT-01/02
- [ ] Recruit through different approaches, assign a job, hold a ritual using ordinary attendance and customize a uniform. Compare follower and nonmember responses.

### M07 Navigate a society
SOC-06/07 · ECON-02/03/04 · QUAL-02
- [ ] Replay one [dispute](DEV_IDEAS.md#interpersonal-conflict-and-mediation) with mediation and inaction. Compare the participants and an informed friend. Test business contributions, coercion and a viable alternative.
- Extend to incompatible wishes after WISH-01. Try a remembered letter reaction separately from deciding how to interpret free text.

### M08 Change the village
WORLD-04/05
- [ ] Test approved traversal, forest and death rules. Change the environment, reload and verify homes, routes and interactions still work.
- Reuse REQUEST-01 for a [site complaint](DEV_IDEAS.md#villager-depth-and-agency) once placements have stable references. Use a marker until a crossing type is chosen.
- Resolve [open questions](DEV_IDEAS.md#open-design-questions) as needed. Set clock and prayer rules before penalties, generation scope before scaling construction, and narrative decisions before final writing.

## Phase IV — Content production readiness

### M09 Prove progression and authoring
[Production tools](FEATURES.md#production-and-release) · PATRON-04/05/07/08 · EVENT-01 · TOOLS-01/02
- [ ] Play both paths to a placeholder ending. Switch patrons, refuse a demand and verify consequences across a reload. Test identity continuity through any approved condition changes.
- Consider [patron interference](DEV_IDEAS.md#patron-interference) only after restoration works. Test whether targeting a favorite discourages conversation before committing to that rule.
- [ ] Add a second example of each supported content type through its documented workflow without editing gameplay code. Verify examples appear in the correct UI, work in play and survive save upgrades.
- [ ] Run reference checks, dialogue coverage and representative volume tests. Trace a failed condition, correct a broken definition and reload an older village with its relationships and furniture intact.

| Production trial | Evidence of reuse |
|---|---|
| Villager and compatible model | Change individual preferences, schedule, head and appearance. Reuse movement, emotes and clothing. |
| Dialogue and event | Add a remembered choice and a later conditional callback. Check fallback, repetition and reachability. |
| Object, furniture and clothing | Register a variant. Buy or gift it, then place and use it or equip it as appropriate. |
| Request, ritual and patron | Combine existing conditions, attendance, actions and outcomes. Verify costs and rewards apply once. |

If an example needs a new behavior, add the missing capability to FEATURES and repeat the trial before scaling that content type.

## Phase V — Creative production and release

### Populate the game
WORLD-01/02/03 · CHAR-01/03/06 · TEXT-03/04
- [ ] Integrate final models, outfits, objects, environment, audio, villager voices, flavor text and patron stories. Check variety and coverage against real play.
- Owner art and writing can proceed throughout. Test representative finished assets early for attachment fit, body sizes, legibility and movement. Keep placeholders available for independent development.

### M10 Release readiness
WORLD-06 · QUAL-04/05
- [ ] `QUAL-03` Regression playtest across input, camera, terrain and gameplay. Review balance, accessibility, social and debt feedback and performance in a populated save. Validate a playable export.
