# SPDX-License-Identifier: MIT

"""
    DAGMakie

Plot directed acyclic and related causal graphs with Makie, building on
GraphMakie.jl. Defaults omit axes and grids; helpers cover common causal
diagram conventions, bidirected confounding, and display-only `do(·)` surgery.

Validated commands edit graph state and preserve a history. Optional extensions
connect the same state to CausalInference and CausalDynamics for identification,
and to Bonito for browser editing. Executable SCMs belong to CausalDynamics.

Layouts are deterministic for DAGs; themes (`dag_theme`, …) control stroke and
spacing. Pattern constructors include chain, fork, collider, and confounding.
Main plot kwargs: `labels`, `label_position`, `color_by`,
`exposure`, `show_removed_edges`.

# Quick Start

```julia
using DAGMakie, CairoMakie

model = @dag begin
    Z → X → Y
    Z → Y
    exposure = X
    outcome = Y
end

fig, ax, p = dagplot(model)
save("confounding_dag.png", fig)
```

`Graphs.jl` graphs are also accepted: `dagplot(g; labels = ["Z", "X", "Y"])`.

# Main Functions

- `@dag begin … end` - Declare a graph by name
- `dagplot(g; kwargs...)` - Create a new figure with DAG plot
- `dagplot!(ax, g; kwargs...)` - Plot DAG into existing axis
- `compute_auto_label_aligns(g, positions)` - Compute optimal label positions
- `dag_theme()` - Return the default Makie theme for DAG figures

# Convenience Patterns

- `dagplot_chain(labels)` - X₁ → X₂ → ... → Xₙ
- `dagplot_fork(labels)` - X ← Y → Z
- `dagplot_collider(labels)` - X → Y ← Z
- `dagplot_confounding(labels)` - Z → X → Y, Z → Y
- `dagplot_mediation(labels)` - X → M → Y, X → Y

See the documentation for full details and examples.
"""
module DAGMakie

# Dependencies
using Graphs
using Makie
using GraphMakie
using NetworkLayout

# Convenience exports from Graphs.jl
using Graphs: SimpleDiGraph, DiGraph, add_edge!, has_edge, nv, ne

# Include source files
include("themes.jl")
include("types.jl")
include("state.jl")
include("commands.jl")
include("auto_align.jl")
include("layout.jl")
include("utils.jl")
include("edge_routing.jl")
include("bidirected.jl")
include("layout_strategy.jl")
include("node_styling.jl")
include("observation_styling.jl")
include("paths.jl")
include("highlighting.jl")
include("interventions.jl")
include("smart.jl")
include("temporal_smart.jl")
include("dagplot.jl")
include("dagplot_state.jl")
include("dagplot_reduced.jl")
include("path_graph.jl")
export path_graph_data, dagplot_path_graph
include("dagitty_io.jl")
include("codegen.jl")
include("julia_import.jl")
include("authoring.jl")
include("tldraw_io.jl")
include("identification_query.jl")
include("studio.jl")
include("visual_grammar.jl")
include("hierarchical_layout.jl")

# =============================================================================
# Exports
# =============================================================================

# Main plotting functions
export dagplot, dagplot!, dagplot_reduced, dagfigure
export dagfigure_dsep, dagfigure_backdoor, dagfigure_do_comparison

# Editable graph state
export from_dagitty, to_dagitty, to_julia_code, from_julia_code
export @dag, inspect_model, from_tldraw, to_tldraw
export evaluate_query, preview_command, dag_studio
export NodeID, DAGState, DAGNodeState, DAGEdgeState, DAGQuery, derive_graph
export node_state
export Command, StateDiff, apply_command!
export AddNode, RemoveNode, MoveNode, RenameNode, SetNodeMetadata, AddEdge, RemoveEdge, SetQuery, Undo, Redo

# Convenience pattern functions
export dagplot_chain, dagplot_fork, dagplot_collider
export dagplot_confounding, dagplot_mediation
export dagplot_confounded, dagplot_frontdoor, dagplot_iv_confounded, dagplot_m_bias

# Auto-alignment
export compute_auto_label_aligns
export align_to_direction
export OUTER_LABEL_DISTANCE, OUTER_LABEL_COLOR, OUTER_LABEL_NODE_SIZE
export DEFAULT_NODE_GAP_INNER, DEFAULT_NODE_GAP_OUTER
# Layout utilities
export estimate_label_extent, compute_label_bounds, compute_padded_limits
export estimate_label_pixel_size, node_size_for_inner_label, fit_node_sizes_to_labels
export FIT_NODE_LABEL_PADDING, FIT_NODE_MIN_SIZE, FIT_NODE_RECT_ASPECT, FIT_NODE_MARKER
export CurvedEdge, DEFAULT_EDGE_BOW
export DAGLayoutResult, classify_graph_kind, compute_graph_layout, feedback_edge_mask, edge_waypoint_vector, count_layered_crossings
export time_indexed_layout, dagplot_time_indexed, temporal_layout, dagplot_temporal
export hierarchical_plate_layout, dagplot_hierarchical, dagplot_hierarchical!
export interval_summary_node_marker, marker_for_value_representation

