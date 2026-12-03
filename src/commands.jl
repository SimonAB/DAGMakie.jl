# SPDX-License-Identifier: MIT

"""Supertype of validated graph editing commands accepted by [`apply_command!`](@ref)."""
abstract type Command end

"""
    AddNode(id, label; node_type=Observed, position=(0, 0), metadata=Dict())

Insert a node with the given ID and canvas position.
"""
struct AddNode <: Command
    node::DAGNodeState
end

function AddNode(id::NodeID, label::AbstractString;
    node_type::NodeType = Observed,
    position = (0, 0),
    metadata = Dict{Symbol, Any}(),
)
    return AddNode(DAGNodeState(id, String(label), node_type, position, Dict{Symbol, Any}(metadata)))
end

"""Remove a node, its incident edges and its query roles."""
struct RemoveNode <: Command
    id::NodeID
end

"""Set a node's canvas position without changing its causal semantics."""
struct MoveNode <: Command
    id::NodeID
    position::DAGPosition
end

"""Rename a node's display label and update its `NodeID` across edges, layout, and query roles."""
struct RenameNode <: Command
    id::NodeID
    label::String
end

"""Replace a node's metadata dictionary atomically."""
struct SetNodeMetadata <: Command
    id::NodeID
    metadata::Dict{Symbol, Any}
end

SetNodeMetadata(id::NodeID, metadata::AbstractDict) =
    SetNodeMetadata(id, Dict{Symbol, Any}(Symbol(k) => v for (k, v) in metadata))

"""
    AddEdge(src, dst; edge_type=Directed, lag=nothing, metadata=Dict())

Insert a directed or bidirected edge. Positive directed lags require a
`:digraph`. The endpoints must already exist.
"""
struct AddEdge <: Command
    edge::DAGEdgeState
end

function AddEdge(src::NodeID, dst::NodeID;
    edge_type::EdgeType = Directed, lag = nothing, metadata = Dict{Symbol, Any}(),
)
    return AddEdge(DAGEdgeState(src, dst, edge_type, lag, Dict{Symbol, Any}(metadata)))
end

"""
    RemoveEdge(src, dst; edge_type=Directed, lag=nothing)

Remove an edge by endpoints, type and lag. Bidirected endpoint order is immaterial.
"""
struct RemoveEdge <: Command
    src::NodeID
    dst::NodeID
    edge_type::EdgeType
    lag::Union{Nothing, Int}
end

RemoveEdge(src::NodeID, dst::NodeID; edge_type::EdgeType = Directed, lag = nothing) =
    RemoveEdge(src, dst, edge_type, lag)

"""Replace the current [`DAGQuery`](@ref) after validating its node IDs."""
struct SetQuery <: Command
    query::DAGQuery
end

"""Restore the previous accepted edit, if available."""
struct Undo <: Command end

"""Reapply the most recently undone edit, if available."""
struct Redo <: Command end

"""
The revisions and affected partitions returned by [`apply_command!`](@ref).
`semantic_revision` advances for semantics or query changes, independent of
layout changes.
"""
struct StateDiff
    revision::Int
    semantic_revision::Int
    semantics_changed::Bool
    layout_changed::Bool
    query_changed::Bool
end

_snapshot(state::DAGState) = DAGSnapshot(state.semantics, state.layout, state.query)

function _copy_snapshot(state::DAGState)
    semantics = state.semantics
    copied = DAGSemantics(
        semantics.graph_kind, copy(semantics.nodes), copy(semantics.order), copy(semantics.edges),
    )
    return DAGSnapshot(copied, copy(state.layout), state.query)
end

_command_snapshot(state::DAGState, ::Command) = _copy_snapshot(state)
_command_snapshot(state::DAGState, ::MoveNode) =
    DAGSnapshot(state.semantics, copy(state.layout), state.query)
_command_snapshot(state::DAGState, ::SetQuery) = _snapshot(state)

function _commit!(state::DAGState, snapshot::DAGSnapshot, change::DAGChange)
    state.semantics = snapshot.semantics
    state.layout = snapshot.layout
    state.query = snapshot.query
    state.revision += 1
    state.semantic_revision += change.semantics || change.query
    return _state_diff(state, change)
end

_state_diff(state::DAGState, change::DAGChange) =
    StateDiff(state.revision, state.semantic_revision, change.semantics, change.layout, change.query)

