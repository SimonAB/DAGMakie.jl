# DAGMakie.jl

```@meta
CurrentModule = DAGMakie
```

```@raw html
<div class="cdcs-suite-banner">
  <div class="cdcs-suite-top">
    <span class="cdcs-suite-kicker">CDCS Suite · Julia General Registry</span>
    <div class="cdcs-badges">
      <span class="cdcs-badge cdcs-badge-visualisation">Visualisation</span>
    </div>
  </div>
  <p><strong>DAGMakie.jl</strong> is part of the <a href="https://simonab.github.io/cdcs/">CDCS</a> suite of Julia packages for causal inference in dynamical and complex systems. It renders publication-ready causal DAGs, temporal unrollings, hierarchical plates, and interactive Graph Studio canvases in Makie.</p>
  <div class="cdcs-suite-links">
    <a class="cdcs-suite-portal" href="https://simonab.github.io/cdcs/">CDCS Portal →</a>
    <a href="https://simonab.github.io/CausalDynamics.jl/dev/">CausalDynamics.jl</a>
    <a href="https://simonab.github.io/CausalTargeted.jl/dev/">CausalTargeted.jl</a>
    <a href="https://simonab.github.io/CausalMediation.jl/dev/">CausalMediation.jl</a>
    <a href="https://simonab.github.io/CausalWorkbench.jl/dev/">CausalWorkbench.jl</a>
    <a href="https://simonab.github.io/causal-dynamics-book/">CDCS Book</a>
  </div>
</div>

<div class="cdcs-install-box">
  <div class="cdcs-install-header"><span>Julia REPL · Install</span><span>Julia 1.13+</span></div>
  <pre><code>using Pkg; Pkg.add("DAGMakie")</code></pre>
</div>
```

```@docs
DAGMakie
```

DAGMakie draws causal diagrams for observational studies, experiments, and
time-evolving biological systems using Makie, making confounders, mediators,
unmeasured variables, interventions, and temporal structure explicit before
fitting a statistical model.

```@raw html
<div class="cdcs-card-grid">
  <div class="cdcs-card">
    <span class="cdcs-card-kicker">Orientation</span>
    <div class="cdcs-card-title">Choosing a diagram</div>
```

Match your biological question or study design to the right graph type and helper.

[Choosing a diagram →](orientation.md)

```@raw html
  </div>
  <div class="cdcs-card">
    <span class="cdcs-card-kicker">First Diagram</span>
    <div class="cdcs-card-title">Observational &amp; intervention graphs</div>
```

Draw your first causal diagram and compare pre- and post-intervention structure.

[Start the tutorial →](tutorial-causal-diagrams.md)

```@raw html
  </div>
  <div class="cdcs-card">
    <span class="cdcs-card-kicker">Reference</span>
    <div class="cdcs-card-title">Interventions &amp; API</div>
```

Read the [intervention guide](guide/interventions.md) and the [API reference](api/highlighting_and_do.md) for graph and plot behaviour.

```@raw html
  </div>
</div>
```

