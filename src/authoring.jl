# SPDX-License-Identifier: MIT

const _DAG_AUTHORING_ROLES = (:exposure, :outcome, :conditioning, :latent)

"""
    @dag begin … end

Build an editable [`DAGState`](@ref) from directed / bidirected arrows and
query roles. Use bare names or literal strings for nodes. A name on its own
declares a node without adding an edge, and arrows introduce their endpoints
on first use. The same label refers to the same node throughout the block.
Each role may be set once to an existing node name, a tuple of names, or a
vector of names. [`evaluate_query`](@ref) checks whether those assignments
support the requested causal query.

Use `→` or `->` in a directed arrow chain. Use Unicode `↔` (or the ASCII
helper `bidirected(X, Y)`) for a single bidirected confounding arc; Julia
cannot parse DAGitty's `<->` token as an operator. Labels supply the node
IDs, all nodes start with the `Observed` display type, and positions come
from the standard graph layout. The `latent` query role explicitly declares
which nodes are latent for the query. [`RenameNode`](@ref) updates the ID
and its references when the label yields a different ID.
[`inspect_model`](@ref) reports the resulting state.

Time-indexed endpoints write discrete-time structure in SSM form. `H(t) → S(t)`
is a same-step edge (`lag = 0`); `H(t) → H(t+1)` and `S(t) → H(t+1)` are lag-1
edges. Any positive lag upgrades `graph_kind` to `:digraph`. Offsets must use
the literal index `t`, optionally plus or minus a non-negative integer literal
(`t+1`, `t-1`). Bare names and time-indexed names must not be mixed on one
arrow. Time indices set **edge lag only**; node `temporal_support` and related
metadata remain explicit scientific declarations via commands. Bidirected
edges cannot carry a lag and must not be mixed into a directed chain.

Prefer `@dag` for **structure-only** work (identification, roles, interchange,
figures). For Pearl-style structural equations, simulation, and `do(·)`, use
CausalDynamics `@scm` instead (see the authoring guide). Bidirected arcs are
the MAG / DAGitty shorthand for an unmeasured common cause; executable SCMs
should introduce an explicit latent instead.

```julia
state = @dag begin
    habitat → grazing → recruitment
    habitat → recruitment
    exposure = grazing
    outcome = recruitment
end

confounded = @dag begin
    X → Y
    X ↔ Y
    exposure = X
    outcome = Y
end

feedback = @dag begin
    R(t) → H(t) → S(t)
    R(t) → S(t)
    H(t) → H(t+1)
    S(t) → S(t+1)
    S(t) → H(t+1)
    exposure = H
    outcome = S
end
```
"""
macro dag(block)
    Meta.isexpr(block, :block) || throw(ArgumentError("@dag expects a begin … end block."))
    labels = String[]
    declared = Set{String}()
    # (src, dst, lag, bidirected)
    arrows = Tuple{String,String,Union{Nothing,Int},Bool}[]
    roles = Dict{Symbol,Tuple}()

    for statement in block.args
        statement isa LineNumberNode && continue
        if statement isa Union{Symbol,String} || _dag_authoring_is_timed_call(statement)
            label = _dag_authoring_endpoint(statement).label
            label in declared && throw(ArgumentError("Duplicate node declaration $(repr(label))."))
            push!(declared, label)
            push!(labels, label)
        elseif Meta.isexpr(statement, :(=), 2)
            role, value = statement.args
            role isa Symbol || throw(ArgumentError("A @dag query role must be a bare name."))
            role in _DAG_AUTHORING_ROLES ||
                throw(ArgumentError("Unknown @dag query role $(repr(role))."))
            haskey(roles, role) && throw(ArgumentError("Query role $role is already declared."))
            names = Meta.isexpr(value, (:tuple, :vect)) ? value.args : (value,)
            roles[role] = Tuple(_dag_authoring_endpoint(name).label for name in names)
        else
            bidirected = _dag_authoring_bidirected(statement)
            if bidirected !== nothing
                source, target = bidirected
                push!(labels, source.label, target.label)
                push!(arrows, _dag_authoring_bidirected_edge(source, target))
            else
                chain = _dag_authoring_chain(statement)
                for endpoint in chain
                    push!(labels, endpoint.label)
                end
                for i in 1:(length(chain) - 1)
                    push!(arrows, _dag_authoring_edge(chain[i], chain[i + 1]))
                end
            end
        end
    end

    query_roles = NamedTuple{_DAG_AUTHORING_ROLES}(
        Tuple(get(roles, role, ()) for role in _DAG_AUTHORING_ROLES),
    )
    return :(_authored_dag($(QuoteNode(Tuple(unique!(labels)))),
                          $(QuoteNode(Tuple(arrows))), $(QuoteNode(query_roles))))