const NO_DAG_CHANGE = DAGChange(false, false, false)

"""
    apply_command!(state, command; expected_revision=nothing) -> StateDiff

Validate and apply one command atomically. Pass the last observed revision to
reject stale edits. Accepted changes create an undo entry, and new edits clear
the redo stack. A rejected command leaves the graph and history intact.
"""
function apply_command!(state::DAGState, ::Undo;
    expected_revision::Union{Nothing, Int} = nothing,
)
    expected_revision === nothing || expected_revision == state.revision ||
        throw(ArgumentError("Stale graph revision $expected_revision. Current revision is $(state.revision)."))
    return _restore!(state, state.history.undo, state.history.redo)
end

function apply_command!(state::DAGState, ::Redo;
    expected_revision::Union{Nothing, Int} = nothing,
)
    expected_revision === nothing || expected_revision == state.revision ||
        throw(ArgumentError("Stale graph revision $expected_revision. Current revision is $(state.revision)."))
    return _restore!(state, state.history.redo, state.history.undo)
end

function apply_command!(state::DAGState, command::Command;
    expected_revision::Union{Nothing, Int} = nothing,
)
    expected_revision === nothing || expected_revision == state.revision ||
        throw(ArgumentError("Stale graph revision $expected_revision. Current revision is $(state.revision)."))
    candidate = _command_snapshot(state, command)
    change = _apply!(candidate, command)
    change === NO_DAG_CHANGE && return _state_diff(state, change)
    push!(state.history.undo, DAGHistoryEntry(_snapshot(state), change))
    empty!(state.history.redo)
    return _commit!(state, candidate, change)
end

function _restore!(state, from, to)
    isempty(from) && return _state_diff(state, NO_DAG_CHANGE)
    entry = pop!(from)
    push!(to, DAGHistoryEntry(_snapshot(state), entry.change))
    return _commit!(state, entry.snapshot, entry.change)
end

function _require_node(semantics, id)
    haskey(semantics.nodes, id) || throw(ArgumentError("Unknown node ID $(repr(id.value))."))
    return semantics.nodes[id]
end

function _validate_position(position)
    all(isfinite, position) || throw(ArgumentError("Node position must be finite."))
    return position
end

function _validate_label(label)
    isempty(strip(label)) && throw(ArgumentError("Node label cannot be blank."))
    return label
end

function _apply!(snapshot::DAGSnapshot, command::AddNode)
    node = command.node
    haskey(snapshot.semantics.nodes, node.id) &&
        throw(ArgumentError("Duplicate node ID $(repr(node.id.value))."))
    _validate_label(node.label)
    snapshot.layout[node.id] = _validate_position(node.position)
    snapshot.semantics.nodes[node.id] = DAGNodeSemantics(
        node.id, node.label, node.node_type, deepcopy(node.metadata),
    )
    push!(snapshot.semantics.order, node.id)
    return DAGChange(true, true, false)
end

function _apply!(snapshot::DAGSnapshot, command::RemoveNode)
    id = command.id
    semantics = snapshot.semantics
    _require_node(semantics, id)
    delete!(semantics.nodes, id)
    filter!(!=(id), semantics.order)
    filter!(edge -> edge.src != id && edge.dst != id, semantics.edges)
    delete!(snapshot.layout, id)
    roles = _query_roles(snapshot.query)
    query_changed = any(role -> id in role, roles)
    if query_changed
        snapshot.query = DAGQuery(map(role -> filter(!=(id), role), roles)..., snapshot.query.estimand)
    end
    return DAGChange(true, true, query_changed)
end

function _apply!(snapshot::DAGSnapshot, command::MoveNode)
    _require_node(snapshot.semantics, command.id)
    position = _validate_position(command.position)
    snapshot.layout[command.id] == position && return NO_DAG_CHANGE
    snapshot.layout[command.id] = position
    return DAGChange(false, true, false)
end

