# It Game

<!-- mirror:pitch -->
<a id="shared-pitch"></a>

> An *Animal Crossing* × *Cult of the Lamb* **debt-em-up**. You owe your soul to a malevolent patron. Build a following in a small village, generate prayers and decide whether to free yourself or become more deeply entangled.

<!-- links -->
[Source · docs/DESIGN.md](docs/DESIGN.md#shared-pitch) · [README.md](README.md#shared-pitch)
<!-- /shared -->

[Design](docs/DESIGN.md) · [Milestones](docs/MILESTONES.md) · [Features](docs/FEATURES.md) · [Dev Ideas](docs/DEV_IDEAS.md) · [Technical index](docs/TECHNICAL.md) · [Workflow](docs/WORKFLOW.md) · [Skills](docs/SKILLS.md)

## Run

1. Install standard [Godot](https://godotengine.org/download) matching `config/features` in [project.godot](project.godot).
2. Clone the repo, import that file and press F5. See the in-game hint and the project's Input Map for controls.

## Headless tests

<!-- source:headless-tests -->
<a id="shared-headless-tests"></a>

> - Import a fresh checkout with `godot --headless --editor --import`.
> - Run a suite with `godot --headless --fixed-fps 60 -s res://tests/<test>.gd`.
> - Run them all, or some by name, with `tools/run_tests.sh` (set `GODOT` to the binary). The whole suite takes about a minute.

<!-- links -->
[Source · README.md](README.md#shared-headless-tests) · [docs/TECHNICAL.md](docs/TECHNICAL.md#shared-headless-tests)
<!-- /shared -->

## Authoring

[Maps](assets/maps/README.md) · [Models and other assets](assets/models/README.md) · [Villagers](data/villagers/README.md) · [Dialogue and coverage](data/dialogue/README.md)
