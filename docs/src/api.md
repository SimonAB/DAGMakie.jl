# API Reference

```@meta
CurrentModule = DAGMakie
```

Public symbols in `DAGMakie` are organised across five reference pages:

- [Plotting](api/plotting.md) — [`dagplot`](@ref), [`dagplot!`](@ref), [`dagplot_reduced`](@ref),
  convenience pattern plotters, edge labels/terminals, and visual-grammar
  (IDAG / DiD SWIG) helpers.
- [Specs & graphs](api/specs_and_graphs.md) — `NodeType`, `EdgeType`, `DAGSpec`,
  `MixedGraph`, graph constructors, and graph utilities.
- [Highlighting & interventions](api/highlighting_and_do.md) — paths,
  `HighlightSpec`, dagitty-style `color_by` role colouring, display-only
  `do_surgery`, and `CausalQuery`.
- [Temporal & skeletons](api/temporal_and_skeletons.md) — time-indexed and mixed
  temporal layouts, temporal role propagation, and CPDAG skeletons.
- [Layout & themes](api/layout_and_themes.md) — layered/SCC layouts, label
  alignment and sizing, edge routing, themes, and node-type styling.

## Keyword names

Public plotting uses discoverable names (legacy aliases were retired in `0.3.0`):

| Keyword | Notes |
|---------|-------|
| `labels` | `nlabels` remains accepted as a GraphMakie pass-through |
| `label_position = :outer` | `:outer` (default) or `:inner` (replaces `auto_align_labels`) |
| `label_obstacle_graph` | Graph for outer-label angular gaps (replaces `auto_align_graph`) |
| `color_by` | `:ancestors`, `:ancestors_temporal`, or `:adjustment` |
| `exposure` | Exposure node index for role colouring |
| `show_removed_edges` | Overlay severed parent edges after `do(·)` (replaces `show_original`) |
| `do_node_labels` | Rewrite node labels to `do(·)` text (replaces `relabel_nodes`) |
| `OUTER_LABEL_*` | Outer-label default constants |

GraphMakie pass-throughs keep the `nlabels_*` / `elabels_*` prefixes.