function _apply!(snapshot::DAGSnapshot, command::RenameNode)
    old_id = command.id
    node = _require_node(snapshot.semantics, old_id)
    label = _validate_label(command.label)
    new_id = NodeID(strip(label))
    if new_id == old_id
        node.label == label && return NO_DAG_CHANGE
        snapshot.semantics.nodes[old_id] = DAGNodeSemantics(old_id, label, node.node_type, node.metadata)
        return DAGChange(true, false, false)
    end
    haskey(snapshot.semantics.nodes, new_id) &&
        throw(ArgumentError("Node ID $(repr(new_id.value)) already exists."))
    delete!(snapshot.semantics.nodes, old_id)
    snapshot.semantics.nodes[new_id] = DAGNodeSemantics(new_id, label, node.node_type, node.metadata)
    idx = findfirst(==(old_id), snapshot.semantics.order)
    idx !== nothing && (snapshot.semantics.order[idx] = new_id)
    for (i, edge) in pairs(snapshot.semantics.edges)
        if edge.src == old_id || edge.dst == old_id
            snapshot.semantics.edges[i] = DAGEdgeState(
                edge.src == old_id ? new_id : edge.src,
                edge.dst == old_id ? new_id : edge.dst,
                edge.edge_type,
                edge.lag,
                edge.metadata,
            )
        end
    end
    pos = pop!(snapshot.layout, old_id)
    snapshot.layout[new_id] = pos
    roles = _query_roles(snapshot.query)
    query_changed = any(role -> old_id in role, roles)
    if query_changed
        replace_id = role -> NodeID[id == old_id ? new_id : id for id in role]
        snapshot.query = DAGQuery(map(replace_id, roles)..., snapshot.query.estimand)
    end
    return DAGChange(true, true, query_changed)
end

function _apply!(snapshot::DAGSnapshot, command::SetNodeMetadata)
    node = _require_node(snapshot.semantics, command.id)
    next_meta = copy(command.metadata)
    node.metadata == next_meta && return NO_DAG_CHANGE
    snapshot.semantics.nodes[node.id] = DAGNodeSemantics(node.id, node.label, node.node_type, next_meta)
    return DAGChange(true, false, false)
end

function _matches_edge(edge, src, dst, edge_type, lag)
    edge.edge_type === edge_type && something(edge.lag, 0) == something(lag, 0) || return false
    return (edge.src == src && edge.dst == dst) ||
        (edge_type === Bidirected && edge.src == dst && edge.dst == src)
end

function _apply!(snapshot::DAGSnapshot, command::AddEdge)
    edge = command.edge
    semantics = snapshot.semantics
    _require_node(semantics, edge.src)
    _require_node(semantics, edge.dst)
    edge.edge_type in (Directed, Bidirected) ||
        throw(ArgumentError("Editable edges must be directed or bidirected."))
    lag = something(edge.lag, 0)
    lag >= 0 || throw(ArgumentError("Edge lag must be non-negative."))
    edge.edge_type === Bidirected && edge.lag !== nothing &&
        throw(ArgumentError("Bidirected edges cannot carry a lag."))
    semantics.graph_kind === :dag && lag > 0 &&
        throw(ArgumentError("Positive edge lags require graph_kind=:digraph."))
    edge.src == edge.dst && (semantics.graph_kind === :dag || edge.edge_type === Bidirected) &&
        throw(ArgumentError("This graph does not allow an edge from a node to itself."))
    any(e -> _matches_edge(e, edge.src, edge.dst, edge.edge_type, edge.lag), semantics.edges) &&
        throw(ArgumentError("Edge already exists."))
    push!(semantics.edges, deepcopy(edge))
    if semantics.graph_kind === :dag && edge.edge_type === Directed
        is_cyclic(_derive_graph(semantics).graph) &&
            throw(ArgumentError("Directed edge would introduce a cycle."))
    end
    return DAGChange(true, false, false)
end

function _apply!(snapshot::DAGSnapshot, command::RemoveEdge)
    edges = snapshot.semantics.edges
    index = findfirst(
        e -> _matches_edge(e, command.src, command.dst, command.edge_type, command.lag), edges,
    )
    index === nothing && throw(ArgumentError("Edge does not exist."))
    deleteat!(edges, index)
    return DAGChange(true, false, false)
end

function _apply!(snapshot::DAGSnapshot, command::SetQuery)
    roles = _query_roles(command.query)
    for role in roles
        allunique(role) || throw(ArgumentError("Query roles must contain unique node IDs."))
        for id in role
            _require_node(snapshot.semantics, id)
        end
    end
    roles == _query_roles(snapshot.query) &&
        command.query.estimand === snapshot.query.estimand && return NO_DAG_CHANGE
    snapshot.query = DAGQuery(map(copy, roles)..., command.query.estimand)
    return DAGChange(false, false, true)
end