# Themes and styling
export dag_theme
export DAGStyle, default_style, minimal_style, bold_style, presentation_style
export NODE_COLOR_CONFOUNDER, NODE_COLOR_MEDIATOR
export NODE_COLOR_EFFECT, NODE_COLOR_SWIG_FIXED
export COLOR_NEUTRAL_FILL, COLOR_NEUTRAL_STROKE
export COLOR_EXPOSURE_FILL, COLOR_EXPOSURE_STROKE
export COLOR_OUTCOME_FILL, COLOR_OUTCOME_STROKE, COLOR_ROLE_LABEL
export DEFAULT_NODE_COLOR
export TREATMENT_STROKEWIDTH, OUTCOME_STROKEWIDTH
export MODIFIER_EDGE_STYLE, MODIFIER_EDGE_COLOR, MODIFIER_EDGE_WIDTH
export UNDIRECTED_EDGE_COLOR
export apply_dag_theme!

# Types
export NodeType, Observed, Latent, Treatment, Outcome, Instrument, Confounder, Mediator, Collider
export EffectMeasure, SwigFixed
export NodeSpec, EdgeSpec, DAGSpec
export EdgeType, Directed, Bidirected, Undirected, Modifier
export node, edge
export default_node_color, default_node_marker, default_node_strokewidth
export default_node_strokecolor, default_node_label_color

# Node type styling
export node_type_marker, node_type_color, node_type_strokewidth, node_type_strokecolor
export node_type_label_color
export apply_node_type_styling
export observation_style
export typed_confounding_graph, typed_mediation_graph, typed_instrumental_graph, typed_collider_graph

# Visual grammar (interactions / DiD SWIGs)
export modifier_edge, dagplot_side_by_side
export did_2x2_factual_spec, did_2x2_swig_spec
export did_2x2_factual_layout, did_2x2_swig_layout, dagplot_did_swig

# Smart / dagitty-style colouring
export SmartNodeRole, SmartExposure, SmartOutcome
export SmartAncestorExposure, SmartAncestorOutcome, SmartAncestorBoth, SmartIrrelevant
export smart_node_color, smart_label_color
export ancestors_via_graphs, ancestor_sets, classify_smart_roles
export smart_style_for_graph, apply_smart_kwargs, dagplot_smart
export temporal_node_index, temporal_variable_time, propagate_temporal_smart_roles
export smart_style_for_temporal_graph, temporal_role_styling, apply_temporal_smart_kwargs
export SMART_COLOR_EXPOSURE, SMART_COLOR_OUTCOME
export SMART_COLOR_ANC_EXPOSURE, SMART_COLOR_ANC_OUTCOME, SMART_COLOR_ANC_BOTH
export SMART_COLOR_IRRELEVANT

# Utilities
export get_node_positions, graph_extent, is_dag, edge_list
export adjacency_to_graph, graph_from_edges, graph_from_structural_matrix
export ensure_structural_self_loops!
export chain_graph, fork_graph, collider_graph, confounding_graph, mediation_graph, instrumental_graph
export digraph_skeleton, dagplot_skeleton
export structural_edge_labels, edge_coefficient_labels
export edge_terminal_markers, INHIBITORY_EDGE_MARKER

# Bidirected edges / Mixed graphs
export MixedGraph, mixed_graph
export add_directed_edge!, add_bidirected_edge!
export has_bidirected_edge, bidirected_edges, num_bidirected_edges
export compute_bidirected_path, compute_all_bidirected_paths, bidirected_arrow_positions
export confounded_graph, frontdoor_graph, iv_confounded_graph, m_bias_graph, m_bias_spec

# Paths (data for highlights — not identification algorithms)
export CausalPath, PathSegment
export path_edges, is_directed_path

# Highlighting
export HighlightSpec
export highlight_from_path, highlight_from_paths
export highlight_adjustment_set, highlight_backdoor_paths
export dagplot_highlighted, dagplot_highlighted!
export dagplot_backdoor, dagplot_dsep, dagplot_causal_paths, dagplot_adjustment
export dsep_axis_title, dsep_axis_subtitle, apply_dsep_axis_labels!

# Interventions (graph surgery + drawing)
export Intervention, CausalQuery
export do_surgery, do_surgery!
export intervention_label, format_intervention_labels
export dagplot_intervention, dagplot_intervention!
export dagplot_do, dagplot_comparison, dagplot_do_comparison
export query_to_string

# Constants
export DEFAULT_NODE_SIZE, DEFAULT_NODE_COLOR, DEFAULT_EDGE_COLOR
export DEFAULT_LABEL_FONTSIZE, DEFAULT_LABEL_DISTANCE, DEFAULT_LABEL_POSITION, DEFAULT_SELFEDGE_SIZE

# Graph construction helpers from Graphs.jl
export SimpleDiGraph, DiGraph, add_edge!, has_edge, nv, ne

using PrecompileTools: @setup_workload, @compile_workload

@setup_workload begin
    @compile_workload begin
        _s = from_dagitty("dag { Z -> X; Z -> Y; X -> Y; X [exposure]; Y [outcome] }")
        to_dagitty(_s)
        to_julia_code(_s)
        _g = DiGraph(3)
        add_edge!(_g, 1, 2); add_edge!(_g, 1, 3); add_edge!(_g, 2, 3)
        _lay = compute_graph_layout(_g)
        compute_auto_label_aligns(_g, _lay.positions)
    end
end

end # module