end

function _dag_authoring_label(value)
    value isa Union{Symbol,String} ||
        throw(ArgumentError("A @dag node name must be a bare name or literal string."))
    return _validate_label(String(value))
end

function _dag_authoring_is_time_expr(expr)
    expr === :t && return true
    return Meta.isexpr(expr, :call, 3) &&
        expr.args[1] in (:+, :-) &&
        expr.args[2] === :t &&
        expr.args[3] isa Integer
end

_dag_authoring_is_timed_call(expr) =
    Meta.isexpr(expr, :call, 2) && expr.args[1] isa Symbol &&
    _dag_authoring_is_time_expr(expr.args[2])

function _dag_authoring_time_offset(expr)
    expr === :t && return 0
    if Meta.isexpr(expr, :call, 3) && expr.args[2] === :t && expr.args[3] isa Integer
        op = expr.args[1]
        step = Int(expr.args[3])
        step >= 0 || throw(ArgumentError(
            "A @dag time offset must use a non-negative integer literal, got $(repr(expr)).",
        ))
        op === :+ && return step
        op === :- && return -step
    end
    throw(ArgumentError(
        "A @dag time index must be `t`, `t+k`, or `t-k` with integer literal k, got $(repr(expr)).",
    ))
end

"""Parse a bare name, string, or timed call `Name(t±k)` into label and offset."""
function _dag_authoring_endpoint(expr)
    if expr isa Union{Symbol,String}
        return (; label=_dag_authoring_label(expr), offset=nothing)
    end
    if _dag_authoring_is_timed_call(expr)
        name, time = expr.args
        return (; label=_dag_authoring_label(name), offset=_dag_authoring_time_offset(time))
    end
    throw(ArgumentError(
        "A @dag endpoint must be a bare name, literal string, or timed form such as `H(t)` / `H(t+1)` (invalid endpoint).",
    ))
end

function _dag_authoring_edge(source, target)
    timed = source.offset !== nothing || target.offset !== nothing
    if !timed
        return (source.label, target.label, nothing, false)
    end
    source.offset !== nothing && target.offset !== nothing || throw(ArgumentError(
        "Time-indexed @dag arrows cannot mix bare names with timed endpoints.",
    ))
    lag = target.offset - source.offset
    lag >= 0 || throw(ArgumentError(
        "A @dag time-indexed arrow must not run backwards in time (got lag $lag).",
    ))
    return (source.label, target.label, lag, false)
end

function _dag_authoring_bidirected_edge(source, target)
    (source.offset === nothing && target.offset === nothing) || throw(ArgumentError(
        "Bidirected @dag edges cannot be time-indexed (no lag on ↔).",
    ))
    source.label == target.label && throw(ArgumentError(
        "A bidirected @dag edge cannot connect a node to itself.",
    ))
    return (source.label, target.label, nothing, true)
end

_dag_authoring_is_nested_edge(expr) =
    _dag_authoring_arrow(expr) !== nothing ||
    _dag_authoring_bidirected_call(expr) !== nothing ||
    (Meta.isexpr(expr, :call, 3) && expr.args[1] === :↔)

"""Return `(left, right)` endpoints for a binary bidirected statement, or `nothing`."""
function _dag_authoring_bidirected(statement)
    if Meta.isexpr(statement, :call, 3) && statement.args[1] === :↔
        left, right = statement.args[2], statement.args[3]
        (_dag_authoring_is_nested_edge(left) || _dag_authoring_is_nested_edge(right)) &&
            throw(ArgumentError("Bidirected @dag edges must be binary (`X ↔ Y`), not mixed chains."))
        return (_dag_authoring_endpoint(left), _dag_authoring_endpoint(right))
    end
    ascii = _dag_authoring_bidirected_call(statement)
    ascii === nothing && return nothing
    left, right = ascii
    (_dag_authoring_is_nested_edge(left) || _dag_authoring_is_nested_edge(right)) &&
        throw(ArgumentError("Bidirected @dag edges must be binary (`bidirected(X, Y)`), not mixed chains."))
    return (_dag_authoring_endpoint(left), _dag_authoring_endpoint(right))
end

_dag_authoring_bidirected_call(expr) =
    Meta.isexpr(expr, :call, 3) && expr.args[1] === :bidirected ?
        (expr.args[2], expr.args[3]) : nothing

