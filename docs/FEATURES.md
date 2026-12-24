# Feature dependencies

Read **Requires** as direct prerequisites. Independent work can overlap. Dash means none listed. ✓ verified, ○ open. [Milestones](MILESTONES.md) track integration. Initial BASE status reflects source review through `7400e17`.

## World and character foundations
| Done | Feature | Requires | Verify |
|---|---|---|---|
| ✓ | `BASE-01` | — | Godot project and greybox village |
| ✓ | `BASE-02` | BASE-01 | Camera-relative movement, sprint and controller bindings |
| ✓ | `BASE-03` | BASE-02 | Rotatable orthographic camera and pixel-snapped follow |
| ✓ | `BASE-04` | BASE-01 | Low-resolution 3D rendering with separate full-resolution UI |
| ✓ | `BASE-05` | BASE-04 | Tiny-globe visual curvature with flat physics |
| ✓ | `BASE-06` | BASE-01 | Painted tile map, heights, ramps, cliffs, water and collision |
| ✓ | `BASE-07` | BASE-06 | Seeded lake, shoreline and conifer forest with village exclusions |
| ✓ | `BASE-08` | BASE-07 | Tree occlusion fade |
| ✓ | `BASE-09` | BASE-06 | Wading, drowning, fade and respawn |
| ✓ | `BASE-10` | BASE-06 | Runtime tile editing and terrain rebuild API |
| ✓ | `TECH-01` | BASE-02 | Separate movement/NPC logic and collision from replaceable visuals. Prove model swapping without gameplay changes. |
| ✓ | `CHAR-02` | TECH-01 | Define provisional body-part/rig conventions, modular head and attachment points using placeholders. Validate with final art later. |
| ✓ | `CHAR-04` | CHAR-02 | Build repeatable GLB import, visual assembly and animation transitions using a disposable test rig. |
| ○ | `CHAR-05` | CHAR-04, BASE-03, BASE-06 | Tune movement, turning, collision and camera. Review wading, wall bumps and ledge balance with the owner when available. |

