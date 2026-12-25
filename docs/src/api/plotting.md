# Plotting

```@meta
CurrentModule = DAGMakie
```

## Main plotting functions

```@docs
dagplot
dagplot!
dagplot_reduced
dagplot_hierarchical
dagplot_hierarchical!
dagfigure
dagfigure_dsep
dagfigure_backdoor
dagfigure_do_comparison
```

### Plot an editable graph

The positions supplied to the commands are used directly by Makie. The ID
and query role remain attached to the same node when its label changes.

```@example
using DAGMakie, CairoMakie

x, y = NodeID("x"), NodeID("y")
state = DAGState()
apply_command!(state, AddNode(x, "Exposure"; position = (0, 0)))
apply_command!(state, AddNode(y, "Outcome"; position = (3, 1)))
apply_command!(state, AddEdge(x, y))
apply_command!(state, SetQuery(DAGQuery(exposure = [x], outcome = [y])))
fig, _, _ = dagplot(state)
fig
```

## Convenience pattern functions

```@docs
dagplot_chain
dagplot_fork
dagplot_collider
dagplot_confounding
dagplot_mediation
dagplot_confounded
dagplot_frontdoor
dagplot_iv_confounded
dagplot_m_bias
```

## Edge labels and terminal markers

```@docs
structural_edge_labels
edge_coefficient_labels
edge_terminal_markers
INHIBITORY_EDGE_MARKER
```

## Observation styling

```@docs
observation_style
```

## Visual grammar (interactions / DiD)

```@docs
modifier_edge
dagplot_side_by_side
did_2x2_factual_spec
did_2x2_swig_spec
did_2x2_factual_layout
did_2x2_swig_layout
dagplot_did_swig
```