function _dag_authoring_arrow(expr)
    if Meta.isexpr(expr, :call, 3) && expr.args[1] === :→
        return (expr.args[2], expr.args[3])
    elseif Meta.isexpr(expr, :->, 2)
        src, body = expr.args
        # Julia wraps the right-hand side of ASCII arrows in a function body.
        if Meta.isexpr(body, :block, 2) && body.args[1] isa LineNumberNode
            return (src, body.args[2])
        end
    end
    return nothing
end

function _dag_authoring_chain(statement)
    endpoints = NamedTuple{(:label, :offset),Tuple{String,Union{Nothing,Int}}}[]
    arrow = _dag_authoring_arrow(statement)
    while arrow !== nothing
        source, target = arrow
        (_dag_authoring_bidirected_call(source) === nothing &&
            !(Meta.isexpr(source, :call, 3) && source.args[1] === :↔)) ||
            throw(ArgumentError("Directed @dag chains cannot include bidirected edges (↔)."))
        push!(endpoints, _dag_authoring_endpoint(source))
        if Meta.isexpr(target, :call, 3) && target.args[1] === :↔
            throw(ArgumentError("Directed @dag chains cannot include bidirected edges (↔)."))
        end
        _dag_authoring_bidirected_call(target) === nothing ||
            throw(ArgumentError("Directed @dag chains cannot include bidirected edges (↔)."))
        next = _dag_authoring_arrow(target)
        if next === nothing
            push!(endpoints, _dag_authoring_endpoint(target))
            return endpoints
        end
        arrow = next
    end
    throw(ArgumentError(
        "Expected a node name, timed endpoint such as H(t), an arrow chain of literal node names, a bidirected edge (`X ↔ Y` or `bidirected(X, Y)`), or a query role.",
    ))
end

function _authored_dag(labels, arrows, query_roles)
    needs_digraph = any(((_, _, lag, _),) -> something(lag, 0) > 0, arrows)
    state = DAGState(; graph_kind=needs_digraph ? :digraph : :dag)
    for label in labels
        apply_command!(state, AddNode(NodeID(label), label))
    end
    for (source, target, lag, bidirected) in arrows
        if bidirected
            apply_command!(
                state,
                AddEdge(NodeID(source), NodeID(target); edge_type=Bidirected),
            )
        else
            apply_command!(state, AddEdge(NodeID(source), NodeID(target); lag=lag))
        end
    end
    roles = map(names -> NodeID[NodeID(name) for name in names], query_roles)
    apply_command!(state, SetQuery(DAGQuery(; roles...)))

    if !isempty(labels)
        graph = derive_graph(state).graph
        positions = compute_graph_layout(graph).positions
        for (id, position) in zip(state.semantics.order, positions)
            apply_command!(state, MoveNode(id, (Float64(position[1]), Float64(position[2]))))
        end
    end
    empty!(state.history.undo)
    return state
end

"""
    inspect_model(state::DAGState) -> NamedTuple

Read the current graph kind, nodes, edges and query as an independent report.
Node entries include the recorded metadata values for `temporal_support`,
`referent_id` and `value_representation`, with `nothing` for missing values.
The `authoring_defaults` entry describes the rules of [`@dag`](@ref).
The report marks provenance as `:untracked` because editable states record
current values without recording which ones came from individual declarations.

```julia
report = inspect_model(@dag begin
    grazing → recruitment
    exposure = grazing
    outcome = recruitment
end)
report.query.exposure
```
"""
function inspect_model(state::DAGState)
    nodes = map(state.semantics.order) do id
        node = node_state(state, id)
        metadata = node.metadata
        return (;
            node.id, node.label, node.node_type, node.position, metadata,
            temporal_support=get(metadata, :temporal_support, nothing),
            referent_id=get(metadata, :referent_id, nothing),
            value_representation=get(metadata, :value_representation, nothing),
        )
    end
    query = state.query
    return (;
        graph_kind=state.semantics.graph_kind,
        nodes,
        edges=deepcopy(state.semantics.edges),
        query=(;
            exposure=copy(query.exposure),
            outcome=copy(query.outcome),
            conditioning=copy(query.conditioning),
            latent=copy(query.latent),
            intervention_preview=copy(query.intervention_preview),
            query.estimand,
        ),
        provenance=:untracked,
        authoring_defaults=(;
            graph_kind=:dag, node_id=:label, node_type=Observed, edge_type=Directed,
            lag=nothing, layout=:automatic, estimand=:total,
            time_index=:optional,
        ),
    )
end