## Interaction and persistent state
| Done | Feature | Requires | Verify |
|---|---|---|---|
| ✓ | `TEXT-02` | — | Context conditions and variations keyed to relationships and events |
| ✓ | `TEXT-06` | TEXT-02 | Run the [dialogue coverage auditor](DIALOGUE_COVERAGE.md) independently of runtime UI and art. |
| ○ | `SOC-01` | — | Keep stable villager IDs (built) and configure personality traits beyond the current ID. |
| ✓ | `TECH-02` | BASE-06 | Extend versioned villager saves to world state. Round-trip stable IDs and migrate an older save. |
| ○ | `TEXT-01` | — | Load editable dialogue, item and patron text by stable ID. Sample dialogue data already exists. |
| ○ | `TEXT-05` | TEXT-01 | Report missing IDs, conditions and references with the offending source. Extend dialogue checks to new catalogs. |
| ○ | `UI-01` | BASE-04 | Share menu focus, navigation, confirm, cancel and input restoration across mouse, keyboard and controller. |
| ○ | `INT-01` | UI-01 | Target one nearby interaction, show its prompt and lock gameplay input until exit. |
| ○ | `SLICE-01` | INT-01, TECH-01 | Interact with a placeholder spawned from an existing catalog ID. Retain that identity across visual swaps. |
| ○ | `SLICE-02` | SLICE-01, TEXT-01, TEXT-02 | Present a line and choices, remember a response once and resume control. An optional emote can be skipped. |
| ○ | `SOC-03` | SOC-01 | Define directional opinions, loyalty and fear over existing persistent relationships. Recall a positive interaction or grievance after return. |
| ✓ | `WORLD-07` | TECH-02 | Place, rotate and remove persistent tile footprints. Restore blocked cells and collision from stable object IDs. |
| ○ | `WORLD-08` | — | Go through a house door with the action button, or as a wisp, into its cutaway interior and walk back out by the doormat, with a dip to black. Basic room built and tested. Furniture, per-house rooms, saves and owner review remain. |
| ✓ | `WORLD-09` | BASE-03, BASE-04, BASE-10, WORLD-07 | Zoom out over the live 3D world with flat shading and coarse pixels. Read terrain height, crossings and water depth. Track the Imp and active villagers by live pins. |
| ○ | `HOME-01` | TECH-02, WORLD-08 | Move an existing resident, replace or upgrade their house and edit its interior without resetting history or requiring departure. |
| ✓ | `VILL-01` | — | Read local time and date, adjust time through the debug menu and measure absence from UTC logout or the last checkpoint. |
| ○ | `LIGHT-01` | VILL-01 | Light the world by local time with a moving sun and moon: overcast late night to late morning, clear afternoons, dusk gold to purple, lanterns at night. Built and following the clock; looks await approval. |
| ○ | `SOC-02` | VILL-01, BASE-06, TECH-01 | Follow a daily schedule, navigate around obstacles and recover when a route changes. |
| ○ | `PLACE-01` | WORLD-07, TECH-01 | Confirm or cancel a tile preview with blocked feedback and the Imp’s channel pose. The mouse or left stick moves it, over cliffs too. Cube tested. Rotation, a check on a real controller and owner review remain. |
| ○ | `PLACE-02` | PLACE-01, BASE-03 | Place structures from a pannable, tiltable map overlook with the Imp hidden. Sunken structures cut persistent terrain holes. Clicking shoos villagers off the site. On a controller the preview stays mid-view. Test pond tested. Rotation, a check on a real controller and owner review remain. |
| ○ | `ITEM-01` | — | Both stash actions use registered stick and cube IDs. Variants and inventory operations (add, inspect, transfer, save without duplication) remain open. |
| ○ | `ITEM-02` | CHAR-02 | Action button holds, then uses. Pick-up button drops, or stashes (gone; no inventory yet): the Imp in his face, large things as a void blanket; villagers in a pocket, large things shrunk. The stick pokes: a villager jolts, stares, and for 10 s swats pokes it sees (proposal). Not saved. |
| ○ | `EMOTE-01` | CHAR-04, BASE-02 | Hold or tap the emote button (D-pad up; B or a wheel click) to pick an emote: a radial on a gamepad (flick the stick), a drum on mouse and keyboard (scroll, then Space). Placeholder set and look (proposal). |
| ○ | `ABIL-01` | EMOTE-01, PLACE-01 | Ability picker and quick cast work mid-run. Subjugate or cleanse the nearest villager, place a block, or cross rivers and cliffs as a wisp. The placeholder map fades during movement while the shortcut stays visible. Set, reach and look are proposals. |
| ○ | `VILL-02` | ITEM-01, SLICE-02, SOC-01 | Give and receive gifts with preference reactions. Showing an item leaves ownership unchanged. |
| ○ | `VILL-03` | CHAR-02, ITEM-01 | Equip, swap and restore compatible placeholder clothing through attachments. |
| ○ | `FURN-01` | ITEM-01, HOME-01, WORLD-07, UI-01, PLACE-01 | Place, rotate, use and remove furniture. Check footprints and restore the same layout after loading. |
| ○ | `ECON-01` | ITEM-01, VILL-01 | Model business owners, sales and income. Verify an item purchase transfers funds and stock once. |
| ○ | `VILL-05` | SOC-02 | Schedule an ordinary gathering, track attendance and complete it with placeholders. |
| ○ | `REQUEST-01` | SLICE-02 | A resident initiates a request. Decline or accept, reload pending work and link a single resolution to the promise. |
| ○ | `REQUEST-02` | REQUEST-01, VILL-02 | Match a gift to its intended recipient and exact requested item. Leave the request open on a mismatch. |

