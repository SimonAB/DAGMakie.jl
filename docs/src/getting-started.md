# Getting Started

## Prerequisites

DAGMakie requires a Makie backend. CairoMakie is typical for static figures:

```julia
using Pkg
Pkg.add("CairoMakie")
Pkg.add("Graphs")
```

## A chain DAG

```@example getting_started
using Graphs, DAGMakie, CairoMakie
nothing # hide
```

```@example getting_started
model = @dag begin
    habitat → grazing → recruitment
    habitat → recruitment
    exposure = grazing
    outcome = recruitment
end

fig, ax, p = dagplot(model)
fig
```

`dagplot` returns:

- `fig`: the `Figure`
- `ax`: the `Axis`
- `p`: the `GraphPlot` (node positions and plot attributes)

By default, labels sit **outside** compact nodes (`label_position = :outer`). Pass
`label_position = :inner` for in-node text with fitted markers
(see [Basic Plotting](guide/basic.md)).

The declaration creates an editable `DAGState`; node identifiers and Julia
types are handled internally. `inspect_model(model)` exposes its current
structure and assumptions. Standard `Graphs.jl` objects remain accepted.

Use `@dag` for structure-only diagrams. Time-indexed endpoints write discrete-time
lags in SSM form (`H(t) → S(t)`, `H(t) → H(t+1)`); node `temporal_support` stays
an explicit declaration. For executable structural equations, prefer
CausalDynamics `@scm` (then plot with `dagfigure`). See
[Authoring & interchange](guide/authoring.md#when-to-use-dag-versus-causaldynamics-scm).

## Edge labels (structural parameters)

GraphMakie `elabels` pass through `dagplot`. Prefer
[`structural_edge_labels`](@ref) so labels follow `Graphs.edges(g)` order and
optional LaTeX maths (path coefficients or short mechanism fragments):

```@example getting_started
model_w = @dag begin
    Z → X → Y
    Z → Y
end
g_w = derive_graph(model_w).graph  # used only to order the edge labels
# B[i,j] = structural weight on j → i, in declaration order Z, X, Y
B = [
    0.0  0.0  0.0;
    0.8  0.0  0.0;
    0.5  1.2  0.0;
]
fig, ax, p = dagplot(model_w;
    elabels = structural_edge_labels(g_w, B; digits = 1),
    elabels_fontsize = 14,
    elabels_distance = 12,
    elabels_rotation = 0,
    padding = 0.45,
)
fig
```

Symbolic TeX on the same topology:

```@example getting_started
fig, ax, p = dagplot(model_w;
    elabels = structural_edge_labels(
        g_w,
        ["\\beta_{ZX}", "\\beta_{ZY}", "\\beta_{XY}"];
        latex = true,
    ),
    elabels_fontsize = 14,
    elabels_distance = 12,
    elabels_rotation = 0,
    padding = 0.45,
)
fig
```

See [Basic Plotting](guide/basic.md#structural-edge-labels-latex) for more
`elabels_*` options.

## Saving figures

```julia
save("my_dag.png", fig)           # PNG
save("my_dag.pdf", fig)           # PDF (vector)
save("my_dag.svg", fig)           # SVG (vector)
```

## Common patterns

Convenience constructors cover the five canonical three-variable causal motifs:

```@example getting_started
fig = Figure(size = (1100, 220))
ax1 = Axis(fig[1, 1], title = "Chain")
ax2 = Axis(fig[1, 2], title = "Fork")
ax3 = Axis(fig[1, 3], title = "Collider")
ax4 = Axis(fig[1, 4], title = "Confounding")
ax5 = Axis(fig[1, 5], title = "Mediation")

g_chain, _ = chain_graph(["X", "Y", "Z"])
g_fork, _ = fork_graph(["X", "Y", "Z"])
g_collider, _ = collider_graph(["X", "Y", "Z"])
# Triangle layout is applied automatically for confounding and mediation
g_conf, _ = confounding_graph(["Z", "X", "Y"])
g_med, _ = mediation_graph(["X", "M", "Y"])

dagplot!(ax1, g_chain; labels = ["X", "Y", "Z"])
dagplot!(ax2, g_fork; labels = ["X", "Y", "Z"])
dagplot!(ax3, g_collider; labels = ["X", "Y", "Z"])
dagplot!(ax4, g_conf; labels = ["Z", "X", "Y"])
dagplot!(ax5, g_med; labels = ["X", "M", "Y"])
fig
```

Each pattern also has a stand-alone one-liner returning `(fig, ax, p)`:

```julia
fig, ax, p = dagplot_chain(["X", "Y", "Z"])
fig, ax, p = dagplot_fork(["X", "Y", "Z"])
fig, ax, p = dagplot_collider(["X", "Y", "Z"])
fig, ax, p = dagplot_confounding(["Z", "X", "Y"])
fig, ax, p = dagplot_mediation(["X", "M", "Y"])
```

Confounding, mediation, and mixed-graph helpers (`dagplot_frontdoor`,
`dagplot_iv_confounded`, etc.) use fixed triangle layouts by default so
shortcut and bidirected edges remain visible. Pass `layout=...` to override.

To compose multiple panels in a single `Figure`, pass `Axis` objects to
`dagplot!`:

```julia
model_a = @dag begin
    habitat → grazing → recruitment
end
model_b = @dag begin
    habitat → grazing
    habitat → recruitment
end

fig = Figure(size = (720, 260))
ax1 = Axis(fig[1, 1], title = "Panel A")
ax2 = Axis(fig[1, 2], title = "Panel B")
dagplot!(ax1, model_a)
dagplot!(ax2, model_b)
```

## Curved edges (skip chords)

Edges are straight unless you pass `edge_routing`. Curve a fork or skip chord with
`:curved`, [`CurvedEdge`](@ref), or a bow fraction (fraction of chord length):

```@example getting_started
model_m = @dag begin
    W → A
    W → M
    W → Y
    A → M → Y
    A → Y
end
for (name, pos) in zip(("W", "A", "M", "Y"), ((0, 0), (1.2, 0), (1.2, 0.9), (2.4, 0)))
    apply_command!(model_m, MoveNode(NodeID(name), pos))
end
fig, ax, p = dagplot(model_m;
    edge_routing = Dict(
        (1, 4) => CurvedEdge(bow = 0.18, side = :right),
        (1, 3) => CurvedEdge(bow = 0.12),
    ),
)
fig
```

## Temporal glyphs

Rounded rectangles mean `value_representation = :interval_summary` only. Single-node
supports (from-onset attributes) stay circles unless you pass that representation:

```@example getting_started
keys = [(:pasture, nothing), (:burden, 0)]
model_t = @dag begin
    pasture → burden
end
fig, ax, p = dagplot_temporal(
    derive_graph(model_t).graph,
    keys;
    onset_times = [0, 0],
    value_representations = [:attribute, :interval_summary],
    labels = ["pasture", "burden"],
    figure_size = (420, 220),
    fit_node_size_to_labels = false,
)
@assert p[:node_marker][][1] == :circle
@assert p[:node_marker][][2] == interval_summary_node_marker()
fig
```

See [Skeletons & Time](guide/skeletons_and_time.md) and [Terminology](terminology.md).

## Signed and cyclic biological feedback

Pass `edge_weights` to distinguish activating (`→`, positive) from inhibitory
(`-|`, negative) influences, and declare `graph_kind = :digraph` when a
biological diagram contains a reciprocal feedback loop (such as host immunity suppressing
parasite load):

```@example getting_started
feedback = @dag begin
    graph_kind = :digraph  # permits the reciprocal I ⇄ M loop
    I → M → I
    I → C
end
# B[i,j] = weight on j → i, in declaration order I, M, C
B_fb = [
     0.0  -0.6   0.0;
     0.7   0.0   0.0;
    -0.5   0.0   0.0;
]
fig, ax, p = dagplot(
    feedback;
    edge_weights = B_fb,
    title = "Host–parasite feedback (inhibitory -|)",
)
fig
```

## Difference-in-differences (BACI) SWIG

In a before–after-control-impact (BACI) or difference-in-differences study, the
parallel-trends assumption is a statement about the untreated potential outcome
`Yₜ(0)` rather than the factual DAG alone. `dagplot_did_swig()` pairs the
factual 2×2 DAG with its Single-World Intervention Graph (Richardson & Robins,
2013; see [Visual Grammar](guide/visual_grammar.md)):

```@example getting_started
fig = dagplot_did_swig()
fig
```

## See also

- [Basic Plotting](@ref) — node and edge appearance
- [Node Types & Styling](@ref) — semantic node types
- [Visual Grammar](guide/visual_grammar.md) — IDAGs, SWIGs, modifier edges
- [Skeletons & Time](guide/skeletons_and_time.md) — CPDAG skeletons and time grids
- [Causal Analysis](guide/causal.md) — d-separation, adjustment sets, and
  dagitty-style `color_by` colouring
