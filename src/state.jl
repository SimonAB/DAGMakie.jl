# SPDX-License-Identifier: MIT

"""
    NodeID(value)

Immutable graph identity independent of a node's label and derived vertex index.
Construct from a non-empty string or integer.
"""
struct NodeID
    value::String

    function NodeID(value::AbstractString)
        isempty(value) && throw(ArgumentError("Node ID cannot be empty."))
        return new(String(value))
    end
end

NodeID(value::Integer) = NodeID(string(value))
Base.:(==)(a::NodeID, b::NodeID) = a.value == b.value
Base.hash(id::NodeID, h::UInt) = hash(id.value, h)

const DAGPosition = NTuple{2, Float64}

"""
A node's identity, label, display type, position and metadata.
Use [`node_state`](@ref) to obtain a snapshot from an editable graph.
"""
struct DAGNodeState
    id::NodeID
    label::String
    node_type::NodeType
    position::DAGPosition
    metadata::Dict{Symbol, Any}
end

struct DAGNodeSemantics
    id::NodeID
    label::String
    node_type::NodeType
    metadata::Dict{Symbol, Any}
end

"""
An edge between two stable node IDs, with a directed lag and optional metadata.
Bidirected edges represent latent confounding and have no lag.
"""
struct DAGEdgeState
    src::NodeID
    dst::NodeID
    edge_type::EdgeType
    lag::Union{Nothing, Int}
    metadata::Dict{Symbol, Any}
end

const _DAG_QUERY_ROLES = (:exposure, :outcome, :conditioning, :latent, :intervention_preview)
const _DAG_QUERY_ESTIMANDS = (:total, :direct, :indirect)

"""
    DAGQuery(; exposure=[], outcome=[], conditioning=[], latent=[], intervention_preview=[], estimand=:total)

The node IDs assigned to each query role and the target `estimand` (`:total`,
`:direct` or `:indirect`). `intervention_preview` controls display surgery. Query roles are
independent of the nodes' display types.
"""
struct DAGQuery
    exposure::Vector{NodeID}
    outcome::Vector{NodeID}
    conditioning::Vector{NodeID}
    latent::Vector{NodeID}
    intervention_preview::Vector{NodeID}
    estimand::Symbol
    function DAGQuery(
        exposure::Vector{NodeID},
        outcome::Vector{NodeID},
        conditioning::Vector{NodeID},
        latent::Vector{NodeID},
        intervention_preview::Vector{NodeID},
        estimand::Symbol = :total,
    )
        estimand in _DAG_QUERY_ESTIMANDS ||
            throw(ArgumentError("DAGQuery estimand must be :total, :direct, or :indirect, got $(repr(estimand))."))
        return new(exposure, outcome, conditioning, latent, intervention_preview, estimand)
    end
end

function DAGQuery(;
    exposure = NodeID[],
    outcome = NodeID[],
    conditioning = NodeID[],
    latent = NodeID[],
    intervention_preview = NodeID[],
    estimand::Symbol = :total,
)
    return DAGQuery(
        collect(NodeID, exposure), collect(NodeID, outcome),
        collect(NodeID, conditioning), collect(NodeID, latent),
        collect(NodeID, intervention_preview), estimand,
    )
end

_query_roles(query::DAGQuery) = (
    query.exposure, query.outcome, query.conditioning,
    query.latent, query.intervention_preview,
)

struct DAGSemantics
    graph_kind::Symbol
    nodes::Dict{NodeID, DAGNodeSemantics}
    order::Vector{NodeID}
    edges::Vector{DAGEdgeState}
end

mutable struct DAGSnapshot
    semantics::DAGSemantics
    layout::Dict{NodeID, DAGPosition}
    query::DAGQuery
end

struct DAGChange
    semantics::Bool
    layout::Bool
    query::Bool
end

struct DAGHistoryEntry
    snapshot::DAGSnapshot
    change::DAGChange
end

struct DAGHistory
    undo::Vector{DAGHistoryEntry}
    redo::Vector{DAGHistoryEntry}
end

"""
    DAGState(; graph_kind=:dag)

The canonical editable graph with separate semantics, layout and query
partitions. The `:dag` graph kind requires an acyclic directed projection.
Use `:digraph` for feedback graphs. Inspect the partitions directly and edit
them through [`apply_command!`](@ref) to retain validation and undo history.
"""
mutable struct DAGState
    semantics::DAGSemantics
    layout::Dict{NodeID, DAGPosition}
    query::DAGQuery
    revision::Int
    semantic_revision::Int
    history::DAGHistory
end

function DAGState(; graph_kind::Symbol = :dag)
    graph_kind in (:dag, :digraph) ||
        throw(ArgumentError("Graph kind must be :dag or :digraph."))
    semantics = DAGSemantics(graph_kind, Dict{NodeID, DAGNodeSemantics}(), NodeID[], DAGEdgeState[])
    return DAGState(
        semantics, Dict{NodeID, DAGPosition}(), DAGQuery(), 0, 0,
        DAGHistory(DAGHistoryEntry[], DAGHistoryEntry[]),
    )
end

"""
    node_state(state::DAGState, id::NodeID) -> DAGNodeState

Read a node's current semantics and position together. The returned metadata
is independent of the graph's metadata.
"""
function node_state(state::DAGState, id::NodeID)
    node = state.semantics.nodes[id]
    return DAGNodeState(id, node.label, node.node_type, state.layout[id], deepcopy(node.metadata))
end

"""
    derive_graph(state::DAGState)

Derive a fresh directed graph and its `id_to_idx` map in node insertion order.
Bidirected edges remain available on `state.semantics.edges`.
"""
derive_graph(state::DAGState) = _derive_graph(state.semantics)

function _derive_graph(semantics::DAGSemantics)
    id_to_idx = Dict(id => index for (index, id) in enumerate(semantics.order))
    graph = SimpleDiGraph(length(id_to_idx))
    for edge in semantics.edges
        edge.edge_type === Directed || continue
        add_edge!(graph, id_to_idx[edge.src], id_to_idx[edge.dst])
    end
    return (; graph, id_to_idx)
end
