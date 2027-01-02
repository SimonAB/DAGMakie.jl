# SPDX-License-Identifier: MIT

# Emit literals independently of arbitrary show methods and of the caller's imports.
_julia_literal(value::Union{Nothing,Missing,Bool,String,Symbol}) = repr(value)
_julia_literal(value::Union{Int8,Int16,Int32,Int64,Int128,UInt8,UInt16,UInt32,UInt64,UInt128}) =
    "$(typeof(value))($(string(value)))"
_julia_literal(value::Union{Float16,Float32,Float64}) =
    isfinite(value) ? repr(value) : "$(typeof(value))($(string(Float64(value))))"
function _julia_literal(value::Tuple)
    arguments = join(map(_julia_literal, value), ", ")
    return "(" * arguments * (length(value) == 1 ? ",)" : ")")
end

_julia_literal(value::Vector) = "[" * join(map(_julia_literal, value), ", ") * "]"

function _julia_literal(value::Dict{Symbol})
    entries = sort!(collect(value); by=first)
    pairs = ["$(_julia_literal(key)) => $(_julia_literal(item))" for (key, item) in entries]
    return "Dict{Symbol,Any}(" * join(pairs, ", ") * ")"
end

function _julia_literal(value)
    throw(ArgumentError("Julia export cannot express metadata of type $(typeof(value))"))
end

_codegen_id(id::NodeID) = "DAGMakie.NodeID($(repr(id.value)))"

function _codegen!(io, state, ::Val{:dagmakie})
    println(io, "import DAGMakie")
    println(io, "state = let state = DAGMakie.DAGState(; graph_kind=$(repr(state.semantics.graph_kind)))")
    for id in state.semantics.order
        node = state.semantics.nodes[id]
        arguments = "$(_codegen_id(id)), $(repr(node.label))"
        options = ["position=$(_julia_literal(state.layout[id]))"]
        node.node_type != Observed && push!(options, "node_type=DAGMakie.$(node.node_type)")
        isempty(node.metadata) || push!(options, "metadata=$(_julia_literal(node.metadata))")
        println(io, "    DAGMakie.apply_command!(state, DAGMakie.AddNode(",
                arguments, "; ", join(options, ", "), "))")
    end
    for edge in state.semantics.edges
        arguments = "$(_codegen_id(edge.src)), $(_codegen_id(edge.dst))"
        options = String[]
        edge.edge_type != Directed && push!(options, "edge_type=DAGMakie.$(edge.edge_type)")
        edge.lag === nothing || push!(options, "lag=$(edge.lag)")
        isempty(edge.metadata) || push!(options, "metadata=$(_julia_literal(edge.metadata))")
        suffix = isempty(options) ? "" : "; " * join(options, ", ")
        println(io, "    DAGMakie.apply_command!(state, DAGMakie.AddEdge(", arguments, suffix, "))")
    end
    options = String[]
    for role in _DAG_QUERY_ROLES
        ids = getproperty(state.query, role)
        isempty(ids) || push!(options, "$role=[" * join(map(_codegen_id, ids), ", ") * "]")
    end
    state.query.estimand === :total || push!(options, "estimand=$(repr(state.query.estimand))")
    if !isempty(options)
        println(io, "    query = DAGMakie.DAGQuery(; ", join(options, ", "), ")")
        println(io, "    DAGMakie.apply_command!(state, DAGMakie.SetQuery(query))")
    end
    println(io, "    empty!(state.history.undo)")
    println(io, "    state")
    println(io, "end")
end

function _codegen!(io, state, ::Val{:causaldynamics})
    state.semantics.graph_kind == :dag ||
        throw(ArgumentError("CausalDynamics graph export requires graph_kind=:dag"))
    edges = state.semantics.edges
    all(edge -> edge.lag === nothing && edge.edge_type in (Directed, Bidirected), edges) ||
        throw(ArgumentError("CausalDynamics graph export requires unlagged directed or bidirected edges"))
    order = state.semantics.order
    index = Dict(id => i for (i, id) in enumerate(order))
    n_vertices = length(order) + count(edge -> edge.edge_type == Bidirected, edges)
    println(io, "import CausalDynamics")
    println(io, "graph = CausalDynamics.CausalGraph(", n_vertices, ")")
    for (i, id) in enumerate(order)
        node = state.semantics.nodes[id]
        println(io, "CausalDynamics.set_node_prop!(graph, $i, :name, ", repr(Symbol(id.value)), ")")
        println(io, "CausalDynamics.set_node_prop!(graph, $i, :label, ", repr(node.label), ")")
        println(io, "CausalDynamics.set_node_prop!(graph, $i, :position, ",
                _julia_literal(state.layout[id]), ")")
    end
    latent = Int[index[id] for id in order if
        id in state.query.latent || state.semantics.nodes[id].node_type === Latent]
    next_latent = length(order) + 1
    for edge in edges
        src, dst = index[edge.src], index[edge.dst]
        if edge.edge_type == Directed
            println(io, "CausalDynamics.add_edge!(graph, $src, $dst)")
        else
            println(io, "CausalDynamics.add_edge!(graph, $next_latent, $src)")
            println(io, "CausalDynamics.add_edge!(graph, $next_latent, $dst)")
            push!(latent, next_latent)
            next_latent += 1
        end
    end
    for i in latent
        println(io, "CausalDynamics.set_node_prop!(graph, $i, :latent, true)")
    end
    for role in (:exposure, :outcome, :conditioning)
        ids = Int[index[id] for id in getproperty(state.query, role)]
        println(io, "CausalDynamics.set_prop!(graph, :$role, ", repr(ids), ")")
    end
    println(io, "graph")
