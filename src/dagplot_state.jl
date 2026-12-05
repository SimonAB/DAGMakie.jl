# SPDX-License-Identifier: MIT

"""
    dagplot(state::DAGState; kwargs...)

Plot the current state at its stored canvas positions. Query intervention
preview applies display surgery to the derived graph only.
"""
function dagplot(state::DAGState; kwargs...)
    graph, options = _state_plot_inputs(state, kwargs)
    return dagplot(graph; options...)
end

"""
    dagplot!(ax, state::DAGState; kwargs...)

Plot the current state into an existing axis using its stored canvas positions.
"""
function dagplot!(ax, state::DAGState; kwargs...)
    graph, options = _state_plot_inputs(state, kwargs)
    return dagplot!(ax, graph; options...)
end

function _state_node_type(node, query)
    node.id in query.latent && return Latent
    node.id in query.exposure && return Treatment
    node.id in query.outcome && return Outcome
    return node.node_type
end

_plot_query_endpoint(ids, id_to_idx) = length(ids) == 1 ? id_to_idx[only(ids)] : nothing

function _state_plot_inputs(state, kwargs)
    (; graph, id_to_idx) = derive_graph(state)
    ids = state.semantics.order
    query = state.query
    intervened = Set(query.intervention_preview)
    if !isempty(intervened)
        graph = do_surgery(graph, [id_to_idx[id] for id in intervened])
    end
    bidirected = [
        (id_to_idx[edge.src], id_to_idx[edge.dst]) for edge in state.semantics.edges
        if edge.edge_type === Bidirected && edge.src ∉ intervened && edge.dst ∉ intervened
    ]
    nodes = [state.semantics.nodes[id] for id in ids]
    styling = apply_node_type_styling(NodeType[_state_node_type(node, query) for node in nodes])
    markers = map(nodes, styling.markers) do node, marker
        representation = get(node.metadata, :value_representation, nothing)
        return representation isa Symbol ? marker_for_value_representation(representation) : marker
    end
    role_styling = resolve_color_by(; color_by = get(kwargs, :color_by, nothing)) === nothing
    options = (
        labels = haskey(kwargs, :nlabels) ? nothing : [node.label for node in nodes],
        node_color = role_styling ? styling.colors : nothing,
        node_marker = markers,
        node_strokecolor = role_styling ? styling.strokecolors : nothing,
        node_strokewidth = role_styling ? styling.strokewidths : nothing,
        nlabels_color = role_styling &&
            get(kwargs, :label_position, DEFAULT_LABEL_POSITION) === :inner ?
            styling.label_colors : nothing,
        exposure = _plot_query_endpoint(query.exposure, id_to_idx),
        outcome = _plot_query_endpoint(query.outcome, id_to_idx),
        adjustment = Set(id_to_idx[id] for id in query.conditioning),
        kwargs...,
        layout = DAGPosition[state.layout[id] for id in ids],
    )
    return isempty(bidirected) ? graph : MixedGraph(graph, bidirected), options
end
