# Highlighting & interventions

```@meta
CurrentModule = DAGMakie
```

## Paths

```@docs
CausalPath
PathSegment
path_edges
is_directed_path
```

## Highlighting

```@docs
HighlightSpec
highlight_from_path
highlight_from_paths
highlight_adjustment_set
highlight_backdoor_paths
dagplot_highlighted
dagplot_highlighted!
dagplot_backdoor
dagplot_dsep
dsep_axis_title
dsep_axis_subtitle
apply_dsep_axis_labels!
dagplot_causal_paths
dagplot_adjustment
```

## Smart / dagitty colouring

```@docs
SmartNodeRole
classify_smart_roles
smart_style_for_graph
apply_smart_kwargs
dagplot_smart
ancestor_sets
ancestors_via_graphs
smart_node_color
smart_label_color
SMART_COLOR_EXPOSURE
SMART_COLOR_OUTCOME
SMART_COLOR_ANC_EXPOSURE
SMART_COLOR_ANC_OUTCOME
SMART_COLOR_ANC_BOTH
SMART_COLOR_IRRELEVANT
```

## Interventions

### Graph copies, overlays and labels

The [tutorial comparison](../tutorial-causal-diagrams.md) uses a directed causal
graph with integer vertices and separate display labels. For the interpretation
of incoming arrows, see the [intervention guide](../guide/interventions.md).

| Interface | Behaviour |
| :-- | :-- |
| `do_surgery(g, nodes; graph_kind, allow_non_causal)` | Returns a new `SimpleDiGraph` with the original vertex count and all edges whose destination is outside `nodes`. Use an `Int` or `Vector{Int}` of vertex indices. With a declared process or semantic graph kind, the function raises `ArgumentError` unless `allow_non_causal=true`. |
| `do_surgery!(g, nodes)` | Removes parent edges in place on a `SimpleDiGraph`. Use `Vector{Int}` for `nodes`. |
| `dagplot_intervention(g, intervention; kwargs...)` | Returns a figure, axis and plot. Supply the original graph to retain the removed edges as a dashed overlay. `show_removed_edges=false` hides that overlay. `do_node_labels=true` rewrites the intervened node labels. |
| `Intervention` and `CausalQuery` | Store display information. The `Intervention` label supplies the plot title. For a query carrying an intervention, `query_to_string` formats `P(Y \| do(A))` using the query's treatment and outcome labels. |

The overlay represents removed edges for comparison and leaves the underlying
post-intervention edge set unchanged. For a quantitative intervention query,
use a graph and model in [CausalDynamics](https://simonab.github.io/CausalDynamics.jl/dev/api/scm/).
With CausalDynamics loaded, prefer the shared token
`dagfigure_do_comparison(scm, Do(:X))` (or `Do(:X => x)` for a labelled panel);
integer `Intervention` / `dagplot_do_comparison(g, i)` remain the low-level path.

```@docs
Intervention
CausalQuery
do_surgery
do_surgery!
dagplot_intervention
dagplot_intervention!
dagplot_do
dagplot_comparison
dagplot_do_comparison
intervention_label
format_intervention_labels
query_to_string
```
