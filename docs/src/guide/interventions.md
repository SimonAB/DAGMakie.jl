# Interventions (`do(·)`)

```@meta
CurrentModule = DAGMakie
```

The [observational and intervention graphs tutorial](../tutorial-causal-diagrams.md)
shows which arrows change when baseline parasite burden is set to a specified level.

## Prefer shared `Do` with CausalDynamics

When CausalDynamics is loaded, author structure with `@dag` or mechanisms with
`@scm`, and use the shared token **`Do`** for both executable surgery and
display:

```julia
using CausalDynamics, DAGMakie, CairoMakie

scm = @scm begin
    Z := u
    X := Z + u
    Y := 2X + u
end

scm_do = intervene(scm, Do(:X => 5.0))
fig = dagfigure_do_comparison(scm, Do(:X))
```

Rule of thumb: **draw and identify with `@dag`; generate data and intervene with
`@scm`.** See [Authoring](authoring.md).

## Read the graph under intervention

A perfect intervention replaces the assignments of the intervened variables and
leaves the other assignments intact. An incoming arrow represents a parent of an
assignment, so replacing an assignment with a constant removes its incoming
arrows. Conditioning on a measured value describes an observed subpopulation.
[Pearl (1995), Definition 2](https://doi.org/10.1093/biomet/82.4.669)

In a diagram with ``W \rightarrow A``, ``W \rightarrow Y`` and ``A \rightarrow Y``,
setting ``A`` removes ``W \rightarrow A`` while preserving the other two edges.
The drawing shows which assignment changes. The intervention label can record the
value used, and you need structural assignments to calculate outcomes under it.

## Boundary with CausalDynamics.jl

DAGMakie uses `Intervention`, `CausalQuery` and `do_surgery` for **diagram
rendering** on integer graphs, which you obtain from an `@dag` model with
[`derive_graph`](@ref). Prefer **`Do`** whenever CausalDynamics is in the
session (`intervene(scm, Do(:X => x))`, `dagfigure_do_comparison(scm, Do(:X))`).
Integer `Intervention(i)` remains the low-level form.

For a graphical identification analysis, see [backdoor adjustment in CausalDynamics](https://simonab.github.io/CausalDynamics.jl/dev/tutorial-adjustment/#Identify-an-adjustment-set).
For executable interventions, see the [CausalDynamics structural model API](https://simonab.github.io/CausalDynamics.jl/dev/api/scm/)
or the [CausalWorkbench intervention tutorial](https://simonab.github.io/CausalWorkbench.jl/dev/tutorial-temporal/).
When starting with a process or semantic graph, obtain an explicit causal
projection before interpreting the intervention diagram. See
[intervention inputs and outputs](../api/highlighting_and_do.md) for the graph-kind check.

## Single-node intervention and removed edges

By default (`show_removed_edges = true`), [`dagplot_intervention`](@ref) and
[`dagplot_do`](@ref) overlay severed incoming arrows in dashed light grey. When
`label_position = :outer`, labels align against the factual graph
(`label_obstacle_graph`) so those grey removed parent edges still count as
obstacles.

```@example interventions
using DAGMakie, CairoMakie, Graphs

model = @dag begin
    Z → X → Y
    Z → Y
end
(; graph, id_to_idx) = derive_graph(model)
labels = ["Z", "X", "Y"]  # declaration order
X = id_to_idx[NodeID("X")]

# do(X): remove incoming edges to X
graph_do = do_surgery(graph, X)
@assert !has_edge(graph_do, id_to_idx[NodeID("Z")], X)
@assert has_edge(graph_do, X, id_to_idx[NodeID("Y")])

fig, ax, p = dagplot_intervention(graph, Intervention(X; label = "do(X)"); labels = labels)
fig
```

The cross marks the removed assignment input, here the arrow from `Z` to `X`.
It sits halfway along the trimmed shaft. On a short shaft the cross takes
precedence over the arrowhead. If the nodes leave no visible shaft, neither
symbol is drawn. Use `show_cut_mark = false` to retain just the dashed arrow.
The following comparison sets the colour and size of the cross in pixels.
For both single figures and comparisons, `size` takes precedence over `figure_size`.

```@example interventions
dagplot_do_comparison(graph, X;
    labels, layout = Point2f[(0, 1), (0, -1), (2, 0)],
    label_position = :outer, size = (800, 360),
    cut_mark_color = :firebrick, cut_mark_size = 14)
```

Pass `show_removed_edges = false` to hide the severed arrows, or
`do_node_labels = true` to rewrite the intervened node’s label to `do(X)`
(by default `do_node_labels = false` keeps the node label `"X"` intact and puts
`do(X)` in the axis title).

## Side-by-side comparison and `CausalQuery`

[`dagplot_do_comparison`](@ref) (and [`dagplot_comparison`](@ref)) place the
factual and intervened DAGs side by side using a shared [`DAGLayoutResult`](@ref)
and linked axes so node positions and scale match across panels. [`CausalQuery`](@ref)
and [`query_to_string`](@ref) format interventional or conditional distributions
for plot titles:

```@example interventions-cmp
using CausalDynamics, DAGMakie, CairoMakie

model = @dag begin
    Z → X → Y
    Z → Y
end
graph = derive_graph(model).graph
labels = ["Z", "X", "Y"]  # declaration order

fig = dagplot_do_comparison(graph, Do(:X); labels = labels)
fig
```

DAGMakie's [`CausalQuery`](@ref) takes vertex indices, here 2 for `X` and 3 for
`Y`. CausalDynamics exports types with the same names, so qualify them when both
packages are loaded:

```@example interventions-cmp
q = DAGMakie.CausalQuery(2, 3; intervention = DAGMakie.Intervention(2))
query_to_string(q, labels)
```