## Cult and social systems
| Done | Feature | Requires | Verify |
|---|---|---|---|
| ○ | `PATRON-01` | VILL-01 | Decide how days, quotas, deadlines and prayer resources work |
| ○ | `SLICE-04` | BASE-10, SLICE-02, PLACE-02 | Place the Abyssal One's pond and receive patron dialogue |
| ○ | `SLICE-03` | SLICE-02 | Recruit a resident and retain membership for the session independently of residency. |
| ○ | `SLICE-05` | SLICE-03, PATRON-01 | Produce and collect or credit a prayer. Show immediate feedback independently of animation playback. |
| ○ | `SLICE-06` | SLICE-04, SLICE-05 | Track a prayer quota, submit payment and show the patron's response |
| ○ | `PATRON-02` | SLICE-06 | Debt progression and missed-payment consequences |
| ○ | `PATRON-03` | PATRON-01 | Define and implement the role of souls in repayment |
| ○ | `QUAL-01` | TECH-02, SLICE-06, SOC-03 | Round-trip world, residents, relationships, membership, prayer and debt together. Check migration and reloading near payment. |
| ○ | `WISH-01` | REQUEST-02, QUAL-01 | Let a villager lead prayer and name an exact item. A matching gift fulfills the wish once. Verify wrong variants, skipped effects and reloads. |
| ○ | `SOC-04` | SLICE-03, SOC-03 | Recruitment and indoctrination through distinct optional approaches |
| ○ | `SOC-05` | SOC-03, SLICE-03 | Benevolent and abusive interactions with meaningful consequences |
| ○ | `PATRON-06` | SLICE-03, SOC-02 | Follower roles, jobs and cult functions |
| ○ | `CULT-01` | VILL-05, SLICE-05 | Implement rituals using the ordinary gathering/attendance system (VILL-05). |
| ○ | `CULT-02` | VILL-03 | Design and paint cult uniforms using the clothing customization system. |
| ○ | `SOC-08` | CULT-02, SLICE-03 | Cult outfits influence followers and nonmembers differently |
| ○ | `SOC-06` | SOC-03 | Combine initial compatibility with changing relationships, gossip and reactions. Verify that only informed villagers respond. |
| ○ | `SOC-07` | SOC-06 | Reproduce a dispute, intervention and inaction. Track both participants and a third party. Preserve grudges across voluntary departure and return. |
| ○ | `ECON-02` | ECON-01, SLICE-03 | Recruitment-based business contributions |
| ○ | `ECON-03` | ECON-02, SOC-05 | Racketeering and extortion with economic and social consequences |
| ○ | `ECON-04` | ECON-03 | Economic balance and viable alternatives to coercion |
| ○ | `QUAL-02` | SOC-07, ECON-04, PATRON-02 | Repeatable tests for social rules, economy and progression |
| ○ | `WORLD-04` | BASE-09 | Decide forest access, traversal options and death consequences |
| ○ | `WORLD-05` | WORLD-04, BASE-10, TECH-02, SOC-02 | Implement agreed building and terrain interactions beyond the pond. Save changes and refresh affected routes. |
| ○ | `PATRON-04` | PATRON-02 | Configure demands, personalities, homes and perks. Test accepting and refusing a demand. |
| ○ | `PATRON-05` | PATRON-04 | Select a second configurable patron. |
| ○ | `PATRON-07` | SLICE-03 | Support zombie livestock cultists under owner-approved rules. Preserve identity and memories across changes of condition. |
| ○ | `PATRON-08` | PATRON-02 | Reach freedom and deeper entrenchment through test choices and trigger the corresponding placeholder endings. |

## Production and release
| Done | Feature | Requires | Verify |
|---|---|---|---|
| ○ | `EVENT-01` | TEXT-05, TECH-02 | Configure triggers, conditions and existing actions by ID. Record completion and prevent a one-time event firing again after reload. |
| ○ | `TOOLS-01` | TEXT-05, TEXT-06 | Provide documented examples, validation, preview and state inspection for supported content. Catch broken references before play. |
| ○ | `TOOLS-02` | TOOLS-01, QUAL-01 | Load representative catalogs at projected scale. Check import, lookup, save migration, performance and missing assets. |
| ○ | `WORLD-01` | — | Define final player appearance and Blender workflow. |
| ○ | `CHAR-01` | WORLD-01 | Model and texture one reusable body and the player in Blender. |
| ○ | `CHAR-03` | CHAR-01, CHAR-04 | Create idle, walk and run animations. Prove reuse with a second character. |
| ○ | `CHAR-06` | CHAR-03, VILL-03 | Integrate owner-created models and animations. Validate the rig, clothing fit and final movement feel. |
| ○ | `WORLD-02` | CHAR-02 | Villager models, animation and cultist clothing assets |
| ○ | `WORLD-03` | — | Village props, buildings, environment art and audio |
| ○ | `TEXT-03` | TEXT-01, SOC-01 | Author villager identities, voices and flavor text |
| ○ | `TEXT-04` | TEXT-01, PATRON-04 | Author patron dialogue, lore and narrative progression |
| ○ | `WORLD-06` | UI-01, SLICE-06, SOC-03 | Final UI, readability and feedback for social and debt systems |
| ○ | `QUAL-04` | TOOLS-02, WORLD-06 | Balance, performance and accessibility review |
| ○ | `QUAL-05` | QUAL-04 | Export and validate a playable distribution build |