end

"""Prefer a bare Julia name when the label is a safe identifier; otherwise quote it."""
function _dag_codegen_name(label::AbstractString)
    if Base.isidentifier(label)
        parsed = Meta.parse(label; raise=false)
        if parsed isa Symbol && string(parsed) == label
            return label
        end
    end
    return repr(String(label))
end

_dag_codegen_name(id::NodeID) = _dag_codegen_name(id.value)

"""Emit a `@dag` endpoint, using timed form when `lag` is set."""
function _dag_codegen_endpoint(id::NodeID, lag, which::Symbol)
    name = _dag_codegen_name(id)
    lag === nothing && return name
    which === :source && return "$name(t)"
    lag == 0 && return "$name(t)"
    lag > 0 || throw(ArgumentError("@dag export requires a non-negative lag, got $lag"))
    return "$name(t+$lag)"
end

"""True when structure and roles fit the `@dag` declaration language."""
function _dag_codegen_capable(state::DAGState)
    for edge in state.semantics.edges
        edge.edge_type in (Directed, Bidirected) || return false
        edge.edge_type == Bidirected && edge.lag !== nothing && return false
        isempty(edge.metadata) || return false
    end
    for id in state.semantics.order
        node = state.semantics.nodes[id]
        node.label == id.value || return false
        # Latent display type is fine when the latent query role also lists the node;
        # other specialised display types need the command API.
        if node.node_type === Latent
            id in state.query.latent || return false
        elseif node.node_type !== Observed
            return false
        end
    end
    for role in _DAG_AUTHORING_ROLES
        all(id -> haskey(state.semantics.nodes, id), getproperty(state.query, role)) || return false
    end
    state.query.estimand in _DAG_QUERY_ESTIMANDS || return false
    return true
end

function _codegen!(io, state, ::Val{:dag})
    _dag_codegen_capable(state) || throw(ArgumentError(
        "@dag export supports directed / bidirected structure, query roles, and estimands only; use target=:dagmakie for edge metadata, specialised node types, or other edge types.",
    ))
    println(io, "using DAGMakie")
    println(io)
    println(io, "state = @dag begin")
    sem = state.semantics
    if sem.graph_kind === :digraph && !any(e -> something(e.lag, 0) > 0, sem.edges)
        println(io, "    graph_kind = :digraph")
    end
    # The macro assigns indices in first-appearance order. Declare nodes up
    # front only when printing arrows first would change the graph indices.
    encountered = unique([id for e in sem.edges for id in (e.src, e.dst)])
    declare_all = encountered != sem.order[1:length(encountered)]
    if declare_all
        for id in sem.order
            println(io, "    ", _dag_codegen_name(id))
        end
    end
    for edge in state.semantics.edges
        src = _dag_codegen_endpoint(edge.src, edge.lag, :source)
        dst = _dag_codegen_endpoint(edge.dst, edge.lag, :target)
        if edge.edge_type == Bidirected
            println(io, "    $src ↔ $dst")
        else
            println(io, "    $src → $dst")
        end
    end
    if !declare_all
        for id in sem.order[length(encountered)+1:end]
            println(io, "    ", _dag_codegen_name(id))
        end
    end
    for role in _DAG_AUTHORING_ROLES
        ids = getproperty(state.query, role)
        isempty(ids) && continue
        if length(ids) == 1
            println(io, "    $role = $(_dag_codegen_name(only(ids)))")
        else
            names = join(_dag_codegen_name.(ids), ", ")
            println(io, "    $role = ($names)")
        end
    end
    state.query.estimand === :total ||
        println(io, "    estimand = $(repr(state.query.estimand))")
    println(io, "end")
    for id in sem.order
        metadata = sem.nodes[id].metadata
        isempty(metadata) && continue
        println(io, "apply_command!(state, SetNodeMetadata(NodeID(", repr(id.value),
                "), ", _julia_literal(metadata), "))")
    end
    # Layout stays outside `@dag`: same pattern as lecture demos (structure, then MoveNode).
    if !isempty(state.semantics.order)
        println(io)
        for id in state.semantics.order
            position = _julia_literal(state.layout[id])
            println(io, "apply_command!(state, MoveNode(NodeID(", repr(id.value), "), ", position, "))")
        end
    end
end

_codegen!(io, state, ::Val{T}) where {T} =
    throw(ArgumentError("Unknown Julia export target $(repr(T))"))

"""
    to_julia_code(state; target=:dagmakie) -> String

Generate Julia source for the current graph.

- `:dag` — readable [`@dag`](@ref) block (structure, query roles including
  `intervention_preview`, and `estimand`), followed by `SetNodeMetadata` for
  node attributes and [`MoveNode`](@ref) lines for canvas layout. Preferred for
  teaching and the Graph Studio code panel when the graph fits that language.
- `:dagmakie` — validated command script (`AddNode` / `AddEdge` / `SetQuery`) that
  round-trips positions, metadata, estimands and specialised display types.
- `:causaldynamics` — static `CausalGraph` (bidirected edges become latent parents).

```julia
code = to_julia_code(from_dagitty("dag { X -> Y }"); target=:dag)
```
"""
function to_julia_code(state::DAGState; target::Symbol=:dagmakie)
    io = IOBuffer()
    _codegen!(io, state, Val(target))
    return String(take!(io))
end
