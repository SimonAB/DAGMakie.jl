# SPDX-License-Identifier: MIT

"""
    dagplot(state::DAGState; kwargs...)

Plot the current state at its stored canvas positions. Query intervention
preview applies display surgery to the derived graph only. Role keyword
arguments (`exposure`, `outcome`, `adjustment`) accept node names as `Symbol`,
`AbstractString`, `NodeID`, or integer vertex indices (and collections thereof
for `adjustment`).
"""
function dagplot(state::DAGState; kwargs...)
    graph, options = _state_plot_inputs(state, kwargs)
    return dagplot(graph; options...)
end

"""
    dagplot!(ax, state::DAGState; kwargs...)

Plot the current state into an existing axis using its stored canvas positions.
Role keyword arguments (`exposure`, `outcome`, `adjustment`) accept `Symbol`,
`AbstractString`, `NodeID`, or integer vertex indices.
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

function _resolve_state_node_ref(ref, id_to_idx::AbstractDict{NodeID, Int})
    ref === nothing && return nothing
    ref isa Integer && return Int(ref)
    if ref isa NodeID
        haskey(id_to_idx, ref) || throw(ArgumentError("Unknown DAG node ID: $(repr(ref))"))
        return id_to_idx[ref]
    end
    if ref isa Symbol || ref isa AbstractString
        nid = NodeID(string(ref))
        haskey(id_to_idx, nid) || throw(ArgumentError("Unknown DAG node: $(repr(ref))"))
        return id_to_idx[nid]
    end
    return ref
end

function _resolve_state_node_set(refs, id_to_idx::AbstractDict{NodeID, Int})
    refs === nothing && return nothing
    if refs isa Symbol || refs isa AbstractString || refs isa NodeID
        return Set{Int}([_resolve_state_node_ref(refs, id_to_idx)])
    elseif refs isa Integer
        return Set{Int}([Int(refs)])
    elseif refs isa AbstractSet || refs isa AbstractVector || refs isa Tuple
        return Set{Int}(_resolve_state_node_ref(r, id_to_idx) for r in refs)
    end
    return refs
end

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
    resolved_exposure = haskey(kwargs, :exposure) ?
        _resolve_state_node_ref(kwargs[:exposure], id_to_idx) :
        _plot_query_endpoint(query.exposure, id_to_idx)
    resolved_outcome = haskey(kwargs, :outcome) ?
        _resolve_state_node_ref(kwargs[:outcome], id_to_idx) :
        _plot_query_endpoint(query.outcome, id_to_idx)
    resolved_adjustment = haskey(kwargs, :adjustment) ?
        _resolve_state_node_set(kwargs[:adjustment], id_to_idx) :
        Set(id_to_idx[id] for id in query.conditioning)
    base_options = (
        labels = haskey(kwargs, :nlabels) ? nothing : [node.label for node in nodes],
        node_color = role_styling ? styling.colors : nothing,
        node_marker = markers,
        node_strokecolor = role_styling ? styling.strokecolors : nothing,
        node_strokewidth = role_styling ? styling.strokewidths : nothing,
        nlabels_color = role_styling &&
            get(kwargs, :label_position, DEFAULT_LABEL_POSITION) === :inner ?
            styling.label_colors : nothing,
    )
    options = merge(
        base_options,
        NamedTuple(kwargs),
        (
            exposure = resolved_exposure,
            outcome = resolved_outcome,
            adjustment = resolved_adjustment,
            layout = DAGPosition[state.layout[id] for id in ids],
        ),
    )
    return isempty(bidirected) ? graph : MixedGraph(graph, bidirected), options
end
