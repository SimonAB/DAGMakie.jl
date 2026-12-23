# DAGMakie.jl

[![CI](https://github.com/SimonAB/DAGMakie.jl/actions/workflows/CI.yml/badge.svg)](https://github.com/SimonAB/DAGMakie.jl/actions/workflows/CI.yml)
[![DOI](https://zenodo.org/badge/DOI/10.5281/zenodo.21703327.svg)](https://doi.org/10.5281/zenodo.21703327)
[![Docs](https://img.shields.io/badge/docs-dev-blue.svg)](https://simonab.github.io/DAGMakie.jl/dev/)
[![codecov](https://codecov.io/gh/SimonAB/DAGMakie.jl/branch/main/graph/badge.svg)](https://codecov.io/gh/SimonAB/DAGMakie.jl)
[![Aqua QA](https://raw.githubusercontent.com/JuliaTesting/Aqua.jl/master/badge.svg)](https://github.com/JuliaTesting/Aqua.jl)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](https://opensource.org/licenses/MIT)

Part of the [Causal Dynamics of Complex Systems (CDCS)](https://simonab.github.io/cdcs/) Julia package ecosystem. An early draft of [*Causal Dynamics of Complex Systems*](https://simonab.github.io/causal-dynamics-book/) uses the packages as a pedagogical implementation.

DAGMakie brings published causal-diagram conventions into Julia’s Makie plotting ecosystem. See [Related literature and software](#related-literature-and-software) for the sources behind those conventions and the tools that informed the design.

DAGMakie plots directed acyclic, directed cyclic, and mixed causal graphs with
Makie, building on [GraphMakie.jl](https://github.com/MakieOrg/GraphMakie.jl).
Defaults omit axes and grids; node types follow common causal-diagram
conventions (observed, latent, treatment, outcome), with helpers for bidirected
confounding, path highlighting, and display-only `do(·)` surgery.

**Design principles:** [DESIGN.md](DESIGN.md) · [BOUNDARIES.md](BOUNDARIES.md) ·
[ecosystem](https://github.com/SimonAB/causal-dynamics-book/blob/main/packages/DESIGN_PRINCIPLES.md)

DAGMakie is on the Julia **General** registry (`Pkg.add("DAGMakie")`). The
development version adds editable graph state and reproducible commands.
Identification and `do(·)` calculus are delegated to upstream causal packages.
[CausalInference.jl](https://github.com/mschauer/CausalInference.jl) ·
[CausalDynamics.jl](https://github.com/SimonAB/CausalDynamics.jl)

Source release **0.1.12** includes the label-alignment corrections in
[CHANGELOG.md](CHANGELOG.md) and is registered in General.

## Installation

```julia
using Pkg
Pkg.add("DAGMakie")
```

From a local clone:

```julia
Pkg.develop(path="path/to/DAGMakie.jl")
```

With CausalDynamics in the same project, use registry GraphMakie **0.6.6**
(CausalInference **≥0.19.4**). DAGMakie provides its own automatic label
alignment, so no GraphMakie fork is required.

## Quick start

```julia
using DAGMakie, CairoMakie

model = @dag begin
    habitat → grazing → recruitment
    habitat → recruitment
    exposure = grazing
    outcome = recruitment
end

fig, ax, p = dagplot(model)
inspect_model(model)
```

Use **`@dag`** for structure-only diagrams (roles, identification plots,
DAGitty / tldraw interchange), including rolled lags such as `H(t) → H(t+1)`.
Use CausalDynamics **`@scm`** when you also need structural equations,
simulation, or `do(·)` — then plot the same object with `dagfigure(scm)` /
`dagfigure_do_comparison(scm, Do(:X))` (shared `Do` token). See
[authoring and interchange](docs/src/guide/authoring.md).

Structural path coefficients can be added separately:

```julia
# Structural path coefficients on edges (Graphs.edges order via helper)
model = @dag begin
    Z → X → Y
    Z → Y
end
g = derive_graph(model).graph
B = [0.0 0.0 0.0; 0.8 0.0 0.0; 0.5 1.2 0.0]
fig, ax, p = dagplot(model;
    elabels = structural_edge_labels(g, B; digits = 1),
    elabels_rotation = 0,
)
```

![Confounding DAG](docs/images/confounding_dag.png)

Common patterns:

```julia
fig, ax, p = dagplot_chain(["X₁", "X₂", "X₃"])
fig, ax, p = dagplot_fork(["Effect₁", "Cause", "Effect₂"])
fig, ax, p = dagplot_collider(["Cause₁", "Effect", "Cause₂"])
fig, ax, p = dagplot_mediation(["Treatment", "Mediator", "Outcome"])
```

## Capabilities

- Compact white nodes, with muted role fills and **external** auto-aligned labels by default
  (`label_position = :outer`; `:inner` places text inside the node)
- Marker size follows label width when `label_position=:inner`
  (`fit_node_size_to_labels = true` by default; skipped for outer labels)
- Prefer `labels=` for node text (`nlabels=` remains a GraphMakie-compatible alias)
- Edge labels via GraphMakie `elabels` and [`structural_edge_labels`](https://simonab.github.io/DAGMakie.jl/dev/api/plotting/) (numeric $B$ or LaTeX path coefficients)
- Optional signed edge terminals: negative declared `edge_weights` values render as inhibitory `-|` bars
- Deterministic layered DAG layout for acyclic graphs (not a generic spring layout)
- SCC-aware cyclic layout with explicit curved feedback edges
- Themes without axes or grids (`default`, `minimal`, `bold`, `presentation`)
- Causal diagram conventions: observed, latent, treatment, outcome, bidirected confounding
- Path highlighting and `color_by = :ancestors` / `:adjustment` with `exposure=` /
  `outcome=` (dagitty-style roles)
- Time-unrolled DAGs: [`dagplot_time_indexed`](https://simonab.github.io/DAGMakie.jl/dev/api/temporal_and_skeletons/) with
  `color_by` roles propagated across variable rows ([#5](https://github.com/SimonAB/DAGMakie.jl/issues/5));
  mixed temporal graphs via [`dagplot_temporal`](https://simonab.github.io/DAGMakie.jl/dev/api/temporal_and_skeletons/)
  (rounded rectangles for `:interval_summary` only; shape ≠ endurance)
- Interventions: display-only `do(·)` surgery with `show_removed_edges` overlays
- Interactive **DAG Studio** (`dag_studio`, optional `Bonito` + `CausalInference` + `CairoMakie` extensions): reactive `DAGState` with stable node IDs, undo/redo, total and controlled direct effect identification with MathML + LaTeX copy, live `Preview do(·)` surgery, ghost-edge previews, bidirectional Julia/DAGitty code, and SVG/PDF export
- Readable `@dag` declarations, structured model inspection, and tagged tldraw
  record exchange through the same editable graph state (development version)

## Ecosystem

| Package | Role |
|---------|------|
| [CausalDynamics.jl](https://github.com/SimonAB/CausalDynamics.jl) | Graphs, identification, CDMs (plot via its DAGMakie extension) |
| [CausalTargeted.jl](https://github.com/SimonAB/CausalTargeted.jl) | Cross-fitted LMTP and Bayesian g-computation |
| [CausalMediation.jl](https://github.com/SimonAB/CausalMediation.jl) | Interventional, natural, organic, and controlled direct mediation |
| **DAGMakie** | Static DAG figures and interactive browser DAG Studio (`dag_studio`) |
| [CausalWorkbench.jl](https://github.com/SimonAB/CausalWorkbench.jl) | Interactive browser workbench extending `dag_studio` with temporal unrolling, shared-`U` simulation, data falsification, certified LMTP, Quarto widgets, Tailscale rooms, and MCP |
| Application repos | Cohort data, registries, concordance (thin) |

### Compared with R and Python

| Need | This package | Familiar elsewhere |
|------|--------------|--------------------|
| Layered causal DAG + bidirected arcs | Yes | ggdag, dagitty |
| Interactive browser DAG editor + live ID | Yes (`dag_studio`) | dagitty |
| Path / adjustment highlighting | Yes | ggdag + dagitty |
| Time-indexed / SWIG / DiD visual grammar | **Unique** | Custom ggplot / matplotlib |
| Same Makie stack as SciML figures | **Unique** | — |

**Choose this** when causal figures and interactive DAG editing should live next
to SciML and Documenter in Julia (load `CausalWorkbench.jl` to extend
`dag_studio` with temporal unrolling, simulation, falsification, and shared
rooms). **Prefer ggdag / dagitty** for tidyverse-centric workflows.

Full matrices: [ECOSYSTEM_COMPARISON.md](https://github.com/SimonAB/causal-dynamics-book/blob/main/packages/ECOSYSTEM_COMPARISON.md) ·
[Documenter comparison](https://simonab.github.io/DAGMakie.jl/dev/comparison/).

## Testing and validation

CI runs `Pkg.test()` on Julia **1.13** on Linux and macOS with CairoMakie. The tests also exercise CausalDynamics query certificates. Codecov and Aqua QA are enabled. Visual regression is exercised through layout geometry and recipe tests rather than pixel diffs.

| Guardrail | What we exercise | Where |
|-----------|------------------|-------|
| **Unit / API** | Node types, layered and SCC-aware layouts, temporal / SWIG / DiD visual grammar, bidirected edges, path highlighting, display-only `do(·)` surgery, label alignment | `test/` |
| **Layout regression** | Waypoints, long-edge routing, oval overlays, node sizing from labels | `test/test_layout.jl`, `test/test_temporal_layout.jl`, `test/test_auto_align.jl` |
| **Integration / extensions** | Optional CausalInference adjustment helpers; CausalDynamics plotting bridge (when developed) | `test/test_smart.jl`, `test/test_causalinference_ext.jl`, `test/test_causaldynamics_ext.jl` |
| **Package QA** | Aqua.jl checks (piracy, unbound args, stale/compat deps; `ambiguities = false`) | `test/test_aqua.jl` |
| **Performance (optional)** | Layout and first-render time budgets (`DAGMAKIE_PERF=1`) | `test/test_perf.jl`, `test/benchmark_layouts.jl` |
| **Manual / dev renders** | Feedback and layered example figures for layout inspection | `test/render_feedback_graphs.jl` |
| **Stack stress (figures)** | Identify → `dagplot` on stress DAGs (sheep, mediation, sequential) | [CausalTargeted stress_validation.qmd](https://github.com/SimonAB/CausalTargeted.jl/blob/main/docs/stress/stress_validation.qmd) |

If you have a graph layout or annotation case that should break less often (dense feedback, long labels, mixed directed / bidirected edges), please open an issue — we welcome fixtures that tighten the guardrails.

Identification algorithms live in CausalInference.jl or CausalDynamics.jl.
Pass adjustment sets / paths into `dagplot_*`, or `using CausalInference` so the
optional extension can compute a minimal backdoor set. Prefer plotting from
CausalDynamics with `using CausalDynamics, DAGMakie` when you already hold an
`IdentificationResult`.

## Path highlighting and interventions

```julia
using CausalDynamics, DAGMakie, CairoMakie

model = @dag begin
    Z → X → Y
    Z → Y
    exposure = X
    outcome = Y
end

fig, ax, p = dagplot_backdoor(model)

# Display-only graph surgery (not an identification API)
fig = dagplot_do_comparison(derive_graph(model).graph, Do(:X); labels = ["Z", "X", "Y"])
```

## Related packages

| Package | Role |
|---------|------|
| [CausalDynamics.jl](https://github.com/SimonAB/CausalDynamics.jl) | Graphs, identification, CDMs |
| [CausalTargeted.jl](https://github.com/SimonAB/CausalTargeted.jl) | Continuous MTP / LMTP estimation |
| [CausalMediation.jl](https://github.com/SimonAB/CausalMediation.jl) | Interventional, natural, organic, and controlled direct mediation |
| [TMLE.jl](https://github.com/TARGENE/TMLE.jl) | Point-treatment TMLE / OSE (CM, ATE, AIE) |
| [CausalInference.jl](https://github.com/mschauer/CausalInference.jl) | Optional weakdep for adjustment / d-separation in plots |
| [CausalTables.jl](https://github.com/salbalkus/CausalTables.jl) | SCM-aware tables; often paired with TMLE.jl |
| [GraphMakie.jl](https://github.com/MakieOrg/GraphMakie.jl) | General graph visualisation for Makie |
| [Graphs.jl](https://github.com/JuliaGraphs/Graphs.jl) | Graph data structures |

## Documentation

- [Documenter site](https://simonab.github.io/DAGMakie.jl/dev/) — getting started, styling, bidirected edges, causal highlighting, interventions, API
- [Stress validation](https://github.com/SimonAB/CausalTargeted.jl/blob/main/STRESS.md) — Quarto notebook ([qmd](https://github.com/SimonAB/CausalTargeted.jl/blob/main/docs/stress/stress_validation.qmd)); toy identify → `dagplot`; [Documenter](https://simonab.github.io/CausalTargeted.jl/dev/stress_validation/)
- [CDCS book](https://simonab.github.io/causal-dynamics-book/) — narrative figures in context

## Roadmap

Phases 1–4 are complete (layouts, themes, bidirected edges, path highlighting,
display-only interventions, optional CausalInference extension). Remaining:

- [x] CausalDynamics.jl package extension (shipped in CausalDynamics.jl as `CausalDynamicsDAGMakieExt`: `plot_causal_graph`, `plot_backdoor_paths`, `dagplot_temporal`)
- [ ] Direct plotting of SCM types (`GraphSCM`, …)

## Acknowledgements

Developed in the [CDCS Julia package set](https://github.com/SimonAB/causal-dynamics-book/tree/main/packages).
Maintainer: [Simon A. Babayan](https://orcid.org/0000-0002-4949-1117).

Plotting builds on [Makie.jl](https://github.com/MakieOrg/Makie.jl) and
[GraphMakie.jl](https://github.com/MakieOrg/GraphMakie.jl). Optional
identification highlighting uses
[CausalInference.jl](https://github.com/mschauer/CausalInference.jl). Closest R
companions for causal-diagram figures are
[dagitty](https://cran.r-project.org/package=dagitty) (Textor et al.) and
[ggdag](https://cran.r-project.org/package=ggdag); role colouring and path
highlighting follow dagitty-style conventions and common Pearl / Cinelli
diagram practice.

## Related literature and software

This package provides Julia-native implementations of diagram practices from
the following papers:

- Pearl (2009). *Causality* (2nd ed.). Cambridge University Press — structural diagrams and display-only `do(·)` surgery
- Textor, van der Zander, Gilthorpe, Liśkiewicz & Ellison (2016). Robust causal inference using directed acyclic graphs: the R package ‘dagitty’. *International Journal of Epidemiology*. [doi:10.1093/ije/dyw341](https://doi.org/10.1093/ije/dyw341) — ancestor / role colouring
- Cinelli, Forney & Pearl (2024). A crash course in good and bad controls. *Sociological Methods & Research*. [doi:10.1177/00491241221099552](https://doi.org/10.1177/00491241221099552) — good-control vs estimand-path layouts
- Richardson & Robins (2013). Single world intervention graphs. [CSSS Working Paper 128](https://csss.uw.edu/files/working-papers/2013/wp128.pdf) — SWIG visual grammar

Related software: [GraphMakie.jl](https://github.com/MakieOrg/GraphMakie.jl),
[Makie.jl](https://github.com/MakieOrg/Makie.jl),
[Graphs.jl](https://github.com/JuliaGraphs/Graphs.jl),
[CausalInference.jl](https://github.com/mschauer/CausalInference.jl),
[CausalDynamics.jl](https://github.com/SimonAB/CausalDynamics.jl),
R [dagitty](https://cran.r-project.org/package=dagitty) /
[ggdag](https://cran.r-project.org/package=ggdag).

## License

MIT License — see [LICENSE](LICENSE).

## Citation

See [CITATION.cff](CITATION.cff) or:

```bibtex
@software{dagmakie2026,
  author = {Babayan, Simon A.},
  title  = {DAGMakie.jl: DAG visualisation for causal diagrams in Julia},
  year   = {2026},
  doi    = {10.5281/zenodo.21703327},
  url    = {https://github.com/SimonAB/DAGMakie.jl}
}
```