DAGMakie plots directed acyclic, directed cyclic, and mixed causal graphs with
Makie, building on [GraphMakie.jl](https://github.com/MakieOrg/GraphMakie.jl).
Defaults omit axes and grids; node types follow common causal-diagram
conventions from Pearl (2009) and related practice (observed, latent, treatment,
outcome), with helpers for bidirected confounding, path highlighting (Textor et
al., 2016, dagitty-style roles), display-only `do(·)` surgery, and a [visual
grammar](guide/visual_grammar.md) for interaction IDAGs and DiD SWIGs. Example
layouts often follow Cinelli, Forney & Pearl (2024,
[doi:10.1177/00491241221099552](https://doi.org/10.1177/00491241221099552)).
Temporal glyphs, single-node placement, and display-only surgery are summarised
in [Terminology](terminology.md); boundaries and validation checks live in
[Scope & boundaries](scope.md) ([BOUNDARIES.md](https://github.com/SimonAB/DAGMakie.jl/blob/main/BOUNDARIES.md)).
DOIs and BibTeX keys: [References](references.md).

## Compared with R and Python

DAGMakie brings layered causal DAGs, bidirected confounding arcs, dagitty-style
path/role highlighting, time-indexed layouts, SWIG/DiD visual grammar, and an
interactive browser DAG Studio (`dag_studio`) into Julia’s Makie
stack—alongside SciML,
[CausalWorkbench.jl](https://simonab.github.io/CausalWorkbench.jl/dev/),
[CausalDynamics.jl](https://simonab.github.io/CausalDynamics.jl/dev/),
[CausalTargeted.jl](https://simonab.github.io/CausalTargeted.jl/dev/), and
[CausalMediation.jl](https://simonab.github.io/CausalMediation.jl/dev/). Choose
DAGMakie when causal figures and interactive DAG editing should live in Julia
and Documenter (loading `CausalWorkbench` to add temporal unrolling,
simulation, data falsification, and shared rooms to `dag_studio`); prefer
`ggdag` / `dagitty` for tidyverse pipelines. See
[Ecosystem comparison](comparison.md) and
[ECOSYSTEM_COMPARISON.md](https://github.com/SimonAB/causal-dynamics-book/blob/main/packages/ECOSYSTEM_COMPARISON.md).

## Capabilities

Layouts are deterministic for DAGs (layered) and SCC-aware for cyclic graphs.
Edges are straight by default; mark curved edges with `:curved`, `CurvedEdge()`,
or a bow fraction to receive quadratic Bézier samples (`long_edge_routing = :quadratic`)
([Basic Plotting](guide/basic.md#basic-layout)). Undirected skeletons and
time-indexed grids cover CPDAG output and unrolled temporal DAGs
([Skeletons & Time](guide/skeletons_and_time.md)). Themes
(`default`, `minimal`, `bold`, `presentation`) control stroke weight and
spacing. Node labels prefer `labels=`; default `label_position = :outer` (compact
markers, external auto-aligned text). Use `:inner` for in-node labels with
fitted markers. Optional `color_by` role colouring; on time-indexed plots,
roles propagate across variable rows (see [Skeletons & Time](guide/skeletons_and_time.md)).
Convenience constructors cover chain,
fork, collider, confounding, and mediation patterns. Edge labels (`elabels`,
[`structural_edge_labels`](@ref)) carry structural path coefficients or short
LaTeX mechanism fragments
([Getting Started](getting-started.md#Edge-labels-(structural-parameters))). Path
helpers accept adjustment sets directly, or load CausalInference /
CausalDynamics when identification should be computed at plot time.

## Installation

```julia
using Pkg
Pkg.add("DAGMakie")
```

DAGMakie is on the Julia **General** registry. The development version adds
editable graph state and reproducible commands. Identification and `do(·)`
calculus are delegated to upstream causal packages.
[CausalInference.jl](https://github.com/mschauer/CausalInference.jl) ·
[CausalDynamics.jl](https://github.com/SimonAB/CausalDynamics.jl)

Or for development:

```julia
Pkg.develop(path="path/to/DAGMakie.jl")
```

## Quick example

```@example home
using DAGMakie, CairoMakie

# Confounding: Z → X → Y, Z → Y
model = @dag begin
    Z → X → Y
    Z → Y
    exposure = X
    outcome = Y
end

fig, ax, p = dagplot(model)
fig
```

## Documentation

- **Guides:** [Choosing a diagram](orientation.md) · [Getting Started](getting-started.md) · [Basic plotting](guide/basic.md) · [Graph studio](guide/studio.md) · [Authoring & interchange](guide/authoring.md) · [Node types & styling](guide/styling.md) · [Visual grammar](guide/visual_grammar.md) · [Skeletons & time](guide/skeletons_and_time.md) · [Continuous-time graphs](guide/continuous-time-graphs.md) · [Bidirected edges](guide/bidirected.md) · [Causal highlighting](guide/causal.md) · [Interventions](guide/interventions.md)
- **API Reference:** [Overview](api.md) · [Plotting](api/plotting.md) · [Specs & graphs](api/specs_and_graphs.md) · [Highlighting & interventions](api/highlighting_and_do.md) · [Temporal & skeletons](api/temporal_and_skeletons.md) · [Layout & themes](api/layout_and_themes.md)
- **Architecture & Validation:** [Scope & boundaries](scope.md) · [Architecture](architecture.md) · [Terminology](terminology.md) · [Ecosystem comparison](comparison.md) · [References](references.md)

```@contents
Pages = [
    "orientation.md",
    "getting-started.md",
    "guide/basic.md",
    "guide/studio.md",
    "guide/authoring.md",
    "guide/styling.md",
    "guide/visual_grammar.md",
    "guide/skeletons_and_time.md",
    "guide/continuous-time-graphs.md",
    "guide/bidirected.md",
    "guide/causal.md",
    "guide/interventions.md",
    "api.md",
    "scope.md",
    "architecture.md",
    "terminology.md",
    "comparison.md",
    "references.md",
]
Depth = 2
```
